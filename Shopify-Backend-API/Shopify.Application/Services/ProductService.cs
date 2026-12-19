using Shopify.Application.DTO;
using Shopify.Application.Interfaces;
using Shopify.Domain.Entities;

namespace Shopify.Application.Services
{
    public class ProductService : IProductService
    {
        private readonly IProductRepository _productRepository;

        public ProductService(IProductRepository productRepository)
        {
            _productRepository = productRepository;
        }

        public Task<ProductCreateResult?> CreateAsync(CreateProductDTO dto)
        {
            var product = new Product
            {
                Name = dto.Name,
                Price = dto.Price,
                Description = dto.Description,
                StockQuantity = dto.StockQuantity,
                CategoryId = dto.CategoryId,
            };
            return _productRepository.CreateAsync(product);
        }

        public async Task<ProductDTO?> DeleteAsync(int id)
        {
            var product = await _productRepository.GetByIdAsync(id);
            if (product is null)
                return null;

            var deletedProduct = MapToDto(product);
            var deleted = await _productRepository.DeleteAsync(id);
            return deleted ? deletedProduct : null;
        }

        public async Task<List<ProductDTO>> GetAllAsync()
        {
            var products = await _productRepository.GetAllAsync();
            return products.Select(MapToDto).ToList();
        }

        public async Task<ProductDTO?> GetByIdAsync(int id)
        {
            var product = await _productRepository.GetByIdAsync(id);
            return product is null ? null : MapToDto(product);
        }

        public Task<bool> UpdateAsync(int id, UpdateProductDTO dto)
        {
            var product = new Product
            {
                Id = id,
                Name = dto.Name,
                Price = dto.Price,
                CategoryId = dto.CategoryId,
                Description = dto.Description,
            };
            return _productRepository.UpdateAsync(product);
        }

        public Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta) =>
            _productRepository.AdjustStockAsync(productId, quantityDelta);

        private static ProductDTO MapToDto(Product product) => new()
        {
            Id = product.Id,
            Name = product.Name,
            Price = product.Price,
            Description = product.Description,
            StockQuantity = product.StockQuantity,
            CategoryId = product.CategoryId,
        };
    }
}
