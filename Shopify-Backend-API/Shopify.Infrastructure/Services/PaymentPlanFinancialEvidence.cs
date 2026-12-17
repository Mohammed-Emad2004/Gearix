using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

// Read under the caller's serializable order lock. Null means the ledger cannot
// authorize collection, cancellation, reservation release, or a legacy refund.
internal sealed record PaymentPlanFinancialEvidence(long Captured, long Refunded)
{
    internal const string FundedExpiry = "ExpiredWithCapturedFunds";

    internal static async Task<PaymentPlanFinancialEvidence?> ReadAsync(AppDbContext db, Order order,
        PaymentPlan plan, CancellationToken ct)
    {
        var items = await db.PaymentPlanInstallments.AsNoTracking().Where(x => x.PaymentPlanId == plan.Id).ToListAsync(ct);
        var attempts = await db.PaymentAttempts.AsNoTracking().Where(x => x.OrderId == order.Id).ToListAsync(ct);
        var ledger = await db.PaymentTransactions.AsNoTracking().Where(x => x.OrderId == order.Id).ToListAsync(ct);
        if (plan.UserId != order.UserId || plan.OrderId != order.Id || order.ActivePaymentPlanId != plan.Id ||
            (plan.PlanType, order.PaymentMode) is not ((PaymentPlanTypes.SplitTwoCard, "Split") or (PaymentPlanTypes.ScheduledSnpl, "Snpl")) ||
            plan.CurrencyCode != order.CurrencyCode || plan.TotalAmountMinor != Money.ToPaymentMinorUnits(order.TotalAmount, plan.CurrencyCode) ||
            items.Count != plan.InstallmentCount || items.Sum(x => x.PlannedAmountMinor) != plan.TotalAmountMinor ||
            items.Any(x => x.OrderId != order.Id || x.CurrencyCode != plan.CurrencyCode || x.PlannedAmountMinor <= 0 ||
                x.Status is not (PaymentPlanInstallmentStatuses.Paid or PaymentPlanInstallmentStatuses.Unpaid or PaymentPlanInstallmentStatuses.Canceled) ||
                (x.Status == PaymentPlanInstallmentStatuses.Paid) != x.SettledTransactionId.HasValue))
            return null;

        var charges = ledger.Where(x => x.Type == PaymentTransactionTypes.Charge).ToDictionary(x => x.Id);
        var refunds = ledger.Where(x => x.Type == PaymentTransactionTypes.Refund).ToArray();
        if (ledger.Any(x => x.Status != PaymentTransactionStatuses.Succeeded || x.VerifiedAtUtc == default ||
            x.Provider != "Stripe" || x.CurrencyCode != plan.CurrencyCode || x.AmountMinor <= 0 ||
            string.IsNullOrWhiteSpace(x.ProviderTransactionReference)) || charges.Count + refunds.Length != ledger.Count)
            return null;

        var matched = new HashSet<Guid>();
        foreach (var attempt in attempts)
        {
            var item = items.SingleOrDefault(x => x.Id == attempt.PaymentPlanInstallmentId);
            if (item == null || attempt.UserId != order.UserId || attempt.Provider != "Stripe" ||
                item.PlannedAmountMinor != attempt.AmountMinor || item.CurrencyCode != attempt.CurrencyCode ||
                string.IsNullOrWhiteSpace(attempt.ProviderCheckoutSessionReference))
                return null;

            if (attempt.Status == PaymentAttemptStatuses.Succeeded)
            {
                if (item.SettledTransactionId is not Guid id || !charges.TryGetValue(id, out var charge) ||
                    charge.PaymentAttemptId != attempt.Id || charge.RelatedTransactionId != null ||
                    charge.AmountMinor != attempt.AmountMinor || charge.ProviderTransactionReference != attempt.ProviderPaymentIntentReference ||
                    !matched.Add(id)) return null;
            }
            else
            {
                var verifiedExpiry = attempt.Status == PaymentAttemptStatuses.Expired &&
                    attempt.SafeFailureCategory == InventoryReservationPolicy.VerifiedExpiry;
                var verifiedCancel = attempt.Status == PaymentAttemptStatuses.Canceled &&
                    attempt.SafeFailureCategory == InventoryReservationPolicy.VerifiedCancellation &&
                    !string.IsNullOrWhiteSpace(attempt.ProviderPaymentIntentReference);
                if ((!verifiedExpiry && !verifiedCancel) || attempt.LastReconciliationAtUtc == null ||
                    attempt.NextReconciliationAtUtc != null) return null;
            }
        }
        if (matched.Count != charges.Count || matched.Count != items.Count(x => x.Status == PaymentPlanInstallmentStatuses.Paid))
            return null;
        foreach (var group in refunds.GroupBy(x => x.RelatedTransactionId))
        {
            if (group.Key is not Guid id || !charges.TryGetValue(id, out var charge) ||
                group.Any(x => x.PaymentAttemptId != charge.PaymentAttemptId) || group.Sum(x => x.AmountMinor) > charge.AmountMinor)
                return null;
        }
        var recorded = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.OrderId == order.Id &&
            x.Status == RefundRequestStatuses.Succeeded).ToListAsync(ct);
        if (recorded.Count != refunds.Length || refunds.Any(r => !recorded.Any(request =>
                request.ResultTransactionId == r.Id && request.OriginalTransactionId == r.RelatedTransactionId &&
                request.PaymentAttemptId == r.PaymentAttemptId && request.AmountMinor == r.AmountMinor &&
                request.ProviderRefundReference == r.ProviderTransactionReference && request.CurrencyCode == r.CurrencyCode)))
            return null;
        return new(charges.Values.Sum(x => x.AmountMinor), refunds.Sum(x => x.AmountMinor));
    }

    internal static async Task<bool> HasRefundExposureAsync(AppDbContext db, int orderId, CancellationToken ct) =>
        await db.PaymentRefundRequests.AsNoTracking().AnyAsync(x => x.OrderId == orderId &&
            x.Status != RefundRequestStatuses.Failed && x.Status != RefundRequestStatuses.Canceled &&
            x.Status != RefundRequestStatuses.Succeeded, ct) ||
        await db.ExternalProviderRefunds.AsNoTracking().AnyAsync(x => x.OrderId == orderId &&
            (x.CountsAgainstCapacity || x.ReconciliationStatus == "NeedsReview"), ct);
}
