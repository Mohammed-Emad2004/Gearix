using Shopify.Application.Services;
using System.Diagnostics;

namespace Shopify.Api.Services;

public sealed class OrderReservationExpirationService(
    IServiceScopeFactory scopeFactory,
    PaymentLifecycleMetrics metrics,
    TimeProvider clock,
    ILogger<OrderReservationExpirationService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(30));
        while (!stoppingToken.IsCancellationRequested)
        {
            var startedAt = clock.GetUtcNow().UtcDateTime;
            var cycleTimer = Stopwatch.StartNew();
            try
            {
                await using var scope = scopeFactory.CreateAsyncScope();
                var repository = scope.ServiceProvider.GetRequiredService<IOrderCheckoutRepository>();
                var count = await repository.ExpireDueOrdersAsync(clock.GetUtcNow().UtcDateTime, stoppingToken);
                metrics.Cycle("reservation_expiration", "completed", cycleTimer.Elapsed.TotalMilliseconds);
                logger.LogInformation("Reservation expiration cycle completed. Operation={Operation} TraceId={TraceId} StartedAtUtc={StartedAtUtc} CompletedAtUtc={CompletedAtUtc} DurationMs={DurationMs} RecordsSucceeded={RecordsSucceeded}.",
                    "reservation_expiration", System.Diagnostics.Activity.Current?.TraceId.ToString() ?? "background",
                    startedAt, clock.GetUtcNow().UtcDateTime, cycleTimer.Elapsed.TotalMilliseconds, count);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (OrderCheckoutException exception) when (exception.StatusCode == System.Net.HttpStatusCode.ServiceUnavailable)
            {
                metrics.Cycle("reservation_expiration", "skipped", cycleTimer.Elapsed.TotalMilliseconds);
                logger.LogWarning("Reservation expiration skipped. Reason {Reason}", "PaymentSchemaUnavailable");
            }
            catch (Exception exception)
            {
                metrics.Cycle("reservation_expiration", "failed", cycleTimer.Elapsed.TotalMilliseconds);
                logger.LogError("Reservation expiration pass failed. Failure type {FailureType}. No unverified release allowed.",
                    exception.GetType().Name);
            }

            try
            {
                if (!await timer.WaitForNextTickAsync(stoppingToken)) break;
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
        }
    }
}
