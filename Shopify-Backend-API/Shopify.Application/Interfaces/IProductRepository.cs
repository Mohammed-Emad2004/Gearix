using Shopify.Application.DTO;
using Shopify.Domain.Entities;

namespace Shopify.Application.Interfaces
{
    public interface IProductRepository
    {
        Task<List<Product>> GetAllAsync();
        Task<Product?> GetByIdAsync(int id);
        Task<Product?> GetByNameAndCategoryAsync(string name, int categoryId);
        Task<ProductCreateResult?> CreateAsync(Product product);
        Task<bool> UpdateAsync(Product product);
        Task<bool> DeleteAsync(int id);
        Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta);
        Task SaveChangesAsync();
    }
}
