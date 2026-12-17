using System.ComponentModel.DataAnnotations;

namespace Shopify.Application.DTO.Orders;

public class OrderCheckoutRequest : IValidatableObject
{
    public PaymentPlanRequest? PaymentPlan { get; set; }
    [Required, MinLength(1), MaxLength(50)]
    public List<OrderLineRequest> Items { get; set; } = [];

    [Required, RegularExpression("^(?i:standard|express)$")]
    public string ShippingOptionId { get; set; } = string.Empty;

    [StringLength(64)]
    public string? PromotionCode { get; set; }

    [Required, StringLength(160, MinimumLength = 1)]
    public string CustomerName { get; set; } = string.Empty;

    [Required, EmailAddress, StringLength(256)]
    public string CustomerEmail { get; set; } = string.Empty;

    [Required, StringLength(40, MinimumLength = 7)]
    public string CustomerPhone { get; set; } = string.Empty;

    [Required, StringLength(240, MinimumLength = 2)]
    public string ShippingStreet { get; set; } = string.Empty;

    [StringLength(120)]
    public string? ShippingBuilding { get; set; }

    [Required, StringLength(120, MinimumLength = 2)]
    public string ShippingCity { get; set; } = string.Empty;

    [Required, StringLength(120, MinimumLength = 2)]
    public string ShippingGovernorate { get; set; } = string.Empty;

    public IEnumerable<ValidationResult> Validate(ValidationContext validationContext)
    {
        if (Items is null || Items.Count == 0 || Items.Count > 50)
            yield return new ValidationResult("Provide between 1 and 50 order lines.", [nameof(Items)]);
        if (Items is not null && Items.GroupBy(x => x.ProductId).Any(group => group.Count() > 1))
            yield return new ValidationResult("Duplicate product lines are not allowed.", [nameof(Items)]);
        if (Items is not null && Items.Any(x => x.ProductId <= 0 || x.Quantity <= 0 || x.Quantity > 100))
            yield return new ValidationResult("Product IDs must be positive and quantities must be between 1 and 100.", [nameof(Items)]);
        if (PromotionCode is not null && string.IsNullOrWhiteSpace(PromotionCode))
            yield return new ValidationResult("Promotion code cannot be blank.", [nameof(PromotionCode)]);
    }
}

public sealed class OrderLineRequest
{
    [Range(1, int.MaxValue)]
    public int ProductId { get; set; }

    [Range(1, 100)]
    public int Quantity { get; set; }
}

public sealed class CreateOrderRequest : OrderCheckoutRequest
{
    [Required, StringLength(4096, MinimumLength = 20)]
    public string QuoteToken { get; set; } = string.Empty;
}

public sealed class PaymentPlanRequest
{
    public string Mode { get; set; } = string.Empty;
    public int? InstallmentCount { get; set; }
    public int? IntervalDays { get; set; }
    public decimal? DownPaymentPercent { get; set; }
    public SplitPaymentLegRequest? Leg1 { get; set; }
    public SplitPaymentLegRequest? Leg2 { get; set; }
}

public sealed class SplitPaymentLegRequest
{
    public long AmountMinor { get; set; }
    public int? DeclaredBankId { get; set; }
    public int? DeclaredBankProductId { get; set; }
}
