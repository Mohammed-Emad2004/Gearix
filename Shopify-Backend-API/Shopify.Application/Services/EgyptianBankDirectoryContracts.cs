namespace Shopify.Application.Services;

public sealed record EgyptianBankCardProductDto(
    int Id,
    string CardProductNameEn,
    string CardProductNameAr,
    string CardType,
    string CardNetwork,
    long? PublishedMinimumLimitMinor,
    long? PublishedMaximumLimitMinor,
    string CurrencyCode,
    string? LimitNotes,
    string? SourceUrl,
    DateTime? LastVerifiedAtUtc);

public sealed record EgyptianBankDirectoryItemDto(
    int Id,
    string BankCode,
    string BankNameArabic,
    string BankNameEnglish,
    string OfficialWebsiteUrl,
    int DisplayOrder,
    DateTime LastVerifiedAtUtc,
    IReadOnlyList<EgyptianBankCardProductDto> CardProducts);

public sealed record EgyptianBankDirectoryResponseDto(
    bool IsReferenceOnly,
    string Disclaimer,
    IReadOnlyList<EgyptianBankDirectoryItemDto> Banks);

public interface IEgyptianBankDirectoryRepository
{
    Task<IReadOnlyList<EgyptianBankDirectoryItemDto>> GetActiveAsync(CancellationToken cancellationToken);
}

public sealed class MultiPaymentOptions
{
    public bool Enabled { get; set; }
    public bool BankDirectoryEnabled { get; set; }
    public bool SplitEnabled { get; set; }
    public bool SnplEnabled { get; set; }
    public bool NotificationsEnabled { get; set; }
    public int SplitWindowMinutes { get; set; } = 45;
    public long MinimumSplitLegMinor { get; set; } = 5_000;
    public long MinimumSnplOrderMinor { get; set; } = 100_000;
    public int MinimumInstallments { get; set; } = 2;
    public int MaximumInstallments { get; set; } = 4;
    public int MinimumDownPaymentPercent { get; set; } = 25;
    public int MaximumRepaymentDays { get; set; } = 14;
    public int GracePeriodHours { get; set; } = 48;
}
