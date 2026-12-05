using Microsoft.Extensions.Options;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore;

namespace Shopify.Api.Services;

public sealed class PaymentReconciliationService(IServiceScopeFactory scopeFactory,
    PaymentGatewayOptions options, ILogger<PaymentReconciliationService> logger) : BackgroundService
{
    private readonly HashSet<Guid> _alerted = [];
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Enabled) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(options.ReconciliationIntervalSeconds));
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await using var scope = scopeFactory.CreateAsyncScope();
                var payments = scope.ServiceProvider.GetRequiredService<IPaymentService>();
                var count = await payments.ReconcilePendingAsync(stoppingToken);
                if (count > 0) logger.LogInformation("Payment reconciliation checked {AttemptCount} attempts.", count);
                if (options.SchemaReady)
                {
                    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
                    var reviewIds = await db.PaymentAttempts.AsNoTracking()
                        .Where(x => x.Status == PaymentAttemptStatuses.NeedsReview)
                        .Select(x => x.Id).Take(100).ToListAsync(stoppingToken);
                    foreach (var id in reviewIds.Where(_alerted.Add))
                        logger.LogWarning("Payment attempt {PaymentAttemptId} requires manual provider reconciliation.", id);
                }
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
            catch (Exception)
            {
                logger.LogWarning("Payment reconciliation pass failed; a later pass will retry safely.");
            }
            try { if (!await timer.WaitForNextTickAsync(stoppingToken)) break; }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { break; }
        }
    }
}
