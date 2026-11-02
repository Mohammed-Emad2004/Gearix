using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Domain.Entities
{
    public class CartItem
    {
        public int Id { get; set; }
        

        public int Quantity { get; set; }

        // nav with cartitem
        public int CartId { get; set; }

        public Cart Cart { get; set; }

        //with product
        public int ProductId { get; set; }
        public Product  Product { get; set; }


    }
}
