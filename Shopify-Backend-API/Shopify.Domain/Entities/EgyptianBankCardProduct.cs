namespace Shopify.Domain.Entities;

public sealed class EgyptianBankCardProduct
{
    public int Id { get; set; }
    public int BankId { get; set; }
    public EgyptianBankDirectoryEntry? Bank { get; set; }
    public string CardProductNameEn { get; set; } = string.Empty;
    public string CardProductNameAr { get; set; } = string.Empty;
    public string CardType { get; set; } = string.Empty;
    public string CardNetwork { get; set; } = string.Empty;
    public long? PublishedMinimumLimitMinor { get; set; }
    public long? PublishedMaximumLimitMinor { get; set; }
    public string CurrencyCode { get; set; } = "EGP";
    public string? LimitNotes { get; set; }
    public string? SourceUrl { get; set; }
    public DateTime? LastVerifiedAtUtc { get; set; }
    public bool IsActive { get; set; }
}
