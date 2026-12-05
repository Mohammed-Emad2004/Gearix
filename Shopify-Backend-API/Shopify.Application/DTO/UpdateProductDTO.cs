using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.DTO
{
    public class UpdateProductDTO
    {
       // public string Id { get; set; } 
        public string Name { get; set; } = string.Empty;

        public decimal Price { get; set; }

        public string? Description { get; set; }

        // Stock is managed only by explicit inventory operations. If supplied by
        // a legacy caller, the API rejects it instead of silently ignoring it.
        public int? StockQuantity { get; set; }

        public int CategoryId { get; set; }
    }
}
