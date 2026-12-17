using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public sealed record SettlementDecision(string SettlementStatus, string VerificationSource,
    bool ProviderPaymentVerified, bool SuccessWebhookProcessed, bool RequiresReview,
    bool CanInitiatePayment, bool CanFulfill, Guid? PaymentAttemptId, string? CheckoutSessionId);

public static class PaymentSettlementService
{
    public static SettlementDecision Decide(Order order, IReadOnlyList<PaymentAttempt> attempts,
        IReadOnlyList<PaymentTransaction> ledger, IReadOnlyList<PaymentTransactionResponse> history,
        DateTime nowUtc, PaymentPlan? plan = null, IReadOnlyList<PaymentPlanInstallment>? installments = null)
    {
        if (plan is not null)
            return DecidePlan(order, attempts, ledger, history, nowUtc, plan, installments ?? []);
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

    private static SettlementDecision DecidePlan(Order order, IReadOnlyList<PaymentAttempt> attempts,
        IReadOnlyList<PaymentTransaction> ledger, IReadOnlyList<PaymentTransactionResponse> history,
        DateTime nowUtc, PaymentPlan plan, IReadOnlyList<PaymentPlanInstallment> installments)
    {
        var last = attempts.OrderByDescending(x => x.CreatedAtUtc).ThenBy(x => x.Id).FirstOrDefault();
        SettlementDecision Other(string state, bool review = false, bool collect = false) =>
            new(state, "None", ledger.Any(x => x.Status == "Succeeded" && x.Type == "Charge"),
                history.Any(x => x.SuccessWebhookProcessed), review, collect, false,
                last?.Id, last?.ProviderCheckoutSessionReference);
        if (plan.OrderId != order.Id || plan.UserId != order.UserId || order.ActivePaymentPlanId != plan.Id ||
            plan.TotalAmountMinor != Money.ToMinorUnits(order.TotalAmount) || plan.CurrencyCode != "EGP" ||
            plan.Status == PaymentPlanStatuses.NeedsReview || installments.Count != plan.InstallmentCount ||
            installments.Any(i => i.PaymentPlanId != plan.Id || i.OrderId != order.Id || i.CurrencyCode != plan.CurrencyCode || i.PlannedAmountMinor <= 0) ||
            installments.Sum(i => i.PlannedAmountMinor) != plan.TotalAmountMinor || order.PaymentStatus == PaymentStatuses.RequiresReview)
            return Other(PaymentStatuses.RequiresReview, true);
        var byId = installments.ToDictionary(x => x.Id);
        if (attempts.Any(a => a.OrderId != order.Id || a.UserId != order.UserId || a.CurrencyCode != plan.CurrencyCode ||
                a.PaymentPlanInstallmentId is not Guid iid || !byId.TryGetValue(iid, out var i) || i.PlannedAmountMinor != a.AmountMinor ||
                a.Status == PaymentAttemptStatuses.NeedsReview))
            return Other(PaymentStatuses.RequiresReview, true);
        var charges = ledger.Where(t => t.Status == "Succeeded" && t.Type == PaymentTransactionTypes.Charge).ToArray();
        if (charges.Any(t => t.OrderId != order.Id || t.CurrencyCode != plan.CurrencyCode || t.AmountMinor <= 0 ||
                attempts.SingleOrDefault(a => a.Id == t.PaymentAttemptId) is not { } a ||
                a.Provider != t.Provider || a.Status != PaymentAttemptStatuses.Succeeded ||
                t.AmountMinor != a.AmountMinor || a.ProviderPaymentIntentReference != t.ProviderTransactionReference) ||
            charges.Select(t => t.PaymentAttemptId).Distinct().Count() != charges.Length)
            return Other(PaymentStatuses.RequiresReview, true);
        var captured = charges.Sum(x => x.AmountMinor);
        var refunds = ledger.Where(t => t.Status == "Succeeded" && t.Type == PaymentTransactionTypes.Refund).Sum(x => x.AmountMinor);
        var net = checked(captured - refunds);
        if (captured > plan.TotalAmountMinor || refunds > captured || net < 0)
            return Other(PaymentStatuses.RequiresReview, true);
        if (order.PaymentStatus == PaymentStatuses.Paid)
        {
            var allSettled = installments.All(i => i.Status == PaymentPlanInstallmentStatuses.Paid) &&
                plan.Status == PaymentPlanStatuses.Completed && net == plan.TotalAmountMinor &&
                order.Status is OrderStatuses.Confirmed or OrderStatuses.Processing or OrderStatuses.Shipped or OrderStatuses.Delivered;
            var allWebhookEvidence = charges.All(charge => history.Any(h => h.TransactionId == charge.Id && h.SuccessWebhookProcessed));
            if (!allSettled) return Other(PaymentStatuses.RequiresReview, true);
            var newest = attempts.OrderByDescending(x => x.CreatedAtUtc).FirstOrDefault();
            return new(PaymentStatuses.Paid, allWebhookEvidence ? "ProviderAndWebhook" : "ProviderReconciliation",
                true, allWebhookEvidence, false, false, allWebhookEvidence && order.Status == OrderStatuses.Confirmed,
                newest?.Id, newest?.ProviderCheckoutSessionReference);
        }
        if (order.Status != OrderStatuses.PendingPayment || plan.Status != PaymentPlanStatuses.Active)
            return Other(order.PaymentStatus ?? PaymentStatuses.Unpaid, order.PaymentStatus == PaymentStatuses.RequiresReview);
        var activeAttempts = attempts.Where(a => !PaymentStateMachine.Closed(a.Status)).ToArray();
        var activeInstallments = activeAttempts.Select(a => a.PaymentPlanInstallmentId).ToHashSet();
        var payable = plan.PlanType == PaymentPlanTypes.SplitTwoCard
            ? installments.Where(i => i.Status == PaymentPlanInstallmentStatuses.Unpaid)
                .OrderBy(i => i.SequenceNumber).Take(1)
            : installments.Where(i => i.Status == PaymentPlanInstallmentStatuses.Unpaid);
        var canCollect = nowUtc < plan.ExpiresAtUtc &&
            payable.Any(i => !activeInstallments.Contains(i.Id) &&
                (plan.PlanType != PaymentPlanTypes.SplitTwoCard || i.SequenceNumber == 1 ||
                 installments.Any(first => first.SequenceNumber == 1 && first.Status == PaymentPlanInstallmentStatuses.Paid)));
        var display = refunds > 0 && net > 0 ? PaymentStatuses.PartiallyRefunded :
            net > 0 ? PaymentStatuses.PartiallyPaid :
            activeAttempts.Any(a => a.Status is PaymentAttemptStatuses.Processing or PaymentAttemptStatuses.Unknown or PaymentAttemptStatuses.RequiresCustomerAction)
                ? "Processing" : PaymentStatuses.Unpaid;
        var verified = charges.Length > 0;
        return new(display, verified ? "Provider" : "None", verified,
            history.Any(x => x.SuccessWebhookProcessed), false, canCollect, false,
            activeAttempts.FirstOrDefault()?.Id ?? last?.Id,
            activeAttempts.FirstOrDefault()?.ProviderCheckoutSessionReference ?? last?.ProviderCheckoutSessionReference);
    }
}
