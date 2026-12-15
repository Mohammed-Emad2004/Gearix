namespace Shopify.Domain.Entities;

public sealed class PaymentRefundRequest
{
    public Guid Id { get; set; }
    public int OrderId { get; set; }
    public Guid PaymentAttemptId { get; set; }
    public Guid OriginalTransactionId { get; set; }
    public string Provider { get; set; } = "Stripe";
    public long AmountMinor { get; set; }
    public string CurrencyCode { get; set; } = "EGP";
    public string Status { get; set; } = RefundRequestStatuses.Reserved;
    public string? SafeDiagnosticCode { get; set; }
    public string RequestedByUserId { get; set; } = string.Empty;
    public string? ApprovedByUserId { get; set; }
    public string ReasonCategory { get; set; } = string.Empty;
    public string ReasonDetail { get; set; } = string.Empty;
    public string ClientIdempotencyKeyHash { get; set; } = string.Empty;
    public string RequestFingerprint { get; set; } = string.Empty;
    public string ProviderIdempotencyKey { get; set; } = string.Empty;
    public DateTime DispatchDeadlineUtc { get; set; }
    public string VerifiedPaymentIntentReference { get; set; } = string.Empty;
    public string VerifiedChargeReference { get; set; } = string.Empty;
    public long VerifiedCapturedAmountMinor { get; set; }
    public string? ProviderRefundReference { get; set; }
    public Guid? ResultTransactionId { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public DateTime UpdatedAtUtc { get; set; }
    public DateTime? LastCheckedAtUtc { get; set; }
    public DateTime? NextCheckAtUtc { get; set; }
    public int CheckAttempts { get; set; }
    public DateTime? ResolvedAtUtc { get; set; }
    public byte[] RowVersion { get; set; } = [];
}

public static class RefundRequestStatuses
{
    public const string Reserved = "Reserved", Dispatching = "Dispatching", Pending = "Pending";
    public const string Unknown = "Unknown", Succeeded = "Succeeded", Failed = "Failed";
    public const string Canceled = "Canceled", NeedsReview = "NeedsReview";
    public static bool HoldsCapacity(string status) => status is Reserved or Dispatching or Pending or Unknown or NeedsReview;
}

public sealed class PaymentRefundTransition
{
    public Guid Id { get; set; }
    public Guid RefundRequestId { get; set; }
    public int SequenceNumber { get; set; }
    public string? FromStatus { get; set; }
    public string ToStatus { get; set; } = string.Empty;
    public string ActorType { get; set; } = string.Empty;
    public string? ActorUserId { get; set; }
    public string TriggerSource { get; set; } = string.Empty;
    public string SafeReasonCode { get; set; } = string.Empty;
    public string? ReviewNote { get; set; }
    public string CorrelationId { get; set; } = string.Empty;
    public string? ProviderRefundReference { get; set; }
    public DateTime CreatedAtUtc { get; set; }
}

public sealed class ExternalProviderRefund
{
    public Guid Id { get; set; }
    public Guid OriginalTransactionId { get; set; }
    public int OrderId { get; set; }
    public Guid PaymentAttemptId { get; set; }
    public string Provider { get; set; } = "Stripe";
    public string ProviderChargeReference { get; set; } = string.Empty;
    public string ProviderRefundReference { get; set; } = string.Empty;
    public long AmountMinor { get; set; }
    public string CurrencyCode { get; set; } = "EGP";
    public string ProviderStatus { get; set; } = string.Empty;
    public bool CountsAgainstCapacity { get; set; } = true;
    public string ReconciliationStatus { get; set; } = "NeedsReview";
    public Guid? LinkedTransactionId { get; set; }
    public DateTime DiscoveredAtUtc { get; set; }
    public DateTime UpdatedAtUtc { get; set; }
    public byte[] RowVersion { get; set; } = [];
}
