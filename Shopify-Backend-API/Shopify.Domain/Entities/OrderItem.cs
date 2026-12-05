using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Domain.Entities
{
    public class OrderItem
    {
        public int Id { get; set; }

        public int Quantity { get; set; }
        
        public decimal Unitprice { get; set; }

        // Nullable for legacy rows; populated on all newly created orders.
        public string? ProductNameSnapshot { get; set; }

        // nav
        public int OrderId { get; set; }
        public Order Order { get; set; }
        //

        public int ProductId { get; set; }
        public Product Product { get; set; }
    }
}
