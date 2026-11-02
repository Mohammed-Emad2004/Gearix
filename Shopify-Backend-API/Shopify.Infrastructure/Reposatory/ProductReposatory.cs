using Microsoft.EntityFrameworkCore;
using Shopify.Application.DTO;
using Shopify.Application.IReposatory;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Infrastructure.Reposatory
{
    public class ProductReposatory : IProductRepository
    {
        private readonly AppDbContext _context;
        public ProductReposatory(AppDbContext context)
        {
              _context = context;
            
        }
        //
        //
        public async Task AddAsync(Product product)
        {
            await _context.Products.AddAsync(product);
            await SaveChangesAsync();



        }

        //
        //

        
        public async Task<bool> AddOrUpdateAsync(Product product)
        {
            var existProduct=await _context.Products
                .FirstOrDefaultAsync(p=>p.Name==product.Name
                 && p.CategoryId==product.CategoryId);
            if(existProduct!=null)
            {
                existProduct.StockQuantity += product.StockQuantity;
                existProduct.Price = product.Price;

            }
            else
            {

                await _context.AddAsync(product);
            }
            var changes=await _context.SaveChangesAsync();
            return changes > 0;
           
        }

       //
       //


        public async Task<bool> DeleteAsync(int Id)
        {
            var product = await GetByIdAsync(Id);
            if (product != null)
            {
                _context.Products.Remove(product);
               return await _context.SaveChangesAsync() >0;
            }
            return false;
        }

        //
        //


        public async Task<List<Product>> GetAllAsync()
        {
             return await _context.Products.ToListAsync();
           
           
        }

        //
        //


        public async Task<Product?> GetByIdAsync(int Id)
        {
            return await _context.Products
                .FirstOrDefaultAsync(p => p.Id == Id);
            
        }

        //
        //


       
        public async Task<Product?> GetByNameAndCategoryAsync(string name, int categoryId)
        {

            return await _context.Products.FirstOrDefaultAsync(
                p => p.Name == name && p.CategoryId == categoryId);
            
        }
        
        //
        //


        public async Task SaveChangesAsync()
        {
          await _context.SaveChangesAsync();
        }

        //
        //


        public async Task<bool> UpdateAsync(Product product)
        {
           
            var existProduct=
                await _context.Products.FirstOrDefaultAsync(d=>d.Id == product.Id);
            if (existProduct != null)
            {
                _context.Entry(existProduct).CurrentValues.SetValues(product);
                return await _context.SaveChangesAsync()>0;
            }

            return false;
        }

    }
}
