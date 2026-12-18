using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Shopify.Api;
using Shopify.Api.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ControlledWorkerRegistrationTests
{
    [Theory]
    [InlineData("PaymentReconciliation:WorkerEnabled", null, true)]
    [InlineData("PaymentReconciliation:WorkerEnabled", "true", true)]
    [InlineData("PaymentReconciliation:WorkerEnabled", "false", false)]
    [InlineData("PaymentWebhookRetry:WorkerEnabled", null, true)]
    [InlineData("PaymentWebhookRetry:WorkerEnabled", "true", true)]
    [InlineData("PaymentWebhookRetry:WorkerEnabled", "false", false)]
    [InlineData("RefundReconciliation:WorkerEnabled", null, true)]
    [InlineData("RefundReconciliation:WorkerEnabled", "true", true)]
    [InlineData("RefundReconciliation:WorkerEnabled", "false", false)]
    [InlineData("PaymentNotifications:WorkerEnabled", null, true)]
    [InlineData("PaymentNotifications:WorkerEnabled", "true", true)]
    [InlineData("PaymentNotifications:WorkerEnabled", "false", false)]
    public void EachWorkerGateControlsItsHostedRegistration(string key, string? value, bool expected)
    {
        var settings = new Dictionary<string, string?>();
        if (value is not null) settings[key] = value;
        var config = new ConfigurationBuilder().AddInMemoryCollection(settings).Build();
        var services = new ServiceCollection();
        var workerType = key switch
        {
            "PaymentReconciliation:WorkerEnabled" => typeof(PaymentReconciliationService),
            "PaymentWebhookRetry:WorkerEnabled" => typeof(PaymentWebhookRetryService),
            "RefundReconciliation:WorkerEnabled" => typeof(RefundReconciliationService),
            _ => typeof(PaymentNotificationWorker)
        };
        switch (key)
        {
            case "PaymentReconciliation:WorkerEnabled":
                Program.AddControlledWorker<PaymentReconciliationService>(services, config, key);
                break;
            case "PaymentWebhookRetry:WorkerEnabled":
                Program.AddControlledWorker<PaymentWebhookRetryService>(services, config, key);
                break;
            case "RefundReconciliation:WorkerEnabled":
                Program.AddControlledWorker<RefundReconciliationService>(services, config, key);
                break;
            default:
                Program.AddControlledWorker<PaymentNotificationWorker>(services, config, key);
                break;
        }
        Assert.Equal(expected, services.Any(s => s.ServiceType == typeof(IHostedService) && s.ImplementationType == workerType));
    }
}
