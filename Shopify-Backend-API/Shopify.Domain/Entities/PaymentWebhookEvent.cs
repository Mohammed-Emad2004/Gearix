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
    public DateTime ReceivedAtUtc { get; set; }
    public DateTime? ProcessedAtUtc { get; set; }
    public DateTime? NextAttemptAtUtc { get; set; }
    public int ProcessingAttempts { get; set; }
    public string ProcessingStatus { get; set; } = PaymentWebhookStatuses.Received;
    public string? SafeDiagnosticCode { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
}
