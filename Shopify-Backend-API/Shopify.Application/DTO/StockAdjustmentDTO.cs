using System.ComponentModel.DataAnnotations;

namespace Shopify.Application.DTO
{
    public sealed class StockAdjustmentDTO
    {
        [Range(-1000000, 1000000)]
        public int QuantityDelta { get; set; }
    }
}
