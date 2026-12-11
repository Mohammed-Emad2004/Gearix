using Stripe;
using Stripe.Checkout;
using Shopify.Application.Services;
using Microsoft.Extensions.Http;

namespace Shopify.Infrastructure.Services;

public sealed class StripePaymentGateway(StripeSecrets secrets, PaymentGatewayOptions options, IHttpClientFactory httpClientFactory) : IPaymentGateway
{
    private readonly StripeClient _client = new(secrets.SecretKey ?? string.Empty,
        httpClient: new SystemNetHttpClient(httpClientFactory.CreateClient("StripeGateway"), maxNetworkRetries: 0));
    public static string SdkApiVersion => StripeConfiguration.ApiVersion;
    public static bool IsCompatibleWebhookApiVersion(string? eventApiVersion) =>
        !string.IsNullOrWhiteSpace(eventApiVersion) &&
        EventUtility.IsCompatibleApiVersion(SdkApiVersion, eventApiVersion);
    public string Provider => "Stripe";

    public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature)
    {
        if (!StripeConfigurationValidator.IsWebhookSigningSecret(secrets.WebhookSecret)) throw new PaymentWebhookVerificationException();
        Event ev;
        try
        {
            ev = EventUtility.ConstructEvent(rawBody, signature, secrets.WebhookSecret,
                options.WebhookToleranceSeconds, throwOnApiVersionMismatch: true);
        }
        catch (Exception ex) when (ex is StripeException or ArgumentException or FormatException)
        { throw new PaymentWebhookVerificationException(); }
        string? objectRef = null;
        string? objectType = null;
        Guid? attemptId = null;
        if (ev.Data?.Object is Session session)
        {
            objectRef = session.Id; objectType = "checkout.session";
            if (session.Metadata?.TryGetValue("gearix_payment_attempt_id", out var sessionAttempt) == true && Guid.TryParse(sessionAttempt, out var parsed)) attemptId = parsed;
        }
        else if (ev.Data?.Object is PaymentIntent intent)
        {
            objectRef = intent.Id; objectType = "payment_intent";
            if (intent.Metadata?.TryGetValue("gearix_payment_attempt_id", out var intentAttempt) == true && Guid.TryParse(intentAttempt, out var parsed)) attemptId = parsed;
        }
        return new("Stripe", ev.Id, ev.Type, ev.ApiVersion ?? "", ev.Livemode, objectRef, objectType, attemptId);
    }

    public async Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromSeconds(options.RequestTimeoutSeconds));
        var service = new SessionService(_client);
        Session created;
        try { created = await service.CreateAsync(new SessionCreateOptions
        {
            Mode = "payment",
            AllowedPaymentMethodTypes = ["card"],
            SuccessUrl = request.SuccessUrl,
            CancelUrl = request.CancelUrl,
            ExpiresAt = request.ExpiresAtUtc,
            AllowPromotionCodes = false,
            Metadata = new Dictionary<string, string>
            {
                ["gearix_payment_attempt_id"] = request.PaymentAttemptId.ToString("D"),
                ["gearix_order_id"] = request.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture)
            },
            PaymentIntentData = new SessionPaymentIntentDataOptions
            {
                Metadata = new Dictionary<string, string>
                {
                    ["gearix_payment_attempt_id"] = request.PaymentAttemptId.ToString("D"),
                    ["gearix_order_id"] = request.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture)
                }
            },
            LineItems =
            [
                new SessionLineItemOptions
                {
                    Quantity = 1,
                    PriceData = new SessionLineItemPriceDataOptions
                    {
                        Currency = request.CurrencyCode.ToLowerInvariant(),
                        UnitAmount = request.AmountMinor,
                        ProductData = new SessionLineItemPriceDataProductDataOptions { Name = $"Gearix order {request.OrderId}" }
                    }
                }
            ]
        }, new RequestOptions { IdempotencyKey = request.ProviderIdempotencyKey }, timeout.Token); }
        catch (StripeException) { throw new PaymentGatewayException("ProviderRequestUncertain"); }
        catch (HttpRequestException) { throw new PaymentGatewayException("ProviderUnavailable"); }
        return Map(created);
    }

    public async Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromSeconds(options.RequestTimeoutSeconds));
        try { return Map(await new SessionService(_client).GetAsync(sessionReference, cancellationToken: timeout.Token)); }
        catch (StripeException) { throw new PaymentGatewayException("SessionLookupFailed"); }
        catch (HttpRequestException) { throw new PaymentGatewayException("ProviderUnavailable"); }
    }

    public async Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromSeconds(options.RequestTimeoutSeconds));
        PaymentIntent pi;
        try { pi = await new PaymentIntentService(_client).GetAsync(paymentIntentReference, cancellationToken: timeout.Token); }
        catch (StripeException) { throw new PaymentGatewayException("PaymentIntentLookupFailed"); }
        catch (HttpRequestException) { throw new PaymentGatewayException("ProviderUnavailable"); }
        Guid? attempt = pi.Metadata?.TryGetValue("gearix_payment_attempt_id", out var text) == true && Guid.TryParse(text, out var id) ? id : null;
        return new("Stripe", pi.Id, attempt, pi.Amount, pi.AmountReceived, pi.Currency.ToUpperInvariant(), pi.Status,
            pi.Livemode, pi.Created);
    }

    private static GatewayCheckoutSession Map(Session x)
    {
        Guid? attempt = x.Metadata?.TryGetValue("gearix_payment_attempt_id", out var text) == true && Guid.TryParse(text, out var id) ? id : null;
        return new("Stripe", x.Id, x.PaymentIntentId, x.Url, attempt, x.AmountTotal ?? 0,
            (x.Currency ?? "").ToUpperInvariant(), x.Status ?? "", x.PaymentStatus ?? "",
            null, 0, x.Livemode, x.ExpiresAt, x.Created);
    }
}
