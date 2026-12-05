using Microsoft.Extensions.Options;
using Shopify.Application.Services;

namespace Shopify.Api.Services;

public sealed class OrderReservationExpirationService(
    IServiceScopeFactory scopeFactory,
    ILogger<OrderReservationExpirationService> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(30));
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await using var scope = scopeFactory.CreateAsyncScope();
                var repository = scope.ServiceProvider.GetRequiredService<IOrderCheckoutRepository>();
                var count = await repository.ExpireDueOrdersAsync(DateTime.UtcNow, stoppingToken);
                if (count > 0) logger.LogInformation("Expired {OrderCount} unpaid order reservations.", count);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception exception)
            {
                logger.LogError(exception, "Order reservation expiration pass failed.");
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
