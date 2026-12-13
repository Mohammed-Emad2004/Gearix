using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.DTO.Categories;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Api.Controllers;

[ApiController]
[Authorize(Policy = "CatalogAdmin")]
[Route("api/categories")]
public sealed class CategoriesController(AppDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<ActionResult<List<CategoryDto>>> List(CancellationToken token) =>
        Ok(await db.Categories.OrderBy(c => c.Id)
            .Select(c => new CategoryDto(c.Id, c.Name, c.Description)).ToListAsync(token));

    [HttpGet("{id:int:min(1)}")]
    public async Task<ActionResult<CategoryDto>> Get(int id, CancellationToken token)
    {
        var category = await db.Categories.Where(c => c.Id == id)
            .Select(c => new CategoryDto(c.Id, c.Name, c.Description)).SingleOrDefaultAsync(token);
        return category is null ? NotFound() : Ok(category);
    }

    [HttpPost]
    public async Task<ActionResult<CategoryDto>> Create(CreateCategoryDto request, CancellationToken token)
    {
        var category = new Category { Name = request.Name!, Description = request.Description };
        db.Categories.Add(category);
        await db.SaveChangesAsync(token);
        return CreatedAtAction(nameof(Get), new { id = category.Id },
            new CategoryDto(category.Id, category.Name, category.Description));
    }
}
