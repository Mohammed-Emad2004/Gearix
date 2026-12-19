using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Shopify.Domain.Entities;

namespace Shopify.Infrastructure.Persistence.Configurations;

internal sealed class EgyptianBankDirectoryEntryConfiguration : IEntityTypeConfiguration<EgyptianBankDirectoryEntry>
{
    internal static readonly DateTime ReferenceVerifiedAt = new(2026, 12, 16, 0, 0, 0, DateTimeKind.Utc);

    public void Configure(EntityTypeBuilder<EgyptianBankDirectoryEntry> entity)
    {
        entity.ToTable("EgyptianBankDirectory");
        entity.HasKey(x => x.Id);
        entity.Property(x => x.BankCode).HasMaxLength(16).IsRequired();
        entity.Property(x => x.BankNameArabic).HasMaxLength(120).IsRequired();
        entity.Property(x => x.BankNameEnglish).HasMaxLength(120).IsRequired();
        entity.Property(x => x.OfficialWebsiteUrl).HasMaxLength(300).IsRequired();
        entity.Property(x => x.LastVerifiedAtUtc).HasColumnType("datetime2");
        entity.HasIndex(x => x.BankCode).IsUnique().HasDatabaseName("UX_EgyptianBankDirectory_BankCode");
        entity.HasMany(x => x.CardProducts)
            .WithOne(x => x.Bank)
            .HasForeignKey(x => x.BankId)
            .OnDelete(DeleteBehavior.Restrict);
        entity.HasData(
            new EgyptianBankDirectoryEntry { Id = 1, BankCode = "NBE", BankNameArabic = "البنك الأهلي المصري", BankNameEnglish = "National Bank of Egypt", OfficialWebsiteUrl = "https://www.nbe.com.eg/", IsActive = true, DisplayOrder = 10, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 2, BankCode = "BM", BankNameArabic = "بنك مصر", BankNameEnglish = "Banque Misr", OfficialWebsiteUrl = "https://www.banquemisr.com/", IsActive = true, DisplayOrder = 20, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 3, BankCode = "CIB", BankNameArabic = "البنك التجاري الدولي - مصر", BankNameEnglish = "Commercial International Bank (CIB)", OfficialWebsiteUrl = "https://www.cibeg.com/", IsActive = true, DisplayOrder = 30, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 4, BankCode = "QNB", BankNameArabic = "بنك قطر الوطني الأهلي - مصر", BankNameEnglish = "QNB Egypt (formerly QNB ALAHLI)", OfficialWebsiteUrl = "https://www.qnb.com.eg/", IsActive = true, DisplayOrder = 40, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 5, BankCode = "BDC", BankNameArabic = "بنك القاهرة", BankNameEnglish = "Banque du Caire", OfficialWebsiteUrl = "https://www.bdc.com.eg/", IsActive = true, DisplayOrder = 50, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 6, BankCode = "ALEX", BankNameArabic = "بنك الإسكندرية", BankNameEnglish = "ALEXBANK", OfficialWebsiteUrl = "https://www.alexbank.com/", IsActive = true, DisplayOrder = 60, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 7, BankCode = "AAIB", BankNameArabic = "البنك العربي الأفريقي الدولي", BankNameEnglish = "Arab African International Bank", OfficialWebsiteUrl = "https://aaib.com/", IsActive = true, DisplayOrder = 70, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 8, BankCode = "HSBC", BankNameArabic = "إتش إس بي سي مصر", BankNameEnglish = "HSBC Bank Egypt", OfficialWebsiteUrl = "https://www.hsbc.com.eg/", IsActive = true, DisplayOrder = 80, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 9, BankCode = "ADIB", BankNameArabic = "مصرف أبوظبي الإسلامي - مصر", BankNameEnglish = "Abu Dhabi Islamic Bank - Egypt", OfficialWebsiteUrl = "https://adib.eg/", IsActive = true, DisplayOrder = 90, LastVerifiedAtUtc = ReferenceVerifiedAt },
            new EgyptianBankDirectoryEntry { Id = 10, BankCode = "FAB", BankNameArabic = "بنك أبوظبي الأول مصر", BankNameEnglish = "First Abu Dhabi Bank Misr (FABMISR)", OfficialWebsiteUrl = "https://www.fabmisr.com.eg/", IsActive = true, DisplayOrder = 100, LastVerifiedAtUtc = ReferenceVerifiedAt });
    }
}

