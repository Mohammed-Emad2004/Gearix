using System.ComponentModel.DataAnnotations;

namespace Shopify.Application.DTO.Auth;

public sealed class ExternalLoginDTO
{
    [Required, MaxLength(16)]
    public string Provider { get; set; } = string.Empty;

    [Required, MaxLength(16384)]
    public string Credential { get; set; } = string.Empty;
}
