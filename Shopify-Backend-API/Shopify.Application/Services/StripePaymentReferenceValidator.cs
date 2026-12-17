namespace Shopify.Application.Services;

public static class StripePaymentReferenceValidator
{
    public static bool Reference(string? value, string prefix) =>
        value != null && value.StartsWith(prefix, StringComparison.Ordinal) && value.Length > prefix.Length &&
        value.All(c => char.IsAsciiLetterOrDigit(c) || c == '_');

    public static bool Session(PaymentAttemptRecord a, GatewayCheckoutSession s)
    {
        if (a.Id == Guid.Empty || a.OrderId <= 0 || s.IsLiveMode || s.Provider != a.Provider ||
            s.OrderId != a.OrderId || s.PaymentAttemptId != a.Id || s.Mode != "payment" ||
            !PlanIdentity(a, s.PaymentPlanId, s.PaymentPlanInstallmentId) ||
            a.AmountMinor is <= 0 or > 99_999_999 || s.AmountTotalMinor != a.AmountMinor ||
            a.CurrencyCode != "EGP" || s.CurrencyCode != a.CurrencyCode ||
            a.CheckoutSessionReference != null && a.CheckoutSessionReference != s.SessionReference ||
            a.PaymentIntentReference != null && a.PaymentIntentReference != s.PaymentIntentReference)
            return false;
        if (a.Provider == "Mock")
            return s.SessionStatus == "open" && s.PaymentStatus == "unpaid" && s.HostedUrl == null &&
                s.PaymentIntentReference == null && Reference(s.SessionReference, "mock_");
        if (a.Provider != "Stripe" || !Reference(s.SessionReference, "cs_test_") ||
            s.PaymentIntentReference != null && !Reference(s.PaymentIntentReference, "pi_") ||
            s.SessionStatus is not ("complete" or "open" or "expired") ||
            s.PaymentStatus is not ("paid" or "unpaid") ||
            s.PaymentStatus == "paid" && (s.SessionStatus != "complete" || s.PaymentIntentReference == null))
            return false;
        return s.HostedUrl == null || Uri.TryCreate(s.HostedUrl, UriKind.Absolute, out var uri) &&
            uri.Scheme == "https" && uri.Host == "checkout.stripe.com" && uri.Port == 443 && uri.UserInfo.Length == 0 &&
            (uri.AbsolutePath == "/c/pay/" + s.SessionReference || uri.AbsolutePath == "/g/pay/" + s.SessionReference);
    }

    public static bool Matches(PaymentAttemptRecord a, GatewayCheckoutSession s, GatewayPaymentIntent? pi)
    {
        if (!Session(a, s)) return false;
        if (pi == null) return s.PaymentIntentReference == null && s.PaymentStatus == "unpaid" &&
            s.AmountReceivedMinor == 0 && s.PaymentIntentStatus == null;
        return !pi.IsLiveMode && pi.Provider == "Stripe" && pi.Provider == a.Provider &&
            pi.PaymentAttemptId == a.Id && pi.OrderId == a.OrderId &&
            PlanIdentity(a, pi.PaymentPlanId, pi.PaymentPlanInstallmentId) &&
            pi.PaymentIntentReference == s.PaymentIntentReference && pi.AmountMinor == a.AmountMinor &&
            pi.CurrencyCode == a.CurrencyCode && (s.PaymentIntentStatus == null || s.PaymentIntentStatus == pi.Status) &&
            (s.AmountReceivedMinor == 0 || s.AmountReceivedMinor == pi.AmountReceivedMinor) &&
            (pi.Status == "succeeded"
                ? s.PaymentStatus == "paid" && pi.AmountReceivedMinor == a.AmountMinor
                : s.PaymentStatus == "unpaid" && pi.AmountReceivedMinor == 0 &&
                    pi.Status is "processing" or "canceled" or "requires_action" or "requires_payment_method"
                        or "requires_confirmation" or "requires_capture");
    }

    // Direct account only. Never infer permission to use Connect or organization contexts.
    // Identity answers "does this verified event belong to this attempt?". It deliberately
    // says nothing about the provider state the event declares, so an out-of-order event
    // whose object has since advanced can still be recognized as the same attempt.
    public static bool Identity(PaymentAttemptRecord a, VerifiedPaymentWebhook e)
    {
        if (e.Provider != "Stripe" || a.Provider != e.Provider || e.IsLiveMode || e.Account != null ||
            e.PaymentAttemptId != a.Id || e.OrderId != a.OrderId || e.Amount != a.AmountMinor ||
            !PlanIdentity(a, e.PaymentPlanId, e.PaymentPlanInstallmentId) ||
            e.Currency != a.CurrencyCode || string.IsNullOrWhiteSpace(e.ProviderEventId) ||
            e.IntentReference != null && a.PaymentIntentReference != null && e.IntentReference != a.PaymentIntentReference)
            return false;
        if (e.ObjectType == "checkout.session")
            return e.ProviderObjectReference == a.CheckoutSessionReference && Reference(e.ProviderObjectReference, "cs_test_");
        return e.ObjectType == "payment_intent" && Reference(e.ProviderObjectReference, "pi_") &&
            e.IntentReference == e.ProviderObjectReference;
    }

    private static bool PlanIdentity(PaymentAttemptRecord attempt, Guid? planId, Guid? installmentId) =>
        attempt.PaymentPlanInstallmentId is Guid expectedInstallment
            ? attempt.PaymentPlanId is Guid expectedPlan && planId == expectedPlan && installmentId == expectedInstallment
            : planId is null && installmentId is null;

    // Full event validation: identity plus the state the event declares must pair with the
    // object status observed at processing time.
    public static bool Event(PaymentAttemptRecord a, VerifiedPaymentWebhook e)
    {
        if (!Identity(a, e)) return false;
        if (e.ObjectType == "checkout.session")
            return (e.EventType, e.ObjectStatus, e.PaymentStatus) switch
            {
                ("checkout.session.completed", "complete", "paid") => Reference(e.IntentReference, "pi_"),
                ("checkout.session.expired", "expired", "unpaid") => true,
                _ => false
            };
        return (e.EventType, e.ObjectStatus) switch
        {
            ("payment_intent.succeeded", "succeeded") => e.Received == a.AmountMinor,
            ("payment_intent.processing", "processing") or
            ("payment_intent.payment_failed", "requires_payment_method") => e.Received == 0,
            _ => false
        };
    }
}
