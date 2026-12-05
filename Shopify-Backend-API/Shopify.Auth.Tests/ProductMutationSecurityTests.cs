using System.Reflection;
using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shopify.Api.Controllers;
using Shopify.Application.DTO;
using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ProductMutationSecurityTests
{
    [Fact]
    public void EveryCatalogMutationRequiresTheCatalogAdminPolicy()
    {
        var actions = typeof(ProductController).GetMethods(BindingFlags.Instance | BindingFlags.Public)
            .Where(method => method.GetCustomAttributes().Any(attribute =>
                attribute is HttpPostAttribute or HttpPutAttribute or HttpDeleteAttribute))
            .ToArray();

        Assert.Equal(5, actions.Length);
        Assert.All(actions, action => Assert.Equal("CatalogAdmin",
            action.GetCustomAttribute<AuthorizeAttribute>()?.Policy));
    }

    [Fact]
    public async Task MetadataUpdateRejectsAStockValueInsteadOfIgnoringIt()
    {
        var service = new FakeProductService();
        var controller = new ProductController(service);

        var result = await controller.Edit(12, new UpdateProductDTO
        {
            Name = "Updated name",
            Price = 10m,
            CategoryId = 2,
            StockQuantity = 99
        });

        Assert.IsType<BadRequestObjectResult>(result);
        Assert.False(service.UpdateCalled);
    }

    [Fact]
    public async Task ProductHistoryDeleteConflictReturnsGenericConflict()
    {
        var controller = new ProductController(new FakeProductService
        {
            DeleteException = new ProductHistoryConflictException()
        });

        var result = Assert.IsType<ConflictObjectResult>(await controller.Delete(12));
        Assert.DoesNotContain("FK_OrderItems", result.Value?.ToString() ?? string.Empty);
    }

    [Fact]
    public void StockRequestContractsRejectZeroRestockAndOutOfRangeAdjustments()
    {
        var restock = new RestockProductDTO { Quantity = 0 };
        Assert.False(Validator.TryValidateObject(restock, new ValidationContext(restock), [], validateAllProperties: true));
        var adjustment = new StockAdjustmentDTO { QuantityDelta = 1000001 };
        Assert.False(Validator.TryValidateObject(adjustment, new ValidationContext(adjustment), [], validateAllProperties: true));
    }

    [Fact]
    public async Task RestockUsesPositiveAdditiveQuantity()
    {
        var service = new FakeProductService();
        var controller = new ProductController(service);

        var result = await controller.Restock(12, new RestockProductDTO { Quantity = 15 });

        Assert.IsType<OkObjectResult>(result);
        Assert.Equal(15, service.LastStockDelta);
    }

    [Fact]
    public async Task ExplicitStockReductionUsesNegativeDeltaAndMapsInsufficientStockToConflict()
    {
        var service = new FakeProductService { StockResult = StockMutationResult.InsufficientStock };
        var controller = new ProductController(service);

        var result = await controller.AdjustStock(12, new StockAdjustmentDTO { QuantityDelta = -3 });

        Assert.IsType<ConflictObjectResult>(result);
        Assert.Equal(-3, service.LastStockDelta);
    }

    private sealed class FakeProductService : IProductService
    {
        public bool UpdateCalled { get; private set; }
        public Exception? DeleteException { get; init; }
        public int? LastStockDelta { get; private set; }
        public StockMutationResult StockResult { get; init; } = StockMutationResult.Updated;

        public Task<List<ProductDTO>> GetAllAsync() => Task.FromResult(new List<ProductDTO>());
        public Task<ProductDTO?> GetByIdAsync(int id) => Task.FromResult<ProductDTO?>(null);
        public Task<ProductCreateResult?> CreateAsync(CreateProductDTO dto) => Task.FromResult<ProductCreateResult?>(null);
        public Task<bool> UpdateAsync(int id, UpdateProductDTO dto)
        {
            UpdateCalled = true;
            return Task.FromResult(true);
        }
        public Task<ProductDTO?> DeleteAsync(int id)
        {
            if (DeleteException is not null)
                throw DeleteException;
            return Task.FromResult<ProductDTO?>(null);
        }
        public Task<StockMutationResult> AdjustStockAsync(int productId, int quantityDelta)
        {
            LastStockDelta = quantityDelta;
            return Task.FromResult(StockResult);
        }
    }
}
