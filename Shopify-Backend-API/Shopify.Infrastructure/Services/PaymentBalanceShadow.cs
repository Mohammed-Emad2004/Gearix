using System.Collections.Immutable;
using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

// Observation only. No return value is available to the caller for authorization.
public static class PaymentBalanceShadow
{
    public enum Path { Summary, History, Settlement }

    internal static async Task ObserveAsync(AppDbContext db, ILogger? logger, Path path, Order[] orders,
        CancellationToken token, OrderSummaryResponse[]? summaries = null,
        PaymentHistoryResponse? history = null, long? settlement = null)
    {
        if (logger == null || orders.Length == 0) return;
        try
        {
            if (db.Database.CurrentTransaction != null || token.IsCancellationRequested) return;
            using var budget = CancellationTokenSource.CreateLinkedTokenSource(token);
            budget.CancelAfter(TimeSpan.FromSeconds(2));
            var ids = orders.Select(o => o.Id).ToArray();
            // A single, bounded page query. Never attach shadow objects to a writer's change tracker.
            var rows = await db.Orders.AsNoTracking().Where(o => ids.Contains(o.Id))
                .Select(o => new
                {
                    o.Id, o.UserId, o.TotalAmount, o.CurrencyCode, o.Status, o.PaymentStatus,
                    o.InventoryReservationExpiresAt, o.RowVersion,
                    Attempts = db.PaymentAttempts.Where(a => a.OrderId == o.Id)
                        .Select(a => new FinancialAttempt(a.Id, a.OrderId, a.UserId, a.Provider, a.Status,
                            a.AmountMinor, a.CurrencyCode, a.ProviderCheckoutSessionReference,
                            a.ProviderPaymentIntentReference, a.LastReconciliationAtUtc != null &&
                            a.NextReconciliationAtUtc == null && a.ProviderCheckoutSessionReference != null &&
                            a.ProviderCheckoutSessionReference != "" &&
                            ((a.Status == "Expired" && a.SafeFailureCategory == InventoryReservationPolicy.VerifiedExpiry) ||
                             (a.Status == "Canceled" && a.SafeFailureCategory == InventoryReservationPolicy.VerifiedCancellation &&
                              a.ProviderPaymentIntentReference != null && a.ProviderPaymentIntentReference != "")))).ToList(),
                    Entries = db.PaymentTransactions.Where(t => t.OrderId == o.Id)
                        .Select(t => new FinancialEntry(t.Id, t.OrderId, t.PaymentAttemptId, t.Provider,
                            t.ProviderTransactionReference, t.Type, t.Status, t.AmountMinor, t.CurrencyCode,
                            t.RelatedTransactionId, t.VerifiedAtUtc)).ToList()
                }).AsSingleQuery().ToListAsync(budget.Token);

            foreach (var row in rows)
            {
                var original = orders.Single(o => o.Id == row.Id);
                if (original.UserId != row.UserId || !original.RowVersion.SequenceEqual(row.RowVersion) ||
                    (history != null && !history.Transactions.OrderBy(t => t.TransactionId)
                        .Select(t => (t.TransactionId, t.PaymentAttemptId, t.Type, t.AmountMinor, t.Currency))
                        .SequenceEqual(row.Entries.Where(t => t.Status == "Succeeded").OrderBy(t => t.Id)
                            .Select(t => (t.Id, (Guid?)t.AttemptId, t.Type, t.AmountMinor, t.Currency)))))
                {
                    Skipped(logger, path, row.Id, "SnapshotChanged");
                    continue;
                }
                var snapshot = new FinancialSnapshot(row.Id, row.UserId, row.TotalAmount, row.CurrencyCode,
                    row.Status, row.PaymentStatus, row.InventoryReservationExpiresAt, DateTime.UtcNow,
                    row.Attempts.ToImmutableArray(), row.Entries.ToImmutableArray());
                var summary = summaries?.Single(x => x.OrderId == row.Id);
                Compare(logger, path, snapshot, history?.ConfirmedPaidMinor ?? settlement,
                    history?.RemainingMinor, summary);
            }
        }
        catch (Exception)
        {
            // Diagnostics cannot convert an already committed payment into a failed request.
            Skipped(logger, path, orders[0].Id, "SnapshotUnavailable");
        }
    }

