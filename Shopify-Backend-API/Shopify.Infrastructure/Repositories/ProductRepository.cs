using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.DTO;
using Shopify.Application.Interfaces;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using System.Data;

namespace Shopify.Infrastructure.Repositories
{
    public class ProductRepository : IProductRepository
    {
        private readonly AppDbContext _context;

        public ProductRepository(AppDbContext context) => _context = context;

        // POST /api/Product creates a new catalog product with its initial available stock.
        // Duplicate name/category combinations must use the explicit restock operation.
        public async Task<ProductCreateResult?> CreateAsync(Product product)
        {
            await using var transaction = await _context.Database.BeginTransactionAsync(IsolationLevel.Serializable);
            var exists = await _context.Products.AnyAsync(p => p.Name == product.Name && p.CategoryId == product.CategoryId);
            if (exists)
            {
                await transaction.RollbackAsync();
                return null;
            }

            await _context.Products.AddAsync(product);
            await _context.SaveChangesAsync();
            await transaction.CommitAsync();
            return new ProductCreateResult(product.Id, product.StockQuantity);
        }

        // One conditional SQL UPDATE serializes with checkout reservations and other stock writes.
        public async Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta)
        {
            if (quantityDelta == 0 || quantityDelta == int.MinValue)
                return StockMutationResult.InvalidQuantity;

            long activeReserved = 0;
            await using var transaction = quantityDelta > 0
                ? await _context.Database.BeginTransactionAsync(IsolationLevel.Serializable)
                : null;

            if (quantityDelta > 0)
            {
                // Keep available plus currently reserved units within the Product int range.
                // Overdue reservations remain counted until the expiration worker releases them.
                activeReserved = await _context.OrderItems
                    .Where(item => item.ProductId == productId &&
                                   item.Order.Status == OrderStatuses.PendingPayment &&
                                   (item.Order.PaymentStatus == PaymentStatuses.Unpaid ||
                                    item.Order.PaymentStatus == PaymentStatuses.PartiallyPaid ||
                                    item.Order.PaymentStatus == PaymentStatuses.RequiresReview) &&
                                   item.Order.InventoryReservationExpiresAt != null)
                    .SumAsync(item => (long?)item.Quantity) ?? 0L;
            }

            var query = _context.Products.Where(p => p.Id == productId);
            if (quantityDelta > 0)
                query = query.Where(p => (long)p.StockQuantity <= int.MaxValue - (long)quantityDelta - activeReserved);
            else
                query = query.Where(p => p.StockQuantity >= -quantityDelta);

            var updated = await query.ExecuteUpdateAsync(update => update
                .SetProperty(p => p.StockQuantity, p => p.StockQuantity + quantityDelta));
            if (updated == 1)
            {
                if (transaction is not null)
                    await transaction.CommitAsync();
                return StockMutationResult.Updated;
            }

            if (!await _context.Products.AnyAsync(p => p.Id == productId))
            {
                if (transaction is not null)
                    await transaction.CommitAsync();
                return StockMutationResult.ProductNotFound;
            }
            if (transaction is not null)
                await transaction.CommitAsync();
            return quantityDelta > 0 ? StockMutationResult.QuantityOverflow : StockMutationResult.InsufficientStock;
        }

        public async Task<bool> DeleteAsync(int id)
        {
            var product = await GetByIdAsync(id);
            if (product is null)
                return false;

            _context.Products.Remove(product);
            try
            {
                return await _context.SaveChangesAsync() > 0;
            }
            catch (DbUpdateException exception) when (IsOrderHistoryForeignKeyConflict(exception))
            {
                throw new ProductHistoryConflictException();
            }
        }

        private static bool IsOrderHistoryForeignKeyConflict(DbUpdateException exception)
        {
            var sql = exception.GetBaseException() as SqlException;
            return sql?.Number == 547 && sql.Message.Contains(
                "FK_OrderItems_Products_ProductId", StringComparison.OrdinalIgnoreCase);
        }

        public Task<List<Product>> GetAllAsync() => _context.Products.ToListAsync();

        public Task<Product?> GetByIdAsync(int id) => _context.Products.FirstOrDefaultAsync(p => p.Id == id);

        public Task<Product?> GetByNameAndCategoryAsync(string name, int categoryId) =>
            _context.Products.FirstOrDefaultAsync(p => p.Name == name && p.CategoryId == categoryId);

        public async Task SaveChangesAsync() => await _context.SaveChangesAsync();

        // Metadata only: StockQuantity is deliberately absent, so a stale product object
        // can never overwrite a concurrent checkout reservation or explicit stock change.
        public async Task<bool> UpdateAsync(Product product) => await _context.Products
            .Where(existing => existing.Id == product.Id)
            .ExecuteUpdateAsync(update => update
                .SetProperty(existing => existing.Name, product.Name)
                .SetProperty(existing => existing.Price, product.Price)
                .SetProperty(existing => existing.Description, product.Description)
                .SetProperty(existing => existing.CategoryId, product.CategoryId)) > 0;
    }
}
