using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

#pragma warning disable CA1814 // Prefer jagged arrays over multidimensional

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddEgyptianBankDirectory : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "EgyptianBankDirectory",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    BankCode = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    BankNameArabic = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    BankNameEnglish = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    OfficialWebsiteUrl = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    IsActive = table.Column<bool>(type: "bit", nullable: false),
                    DisplayOrder = table.Column<int>(type: "int", nullable: false),
                    LastVerifiedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_EgyptianBankDirectory", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "EgyptianBankCardProducts",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    BankId = table.Column<int>(type: "int", nullable: false),
                    CardProductNameEn = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    CardProductNameAr = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    CardType = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    CardNetwork = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    PublishedMinimumLimitMinor = table.Column<long>(type: "bigint", nullable: true),
                    PublishedMaximumLimitMinor = table.Column<long>(type: "bigint", nullable: true),
                    CurrencyCode = table.Column<string>(type: "nchar(3)", nullable: false),
                    LimitNotes = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: true),
                    SourceUrl = table.Column<string>(type: "nvarchar(400)", maxLength: 400, nullable: true),
                    LastVerifiedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    IsActive = table.Column<bool>(type: "bit", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_EgyptianBankCardProducts", x => x.Id);
                    table.UniqueConstraint("AK_EgyptianBankCardProducts_Id_BankId", x => new { x.Id, x.BankId });
                    table.CheckConstraint("CK_EgyptianBankCardProducts_CardNetwork", "[CardNetwork] COLLATE Latin1_General_100_BIN2 IN (N'Visa',N'Mastercard',N'Meeza')");
                    table.CheckConstraint("CK_EgyptianBankCardProducts_CardType", "[CardType] COLLATE Latin1_General_100_BIN2 IN (N'Credit',N'Debit',N'Prepaid')");
                    table.CheckConstraint("CK_EgyptianBankCardProducts_CurrencyCode", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
                    table.CheckConstraint("CK_EgyptianBankCardProducts_LimitsRequireSource", "(([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL) OR ([SourceUrl] IS NOT NULL AND LEN(LTRIM(RTRIM([SourceUrl]))) > 0 AND [LastVerifiedAtUtc] IS NOT NULL))");
                    table.CheckConstraint("CK_EgyptianBankCardProducts_LimitValues", "([PublishedMinimumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] >= 0) AND ([PublishedMaximumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] >= 0) AND ([PublishedMinimumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] <= [PublishedMaximumLimitMinor])");
                    table.CheckConstraint("CK_EgyptianBankCardProducts_NonCreditHasNoCreditLimits", "([CardType] NOT IN (N'Debit',N'Prepaid') OR ([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL))");
                    table.ForeignKey(
                        name: "FK_EgyptianBankCardProducts_EgyptianBankDirectory_BankId",
                        column: x => x.BankId,
                        principalTable: "EgyptianBankDirectory",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.InsertData(
                table: "EgyptianBankDirectory",
                columns: new[] { "Id", "BankCode", "BankNameArabic", "BankNameEnglish", "DisplayOrder", "IsActive", "LastVerifiedAtUtc", "OfficialWebsiteUrl" },
                values: new object[,]
                {
                    { 1, "NBE", "البنك الأهلي المصري", "National Bank of Egypt", 10, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.nbe.com.eg/" },
                    { 2, "BM", "بنك مصر", "Banque Misr", 20, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.banquemisr.com/" },
                    { 3, "CIB", "البنك التجاري الدولي - مصر", "Commercial International Bank (CIB)", 30, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.cibeg.com/" },
                    { 4, "QNB", "بنك قطر الوطني الأهلي - مصر", "QNB Egypt (formerly QNB ALAHLI)", 40, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.qnb.com.eg/" },
                    { 5, "BDC", "بنك القاهرة", "Banque du Caire", 50, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.bdc.com.eg/" },
                    { 6, "ALEX", "بنك الإسكندرية", "ALEXBANK", 60, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.alexbank.com/" },
                    { 7, "AAIB", "البنك العربي الأفريقي الدولي", "Arab African International Bank", 70, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://aaib.com/" },
                    { 8, "HSBC", "إتش إس بي سي مصر", "HSBC Bank Egypt", 80, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.hsbc.com.eg/" },
                    { 9, "ADIB", "مصرف أبوظبي الإسلامي - مصر", "Abu Dhabi Islamic Bank - Egypt", 90, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://adib.eg/" },
                    { 10, "FAB", "بنك أبوظبي الأول مصر", "First Abu Dhabi Bank Misr (FABMISR)", 100, true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "https://www.fabmisr.com.eg/" }
                });

            migrationBuilder.InsertData(
                table: "EgyptianBankCardProducts",
                columns: new[] { "Id", "BankId", "CardNetwork", "CardProductNameAr", "CardProductNameEn", "CardType", "CurrencyCode", "IsActive", "LastVerifiedAtUtc", "LimitNotes", "PublishedMaximumLimitMinor", "PublishedMinimumLimitMinor", "SourceUrl" },
                values: new object[,]
                {
                    { 1, 1, "Visa", "بطاقة فيزا الكلاسيكية الائتمانية", "Visa Classic Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://www.nbe.com.eg/AssetsManager/15465a4f-afc3-4867-b021-1925a52631f8.pdf" },
                    { 2, 2, "Visa", "بطاقة فيزا الكلاسيكية الائتمانية", "Classic Visa Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://banquemisr.com/en/Home/Pages/Banque-Misr-Visa-cards?sc_lang=en" },
                    { 3, 3, "Visa", "بطاقة CIB SHARE فيزا الائتمانية", "CIB SHARE Visa Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://www.cibeg.com/en/personal/cards/credit/cib-share" },
                    { 4, 4, "Visa", "بطاقة فيزا Signature الائتمانية", "Visa Signature Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://www.qnb.com.eg/sites/qnb/qnbegypt/page/en/ensignaturecreditcard.html" },
                    { 5, 5, "Mastercard", "بطاقة ماستركارد تيتانيوم الائتمانية", "Mastercard Titanium Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "Official published credit-line range: EGP 10,000–49,999; not the customer's available credit.", 4_999_900L, 1_000_000L, "https://www.bdc.com.eg/bdcwebsite/ar/personal/cards/credit-cards.html" },
                    { 6, 6, "Mastercard", "بطاقة وورلد ماستركارد الائتمانية", "World Mastercard Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), "Official published credit-line range: EGP 250,000–3,000,000; not the customer's available credit.", 300_000_000L, 25_000_000L, "https://www.alexbank.com/en/retail/cards/world-credit-card.html" },
                    { 7, 7, "Visa", "بطاقة فيزا الذهبية الائتمانية", "Visa Gold Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://aaib.com/cards/credit-card/visa-gold" },
                    { 8, 8, "Mastercard", "بطاقة HSBC Premier ماستركارد الائتمانية", "Premier Mastercard Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://www.hsbc.com.eg/credit-cards/products/" },
                    { 9, 9, "Mastercard", "بطاقة الكاش باك الكلاسيكية", "Classic Cash Back Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://adib.eg/personal-banking/adib-cards" },
                    { 10, 10, "Mastercard", "بطاقة وورلد إيليت ماستركارد الائتمانية", "World Elite Mastercard Credit Card", "Credit", "EGP", true, new DateTime(2026, 12, 16, 0, 0, 0, 0, DateTimeKind.Utc), null, null, null, "https://www.fabmisr.com.eg/en/personal-banking/credit-cards" }
                });

            migrationBuilder.CreateIndex(
                name: "UX_EgyptianBankCardProducts_Bank_Type_Name_Network",
                table: "EgyptianBankCardProducts",
                columns: new[] { "BankId", "CardType", "CardProductNameEn", "CardNetwork" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "UX_EgyptianBankDirectory_BankCode",
                table: "EgyptianBankDirectory",
                column: "BankCode",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [dbo].[EgyptianBankCardProducts]) THROW 51030, 'M4a rollback prohibited: Egyptian bank card product records must be preserved.', 1; IF EXISTS (SELECT 1 FROM [dbo].[EgyptianBankDirectory]) THROW 51031, 'M4a rollback prohibited: Egyptian bank directory records must be preserved.', 1;");

            migrationBuilder.DropTable(
                name: "EgyptianBankCardProducts");

            migrationBuilder.DropTable(
                name: "EgyptianBankDirectory");
        }
    }
}
