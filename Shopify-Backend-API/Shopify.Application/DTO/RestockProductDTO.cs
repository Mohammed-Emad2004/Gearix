using System.ComponentModel.DataAnnotations;

namespace Shopify.Application.DTO
{
    public sealed class RestockProductDTO
    {
        [Range(1, 1000000)]
        public int Quantity { get; set; }
    }
}
