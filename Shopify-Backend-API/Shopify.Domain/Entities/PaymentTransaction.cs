namespace Shopify.Domain.Entities;

public sealed class PaymentTransaction
{
    public Guid Id { get; set; }
    public int OrderId { get; set; }
    public Order Order { get; set; } = null!;
    public Guid PaymentAttemptId { get; set; }
    public PaymentAttempt PaymentAttempt { get; set; } = null!;
    public string Provider { get; set; } = string.Empty;
    public string ProviderTransactionReference { get; set; } = string.Empty;
    public string? ProviderChargeReference { get; set; }
    public string Type { get; set; } = PaymentTransactionTypes.Charge;
    public string Status { get; set; } = PaymentTransactionStatuses.Succeeded;
    public long AmountMinor { get; set; }
    public string CurrencyCode { get; set; } = string.Empty;
    // Legacy timestamp retained for existing API consumers. Use the explicitly named
    // evidence fields below when distinguishing provider creation from collection.
    public DateTime ProviderTransactionAtUtc { get; set; }
    public DateTime? ProviderCreatedAtUtc { get; set; }
    public DateTime? ProviderCollectedAtUtc { get; set; }
    public DateTime VerifiedAtUtc { get; set; }
    public Guid? RelatedTransactionId { get; set; }
}
