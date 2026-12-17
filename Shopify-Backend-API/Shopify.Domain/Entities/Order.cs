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
        public string Status { get; set; } = OrderStatuses.PendingPayment;
        public decimal TotalAmount { get; set; }

        // Nullable only to preserve the meaning of legacy orders whose breakdown
        // and currency were never recorded. New checkout orders always set these.
        public string? CurrencyCode { get; set; }
        public decimal? SubtotalAmount { get; set; }
        public decimal? DiscountAmount { get; set; }
        public decimal? ShippingAmount { get; set; }
        public decimal? TaxAmount { get; set; }
        public string? PromotionCode { get; set; }

        public string? PaymentStatus { get; set; } = PaymentStatuses.Unpaid;
        // Null preserves historical Single-payment orders.
        public string? PaymentMode { get; set; }
        public Guid? ActivePaymentPlanId { get; set; }
        public DateTime? InventoryReservationExpiresAt { get; set; }

        public string? CustomerNameSnapshot { get; set; }
        public string? CustomerEmailSnapshot { get; set; }
        public string? CustomerPhoneSnapshot { get; set; }
        public string? ShippingStreetSnapshot { get; set; }
        public string? ShippingBuildingSnapshot { get; set; }
        public string? ShippingCitySnapshot { get; set; }
        public string? ShippingGovernorateSnapshot { get; set; }

        public string? IdempotencyKey { get; set; }
        public string? RequestFingerprint { get; set; }
        public byte[] RowVersion { get; set; } = Array.Empty<byte>();

        public ICollection<OrderItem> OrderItems { get; set; }
        =new  List<OrderItem>();

    }

    public static class OrderStatuses
    {
        public const string PendingPayment = "PendingPayment";
        public const string Confirmed = "Confirmed";
        public const string Processing = "Processing";
        public const string Shipped = "Shipped";
        public const string Delivered = "Delivered";
        public const string Cancelled = "Cancelled";
        public const string Expired = "Expired";
    }

    public static class PaymentStatuses
    {
        public const string Unpaid = "Unpaid";
        public const string PartiallyPaid = "PartiallyPaid";
        public const string Paid = "Paid";
        public const string PartiallyRefunded = "PartiallyRefunded";
        public const string Refunded = "Refunded";
        public const string RequiresReview = "RequiresReview";
    }
}