internal sealed class EgyptianBankCardProductConfiguration : IEntityTypeConfiguration<EgyptianBankCardProduct>
{
    public void Configure(EntityTypeBuilder<EgyptianBankCardProduct> entity)
    {
        var referenceVerifiedAt = EgyptianBankDirectoryEntryConfiguration.ReferenceVerifiedAt;

        entity.ToTable("EgyptianBankCardProducts", table =>
        {
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_CardType", "[CardType] COLLATE Latin1_General_100_BIN2 IN (N'Credit',N'Debit',N'Prepaid')");
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_CardNetwork", "[CardNetwork] COLLATE Latin1_General_100_BIN2 IN (N'Visa',N'Mastercard',N'Meeza')");
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_CurrencyCode", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_LimitValues", "([PublishedMinimumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] >= 0) AND ([PublishedMaximumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] >= 0) AND ([PublishedMinimumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] <= [PublishedMaximumLimitMinor])");
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_LimitsRequireSource", "(([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL) OR ([SourceUrl] IS NOT NULL AND LEN(LTRIM(RTRIM([SourceUrl]))) > 0 AND [LastVerifiedAtUtc] IS NOT NULL))");
            table.HasCheckConstraint("CK_EgyptianBankCardProducts_NonCreditHasNoCreditLimits", "([CardType] NOT IN (N'Debit',N'Prepaid') OR ([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL))");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.CardProductNameEn).HasMaxLength(120).IsRequired();
        entity.Property(x => x.CardProductNameAr).HasMaxLength(120).IsRequired();
        entity.Property(x => x.CardType).HasMaxLength(24).IsRequired();
        entity.Property(x => x.CardNetwork).HasMaxLength(24).IsRequired();
        entity.Property(x => x.CurrencyCode).HasColumnType("nchar(3)").IsRequired();
        entity.Property(x => x.LimitNotes).HasMaxLength(300);
        entity.Property(x => x.SourceUrl).HasMaxLength(400);
        entity.Property(x => x.LastVerifiedAtUtc).HasColumnType("datetime2");
        entity.HasAlternateKey(x => new { x.Id, x.BankId }).HasName("AK_EgyptianBankCardProducts_Id_BankId");
        entity.HasIndex(x => new { x.BankId, x.CardType, x.CardProductNameEn, x.CardNetwork }).IsUnique()
            .HasDatabaseName("UX_EgyptianBankCardProducts_Bank_Type_Name_Network");
        entity.HasOne(x => x.Bank).WithMany(x => x.CardProducts).HasForeignKey(x => x.BankId)
            .OnDelete(DeleteBehavior.Restrict);
        entity.HasData(
            new EgyptianBankCardProduct { Id = 1, BankId = 1, CardProductNameEn = "Visa Classic Credit Card", CardProductNameAr = "بطاقة فيزا الكلاسيكية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.nbe.com.eg/AssetsManager/15465a4f-afc3-4867-b021-1925a52631f8.pdf", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 2, BankId = 2, CardProductNameEn = "Classic Visa Credit Card", CardProductNameAr = "بطاقة فيزا الكلاسيكية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://banquemisr.com/en/Home/Pages/Banque-Misr-Visa-cards?sc_lang=en", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 3, BankId = 3, CardProductNameEn = "CIB SHARE Visa Credit Card", CardProductNameAr = "بطاقة CIB SHARE فيزا الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.cibeg.com/en/personal/cards/credit/cib-share", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 4, BankId = 4, CardProductNameEn = "Visa Signature Credit Card", CardProductNameAr = "بطاقة فيزا Signature الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.qnb.com.eg/sites/qnb/qnbegypt/page/en/ensignaturecreditcard.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 5, BankId = 5, CardProductNameEn = "Mastercard Titanium Credit Card", CardProductNameAr = "بطاقة ماستركارد تيتانيوم الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", PublishedMinimumLimitMinor = 1_000_000, PublishedMaximumLimitMinor = 4_999_900, CurrencyCode = "EGP", LimitNotes = "Official published credit-line range: EGP 10,000–49,999; not the customer's available credit.", SourceUrl = "https://www.bdc.com.eg/bdcwebsite/ar/personal/cards/credit-cards.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 6, BankId = 6, CardProductNameEn = "World Mastercard Credit Card", CardProductNameAr = "بطاقة وورلد ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", PublishedMinimumLimitMinor = 25_000_000, PublishedMaximumLimitMinor = 300_000_000, CurrencyCode = "EGP", LimitNotes = "Official published credit-line range: EGP 250,000–3,000,000; not the customer's available credit.", SourceUrl = "https://www.alexbank.com/en/retail/cards/world-credit-card.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 7, BankId = 7, CardProductNameEn = "Visa Gold Credit Card", CardProductNameAr = "بطاقة فيزا الذهبية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://aaib.com/cards/credit-card/visa-gold", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 8, BankId = 8, CardProductNameEn = "Premier Mastercard Credit Card", CardProductNameAr = "بطاقة HSBC Premier ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://www.hsbc.com.eg/credit-cards/products/", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 9, BankId = 9, CardProductNameEn = "Classic Cash Back Card", CardProductNameAr = "بطاقة الكاش باك الكلاسيكية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://adib.eg/personal-banking/adib-cards", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
            new EgyptianBankCardProduct { Id = 10, BankId = 10, CardProductNameEn = "World Elite Mastercard Credit Card", CardProductNameAr = "بطاقة وورلد إيليت ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://www.fabmisr.com.eg/en/personal-banking/credit-cards", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true });
    }
}