    public static void Compare(ILogger logger, Path path, FinancialSnapshot snapshot,
        long? actualPaid = null, long? actualRemaining = null, OrderSummaryResponse? summary = null)
    {
        try
        {
            var b = OrderPaymentBalanceCalculator.Calculate(snapshot);
            var legacy = snapshot.Entries.Where(t => t.Status == "Succeeded")
                .Sum(t => t.Type == "Refund" ? checked(-t.AmountMinor) : t.AmountMinor);
            var legacyRemaining = checked(b.OrderTotalMinor - legacy);
            // Reproduce the legacy history floor only on the comparison side.
            if (path == Path.History && legacyRemaining < 0) legacyRemaining = 0;
            if ((actualPaid.HasValue && actualPaid != legacy) ||
                (actualRemaining.HasValue && actualRemaining != legacyRemaining))
            {
                Skipped(logger, path, snapshot.OrderId, "SnapshotChanged");
                return;
            }
            long? paid = legacy, remaining = legacyRemaining;
            if (summary != null)
            {
                paid = summary.ConfirmedPaidAmount is decimal p ? Money.ToMinorUnits(p) : null;
                remaining = summary.RemainingAmount is decimal r ? Money.ToMinorUnits(r) : null;
            }
            var legacyEligible = snapshot.OrderStatus == OrderStatuses.PendingPayment &&
                snapshot.PaymentStatus == PaymentStatuses.Unpaid && snapshot.ReservationExpiresAtUtc > snapshot.AsOfUtc &&
                !snapshot.Attempts.Any(a => a.Status is "Created" or "RequiresCustomerAction" or "Processing" or "Unknown" or "NeedsReview");
            var source = summary != null ? "SummaryResponse" : actualPaid.HasValue ? "Observed" : "LedgerReplay";
            var different = paid != b.NetSettledMinor || remaining != b.OutstandingMinor ||
                legacyEligible != b.CanInitiatePayment || b.RequiresReview;
            var classes = string.Join(",", b.Evidence.Select(e => e.Classification).Distinct().Order());
            var reason = b.Reasons.Length > 0 ? string.Join(",", b.Reasons) :
                b.Evidence.Any(e => e.Classification == EvidenceClass.Duplicate) ? "RepeatedEvidence" :
                different ? "LegacyDifference" : "Agreement";
            logger.Log(different ? LogLevel.Warning : LogLevel.Information,
                "BalanceShadow {Path} {OrderId} {Currency} {LegacySource} legacy={LegacyPaid} proposed={ProposedPaid} delta={PaidDelta} " +
                "remaining={LegacyRemaining} outstanding={Outstanding} delta={RemainingDelta} " +
                "eligible={LegacyEligible} proposed={CanInitiatePayment} allocated={ActiveAllocated} available={Available} " +
                "fulfill={CanFulfill} review={RequiresReview} classes={Classification} reason={Reason} utc={Timestamp} correlation={CorrelationId}",
                path, snapshot.OrderId, "EGP", source, paid, b.NetSettledMinor, checked(b.NetSettledMinor - paid),
                remaining, b.OutstandingMinor, checked(b.OutstandingMinor - remaining), legacyEligible,
                b.CanInitiatePayment, b.ActiveAllocatedMinor, b.AvailableToCollectMinor, b.CanFulfill, b.RequiresReview,
                classes.Length == 0 ? "NoEvidence" : classes, reason, DateTime.UtcNow,
                Activity.Current?.TraceId.ToString() ?? Guid.NewGuid().ToString("N"));
        }
        catch (Exception)
        {
            Skipped(logger, path, snapshot.OrderId, "CalculationUnavailable");
        }
    }

    private static void Skipped(ILogger logger, Path path, int orderId, string reason)
    {
        try
        {
            logger.LogWarning("BalanceShadow {Path} {OrderId} skipped {Reason} utc={Timestamp} correlation={CorrelationId}",
                path, orderId, reason, DateTime.UtcNow, Activity.Current?.TraceId.ToString() ?? Guid.NewGuid().ToString("N"));
        }
        catch (Exception) { /* Never propagate a failed diagnostic sink into checkout. */ }
    }
}
