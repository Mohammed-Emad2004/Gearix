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
        if (!string.IsNullOrEmpty(ev.Context)) throw new PaymentWebhookVerificationException();
        string? objectRef = null;
        string? objectType = null;
        Guid? attemptId = null;
        Guid? paymentPlanId = null;
        Guid? paymentPlanInstallmentId = null;
        if (ev.Data?.Object is Session session)
        {
            objectRef = session.Id; objectType = "checkout.session";
            if (session.Metadata?.TryGetValue("gearix_payment_attempt_id", out var sessionAttempt) == true && Guid.TryParse(sessionAttempt, out var parsed)) attemptId = parsed;
            paymentPlanId = MetadataGuid(session.Metadata, "gearix_payment_plan_id");
            paymentPlanInstallmentId = MetadataGuid(session.Metadata, "gearix_payment_plan_installment_id");
        }
        else if (ev.Data?.Object is PaymentIntent intent)
        {
            objectRef = intent.Id; objectType = "payment_intent";
            if (intent.Metadata?.TryGetValue("gearix_payment_attempt_id", out var intentAttempt) == true && Guid.TryParse(intentAttempt, out var parsed)) attemptId = parsed;
            paymentPlanId = MetadataGuid(intent.Metadata, "gearix_payment_plan_id");
            paymentPlanInstallmentId = MetadataGuid(intent.Metadata, "gearix_payment_plan_installment_id");
        }
        else if (ev.Data?.Object is Stripe.Refund refund)
        {
            objectRef = refund.Id; objectType = "refund";
        }
        var result = new VerifiedPaymentWebhook("Stripe", ev.Id, ev.Type, ev.ApiVersion ?? "",
            ev.Livemode, objectRef, objectType, attemptId, Account: ev.Account,
            PaymentPlanId: paymentPlanId, PaymentPlanInstallmentId: paymentPlanInstallmentId);
        return ev.Data?.Object switch
        {
            Session s when s.Mode == "payment" && !s.Livemode => result with
            {
                OrderId = OrderId(s.Metadata), IntentReference = s.PaymentIntentId, Amount = s.AmountTotal,
                Currency = s.Currency?.ToUpperInvariant(), ObjectStatus = s.Status, PaymentStatus = s.PaymentStatus,
                PaymentPlanId = MetadataGuid(s.Metadata, "gearix_payment_plan_id"),
                PaymentPlanInstallmentId = MetadataGuid(s.Metadata, "gearix_payment_plan_installment_id")
            },
            PaymentIntent p when !p.Livemode => result with
            {
                OrderId = OrderId(p.Metadata), IntentReference = p.Id, Amount = p.Amount,
                Currency = p.Currency?.ToUpperInvariant(), ObjectStatus = p.Status, Received = p.AmountReceived,
                PaymentPlanId = MetadataGuid(p.Metadata, "gearix_payment_plan_id"),
                PaymentPlanInstallmentId = MetadataGuid(p.Metadata, "gearix_payment_plan_installment_id")
            },
            Stripe.Refund r when secrets.SecretKey?.StartsWith("sk_test_", StringComparison.Ordinal) == true ||
                secrets.SecretKey?.StartsWith("rk_test_", StringComparison.Ordinal) == true => result with
            {
                IntentReference = r.PaymentIntentId, Amount = r.Amount, Currency = r.Currency?.ToUpperInvariant(),
                ObjectStatus = r.Status, RefundRequestId = r.Metadata?.GetValueOrDefault("gearix_refund_request_id")
            },
            _ => result
        };
    }

    public async Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken)
    {
        var metadata = new Dictionary<string, string>
        {
            ["gearix_payment_attempt_id"] = request.PaymentAttemptId.ToString("D"),
            ["gearix_order_id"] = request.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture)
        };
        if (request.PaymentPlanId is Guid planId) metadata["gearix_payment_plan_id"] = planId.ToString("D");
        if (request.PaymentPlanInstallmentId is Guid installmentId)
            metadata["gearix_payment_plan_installment_id"] = installmentId.ToString("D");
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
            Metadata = metadata,
            PaymentIntentData = new SessionPaymentIntentDataOptions
            {
                Metadata = metadata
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

    public async Task<GatewayCheckoutSession?> FindCheckoutSessionForPaymentIntentAsync(string paymentIntentReference,
        CancellationToken cancellationToken)
    {
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromSeconds(options.RequestTimeoutSeconds));
        try
        {
            var page = await new SessionService(_client).ListAsync(new SessionListOptions
            {
                PaymentIntent = paymentIntentReference,
                Limit = 2
            }, cancellationToken: timeout.Token);
            if (page.Data.Count == 0) return null;
            if (page.Data.Count != 1) throw new PaymentGatewayException("AmbiguousSessionCorrelation");
            return Map(page.Data[0]);
        }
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
            pi.Livemode, null, OrderId(pi.Metadata), pi.Created, null,
            MetadataGuid(pi.Metadata, "gearix_payment_plan_id"), MetadataGuid(pi.Metadata, "gearix_payment_plan_installment_id"));
    }

    private static int? OrderId(Dictionary<string, string>? metadata) =>
        metadata?.TryGetValue("gearix_order_id", out var value) == true &&
        int.TryParse(value, System.Globalization.NumberStyles.None, System.Globalization.CultureInfo.InvariantCulture, out var id)
            ? id : null;

    private static Guid? MetadataGuid(Dictionary<string, string>? metadata, string key) =>
        metadata?.TryGetValue(key, out var text) == true && Guid.TryParse(text, out var value) ? value : null;

    private static GatewayCheckoutSession Map(Session x)
    {
        Guid? attempt = x.Metadata?.TryGetValue("gearix_payment_attempt_id", out var text) == true && Guid.TryParse(text, out var id) ? id : null;
        return new("Stripe", x.Id, x.PaymentIntentId, x.Url, attempt, x.AmountTotal ?? 0,
            (x.Currency ?? "").ToUpperInvariant(), x.Status ?? "", x.PaymentStatus ?? "",
            null, 0, x.Livemode, x.ExpiresAt, x.Created, OrderId(x.Metadata), x.Mode,
            PaymentPlanId: MetadataGuid(x.Metadata, "gearix_payment_plan_id"),
            PaymentPlanInstallmentId: MetadataGuid(x.Metadata, "gearix_payment_plan_installment_id"));
    }
}
