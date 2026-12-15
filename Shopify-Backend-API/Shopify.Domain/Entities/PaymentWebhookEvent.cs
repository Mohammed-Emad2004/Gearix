namespace Shopify.Domain.Entities;

public sealed class PaymentWebhookEvent
{
    public Guid Id { get; set; }
    public string Provider { get; set; } = string.Empty;
    public string ProviderEventId { get; set; } = string.Empty;
    public string EventType { get; set; } = string.Empty;
    public string? ProviderObjectReference { get; set; }
    public Guid? PaymentAttemptId { get; set; }
    public PaymentAttempt? PaymentAttempt { get; set; }
    // Correlation evidence preserved from the signature-verified event payload. These
    // columns intentionally carry no foreign key: metadata is validated against the
    // retrieved provider resource and the local attempt before any association is made,
    // and it never proves payment by itself.
    public Guid? VerifiedPaymentAttemptId { get; set; }
    public int? VerifiedOrderId { get; set; }
    public string? VerifiedIntentReference { get; set; }
    public DateTime ReceivedAtUtc { get; set; }
    public DateTime? ProcessedAtUtc { get; set; }
    public DateTime? NextAttemptAtUtc { get; set; }
    public int ProcessingAttempts { get; set; }
    public string ProcessingStatus { get; set; } = PaymentWebhookStatuses.Received;
    public string? SafeDiagnosticCode { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
}
