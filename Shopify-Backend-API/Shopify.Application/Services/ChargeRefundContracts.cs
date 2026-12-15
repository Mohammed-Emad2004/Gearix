namespace Shopify.Application.Services;

public enum RefundCapacityBucket
{
    Succeeded,
    Pending,
    Unknown,
    External
}

public sealed record RefundCapacityEvidence(
    string ProviderRefundReference,
    long AmountMinor,
    string CurrencyCode,
    RefundCapacityBucket Bucket);

public sealed record ChargeRefundSnapshot(
    long CapturedAmountMinor,
    string CurrencyCode,
    IReadOnlyList<RefundCapacityEvidence> Refunds);

public sealed record ChargeRefundCapacity(
    long CapturedAmountMinor,
    long SucceededRefundsMinor,
    long PendingRefundsMinor,
    long UnknownRefundsMinor,
    long ExternalRefundsMinor,
    long AvailableRefundMinor,
    bool RequiresReview,
    bool CanRefund,
    string? DiagnosticCode);

public sealed class RefundCapacityException(string safeCode) : Exception("Refund capacity evidence is invalid.")
{
    public string SafeCode { get; } = safeCode;
}
