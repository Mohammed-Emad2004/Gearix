using System.Net;
using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentWebhookRetryPolicyTests
{
    [Fact]
    public void FirstRetryUsesAtLeastThirtySecondsAndBoundedJitter()
    {
        var now = new DateTime(2026, 12, 14, 12, 0, 0, DateTimeKind.Utc);
        Assert.Equal(now.AddSeconds(30), PaymentWebhookRetryPolicy.NextAttemptUtc(now, 1, 0));
        Assert.Equal(now.AddSeconds(35), PaymentWebhookRetryPolicy.NextAttemptUtc(now, 1, 5));
        Assert.Throws<ArgumentOutOfRangeException>(() => PaymentWebhookRetryPolicy.NextAttemptUtc(now, 1, 6));
    }

    [Fact]
    public void ExponentialDelayIsCappedAtThirtyMinutes()
    {
        var now = DateTime.UtcNow;
        Assert.Equal(now.AddSeconds(960), PaymentWebhookRetryPolicy.NextAttemptUtc(now, 6, 0));
        Assert.Equal(now.AddSeconds(1800), PaymentWebhookRetryPolicy.NextAttemptUtc(now, 7, 0));
        Assert.Null(PaymentWebhookRetryPolicy.NextAttemptUtc(now, 8, 0));
    }

    [Theory]
    [InlineData(1, 30)]
    [InlineData(2, 60)]
    [InlineData(3, 120)]
    [InlineData(4, 240)]
    public void RetryDelayDoublesBeforeCap(int failedClaims, int expectedSeconds) =>
        Assert.Equal(DateTime.UnixEpoch.AddSeconds(expectedSeconds),
            PaymentWebhookRetryPolicy.NextAttemptUtc(DateTime.UnixEpoch, failedClaims, 0));

    [Theory]
    [InlineData("Unknown", 1)]
    [InlineData("NeedsReview", 23 * 60)]
    public async Task RepostingAnExistingAttemptWithoutSessionNeverCreatesAnotherSession(string status, int ageMinutes)
    {
        var attempt = new PaymentAttemptRecord(Guid.NewGuid(), 7, "test-owner", "Stripe", 25000, "EGP", status,
            "key-hash", "FULL_ORDER_EGP_V1", "provider-key", null, null,
            DateTime.UtcNow.AddMinutes(-ageMinutes), null, null, 0, null, [1]);
        var repository = new ExistingAttemptRepository(attempt);
        var gateway = new NoCreateGateway();
        var service = new PaymentService(repository, gateway, new PaymentGatewayOptions { Enabled = true, SchemaReady = true });

        if (status == "Unknown")
        {
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                service.CreateFullPaymentAttemptAsync("test-owner", 7, "same-client-key", default));
            Assert.Equal(HttpStatusCode.Conflict, error.StatusCode);
        }
        else
        {
            var response = await service.CreateFullPaymentAttemptAsync("test-owner", 7, "same-client-key", default);
            Assert.Equal("NeedsReview", response.Status);
            Assert.Null(response.HostedCheckoutUrl);
        }
        Assert.Equal(0, gateway.CreateCalls);
    }

    private sealed class NoCreateGateway : IPaymentGateway
    {
        public int CreateCalls { get; private set; }
        public string Provider => "Stripe";
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new NotSupportedException();
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken)
        { CreateCalls++; throw new InvalidOperationException("Session creation must not occur for an existing unresolved attempt."); }
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken) => throw new NotSupportedException();
    }

    private sealed class ExistingAttemptRepository(PaymentAttemptRecord attempt) : IPaymentRepository
    {
        public Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(string userId, int orderId, string provider,
            string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken) =>
            Task.FromResult(new PaymentAttemptRegistration(attempt, true));
        public Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => Task.FromResult<PaymentAttemptRecord?>(attempt);
        public Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) => Task.FromResult<PaymentAttemptRecord?>(attempt);
        public Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken) => Task.FromResult<PaymentAttemptRecord?>(null);
        public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken) => Task.FromResult<PaymentHistoryResponse?>(null);
        public Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) => Task.FromResult<IReadOnlyList<Guid>>([]);
        public Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken) => Task.CompletedTask;
        public Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedVersion = null) => Task.CompletedTask;
        public Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedWebhookVersion = null) => Task.CompletedTask;
        public Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken) => Task.FromResult(new PaymentWebhookRegistration(Guid.NewGuid(), false, false));
    }
}
