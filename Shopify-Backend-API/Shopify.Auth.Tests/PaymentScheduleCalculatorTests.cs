using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentScheduleCalculatorTests
{
    private readonly PaymentScheduleCalculator _calculator = new();
    private static readonly DateTime Created = new(2026, 12, 16, 12, 0, 0, DateTimeKind.Utc);

    [Fact]
    public void SnplUsesTotalCountIncludingDownPaymentAndAllocatesEveryMinorUnit()
    {
        var schedule = _calculator.CalculateSnpl(1_000_003, 4, 25, 4, Created);

        Assert.Equal(4, schedule.Count);
        Assert.Equal("DownPayment", schedule[0].Kind);
        Assert.Equal(250_001, schedule[0].AmountMinor); // ceil: never below 25%.
        Assert.Equal(1_000_003, schedule.Aggregate(0L, (sum, row) => checked(sum + row.AmountMinor)));
        Assert.All(schedule.Skip(1), x => Assert.Equal(x.DueAtUtc.AddHours(PaymentScheduleCalculator.GracePeriodHours), x.GraceEndsAtUtc));
        Assert.Equal(Created.AddDays(12), schedule[^1].DueAtUtc);
        Assert.Equal(250_001, schedule[1].AmountMinor);
        Assert.Equal(schedule[1].AmountMinor, schedule[2].AmountMinor);
        Assert.Equal(250_000, schedule[3].AmountMinor);
    }

    [Theory]
    [InlineData(99_999, 2, 25, 1)]
    [InlineData(100_000, 1, 25, 1)]
    [InlineData(100_000, 5, 25, 1)]
    [InlineData(100_000, 2, 24, 1)]
    [InlineData(100_000, 4, 25, 5)]
    public void SnplRejectsValuesOutsideApprovedMvpBounds(long total, int count, int down, int interval)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() =>
            _calculator.CalculateSnpl(total, count, down, interval, Created));
    }

    [Fact]
    public void SnplRequiresUtcScheduleAnchor()
    {
        Assert.Throws<ArgumentException>(() =>
            _calculator.CalculateSnpl(100_000, 2, 25, 1, DateTime.SpecifyKind(Created, DateTimeKind.Local)));
    }

    [Fact]
    public void SplitRequiresExactTotalMinimumLegsAndDifferentMatchingBanks()
    {
        PaymentScheduleCalculator.ValidateSplit(10_000, 5_000, 5_000, 1, 1, 2, 2);
        Assert.Throws<ArgumentException>(() => PaymentScheduleCalculator.ValidateSplit(10_000, 4_999, 5_001, 1, 1, 2, 2));
        Assert.Throws<ArgumentException>(() => PaymentScheduleCalculator.ValidateSplit(10_001, 5_000, 5_000, 1, 1, 2, 2));
        Assert.Throws<ArgumentException>(() => PaymentScheduleCalculator.ValidateSplit(10_000, 5_000, 5_000, 1, 1, 1, 1));
        Assert.Throws<ArgumentException>(() => PaymentScheduleCalculator.ValidateSplit(10_000, 5_000, 5_000, 1, 2, 3, 3));
    }
}
