using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class EgyptianBankDirectoryRepository(AppDbContext db) : IEgyptianBankDirectoryRepository
{
    public async Task<IReadOnlyList<EgyptianBankDirectoryItemDto>> GetActiveAsync(CancellationToken cancellationToken)
    {
        var banks = await db.EgyptianBankDirectory.AsNoTracking()
            .Where(bank => bank.IsActive)
            .OrderBy(bank => bank.DisplayOrder)
            .ThenBy(bank => bank.BankCode)
            .Select(bank => new EgyptianBankDirectoryItemDto(
                bank.Id,
                bank.BankCode,
                bank.BankNameArabic,
                bank.BankNameEnglish,
                bank.OfficialWebsiteUrl,
                bank.DisplayOrder,
                bank.LastVerifiedAtUtc,
                bank.CardProducts.Where(product => product.IsActive)
                    .OrderBy(product => product.CardType)
                    .ThenBy(product => product.CardProductNameEn)
                    .ThenBy(product => product.CardNetwork)
                    .Select(product => new EgyptianBankCardProductDto(
                        product.Id,
                        product.CardProductNameEn,
                        product.CardProductNameAr,
                        product.CardType,
                        product.CardNetwork,
                        product.PublishedMinimumLimitMinor,
                        product.PublishedMaximumLimitMinor,
                        product.CurrencyCode,
                        product.LimitNotes,
                        product.SourceUrl,
                        product.LastVerifiedAtUtc))
                    .ToArray()))
            .ToArrayAsync(cancellationToken);
        return banks;
    }
}
