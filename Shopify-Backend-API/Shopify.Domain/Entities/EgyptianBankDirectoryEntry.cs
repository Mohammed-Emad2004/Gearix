namespace Shopify.Domain.Entities;

public sealed class EgyptianBankDirectoryEntry
{
    public int Id { get; set; }
    public string BankCode { get; set; } = string.Empty;
    public string BankNameArabic { get; set; } = string.Empty;
    public string BankNameEnglish { get; set; } = string.Empty;
    public string OfficialWebsiteUrl { get; set; } = string.Empty;
    public bool IsActive { get; set; }
    public int DisplayOrder { get; set; }
    public DateTime LastVerifiedAtUtc { get; set; }
    public ICollection<EgyptianBankCardProduct> CardProducts { get; set; } = new List<EgyptianBankCardProduct>();
}
