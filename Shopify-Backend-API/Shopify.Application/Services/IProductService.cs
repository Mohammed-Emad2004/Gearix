using Shopify.Application.DTO;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.Services
{
    public interface IProductService
    {
        Task<List<ProductDTO>> GetAllAsync();

        Task<ProductDTO?> GetByIdAsync(int id);

        Task<ProductCreateResult?> CreateAsync(CreateProductDTO dto);

        Task<bool> UpdateAsync(int id, UpdateProductDTO dto);

        Task<ProductDTO?> DeleteAsync(int id);

        Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta);
    }
}
