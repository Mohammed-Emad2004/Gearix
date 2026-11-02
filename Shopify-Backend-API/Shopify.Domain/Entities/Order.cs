using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Domain.Entities
{
    public class Order
    {
        public int Id { get; set; }
        public string UserId { get; set; }=string.Empty;
        public  DateTime OrderDate { get; set; }
        public string Status { get; set; } = "Pending";
        public decimal TotalAmount { get; set; }

        public ICollection<OrderItem> OrderItems { get; set; }
        =new  List<OrderItem>();

    }
}
