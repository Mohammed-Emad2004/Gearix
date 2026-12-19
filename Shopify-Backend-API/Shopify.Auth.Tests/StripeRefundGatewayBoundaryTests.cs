using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class StripeRefundGatewayBoundaryTests
{
    private const string ExpectedAccountId = "acct_1UijIFKF3Vpirb9i";

    [Fact]
    public async Task LiveSecretIsRejectedBeforeAnyHttpRequest()
    {
        var handler = new CountingHandler("{}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_live_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        Assert.Equal(0, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task EmptySecretDoesNotThrowOnConstructionAndFailsClosedBeforeAnyHttpRequest()
    {
        var handler = new CountingHandler("{}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = string.Empty },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.ListAsync("ch_fixture", CancellationToken.None));
        Assert.Equal(0, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task MatchingAccountIdSucceedsWithoutLivemodeProperty()
    {
        var handler = new CountingHandler("{\"id\":\"acct_1UijIFKF3Vpirb9i\"}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var factory = new TestClientFactory(handler);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, factory);
        await gateway.VerifyConfiguredAccountAsync(CancellationToken.None);
        Assert.Equal(1, handler.Calls);
        Assert.True(handler.BearerCredentialSent);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task ConfiguredTestAccountMismatchIsRejected()
    {
        var handler = new CountingHandler("{\"id\":\"acct_different0000000\"}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));
        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        await db.DisposeAsync();
    }

    [Fact]
    public async Task MissingAccountIdIsRejected()
    {
        var handler = new CountingHandler("{\"object\":\"account\"}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        Assert.Equal(1, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task NonStringAccountIdIsRejected()
    {
        var handler = new CountingHandler("{\"id\":123}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        Assert.Equal(1, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task MissingExpectedAccountConfigurationIsRejectedBeforeHttpRequest()
    {
        var handler = new CountingHandler("{\"id\":\"acct_1UijIFKF3Vpirb9i\"}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = " " }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        Assert.Equal(0, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task InvalidExpectedAccountConfigurationIsRejected()
    {
        var handler = new CountingHandler("{\"id\":\"acct_1UijIFKF3Vpirb9i\"}");
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = "acct_invalid" }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.VerifyConfiguredAccountAsync(CancellationToken.None));
        Assert.Equal(1, handler.Calls);
        await db.DisposeAsync();
    }

    [Fact]
    public async Task OriginalPaymentIntentMustMatchOrderAndAttemptMetadataBeforeChargeResolution()
    {
        var transactionId = Guid.NewGuid();
        var attemptId = Guid.NewGuid();
        var orderId = 42;
        var handler = new StripeEvidenceHandler(transactionId, orderId + 1, attemptId);
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        db.PaymentTransactions.Add(new Shopify.Domain.Entities.PaymentTransaction
        {
            Id = transactionId, OrderId = orderId, PaymentAttemptId = attemptId, Provider = "Stripe",
            ProviderTransactionReference = "pi_" + transactionId.ToString("N"), Type = "Charge", Status = "Succeeded",
            AmountMinor = 10000, CurrencyCode = "EGP", ProviderTransactionAtUtc = DateTime.UtcNow
        });
        await db.SaveChangesAsync();
        var gateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccountId }, new TestClientFactory(handler));

        await Assert.ThrowsAsync<InvalidOperationException>(() => gateway.ResolveCapturedChargeAsync(transactionId, CancellationToken.None));
        Assert.Equal(1, handler.Calls);
        await db.DisposeAsync();
    }

    private sealed class CountingHandler(string body) : HttpMessageHandler
    {
        public int Calls { get; private set; }
        public bool BearerCredentialSent { get; private set; }
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Calls++;
            BearerCredentialSent = request.Headers.Authorization?.Scheme == "Bearer" && request.Headers.Authorization.Parameter == "sk_test_fixture";
            return Task.FromResult(new HttpResponseMessage(System.Net.HttpStatusCode.OK)
            { Content = new StringContent(body) });
        }
    }

    private sealed class TestClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }

    private sealed class StripeEvidenceHandler(Guid transactionId, int metadataOrderId, Guid attemptId) : HttpMessageHandler
    {
        public int Calls { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Calls++;
            var uri = request.RequestUri!;
            var body = uri.AbsolutePath.Contains("payment_intents", StringComparison.Ordinal)
                ? $$"""{"id":"pi_{{transactionId:N}}","object":"payment_intent","livemode":false,"amount":10000,"amount_received":10000,"currency":"egp","metadata":{"gearix_order_id":"{{metadataOrderId}}","gearix_payment_attempt_id":"{{attemptId:D}}"},"latest_charge":"ch_fixture"}"""
                : $$"""{"object":"list","data":[{"id":"ch_fixture","object":"charge","livemode":false,"payment_intent":"pi_{{transactionId:N}}","captured":true,"paid":true,"status":"succeeded","amount":10000,"amount_captured":10000,"amount_refunded":0,"currency":"egp"}],"has_more":false}""";
            return Task.FromResult(new HttpResponseMessage(System.Net.HttpStatusCode.OK) { Content = new StringContent(body) });
        }
    }
}
