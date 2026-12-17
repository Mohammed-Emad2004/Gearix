namespace Shopify.Domain.Entities;

public sealed class PaymentAttempt
{
    public Guid Id { get; set; }
    public int OrderId { get; set; }
    public Guid? PaymentPlanInstallmentId { get; set; }
    public Order Order { get; set; } = null!;
    public string UserId { get; set; } = string.Empty;
    public string Provider { get; set; } = string.Empty;
    public long AmountMinor { get; set; }
    public string CurrencyCode { get; set; } = string.Empty;
    public string Status { get; set; } = PaymentAttemptStatuses.Created;
    public string ClientIdempotencyKeyHash { get; set; } = string.Empty;
    public string RequestFingerprint { get; set; } = string.Empty;
    public string ProviderIdempotencyKey { get; set; } = string.Empty;
    public string? ProviderCheckoutSessionReference { get; set; }
    public string? ProviderPaymentIntentReference { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public DateTime UpdatedAtUtc { get; set; }
    public DateTime? LastReconciliationAtUtc { get; set; }
    public DateTime? NextReconciliationAtUtc { get; set; }
    public int ReconciliationAttempts { get; set; }
    public string? SafeFailureCategory { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
    public ICollection<PaymentTransaction> Transactions { get; set; } = new List<PaymentTransaction>();
}

public static class PaymentAttemptStatuses
{
    public const string Created = "Created";
    public const string RequiresCustomerAction = "RequiresCustomerAction";
    public const string Processing = "Processing";
    public const string Succeeded = "Succeeded";
    public const string Failed = "Failed";
    public const string Canceled = "Canceled";
    public const string Expired = "Expired";
    public const string Unknown = "Unknown";
    public const string NeedsReview = "NeedsReview";

    // A false result only permits checking terminal evidence. Status alone never authorizes release.
    public static bool ProtectsReservation(string status) => status is not (Expired or Canceled);
}

public static class PaymentTransactionTypes
{
    public const string Charge = "Charge";
    public const string Refund = "Refund";
}

public static class PaymentTransactionStatuses
{
    public const string Succeeded = "Succeeded";
    public const string Failed = "Failed";
}

public static class PaymentWebhookStatuses
{
    public const string Received = "Received";
    public const string Processing = "Processing";
    public const string Processed = "Processed";
    public const string Retry = "Retry";
    public const string NeedsReview = "NeedsReview";
}
