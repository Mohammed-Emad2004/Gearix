namespace Shopify.Domain.Entities;

public sealed class PaymentPlan
{
    public Guid Id { get; set; }
    public int OrderId { get; set; }
    public string UserId { get; set; } = string.Empty;
    public string PlanType { get; set; } = PaymentPlanTypes.SplitTwoCard;
    public string Status { get; set; } = PaymentPlanStatuses.Active;
    public long TotalAmountMinor { get; set; }
    public string CurrencyCode { get; set; } = "EGP";
    public int InstallmentCount { get; set; }
    public int? IntervalDays { get; set; }
    public string? CancellationReason { get; set; }
    public DateTime ExpiresAtUtc { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public DateTime UpdatedAtUtc { get; set; }
    public DateTime? CompletedAtUtc { get; set; }
    public DateTime? CanceledAtUtc { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
    public ICollection<PaymentPlanInstallment> Installments { get; set; } = new List<PaymentPlanInstallment>();
}

public static class PaymentPlanTypes
{
    public const string SplitTwoCard = "SplitTwoCard";
    public const string ScheduledSnpl = "ScheduledSnpl";
}

public static class PaymentPlanStatuses
{
    public const string Active = "Active";
    public const string Completed = "Completed";
    public const string Defaulted = "Defaulted";
    public const string Canceled = "Canceled";
    public const string NeedsReview = "NeedsReview";
}
