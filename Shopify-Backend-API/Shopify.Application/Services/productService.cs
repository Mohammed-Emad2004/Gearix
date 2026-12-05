using Shopify.Application.DTO;
using Shopify.Application.IReposatory;
using Shopify.Domain.Entities;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.Services
{
    public class ProductService : IProductService
    {
        private readonly IProductRepository _productReposatory;
        public ProductService(IProductRepository productReposatory)
        {
            _productReposatory = productReposatory;
            
        }
        public async Task<ProductCreateResult?> CreateAsync(CreateProductDTO dto)
        {
            var product = new Product()
            {
                Name = dto.Name,
                Price = dto.Price,
                Description = dto.Description,
                StockQuantity = dto.StockQuantity,
                CategoryId = dto.CategoryId,
            };
          return await _productReposatory.CreateAsync(product);
           
        }

        public async Task<ProductDTO?> DeleteAsync(int id)
        {
            //search
           var product=await _productReposatory.GetByIdAsync(id);
            if(product == null)
            {
                return null;
            }
            // map dto
            var deleted_product = new ProductDTO()
            {
                Id=product.Id,
                Name = product.Name,
                Price = product.Price,
                Description = product.Description,
                StockQuantity = product.StockQuantity,
                CategoryId = product.CategoryId,
            
            };

            // return controller
           var deleted= await _productReposatory.DeleteAsync(id);
            if(!deleted)
            {
                return null;
            }
            return deleted_product;
            
        }

        public async Task<List<ProductDTO>> GetAllAsync()
        {
            var productdb= await _productReposatory.GetAllAsync();

            List<ProductDTO> productDTOs = new List<ProductDTO>();
            foreach(var item in productdb)
            {
                ProductDTO productDTO = new ProductDTO()
                {
                    Name =item.Name,
                    Id = item.Id,
                    Description = item.Description,
                    Price = item.Price,
                    CategoryId = item.CategoryId,
                    StockQuantity = item.StockQuantity,
                };
                productDTOs.Add(productDTO);

            }
            return productDTOs;

        }

        public async Task<ProductDTO?> GetByIdAsync(int id)
        {
            // search
            var product=await _productReposatory.GetByIdAsync(id);
            if(product == null)
            {
                return null;
            }
            var productdto = new ProductDTO()
            {
               Name=product.Name, Id = product.Id,
                CategoryId = product.CategoryId,
                StockQuantity = product.StockQuantity,
                Description=product.Description,
                Price = product.Price,
               
            };
            //check
            return productdto;
            // retrive
        }

        public async Task<bool> UpdateAsync(int id, UpdateProductDTO dto)
        {
            var product = new Product
            {
                Id = id,
                Name = dto.Name,
                Price = dto.Price,
                CategoryId = dto.CategoryId,
                Description = dto.Description
            };
            return await _productReposatory.UpdateAsync(product);
        }

        public Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta) =>
            _productReposatory.AdjustStockAsync(productId, quantityDelta);

    }
}
