using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public static class PaymentStateMachine
{
    public static bool Closed(string state) => state is "Succeeded" or "Expired" or "Canceled" or "Failed";

    // Only fresh positive evidence can supersede an inconclusive observation.
    public static bool Allows(string current, string next) => (current, next) switch
    {
        ("Succeeded", _) => false,
        ("Expired" or "Canceled" or "Failed", "Succeeded") => true, // late collection, review only
        ("Expired" or "Canceled" or "Failed", _) => false,
        ("NeedsReview", "Succeeded" or "Canceled" or "Expired") => true,
        ("NeedsReview", _) => false,
        ("Processing", "RequiresCustomerAction" or "Unknown") => false,
        ("Created" or "Unknown" or "Processing" or "RequiresCustomerAction",
            "RequiresCustomerAction" or "Processing" or "Unknown" or "NeedsReview" or "Expired" or "Canceled" or "Succeeded") => true,
        _ => false
    };

    public static bool Reversed(string? payment) => payment is PaymentStatuses.Refunded or PaymentStatuses.PartiallyRefunded;

    // Refunds/reversals require a separate, evidence-backed writer. A checkout observation never applies them.
    public static string AfterCollection(string order, string? payment, bool late, bool exact) =>
        Reversed(payment) ? payment! :
        late || !exact || payment is not (PaymentStatuses.Unpaid or PaymentStatuses.Paid) ||
        order is not (OrderStatuses.PendingPayment or OrderStatuses.Confirmed or OrderStatuses.Processing
            or OrderStatuses.Shipped or OrderStatuses.Delivered)
            ? PaymentStatuses.RequiresReview : PaymentStatuses.Paid;
}
