using System.Collections.Concurrent;
using Shopify.Application.Services;

namespace Shopify.Infrastructure.Services;

/// <summary>Explicit development/test adapter. It never reports a successful charge.</summary>
public sealed class MockPaymentGateway : IPaymentGateway
{
    private readonly ConcurrentDictionary<string, GatewayCheckoutSession> _sessions = new(StringComparer.Ordinal);
    public string Provider => "Mock";
    public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new PaymentWebhookVerificationException();

    public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        var session = _sessions.GetOrAdd(request.ProviderIdempotencyKey, _ => new GatewayCheckoutSession(
            Provider, "mock_" + Guid.NewGuid().ToString("N"), null, null, request.PaymentAttemptId,
            request.AmountMinor, request.CurrencyCode, "open", "unpaid", null, 0, false, request.ExpiresAtUtc, DateTime.UtcNow, request.OrderId, "payment"));
        return Task.FromResult(session);
    }

    public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        return Task.FromResult(_sessions.Values.SingleOrDefault(x => x.SessionReference == sessionReference)
            ?? throw new PaymentGatewayException("MockSessionNotFound"));
    }

    public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken) =>
        throw new PaymentGatewayException("MockPaymentIntentNotSupported");
}
