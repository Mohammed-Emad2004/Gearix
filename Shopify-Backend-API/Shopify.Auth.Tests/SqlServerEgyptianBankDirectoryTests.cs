using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerEgyptianBankDirectoryTests
{
    private const string MigrationId = "20261215224825_AddEgyptianBankDirectory";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task M4aIsAppliedAndOnlyOfficiallySourcedCreditLineLimitsArePublished()
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        Assert.Contains(MigrationId, await db.Database.GetAppliedMigrationsAsync());
        Assert.Equal(10, await db.EgyptianBankDirectory.CountAsync());
        Assert.Equal(10, await db.EgyptianBankCardProducts.CountAsync());
        Assert.Equal(2, await db.EgyptianBankCardProducts.CountAsync(x =>
            x.PublishedMinimumLimitMinor != null || x.PublishedMaximumLimitMinor != null));
        Assert.Equal(10, await db.EgyptianBankDirectory.Select(x => x.BankCode).Distinct().CountAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SqlConstraintsRejectInvalidAndDuplicateReferenceRowsAndFixtureRollsBack()
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        await using var transaction = await db.Database.BeginTransactionAsync();
        var code = SqlTestDatabase.RunPrefix.Replace("-", string.Empty, StringComparison.Ordinal)[..16].ToUpperInvariant();
        try
        {
            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT INTO dbo.EgyptianBankDirectory
                    (BankCode, BankNameArabic, BankNameEnglish, OfficialWebsiteUrl, IsActive, DisplayOrder, LastVerifiedAtUtc)
                VALUES ({code}, N'اختبار', N'Test fixture', N'https://example.invalid/', 0, 99999, SYSUTCDATETIME());
                """);

            await AssertSqlFailureAsync(db, 2601, $"""
                INSERT INTO dbo.EgyptianBankDirectory
                    (BankCode, BankNameArabic, BankNameEnglish, OfficialWebsiteUrl, IsActive, DisplayOrder, LastVerifiedAtUtc)
                VALUES ({code}, N'Duplicate', N'Duplicate', N'https://example.invalid/', 0, 100000, SYSUTCDATETIME());
                """);

            var invalidBank = int.MaxValue;
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({invalidBank}, N'Bad FK', N'غير صالح', N'Credit', N'Visa', N'EGP', 0);
                """);

            var fixtureBankId = await db.EgyptianBankDirectory.Where(x => x.BankCode == code).Select(x => x.Id).SingleAsync();
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({fixtureBankId}, N'Invalid type', N'غير صالح', N'Charge', N'Visa', N'EGP', 0);
                """);
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({fixtureBankId}, N'Invalid network', N'غير صالح', N'Credit', N'Amex', N'EGP', 0);
                """);
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({fixtureBankId}, N'Invalid currency', N'غير صالح', N'Credit', N'Visa', N'USD', 0);
                """);
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, PublishedMinimumLimitMinor, PublishedMaximumLimitMinor, SourceUrl, LastVerifiedAtUtc, IsActive)
                VALUES ({fixtureBankId}, N'Invalid range', N'غير صالح', N'Credit', N'Visa', N'EGP', 200, 100, N'https://example.invalid/source', SYSUTCDATETIME(), 0);
                """);
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, PublishedMinimumLimitMinor, PublishedMaximumLimitMinor, SourceUrl, LastVerifiedAtUtc, IsActive)
                VALUES ({fixtureBankId}, N'Debit limit', N'غير صالح', N'Debit', N'Visa', N'EGP', 1, 10, N'https://example.invalid/source', SYSUTCDATETIME(), 0);
                """);
            await AssertSqlFailureAsync(db, 547, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, PublishedMinimumLimitMinor, IsActive)
                VALUES ({fixtureBankId}, N'Missing source', N'غير صالح', N'Credit', N'Visa', N'EGP', 1, 0);
                """);

            await db.Database.ExecuteSqlInterpolatedAsync($"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({fixtureBankId}, N'Valid fixture', N'منتج اختبار', N'Credit', N'Visa', N'EGP', 0);
                """);
            await AssertSqlFailureAsync(db, 2601, $"""
                INSERT INTO dbo.EgyptianBankCardProducts
                    (BankId, CardProductNameEn, CardProductNameAr, CardType, CardNetwork, CurrencyCode, IsActive)
                VALUES ({fixtureBankId}, N'Valid fixture', N'منتج مكرر', N'Credit', N'Visa', N'EGP', 0);
                """);
        }
        finally
        {
            await transaction.RollbackAsync();
        }

        Assert.False(await db.EgyptianBankDirectory.AnyAsync(x => x.BankCode == code));
    }

    private static async Task AssertSqlFailureAsync(AppDbContext db, int expectedNumber, FormattableString sql)
    {
        var error = await Assert.ThrowsAsync<SqlException>(() => db.Database.ExecuteSqlInterpolatedAsync(sql));
        Assert.Equal(expectedNumber, error.Number);
    }
}
