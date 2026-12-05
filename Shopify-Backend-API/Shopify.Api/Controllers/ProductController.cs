using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shopify.Api.Fillters;
using Shopify.Application.DTO;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class ProductController : ControllerBase
    {
        private const string CatalogAdminPolicy = "CatalogAdmin";
        private readonly IProductService _productService;

        public ProductController(IProductService productService) => _productService = productService;

        [HttpGet]
        [AllowAnonymous]
        public async Task<IActionResult> GetProducts() => Ok(await _productService.GetAllAsync());

        [HttpGet("{id:int:min(1)}")]
        [AllowAnonymous]
        [ServiceFilter(typeof(ProductIdValidation))]
        public async Task<IActionResult> GetProduct(int id)
        {
            var product = await _productService.GetByIdAsync(id);
            return product is null ? NotFound("Product not found.") : Ok(product);
        }

        [HttpPost]
        [Authorize(Policy = CatalogAdminPolicy)]
        public async Task<IActionResult> AddProduct([FromBody] CreateProductDTO createProductDTO)
        {
            var result = await _productService.CreateAsync(createProductDTO);
            if (result is null)
                return Conflict("A product with this name and category already exists. Use the restock endpoint to add available stock.");

            return CreatedAtAction(nameof(GetProduct), new { id = result.ProductId }, new
            {
                message = "Product created successfully.",
                result.ProductId,
                availableQuantity = result.AvailableQuantity
            });
        }

        [HttpPut("{id:int:min(1)}")]
        [Authorize(Policy = CatalogAdminPolicy)]
        public async Task<IActionResult> Edit(int id, [FromBody] UpdateProductDTO updateProductDTO)
        {
            if (updateProductDTO.StockQuantity.HasValue)
                return BadRequest("StockQuantity cannot be updated through the metadata endpoint. Use a restock or stock-adjustment endpoint.");

            var updated = await _productService.UpdateAsync(id, updateProductDTO);
            return updated ? Ok("Product metadata updated successfully.") : NotFound($"Product with ID {id} was not found.");
        }

        [HttpPost("{id:int:min(1)}/restock")]
        [Authorize(Policy = CatalogAdminPolicy)]
        public async Task<IActionResult> Restock(int id, [FromBody] RestockProductDTO request)
        {
            var result = await _productService.AdjustStockAsync(id, request.Quantity);
            return StockResult(result, "Available stock increased by the requested quantity.");
        }

        [HttpPost("{id:int:min(1)}/stock-adjustments")]
        [Authorize(Policy = CatalogAdminPolicy)]
        public async Task<IActionResult> AdjustStock(int id, [FromBody] StockAdjustmentDTO request)
        {
            var result = await _productService.AdjustStockAsync(id, request.QuantityDelta);
            return StockResult(result, "Available stock adjusted successfully.");
        }

        private IActionResult StockResult(StockMutationResult result, string successMessage) => result switch
        {
            StockMutationResult.Updated => Ok(new { message = successMessage }),
            StockMutationResult.ProductNotFound => NotFound("The product was not found."),
            StockMutationResult.InsufficientStock => Conflict("The adjustment would make available stock negative."),
            StockMutationResult.QuantityOverflow => Conflict("The adjustment exceeds the supported stock quantity."),
            _ => BadRequest("The stock quantity must be a non-zero valid integer.")
        };

        [HttpDelete("{id:int:min(1)}")]
        [Authorize(Policy = CatalogAdminPolicy)]
        public async Task<IActionResult> Delete(int id)
        {
            try
            {
                var deletedProduct = await _productService.DeleteAsync(id);
                if (deletedProduct is null)
                    return NotFound("The product was not found.");

                return Ok(new { message = "The product deleted successfully.", deletedProduct });
            }
            catch (ProductHistoryConflictException)
            {
                return Conflict("This product is referenced by order history and cannot be deleted.");
            }
        }
    }
}
