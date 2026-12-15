using System.Collections.Immutable;
using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

// All amounts except the persisted decimal order total are minor units.
// No ambient clock or mutable entity references.
public sealed record FinancialSnapshot(int OrderId, string Owner, decimal Total, string? Currency,
    string OrderStatus, string? PaymentStatus, DateTime? ReservationExpiresAtUtc, DateTime AsOfUtc,
    ImmutableArray<FinancialAttempt> Attempts, ImmutableArray<FinancialEntry> Entries);

public sealed record FinancialAttempt(Guid Id, int OrderId, string Owner, string Provider, string Status,
    long? AmountMinor, string Currency, string? Session, string? Intent, bool VerifiedClosed);

public sealed record FinancialEntry(Guid Id, int OrderId, Guid AttemptId, string Provider, string Reference,
    string Type, string Status, long AmountMinor, string Currency, Guid? OriginalId, DateTime VerifiedAtUtc);

public enum EvidenceClass { Eligible, Pending, Quarantined, Duplicate, Conflicting, Invalid }

public sealed record EvidenceDecision(Guid Id, bool IsAttempt, EvidenceClass Classification, string Reason);
public sealed record CurrencyEvidence(long ChargesMinor, long RefundsMinor);

public sealed record OrderPaymentBalance(long OrderTotalMinor, long EligibleSuccessfulChargesMinor,
    long EligibleSuccessfulRefundsMinor, long NetSettledMinor, long OutstandingMinor,
    long? ActiveAllocatedMinor, long? AvailableToCollectMinor, bool CanInitiatePayment,
    bool CanFulfill, bool RequiresReview, ImmutableDictionary<string, CurrencyEvidence> ObservedSuccessful,
    ImmutableArray<EvidenceDecision> Evidence, ImmutableArray<string> Reasons);

public static class OrderPaymentBalanceCalculator
{
    private const long Limit = 99_999_999;

