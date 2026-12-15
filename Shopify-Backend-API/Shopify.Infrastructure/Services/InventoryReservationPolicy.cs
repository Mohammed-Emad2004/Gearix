using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public static class InventoryReservationPolicy
{
    // Durable evidence in the existing diagnostic field. A legacy status alone
    // cannot tell us whether a provider intent was missing or still collectible.
    public const string VerifiedExpiry = "VerifiedUnpaidExpiry";
    public const string VerifiedCancellation = "VerifiedIntentCancellation";

    public static IQueryable<Order> ReleasableOrders(AppDbContext db, bool schemaReady)
    {
        if (!schemaReady)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.ServiceUnavailable,
                "Payment verification is unavailable. Inventory remains reserved.");

        return db.Orders.Where(o => o.Status == OrderStatuses.PendingPayment &&
            o.PaymentStatus == PaymentStatuses.Unpaid &&
            !db.PaymentTransactions.Any(t => t.OrderId == o.Id && t.Status == PaymentTransactionStatuses.Succeeded) &&
            !db.PaymentAttempts.Any(a => a.OrderId == o.Id &&
                (a.UserId != o.UserId || a.LastReconciliationAtUtc == null ||
                 a.NextReconciliationAtUtc != null || a.ProviderCheckoutSessionReference == null ||
                 a.ProviderCheckoutSessionReference == "" || a.SafeFailureCategory == null ||
                 !((a.Status == PaymentAttemptStatuses.Expired && a.SafeFailureCategory == VerifiedExpiry) ||
                   (a.Status == PaymentAttemptStatuses.Canceled && a.SafeFailureCategory == VerifiedCancellation &&
                    a.ProviderPaymentIntentReference != null && a.ProviderPaymentIntentReference != "")))));
    }

    public static IQueryable<int> DueBatch(IQueryable<Order> eligible, DateTime nowUtc) =>
        eligible.Where(o => o.InventoryReservationExpiresAt <= nowUtc)
            .OrderBy(o => o.InventoryReservationExpiresAt).ThenBy(o => o.Id)
            .Select(o => o.Id).Take(100);

    // Evaluate against the original provider references, before accepting a terminal observation.
    private static string? TerminalEvidence(PaymentAttempt a, GatewayCheckoutSession? s, GatewayPaymentIntent? pi)
    {
        if (s is not { IsLiveMode: false, PaymentStatus: "unpaid", AmountReceivedMinor: 0 } ||
            s.Provider != a.Provider || s.PaymentAttemptId != a.Id || a.AmountMinor <= 0 || a.CurrencyCode != "EGP" ||
            string.IsNullOrWhiteSpace(s.SessionReference) || a.ProviderCheckoutSessionReference != s.SessionReference ||
            s.AmountTotalMinor != a.AmountMinor || s.CurrencyCode != a.CurrencyCode ||
            s.PaymentIntentStatus is not (null or "canceled"))
            return null;

        if (pi is null)
            return s.SessionStatus == "expired" && s.PaymentIntentReference is null &&
                a.ProviderPaymentIntentReference is null && s.PaymentIntentStatus is null ? VerifiedExpiry : null;

        if (pi is not { IsLiveMode: false, Status: "canceled", AmountReceivedMinor: 0 } ||
            pi.Provider != a.Provider || pi.PaymentAttemptId != a.Id ||
            pi.AmountMinor != a.AmountMinor || pi.CurrencyCode != a.CurrencyCode ||
            string.IsNullOrWhiteSpace(pi.PaymentIntentReference) ||
            pi.PaymentIntentReference != s.PaymentIntentReference ||
            (a.ProviderPaymentIntentReference != null && a.ProviderPaymentIntentReference != pi.PaymentIntentReference))
            return null;

        return s.SessionStatus switch
        {
            "expired" => VerifiedExpiry,
            "complete" => VerifiedCancellation,
            _ => null
        };
    }

    public static void ScheduleUnsettled(PaymentAttempt attempt, GatewayCheckoutSession? session,
        GatewayPaymentIntent? intent, DateTime nowUtc)
    {
        var terminalEvidence = TerminalEvidence(attempt, session, intent);
        if (terminalEvidence != null)
        {
            attempt.Status = terminalEvidence == VerifiedExpiry ? PaymentAttemptStatuses.Expired : PaymentAttemptStatuses.Canceled;
            attempt.SafeFailureCategory = terminalEvidence;
            attempt.NextReconciliationAtUtc = null;
            return;
        }

        var live = intent is { IsLiveMode: true } || session is { IsLiveMode: true };
        var waiting = !live && session is { SessionStatus: "open", PaymentStatus: "unpaid", AmountReceivedMinor: 0 }
            && session.SessionReference == attempt.ProviderCheckoutSessionReference
            && session.PaymentAttemptId == attempt.Id && session.PaymentIntentReference == intent?.PaymentIntentReference
            && (intent is { Status: "requires_payment_method", AmountReceivedMinor: 0 } ||
                (intent == null && session.PaymentIntentReference == null && attempt.ProviderPaymentIntentReference == null));
        if (waiting && attempt.Status != PaymentAttemptStatuses.NeedsReview)
        {
            // A normal customer wait is not a provider failure.
            attempt.Status = PaymentAttemptStatuses.RequiresCustomerAction;
            attempt.SafeFailureCategory = null;
            attempt.NextReconciliationAtUtc = nowUtc.AddMinutes(2);
            return;
        }

        attempt.ReconciliationAttempts++;
        if (attempt.ReconciliationAttempts >= 12 || attempt.Status == PaymentAttemptStatuses.NeedsReview)
        {
            attempt.Status = PaymentAttemptStatuses.NeedsReview;
            attempt.SafeFailureCategory = "ReconciliationLimitReached";
            attempt.NextReconciliationAtUtc = null;
            return;
        }

        attempt.Status = !live && intent?.Status == "processing"
            ? PaymentAttemptStatuses.Processing : PaymentAttemptStatuses.Unknown;
        attempt.SafeFailureCategory = live ? "LiveModeMismatch" :
            attempt.Status == PaymentAttemptStatuses.Unknown ? "ProviderStateUnresolved" : null;
        attempt.NextReconciliationAtUtc = nowUtc.AddMinutes(2);
    }
}

