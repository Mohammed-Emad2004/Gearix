using System.ComponentModel.DataAnnotations;

namespace Shopify.Application.DTO.Categories;

public sealed class CreateCategoryDto
{
    private string? name;

    [Required, StringLength(100)]
    public string? Name { get => name; init => name = value?.Trim(); }

    [StringLength(2000)]
    public string? Description { get; init; }
}

public sealed record CategoryDto(int Id, string Name, string? Description);
