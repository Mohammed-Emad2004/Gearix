using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Metadata;
using Microsoft.Extensions.Options;
using Shopify.Api.Controllers;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class EgyptianBankDirectoryTests
{
    [Fact]
    public async Task EndpointIsClosedUnlessBothIndependentFlagsAreEnabled()
    {
        var repository = new StubDirectoryRepository();
        foreach (var flags in new[]
        {
            new MultiPaymentOptions(),
            new MultiPaymentOptions { Enabled = true },
            new MultiPaymentOptions { BankDirectoryEnabled = true }
        })
        {
            var controller = new EgyptianBankDirectoryController(repository, Options.Create(flags));
            var result = await controller.Get(CancellationToken.None);
            Assert.Equal(503, Assert.IsType<StatusCodeResult>(result).StatusCode);
        }

        Assert.Equal(0, repository.Calls);
    }

    [Fact]
    public async Task EnabledEndpointReturnsReferenceOnlyContractAndStableOrderingFromRepository()
    {
        var product = new EgyptianBankCardProductDto(1, "Visa Classic", "فيزا كلاسيك", "Credit", "Visa", null, null, "EGP", null,
            "https://bank.example/cards", new DateTime(2026, 12, 16, 0, 0, 0, DateTimeKind.Utc));
        var bank = new EgyptianBankDirectoryItemDto(1, "NBE", "البنك الأهلي المصري", "National Bank of Egypt",
            "https://www.nbe.com.eg/", 10, product.LastVerifiedAtUtc!.Value, [product]);
        var repository = new StubDirectoryRepository([bank]);
        var controller = new EgyptianBankDirectoryController(repository,
            Options.Create(new MultiPaymentOptions { Enabled = true, BankDirectoryEnabled = true }));

        var result = Assert.IsType<OkObjectResult>(await controller.Get(CancellationToken.None));
        var response = Assert.IsType<EgyptianBankDirectoryResponseDto>(result.Value);
        Assert.True(response.IsReferenceOnly);
        Assert.Contains("customer-declared", response.Disclaimer, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("not independently verified", response.Disclaimer, StringComparison.OrdinalIgnoreCase);
        Assert.Equal("NBE", Assert.Single(response.Banks).BankCode);
        Assert.Null(Assert.Single(response.Banks[0].CardProducts).PublishedMaximumLimitMinor);
        Assert.Equal(1, repository.Calls);
    }

    [Fact]
    public void EfModelContainsRequiredDirectoryChecksAlternateKeyAndStableSeedData()
    {
        var options = new DbContextOptionsBuilder<AppDbContext>().UseSqlServer("Server=(local);Database=unused;Trusted_Connection=True;TrustServerCertificate=True").Options;
        using var db = new AppDbContext(options);
        var model = db.GetService<IDesignTimeModel>().Model;
        var bankType = model.FindEntityType(typeof(EgyptianBankDirectoryEntry))!;
        var productType = model.FindEntityType(typeof(EgyptianBankCardProduct))!;
        var bankSeeds = bankType.GetSeedData().ToArray();
        var productSeeds = productType.GetSeedData().ToArray();

        Assert.Equal(10, bankSeeds.Length);
        Assert.Equal(10, productSeeds.Length);
        Assert.Equal(10, bankSeeds.Select(x => x[nameof(EgyptianBankDirectoryEntry.BankCode)]).Distinct().Count());
        Assert.Equal(10, productSeeds.Select(x => (x[nameof(EgyptianBankCardProduct.BankId)], x[nameof(EgyptianBankCardProduct.CardType)], x[nameof(EgyptianBankCardProduct.CardProductNameEn)], x[nameof(EgyptianBankCardProduct.CardNetwork)])).Distinct().Count());
        Assert.Equal(8, productSeeds.Count(seed => seed[nameof(EgyptianBankCardProduct.PublishedMinimumLimitMinor)] is null &&
            seed[nameof(EgyptianBankCardProduct.PublishedMaximumLimitMinor)] is null));
        var banqueDuCaire = productSeeds.Single(seed => Equals(seed[nameof(EgyptianBankCardProduct.Id)], 5));
        Assert.Equal(1_000_000L, banqueDuCaire[nameof(EgyptianBankCardProduct.PublishedMinimumLimitMinor)]);
        Assert.Equal(4_999_900L, banqueDuCaire[nameof(EgyptianBankCardProduct.PublishedMaximumLimitMinor)]);
        var alexBank = productSeeds.Single(seed => Equals(seed[nameof(EgyptianBankCardProduct.Id)], 6));
        Assert.Equal(25_000_000L, alexBank[nameof(EgyptianBankCardProduct.PublishedMinimumLimitMinor)]);
        Assert.Equal(300_000_000L, alexBank[nameof(EgyptianBankCardProduct.PublishedMaximumLimitMinor)]);
        Assert.All(productSeeds, seed =>
        {
            Assert.NotNull(seed[nameof(EgyptianBankCardProduct.SourceUrl)]);
            Assert.NotNull(seed[nameof(EgyptianBankCardProduct.LastVerifiedAtUtc)]);
        });

        _ = Assert.Single(productType.GetKeys(), key => key.Properties.Select(p => p.Name)
            .SequenceEqual([nameof(EgyptianBankCardProduct.Id), nameof(EgyptianBankCardProduct.BankId)]));
        var checks = productType.GetCheckConstraints().Select(x => x.Name).ToHashSet(StringComparer.Ordinal);
        Assert.Contains("CK_EgyptianBankCardProducts_CardType", checks);
        Assert.Contains("CK_EgyptianBankCardProducts_CardNetwork", checks);
        Assert.Contains("CK_EgyptianBankCardProducts_CurrencyCode", checks);
        Assert.Contains("CK_EgyptianBankCardProducts_LimitValues", checks);
        Assert.Contains("CK_EgyptianBankCardProducts_NonCreditHasNoCreditLimits", checks);
        Assert.Contains("CK_EgyptianBankCardProducts_LimitsRequireSource", checks);
    }

    [Fact]
    public async Task RepositoryReturnsOnlyActiveProductsUnderTheirActiveParentInDeterministicOrder()
    {
        var options = new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString("N")).Options;
        await using var db = new AppDbContext(options);
        var active = new EgyptianBankDirectoryEntry
        {
            Id = 1, BankCode = "NBE", BankNameArabic = "البنك الأهلي المصري", BankNameEnglish = "National Bank of Egypt",
            OfficialWebsiteUrl = "https://www.nbe.com.eg/", IsActive = true, DisplayOrder = 10,
            LastVerifiedAtUtc = new DateTime(2026, 12, 16, 0, 0, 0, DateTimeKind.Utc),
            CardProducts =
            [
                new() { Id = 2, BankId = 1, CardProductNameEn = "Visa Gold", CardProductNameAr = "فيزا جولد", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", IsActive = true },
                new() { Id = 1, BankId = 1, CardProductNameEn = "Visa Classic", CardProductNameAr = "فيزا كلاسيك", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", IsActive = true },
                new() { Id = 3, BankId = 1, CardProductNameEn = "Inactive product", CardProductNameAr = "غير نشط", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", IsActive = false }
            ]
        };
        db.EgyptianBankDirectory.AddRange(active, new EgyptianBankDirectoryEntry
        {
            Id = 2, BankCode = "CIB", BankNameArabic = "البنك التجاري الدولي", BankNameEnglish = "CIB",
            OfficialWebsiteUrl = "https://www.cibeg.com/", IsActive = false, DisplayOrder = 20,
            LastVerifiedAtUtc = active.LastVerifiedAtUtc
        });
        await db.SaveChangesAsync();

        var result = await new EgyptianBankDirectoryRepository(db).GetActiveAsync(CancellationToken.None);
        var bank = Assert.Single(result);
        Assert.Equal("NBE", bank.BankCode);
        Assert.Equal(new[] { "Visa Classic", "Visa Gold" }, bank.CardProducts.Select(x => x.CardProductNameEn));
        Assert.Equal(2, bank.CardProducts.Count);
    }

    private sealed class StubDirectoryRepository(IReadOnlyList<EgyptianBankDirectoryItemDto>? rows = null) : IEgyptianBankDirectoryRepository
    {
        public int Calls { get; private set; }
        public Task<IReadOnlyList<EgyptianBankDirectoryItemDto>> GetActiveAsync(CancellationToken cancellationToken)
        {
            Calls++;
            return Task.FromResult(rows ?? (IReadOnlyList<EgyptianBankDirectoryItemDto>)Array.Empty<EgyptianBankDirectoryItemDto>());
        }
    }
}
