using Microsoft.Extensions.Options;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;
using System.Diagnostics;

namespace Shopify.Api.Services;

public sealed class PaymentReconciliationService(IServiceScopeFactory scopeFactory,
    PaymentGatewayOptions options, PaymentLifecycleMetrics metrics, TimeProvider clock,
    ILogger<PaymentReconciliationService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Enabled) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(options.ReconciliationIntervalSeconds));
        while (!stoppingToken.IsCancellationRequested)
        {
            var startedAtUtc = clock.GetUtcNow().UtcDateTime;
            var cycle = Stopwatch.StartNew();
            try
            {
                await using var scope = scopeFactory.CreateAsyncScope();
                var payments = scope.ServiceProvider.GetRequiredService<IPaymentService>();
                var count = await payments.ReconcilePendingAsync(stoppingToken);
                metrics.Cycle("payment_reconciliation", "completed", cycle.Elapsed.TotalMilliseconds);
                logger.LogInformation("Payment reconciliation cycle completed. Operation={Operation} CycleId={CycleId} StartedAtUtc={StartedAtUtc} CompletedAtUtc={CompletedAtUtc} DurationMs={DurationMs} RecordsSucceeded={RecordsSucceeded} Result={Result}.",
                    "payment_reconciliation", TraceId(), startedAtUtc,
                    clock.GetUtcNow().UtcDateTime, cycle.Elapsed.TotalMilliseconds, count, "completed");
                if (options.SchemaReady)
                {
                    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
                    var reviewCount = await db.PaymentAttempts.AsNoTracking()
                        .LongCountAsync(x => x.Status == PaymentAttemptStatuses.NeedsReview, stoppingToken);
                    if (reviewCount > 0) logger.LogWarning("Payment reconciliation review backlog is {ReviewCount} records.", reviewCount);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
            catch (Exception)
            {
                metrics.Cycle("payment_reconciliation", "failed", cycle.Elapsed.TotalMilliseconds);
                logger.LogWarning("Payment reconciliation pass failed; a later pass will retry safely.");
            }
            try { if (!await timer.WaitForNextTickAsync(stoppingToken)) break; }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
        }
    }

    private static string TraceId() => System.Diagnostics.Activity.Current?.TraceId.ToString() ?? "background";
}
