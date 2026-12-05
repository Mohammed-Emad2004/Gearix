using Shopify.Application.Services;

namespace Shopify.Infrastructure.Services;

/// <summary>Fail-closed adapter used while payment functionality is disabled.</summary>
public sealed class DisabledPaymentGateway : IPaymentGateway
{
    public string Provider => "Stripe";
    public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new PaymentWebhookVerificationException();
    public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken) =>
        throw new PaymentGatewayException("PaymentsDisabled");
    public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken) =>
        throw new PaymentGatewayException("PaymentsDisabled");
    public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken) =>
        throw new PaymentGatewayException("PaymentsDisabled");
}
