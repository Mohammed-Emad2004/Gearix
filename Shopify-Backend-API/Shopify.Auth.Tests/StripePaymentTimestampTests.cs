using System.Net;
using System.Text.Json;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class StripePaymentTimestampTests
{
    [Fact]
    public async Task K3_DistinctClocks_PaymentIntentCreationDoesNotBecomeCollectionTime()
    {
        var createdUnix = 1_797_269_400L;
        var attemptId = Guid.NewGuid();
        var body = JsonSerializer.Serialize(new
        {
            id = "pi_test_evidence", @object = "payment_intent", amount = 25000,
            amount_received = 25000, currency = "egp", status = "succeeded",
            livemode = false, created = createdUnix,
            metadata = new Dictionary<string, string>
            {
                ["gearix_payment_attempt_id"] = attemptId.ToString("D"),
                ["gearix_order_id"] = "3"
            }
        });
        var gateway = new StripePaymentGateway(
            new StripeSecrets { SecretKey = "sk_test_synthetic" },
            new PaymentGatewayOptions { RequestTimeoutSeconds = 2 },
            new StubHttpClientFactory(() => new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(body, System.Text.Encoding.UTF8, "application/json")
            }));

        var evidence = await gateway.GetPaymentIntentAsync("pi_test_evidence", default);

        Assert.Equal(DateTimeOffset.FromUnixTimeSeconds(createdUnix).UtcDateTime, evidence.ProviderCreatedAtUtc);
        Assert.Null(evidence.ProviderCollectedAtUtc);
        Assert.Null(evidence.ProviderUpdatedAtUtc);
    }

    private sealed class StubHttpClientFactory(Func<HttpResponseMessage> response) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(new Handler(response), disposeHandler: true);
    }

    private sealed class Handler(Func<HttpResponseMessage> response) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(response());
    }
}
