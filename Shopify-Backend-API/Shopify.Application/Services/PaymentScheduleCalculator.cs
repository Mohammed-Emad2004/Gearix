namespace Shopify.Application.Services;

public sealed record ScheduledInstallmentAmount(int SequenceNumber, string Kind, long AmountMinor,
    DateTime DueAtUtc, DateTime? GraceEndsAtUtc);

public sealed class PaymentScheduleCalculator
{
    public const long MinimumSnplOrderMinor = 100_000;
    public const long MinimumSplitLegMinor = 5_000;
    public const int MinimumInstallments = 2;
    public const int MaximumInstallments = 4;
    public const int MinimumDownPaymentPercent = 25;
    public const int MaximumRepaymentDays = 14;
    public const int GracePeriodHours = 48;

    public IReadOnlyList<ScheduledInstallmentAmount> CalculateSnpl(long orderTotalMinor,
        int installmentCount, int downPaymentPercent, int intervalDays, DateTime createdAtUtc)
    {
        if (orderTotalMinor < MinimumSnplOrderMinor || orderTotalMinor > 99_999_999)
            throw new ArgumentOutOfRangeException(nameof(orderTotalMinor), "SNPL order amount is outside the approved range.");
        if (installmentCount is < MinimumInstallments or > MaximumInstallments)
            throw new ArgumentOutOfRangeException(nameof(installmentCount), "SNPL supports 2–4 total installments including the down payment.");
        if (downPaymentPercent is < MinimumDownPaymentPercent or > 100)
            throw new ArgumentOutOfRangeException(nameof(downPaymentPercent), "The down payment must be at least 25 percent.");
        if (intervalDays < 1 || checked(intervalDays * (installmentCount - 1)) > MaximumRepaymentDays)
            throw new ArgumentOutOfRangeException(nameof(intervalDays), "The full repayment period must be no more than 14 days.");
        if (createdAtUtc.Kind != DateTimeKind.Utc)
            throw new ArgumentException("Schedule timestamps must be UTC.", nameof(createdAtUtc));

        var downPayment = checked((orderTotalMinor * downPaymentPercent + 99) / 100);
        var remainder = checked(orderTotalMinor - downPayment);
        if (remainder < installmentCount - 1)
            throw new ArgumentException("The remaining amount cannot fund every installment with positive minor units.", nameof(orderTotalMinor));

        var count = installmentCount - 1;
        var baseAmount = remainder / count;
        var extraMinor = remainder % count;
        var result = new List<ScheduledInstallmentAmount>(installmentCount)
        {
            new(1, "DownPayment", downPayment, createdAtUtc, null)
        };

        for (var index = 0; index < count; index++)
        {
            var sequence = index + 2;
            var due = createdAtUtc.AddDays(checked(intervalDays * (index + 1)));
            var amount = checked(baseAmount + (index < extraMinor ? 1 : 0));
            result.Add(new ScheduledInstallmentAmount(sequence, "ScheduledInstallment", amount,
                due, due.AddHours(GracePeriodHours)));
        }

        if (result.Aggregate(0L, (sum, row) => checked(sum + row.AmountMinor)) != orderTotalMinor)
            throw new InvalidOperationException("Installment allocation did not preserve the order total.");
        return result;
    }

    public static void ValidateSplit(long orderTotalMinor, long firstLegMinor, long secondLegMinor,
        int firstBankId, int firstProductBankId, int secondBankId, int secondProductBankId)
    {
        if (orderTotalMinor is <= 0 or > 99_999_999 || firstLegMinor < MinimumSplitLegMinor ||
            secondLegMinor < MinimumSplitLegMinor || checked(firstLegMinor + secondLegMinor) != orderTotalMinor)
            throw new ArgumentException("Split amounts must each be at least 50 EGP and sum exactly to the order total.");
        if (firstBankId <= 0 || secondBankId <= 0 || firstProductBankId != firstBankId ||
            secondProductBankId != secondBankId || firstBankId == secondBankId)
            throw new ArgumentException("Split legs require matching customer-declared products from two different banks.");
    }
}
