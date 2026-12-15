using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentServiceClockTests
{
    [Fact]
    public async Task K3_DistinctClocks_UsesSessionExpiryAndReturnsNullWhenUnknown()
    {
        var attemptId = Guid.NewGuid();
        var scheduledReconciliation = new DateTime(2026, 12, 14, 12, 1, 0, DateTimeKind.Utc);
        var sessionExpiry = new DateTime(2026, 12, 14, 13, 0, 0, DateTimeKind.Utc);
        var attempt = new PaymentAttemptRecord(attemptId, 3, "owner", "Stripe", 25000, "EGP",
            "RequiresCustomerAction", "key", "FULL_ORDER_EGP_V1", "provider-key", "cs_test_original",
            null, DateTime.UtcNow, null, scheduledReconciliation, 0, null);
        var repository = new ClockRepository(attempt);
        var gateway = new ClockGateway(sessionExpiry, attemptId);
        var service = new PaymentService(repository, gateway, new PaymentGatewayOptions { Enabled = true, SchemaReady = true });

        var response = await service.GetAttemptAsync("owner", 3, attemptId, default);
        Assert.Equal(sessionExpiry, response!.ExpiresAtUtc);
        Assert.NotEqual(scheduledReconciliation, response.ExpiresAtUtc);

        gateway.Expiry = null;
        var unknown = await service.GetAttemptAsync("owner", 3, attemptId, default);
        Assert.Null(unknown!.ExpiresAtUtc);
    }

    private sealed class ClockGateway(DateTime? expiry, Guid attemptId) : IPaymentGateway
    {
        public DateTime? Expiry { get; set; } = expiry;
        public Guid AttemptId { get; } = attemptId;
        public string Provider => "Stripe";
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new NotSupportedException();
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken) => Task.FromResult(
            new GatewayCheckoutSession("Stripe", sessionReference, null,
                "https://checkout.stripe.com/c/pay/" + sessionReference, AttemptId, 25000, "EGP", "open", "unpaid", null,
                0, false, Expiry, null, 3, "payment"));
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken) => throw new NotSupportedException();
    }

    private sealed class ClockRepository(PaymentAttemptRecord attempt) : IPaymentRepository
    {
        public Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(string userId, int orderId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => Task.FromResult<PaymentAttemptRecord?>(attempt);
        public Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedVersion = null) => throw new NotSupportedException();
        public Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedWebhookVersion = null) => throw new NotSupportedException();
        public Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken) => throw new NotSupportedException();
    }
}
