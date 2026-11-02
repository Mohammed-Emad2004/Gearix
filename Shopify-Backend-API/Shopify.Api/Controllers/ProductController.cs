using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Shopify.Api.Fillters;
using Shopify.Application.DTO;
using Shopify.Application.Services;
using System.Diagnostics.Contracts;
using System.Threading.Tasks;

namespace Shopify.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class ProductController : ControllerBase
    {
        private readonly IProductService _productService;
        public ProductController(IProductService productService)
        {
            _productService = productService;
        }

        [HttpGet]
        public async Task<IActionResult> GetProducts()
        {

            var products = await _productService.GetAllAsync();
            return Ok(products);


        }
        [HttpGet("{id:int:min(1)}")]
        [ServiceFilter(typeof(ProductIdValidation))]
        public async Task<IActionResult> GetProduct(int id)
        {
            var product=await _productService.GetByIdAsync(id);
            if (product == null)
                return NotFound("Product not found.");

            return Ok(product);

        }

        [HttpPost]
        [Authorize]
        public async Task<IActionResult>AddProduct(CreateProductDTO createProductDTO)
        {
         
            var result=await _productService.CreateAsync(createProductDTO);
            if (result)
            {
                return Ok("Product added or updated successfully.");
            }

            return BadRequest("The product operation could not be completed.");


        }

        [HttpPut("{id:int}")]
        public async Task<IActionResult> Edit(
     int id,
     UpdateProductDTO updateProductDTO)
        {
            var result = await _productService.UpdateAsync(id, updateProductDTO);

            if (result==true)
                return Ok("Product updated successfully.");

            return NotFound($"Product with ID {id} was not found.");
        }

        [HttpDelete("{id:int}")]
        public async Task<IActionResult> Delete(int id)
        {
            var deletedProduct = await _productService.DeleteAsync(id);

            if (deletedProduct==null)
            {
                return NotFound("The product was not found.");
            }
            return Ok(new
            {
                message = "The product deleted successfully.",
                deletedProduct
            });

        }
    }
}