    public static OrderPaymentBalance Calculate(FinancialSnapshot s)
    {
        if (s.OrderId <= 0 || s.Currency != "EGP" || s.Attempts.IsDefault || s.Entries.IsDefault)
            throw new ArgumentException("Unsupported or incomplete financial snapshot.");
        var total = Money.ToMinorUnits(s.Total);
        if (total is <= 0 or > Limit) throw new ArgumentOutOfRangeException(nameof(s.Total));

        var decisions = ImmutableArray.CreateBuilder<EvidenceDecision>();
        var reasons = new SortedSet<string>(StringComparer.Ordinal);
        var observed = ImmutableDictionary.CreateBuilder<string, CurrencyEvidence>(StringComparer.Ordinal);
        var attempts = new Dictionary<Guid, FinancialAttempt>();
        var charges = new Dictionary<Guid, FinancialEntry>();
        var settled = new HashSet<Guid>();
        var refunds = new List<FinancialEntry>();
        long collected = 0, refunded = 0, allocated = 0;
        bool uncertain = false;
        bool closed = s.OrderStatus is OrderStatuses.Expired or OrderStatuses.Cancelled;
        if (string.IsNullOrWhiteSpace(s.Owner)) reasons.Add("OwnerMissing");

        void Flag(Guid id, bool isAttempt, EvidenceClass kind, string reason)
        {
            decisions.Add(new(id, isAttempt, kind, reason));
            reasons.Add(reason);
            uncertain = true;
        }

        // Detect conflicts before summing. Neither input order nor a first-writer
        // preference may decide which side of a collision is eligible.
        var uniqueAttempts = s.Attempts.Distinct().ToArray();
        var sharedReferences = uniqueAttempts
            .SelectMany(a => new[] { (a.Provider, Key: a.Session), (a.Provider, Key: a.Intent) })
            .Where(x => !string.IsNullOrWhiteSpace(x.Key)).GroupBy(x => x)
            .Where(g => g.Count() > 1).Select(g => g.Key).ToHashSet();
        foreach (var group in s.Attempts.GroupBy(a => a.Id).OrderBy(g => g.Key))
        {
            var a = group.First();
            if (group.Any(x => x != a) || sharedReferences.Contains((a.Provider, a.Session)) ||
                sharedReferences.Contains((a.Provider, a.Intent)))
            {
                foreach (var item in group) Flag(item.Id, true, EvidenceClass.Conflicting, "AttemptConflict");
                continue;
            }
            foreach (var copy in group.Skip(1))
                decisions.Add(new(copy.Id, true, EvidenceClass.Duplicate, "RepeatedAttempt"));
            if (a.Id == Guid.Empty || a.AmountMinor is null or <= 0 or > Limit ||
                string.IsNullOrWhiteSpace(a.Provider) || a.Provider != a.Provider.Trim() ||
                (a.Session != null && (string.IsNullOrWhiteSpace(a.Session) || a.Session != a.Session.Trim())) ||
                (a.Intent != null && (string.IsNullOrWhiteSpace(a.Intent) || a.Intent != a.Intent.Trim())))
                Flag(a.Id, true, EvidenceClass.Invalid, "InvalidAttempt");
            else if (a.OrderId != s.OrderId || a.Owner != s.Owner || string.IsNullOrWhiteSpace(a.Owner) ||
                     a.Currency != s.Currency || a.AmountMinor != total)
                Flag(a.Id, true, EvidenceClass.Quarantined, "AttemptScopeOrAmount");
            else attempts.Add(a.Id, a);
        }

        var entries = s.Entries.Distinct().ToArray();
        var badIds = entries.GroupBy(t => t.Id).Where(g => g.Count() > 1).Select(g => g.Key).ToHashSet();
        var badRefs = entries.GroupBy(t => (t.Provider, t.Reference))
            .Where(g => g.Count() > 1).Select(g => g.Key).ToHashSet();

        foreach (var g in s.Entries.GroupBy(t => t.Id).OrderBy(g => g.Key))
        {
            var t = g.First();
            if (badIds.Contains(t.Id) || badRefs.Contains((t.Provider, t.Reference)))
            {
                foreach (var item in g) Flag(item.Id, false, EvidenceClass.Conflicting, "LedgerConflict");
                continue;
            }
            foreach (var copy in g.Skip(1))
                decisions.Add(new(copy.Id, false, EvidenceClass.Duplicate, "RepeatedEntry"));

            if (t.Id == Guid.Empty || string.IsNullOrWhiteSpace(t.Provider) || string.IsNullOrWhiteSpace(t.Reference) ||
                t.Reference != t.Reference.Trim() || t.AmountMinor is <= 0 or > Limit || t.Currency is not { Length: 3 } ||
                !t.Currency.All(char.IsAsciiLetterUpper) || t.Type is not ("Charge" or "Refund") ||
                t.Status is not ("Succeeded" or "Failed"))
            {
                Flag(t.Id, false, EvidenceClass.Invalid, "InvalidLedgerEntry");
                continue;
            }
            if (t.Status == "Succeeded")
            {
                var amount = observed.TryGetValue(t.Currency, out var bucket) ? bucket : new CurrencyEvidence(0, 0);
                observed[t.Currency] = t.Type == "Charge"
                    ? amount with { ChargesMinor = checked(amount.ChargesMinor + t.AmountMinor) }
                    : amount with { RefundsMinor = checked(amount.RefundsMinor + t.AmountMinor) };
            }
            if (t.Currency != s.Currency)
                Flag(t.Id, false, EvidenceClass.Quarantined, "ForeignCurrency");
            else if (t.OrderId != s.OrderId || !attempts.TryGetValue(t.AttemptId, out var a) || a.Provider != t.Provider)
                Flag(t.Id, false, EvidenceClass.Quarantined, "LedgerScope");
            else if (t.Status != "Succeeded" || t.VerifiedAtUtc == default || t.VerifiedAtUtc > s.AsOfUtc)
                Flag(t.Id, false, EvidenceClass.Quarantined, "UnverifiedOutcome");
            else if (t.Type == "Refund")
                refunds.Add(t);
            else if (closed)
                Flag(t.Id, false, EvidenceClass.Quarantined, "ClosedOrderCharge");
            else if (t.Provider != "Stripe" || t.OriginalId != null || t.AmountMinor != a.AmountMinor || t.Reference != a.Intent ||
                     string.IsNullOrWhiteSpace(a.Session) || a.Status is not ("Succeeded" or "RequiresCustomerAction" or "Processing"))
                Flag(t.Id, false, EvidenceClass.Quarantined, "ChargeMismatch");
            else
            {
                charges.Add(t.Id, t);
                settled.Add(a.Id);
                collected = checked(collected + t.AmountMinor);
                decisions.Add(new(t.Id, false, EvidenceClass.Eligible, "MatchedCharge"));
            }
        }

        // Evaluate the entire refund group first. No arbitrary subset wins an excessive request.
        foreach (var group in refunds.GroupBy(r => r.OriginalId).OrderBy(g => g.Key))
        {
            var reason = group.Key == null || !charges.TryGetValue(group.Key.Value, out var original) ||
                group.Any(r => r.AttemptId != original.AttemptId || r.Provider != original.Provider)
                ? "RefundLink" : group.Sum(r => r.AmountMinor) > original.AmountMinor ? "RefundExcess" : null;
            foreach (var r in group)
            {
                if (reason != null) Flag(r.Id, false, EvidenceClass.Quarantined, reason);
                else
                {
                    refunded = checked(refunded + r.AmountMinor);
                    decisions.Add(new(r.Id, false, EvidenceClass.Eligible, "MatchedRefund"));
                }
            }
        }

        foreach (var a in attempts.Values)
        {
            if (settled.Contains(a.Id))
                decisions.Add(new(a.Id, true, EvidenceClass.Eligible, "AlreadySettled"));
            else if (a.Status is "Expired" or "Canceled" && a.VerifiedClosed && a.Session != null &&
                     (a.Status != "Canceled" || a.Intent != null))
                decisions.Add(new(a.Id, true, EvidenceClass.Eligible, "VerifiedClosed"));
            else if (a.Status is "Created" or "RequiresCustomerAction" or "Processing" or "Unknown" or "NeedsReview")
            {
                allocated = checked(allocated + a.AmountMinor!.Value);
                decisions.Add(new(a.Id, true, EvidenceClass.Pending, "ActiveExposure"));
                if (a.Status is "Unknown" or "NeedsReview") reasons.Add("UnresolvedAttempt");
            }
            else Flag(a.Id, true, EvidenceClass.Quarantined, "UnprovenAttemptOutcome");
        }

        long net = checked(collected - refunded), outstanding = checked(total - net);
        long? active = uncertain ? null : allocated;
        long? available = checked(outstanding - active);
        if (collected > total || outstanding < 0) reasons.Add("Overpayment");
        if (allocated > 0 && allocated > outstanding) reasons.Add("OverAllocation");
        if (s.PaymentStatus == PaymentStatuses.RequiresReview) reasons.Add("OrderReview");
        if (s.PaymentStatus == PaymentStatuses.Paid && net != total) reasons.Add("PaidWithoutFullSettlement");
        var expected = refunded > 0 ? (net == 0 ? PaymentStatuses.Refunded : PaymentStatuses.PartiallyRefunded)
            : net == total ? PaymentStatuses.Paid : net == 0 ? PaymentStatuses.Unpaid : PaymentStatuses.PartiallyPaid;
        if (s.PaymentStatus != expected) reasons.Add("LedgerStatusMismatch");
        if (s.OrderStatus is not (OrderStatuses.PendingPayment or OrderStatuses.Confirmed or OrderStatuses.Processing
            or OrderStatuses.Shipped or OrderStatuses.Delivered or OrderStatuses.Expired or OrderStatuses.Cancelled) ||
            (s.OrderStatus == OrderStatuses.PendingPayment && net == total) ||
            (!closed && s.OrderStatus != OrderStatuses.PendingPayment && collected == 0) ||
            (closed && allocated != 0)) reasons.Add("OrderStatusMismatch");

        bool clear = reasons.Count == 0 && active == 0 && refunded == 0;
        bool initiate = clear && s.OrderStatus == OrderStatuses.PendingPayment && s.PaymentStatus == PaymentStatuses.Unpaid &&
            s.ReservationExpiresAtUtc > s.AsOfUtc && available == total && collected == 0;
        bool fulfill = clear && s.OrderStatus == OrderStatuses.Confirmed && s.PaymentStatus == PaymentStatuses.Paid &&
            net == total && outstanding == 0;
        return new(total, collected, refunded, net, outstanding, active, available, initiate, fulfill,
            reasons.Count != 0, observed.ToImmutable(), decisions.ToImmutable(), reasons.ToImmutableArray());
    }
}
