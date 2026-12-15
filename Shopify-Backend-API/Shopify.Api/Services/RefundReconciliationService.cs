using System.Diagnostics;
using Shopify.Application.Services;

namespace Shopify.Api.Services;

/// <summary>Read-only provider recovery worker. This type has no IRefundGateway/CreateAsync dependency.</summary>
public sealed class RefundReconciliationService(IServiceScopeFactory scopes, RefundOptions options,
    TimeProvider clock, PaymentLifecycleMetrics metrics, ILogger<RefundReconciliationService> logger) : BackgroundService
{
    private DateTime? _lastExternalDiscoveryUtc;
    private DateTime? _cursorVerifiedAtUtc;
    private Guid? _cursorTransactionId;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.SchemaReady) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(30));
        while (!stoppingToken.IsCancellationRequested)
        {
            var cycle = Stopwatch.StartNew();
            var examined = 0;
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                var repository = scope.ServiceProvider.GetRequiredService<IRefundRepository>();
                var candidates = await repository.GetDueRecoveryCandidatesAsync(clock.GetUtcNow().UtcDateTime, 50, stoppingToken);
                var gateway = scope.ServiceProvider.GetRequiredService<IGatewayRefundReader>();
                foreach (var candidate in candidates)
                {
                    stoppingToken.ThrowIfCancellationRequested();
                    examined++;
                    var probeTimer = Stopwatch.StartNew();
                    try
                    {
                        await gateway.VerifyConfiguredAccountAsync(stoppingToken);
                        var charge = await gateway.ResolveCapturedChargeAsync(candidate.OriginalTransactionId, stoppingToken);
                        var listed = await gateway.ListAsync(charge.ChargeReference, stoppingToken);
                        var chargeRefunded = await gateway.GetChargeAmountRefundedAsync(charge.ChargeReference, stoppingToken);
                        var newlyDiscovered = await repository.DiscoverExternalRefundsAsync(candidate.OriginalTransactionId, charge, listed,
                            chargeRefunded, clock.GetUtcNow().UtcDateTime, stoppingToken);
                        for (var i = 0; i < newlyDiscovered; i++) metrics.RefundExternalDiscovered();
                        ProviderRefundEvidence? matched = null;
                        if (candidate.ProviderRefundReference is not null)
                            matched = await gateway.GetAsync(candidate.ProviderRefundReference, stoppingToken);
                        else
                        {
                            var matching = listed.Where(x => string.Equals(x.RequestId, candidate.RequestMetadata, StringComparison.Ordinal)).ToArray();
                            if (matching.Length == 1) matched = await gateway.GetAsync(matching[0].RefundReference, stoppingToken);
                            else if (matching.Length > 1)
                                await repository.MarkNeedsReviewAsync(candidate.Id, "DuplicateProviderRefundEvidence",
                                    clock.GetUtcNow().UtcDateTime, "ProviderPoll", stoppingToken);
                        }

                        if (matched is null)
                        {
                            await repository.RecordProbeOutcomeAsync(candidate.Id, false, "provider_refund_not_found",
                                clock.GetUtcNow().UtcDateTime, options, stoppingToken);
                            metrics.RefundProbe("not_found", probeTimer.Elapsed.TotalMilliseconds);
                            continue;
                        }
                        var actualRequest = await repository.FindRequestIdAsync(matched.RefundReference, matched.RequestId, stoppingToken);
                        if (actualRequest != candidate.Id)
                        {
                            await repository.MarkNeedsReviewAsync(candidate.Id, "RefundCorrelationMismatch",
                                clock.GetUtcNow().UtcDateTime, "ProviderPoll", stoppingToken);
                            metrics.RefundProbe("correlation_conflict", probeTimer.Elapsed.TotalMilliseconds);
                            continue;
                        }
                        await repository.ApplyProviderStateAsync(candidate.Id, matched, clock.GetUtcNow().UtcDateTime,
                            "ProviderPoll", stoppingToken);
                        metrics.RefundOutcome(matched.Status switch { "succeeded" => "succeeded", "failed" => "failed", "canceled" => "canceled", _ => "pending" });
                        metrics.RefundProbe("verified", probeTimer.Elapsed.TotalMilliseconds);
                        await repository.RecordProbeOutcomeAsync(candidate.Id, true, "provider_refund_found",
                            clock.GetUtcNow().UtcDateTime, options, stoppingToken);
                    }
                    catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { throw; }
                    catch
                    {
                        await repository.RecordProbeOutcomeAsync(candidate.Id, false, "provider_retrieval_failed",
                            clock.GetUtcNow().UtcDateTime, options, stoppingToken);
                        metrics.RefundProbe("provider_failure", probeTimer.Elapsed.TotalMilliseconds);
                    }
                }
                await DiscoverExternalForDueChargesAsync(repository, gateway, stoppingToken);
                var backlog = await repository.GetQueueSnapshotAsync(clock.GetUtcNow().UtcDateTime, stoppingToken);
                metrics.RefundBacklog(backlog.NeedsReview, backlog.OldestUnknownAgeSeconds);
                metrics.Cycle("refund_reconciliation", "completed", cycle.Elapsed.TotalMilliseconds);
                logger.LogInformation("Refund reconciliation cycle completed. Operation={Operation} CycleId={CycleId} RecordsExamined={RecordsExamined} DurationMs={DurationMs} Result={Result}.",
                    "refund_reconciliation", Activity.Current?.TraceId.ToString() ?? "background", examined,
                    cycle.Elapsed.TotalMilliseconds, "completed");
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
            catch (Exception)
            {
                logger.LogWarning("Refund reconciliation cycle failed. Operation={Operation} DurationMs={DurationMs} Result={Result}.",
                    "refund_reconciliation", cycle.Elapsed.TotalMilliseconds, "failed");
            }
            try { if (!await timer.WaitForNextTickAsync(stoppingToken)) break; }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
        }
    }

    public async Task<int> DiscoverExternalForDueChargesAsync(IRefundRepository repository, IGatewayRefundReader gateway,
        CancellationToken cancellationToken)
    {
        if (!options.Enabled || !options.SchemaReady || string.IsNullOrWhiteSpace(options.ExpectedAccountId) ||
            options.ExternalDiscoveryIntervalMinutes <= 0 || options.ExternalDiscoveryBatchSize <= 0)
            return 0;

        var nowUtc = clock.GetUtcNow().UtcDateTime;
        if (_lastExternalDiscoveryUtc is DateTime last &&
            nowUtc - last < TimeSpan.FromMinutes(options.ExternalDiscoveryIntervalMinutes))
            return 0;

        _lastExternalDiscoveryUtc = nowUtc;
        var batchSize = Math.Clamp(options.ExternalDiscoveryBatchSize, 1, 10);
        var charges = await repository.GetDueExternalDiscoveryChargesAsync(_cursorVerifiedAtUtc, _cursorTransactionId, batchSize, cancellationToken);
        if (charges.Count == 0 && (_cursorVerifiedAtUtc is not null || _cursorTransactionId is not null))
        {
            _cursorVerifiedAtUtc = null;
            _cursorTransactionId = null;
            charges = await repository.GetDueExternalDiscoveryChargesAsync(null, null, batchSize, cancellationToken);
        }
        if (charges.Count == 0) return 0;

        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        var discoveredTotal = 0;
        foreach (var candidate in charges)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                var evidence = await gateway.ResolveCapturedChargeAsync(candidate.TransactionId, cancellationToken);
                var listed = await gateway.ListAsync(evidence.ChargeReference, cancellationToken);
                var amountRefunded = await gateway.GetChargeAmountRefundedAsync(evidence.ChargeReference, cancellationToken);
                var discovered = await repository.DiscoverExternalRefundsAsync(candidate.TransactionId, evidence, listed,
                    amountRefunded, clock.GetUtcNow().UtcDateTime, cancellationToken);
                discoveredTotal += discovered;
                for (var i = 0; i < discovered; i++) metrics.RefundExternalDiscovered();
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
            catch (InvalidOperationException)
            {
                await repository.LatchOrderRequiresReviewAsync(candidate.TransactionId, "ExternalDiscoveryEvidenceConflict",
                    clock.GetUtcNow().UtcDateTime, cancellationToken);
            }
            catch
            {
                // Transient provider read failures skip this charge cleanly until the next scheduled sweep.
            }
        }

        if (charges.Count < batchSize)
        {
            _cursorVerifiedAtUtc = null;
            _cursorTransactionId = null;
        }
        else
        {
            var lastCharge = charges[^1];
            _cursorVerifiedAtUtc = lastCharge.VerifiedAtUtc;
            _cursorTransactionId = lastCharge.TransactionId;
        }
        return discoveredTotal;
    }
}
