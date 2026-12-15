using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Api.Services;

public sealed class PaymentWebhookRetryService(IServiceScopeFactory scopeFactory, PaymentGatewayOptions options,
    PaymentLifecycleMetrics metrics, TimeProvider clock, ILogger<PaymentWebhookRetryService> logger) : BackgroundService
{

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Enabled || !options.SchemaReady) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(Math.Clamp(options.WebhookPollIntervalSeconds, 1, 60)));
        while (!stoppingToken.IsCancellationRequested)
        {
            var startedAtUtc = clock.GetUtcNow().UtcDateTime;
            var cycle = Stopwatch.StartNew();
            try
            {
                IReadOnlyList<WebhookEventClaim> claims;
                await using (var scope = scopeFactory.CreateAsyncScope())
                {
                    var inbox = scope.ServiceProvider.GetRequiredService<IPaymentWebhookInboxRepository>();
                    var now = clock.GetUtcNow().UtcDateTime;
                    var queue = await inbox.GetQueueSnapshotAsync(now, stoppingToken);
                    metrics.QueueSnapshot(queue.Received, queue.Retry, queue.Processing, queue.NeedsReview,
                        queue.OldestPendingAgeSeconds, queue.OldestRetryAgeSeconds, queue.MaximumPendingAgeSeconds);
                    metrics.ExpiredLeases(queue.ExpiredLeases);
                    if (queue.ExpiredLeases > 0)
                        logger.LogWarning("Payment webhook lease recovery observed {ExpiredLeaseCount} expired leases.", queue.ExpiredLeases);
                    // Allow room for the bounded Session and PaymentIntent reads plus persistence.
                    // Fencing remains the correctness boundary if the provider takes longer.
                    var minimumProviderWindow = checked(options.RequestTimeoutSeconds * 2 + 30);
                    var leaseSeconds = Math.Clamp(Math.Max(options.WebhookLeaseSeconds, minimumProviderWindow), 30, 300);
                    claims = await inbox.ClaimDueAsync(now, now.AddSeconds(leaseSeconds),
                        Math.Clamp(options.WebhookBatchSize, 1, 100), stoppingToken);
                }
                foreach (var _ in claims) metrics.WorkerResult("claimed", 0);
                var succeeded = 0;
                var retried = 0;
                var needsReview = 0;
                var leaseLost = 0;

                foreach (var claim in claims)
                {
                    stoppingToken.ThrowIfCancellationRequested();
                    var elapsed = Stopwatch.StartNew();
                    try
                    {
                        await using var scope = scopeFactory.CreateAsyncScope();
                        var result = await scope.ServiceProvider.GetRequiredService<IPaymentService>()
                            .ProcessWebhookEventAsync(claim, stoppingToken);
                        if (result == PaymentWebhookStatuses.NeedsReview)
                        {
                            needsReview++;
                            metrics.WorkerResult("needs_review", elapsed.Elapsed.TotalMilliseconds);
                        }
                        else
                        {
                            succeeded++;
                            metrics.WorkerResult("processed", elapsed.Elapsed.TotalMilliseconds);
                        }
                        logger.LogInformation("Payment webhook operation completed. EventType={EventType} Attempt={Attempt} DurationMs={DurationMs} Result={Result}.",
                            claim.EventType, claim.ProcessingAttempts, elapsed.Elapsed.TotalMilliseconds, result);
                    }
                    catch (PaymentWebhookLeaseLostException)
                    {
                        leaseLost++;
                        metrics.WorkerResult("lease_lost", elapsed.Elapsed.TotalMilliseconds);
                        logger.LogWarning("Payment webhook finalization rejected a stale lease. EventType={EventType} Attempt={Attempt}.",
                            claim.EventType, claim.ProcessingAttempts);
                    }
                    catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { throw; }
                    catch (PaymentWebhookReviewException ex)
                    {
                        // A correlated review carries the proven attempt so the event is linked
                        // to the attempt and order it belongs to; ambiguous evidence keeps the
                        // claim's existing link (normally null) for manual triage.
                        await FinishAsync(claim, PaymentWebhookStatuses.NeedsReview, ex.SafeCategory,
                            claim.PaymentAttemptId ?? ex.PaymentAttemptId, null, stoppingToken);
                        needsReview++;
                        metrics.WorkerResult("needs_review", elapsed.Elapsed.TotalMilliseconds);
                        logger.LogWarning("Payment webhook requires review. EventType={EventType} Attempt={Attempt} Category={Category} DurationMs={DurationMs}.",
                            claim.EventType, claim.ProcessingAttempts, ex.SafeCategory, elapsed.Elapsed.TotalMilliseconds);
                    }
                    catch (Exception ex)
                    {
                        var category = ex is PaymentGatewayException gateway ? gateway.SafeCategory :
                            ex is PaymentWebhookRetryException retry ? retry.SafeCategory : "ProcessingFailure";
                        var exhausted = claim.ProcessingAttempts >= PaymentWebhookRetryPolicy.MaximumClaims;
                        var next = PaymentWebhookRetryPolicy.NextAttemptUtc(clock.GetUtcNow().UtcDateTime,
                            claim.ProcessingAttempts, exhausted ? 0 : Random.Shared.Next(0,
                                Math.Max(1, Math.Min(PaymentWebhookRetryPolicy.MaximumDelaySeconds,
                                    PaymentWebhookRetryPolicy.InitialDelaySeconds * (1 << Math.Min(claim.ProcessingAttempts - 1, 6))) / 5)));
                        if (next.HasValue) metrics.RetryDelay((next.Value - clock.GetUtcNow().UtcDateTime).TotalSeconds);
                        await FinishAsync(claim, exhausted ? PaymentWebhookStatuses.NeedsReview : PaymentWebhookStatuses.Retry,
                            exhausted ? "RetryLimitReached" : category, claim.PaymentAttemptId, next, stoppingToken);
                        if (exhausted) needsReview++; else retried++;
                        metrics.WorkerResult(exhausted ? "needs_review" : "retry", elapsed.Elapsed.TotalMilliseconds);
                        logger.LogWarning("Payment webhook processing did not complete. EventType={EventType} Attempt={Attempt} Category={Category} DurationMs={DurationMs} Result={Result}.",
                            claim.EventType, claim.ProcessingAttempts, exhausted ? "RetryLimitReached" : category,
                            elapsed.Elapsed.TotalMilliseconds, exhausted ? "NeedsReview" : "Retry");
                    }
                }
                metrics.Cycle("webhook_worker", "completed", cycle.Elapsed.TotalMilliseconds);
                if (claims.Count > 0)
                    logger.LogInformation("Webhook worker cycle completed. Operation={Operation} TraceId={TraceId} StartedAtUtc={StartedAtUtc} CompletedAtUtc={CompletedAtUtc} DurationMs={DurationMs} RecordsExamined={RecordsExamined} RecordsSucceeded={RecordsSucceeded} RecordsFailed={RecordsFailed} RetryCount={RetryCount} NeedsReviewCount={NeedsReviewCount} LeaseLostCount={LeaseLostCount}.",
                        "webhook_retry", System.Diagnostics.Activity.Current?.TraceId.ToString() ?? "background", startedAtUtc,
                        clock.GetUtcNow().UtcDateTime, cycle.Elapsed.TotalMilliseconds, claims.Count, succeeded,
                        retried + needsReview + leaseLost, retried, needsReview, leaseLost);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
            catch (Exception)
            {
                metrics.Cycle("webhook_worker", "failed", cycle.Elapsed.TotalMilliseconds);
                logger.LogWarning("Payment webhook worker cycle failed; durable inbox records remain eligible for recovery.");
            }

            try { if (!await timer.WaitForNextTickAsync(stoppingToken)) break; }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
        }
    }

    private async Task FinishAsync(WebhookEventClaim claim, string status, string category,
        Guid? attemptId, DateTime? nextAttemptAtUtc, CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        await scope.ServiceProvider.GetRequiredService<IPaymentWebhookInboxRepository>().CompleteClaimAsync(
            claim, status, attemptId, category, clock.GetUtcNow().UtcDateTime,
            nextAttemptAtUtc, cancellationToken);
    }

}
