namespace Shopify.Domain.Entities;

public sealed class PaymentPlanInstallment
{
    public Guid Id { get; set; }
    public Guid PaymentPlanId { get; set; }
    public int OrderId { get; set; }
    public int SequenceNumber { get; set; }
    public string Kind { get; set; } = PaymentPlanInstallmentKinds.SplitLeg;
    public long PlannedAmountMinor { get; set; }
    public string CurrencyCode { get; set; } = "EGP";
    public DateTime DueAtUtc { get; set; }
    public DateTime? GraceEndsAtUtc { get; set; }
    public string Status { get; set; } = PaymentPlanInstallmentStatuses.Unpaid;
    public Guid? SettledTransactionId { get; set; }
    public int? DeclaredBankId { get; set; }
    public int? DeclaredBankProductId { get; set; }
    public string? LastFailureCode { get; set; }
    public DateTime? PaidAtUtc { get; set; }
    public DateTime? CanceledAtUtc { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public DateTime UpdatedAtUtc { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
}

public static class PaymentPlanInstallmentKinds
{
    public const string SplitLeg = "SplitLeg";
    public const string DownPayment = "DownPayment";
    public const string ScheduledInstallment = "ScheduledInstallment";
}

public static class PaymentPlanInstallmentStatuses
{
    public const string Unpaid = "Unpaid";
    public const string Paid = "Paid";
    public const string Canceled = "Canceled";
    public const string NeedsReview = "NeedsReview";
}
