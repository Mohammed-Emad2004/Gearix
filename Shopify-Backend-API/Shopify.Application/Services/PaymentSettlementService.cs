using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public sealed record SettlementDecision(string SettlementStatus, string VerificationSource,
    bool ProviderPaymentVerified, bool SuccessWebhookProcessed, bool RequiresReview,
    bool CanInitiatePayment, bool CanFulfill, Guid? PaymentAttemptId, string? CheckoutSessionId);

public static class PaymentSettlementService
{
    public static SettlementDecision Decide(Order order, IReadOnlyList<PaymentAttempt> attempts,
        IReadOnlyList<PaymentTransaction> ledger, IReadOnlyList<PaymentTransactionResponse> history,
        DateTime nowUtc)
    {
        // This decision is restricted to a single full payment. Never promote the shadow calculator.
        var last = attempts.OrderByDescending(x => x.CreatedAtUtc).ThenBy(x => x.Id).FirstOrDefault();
        SettlementDecision Other(string state, bool review = false, bool collect = false) =>
            new(state, "None", false, false, review, collect, false, last?.Id, last?.ProviderCheckoutSessionReference);
        var total = Money.ToMinorUnits(order.TotalAmount);
        if (order.PaymentStatus == "RequiresReview" || order.CurrencyCode != "EGP" || total is <= 0 or > 99_999_999 ||
            attempts.Any(a => a.OrderId != order.Id || a.UserId != order.UserId || a.AmountMinor != total ||
                a.CurrencyCode != order.CurrencyCode || a.Status == "NeedsReview"))
            return Other("RequiresReview", true);
        if (PaymentStateMachine.Reversed(order.PaymentStatus) || ledger.Any(t => t.Type == "Refund"))
            return Other("RequiresReview", true);
        if (ledger.Count != 0 || order.PaymentStatus != "Unpaid" || attempts.Any(a => a.Status == "Succeeded"))
        {
            if (ledger.Count != 1 || history.Count != 1 || order.PaymentStatus != "Paid" ||
                order.Status is not ("Confirmed" or "Processing" or "Shipped" or "Delivered"))
                return Other("RequiresReview", true);
            var t = ledger[0];
            var a = attempts.SingleOrDefault(x => x.Id == t.PaymentAttemptId);
            if (a == null || a.Status != "Succeeded" || a.Provider != "Stripe" ||
                t.OrderId != order.Id || t.Type != "Charge" || t.Status != "Succeeded" || t.VerifiedAtUtc == default ||
                t.Provider != a.Provider || t.AmountMinor != total || t.CurrencyCode != order.CurrencyCode ||
                !StripePaymentReferenceValidator.Reference(a.ProviderPaymentIntentReference, "pi_") ||
                a.ProviderPaymentIntentReference != t.ProviderTransactionReference ||
                !StripePaymentReferenceValidator.Reference(a.ProviderCheckoutSessionReference, "cs_test_") ||
                history[0].TransactionId != t.Id || attempts.Any(x => x.Id != a.Id &&
                    x.Status is not ("Failed" or "Canceled" or "Expired")))
                return Other("RequiresReview", true);
            var delivered = history[0].SuccessWebhookProcessed;
            return new("Paid", delivered ? "ProviderAndWebhook" : "ProviderReconciliation", true, delivered,
                false, false, delivered && order.Status == "Confirmed", a.Id, a.ProviderCheckoutSessionReference);
        }
        if (order.Status is "Expired" or "Cancelled") return Other(order.Status);
        if (order.Status != "PendingPayment") return Other("RequiresReview", true);
        if (attempts.Any(a => !PaymentStateMachine.Closed(a.Status))) return Other("Processing");
        var collect = order.InventoryReservationExpiresAt > nowUtc;
        return Other(last?.Status ?? "Unpaid", collect: collect);
    }
}
