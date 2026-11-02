using Shopify.Application.DTO;
using Shopify.Domain.Entities;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.IReposatory
{
    public interface IProductRepository
    {
        Task< List<Product>> GetAllAsync();
        Task <Product> GetByIdAsync(int Id);

        
        //crud

        //add
        Task AddAsync(Product product);

        //update
        Task<bool> UpdateAsync(Product product);

        //delete
        Task<bool> DeleteAsync(int Id);

        Task SaveChangesAsync();
        Task<Product?> GetByNameAndCategoryAsync(
    string name,
    int categoryId);

       Task<bool> AddOrUpdateAsync(Product product);










    }
}
