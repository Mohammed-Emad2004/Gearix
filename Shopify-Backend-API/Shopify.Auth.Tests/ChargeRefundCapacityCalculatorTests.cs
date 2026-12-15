using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ChargeRefundCapacityCalculatorTests
{
    [Fact]
    public void SubtractsSucceededPendingUnknownAndExternalRefunds()
    {
        var result = ChargeRefundCapacityCalculator.Calculate(new(10000, "EGP", [
            new("re_1", 1000, "EGP", RefundCapacityBucket.Succeeded),
            new("re_2", 2000, "EGP", RefundCapacityBucket.Pending),
            new("re_3", 3000, "EGP", RefundCapacityBucket.Unknown),
            new("re_4", 500, "EGP", RefundCapacityBucket.External)]));

        Assert.Equal(3500, result.AvailableRefundMinor);
        Assert.True(result.CanRefund);
        Assert.False(result.RequiresReview);
    }

    [Fact]
    public void NegativeCapacityIsNotClampedAndFailsClosed()
    {
        var result = ChargeRefundCapacityCalculator.Calculate(new(1000, "EGP", [
            new("re_1", 1200, "EGP", RefundCapacityBucket.Unknown)]));
        Assert.Equal(-200, result.AvailableRefundMinor);
        Assert.False(result.CanRefund);
        Assert.True(result.RequiresReview);
    }

    [Fact]
    public void DuplicateReferenceAndCurrencyMismatchFailClosed()
    {
        var duplicate = ChargeRefundCapacityCalculator.Calculate(new(1000, "EGP", [
            new("re_same", 200, "EGP", RefundCapacityBucket.Succeeded),
            new("re_same", 200, "EGP", RefundCapacityBucket.External)]));
        Assert.True(duplicate.RequiresReview);
        Assert.Equal("duplicate_provider_refund", duplicate.DiagnosticCode);

        Assert.Throws<RefundCapacityException>(() => ChargeRefundCapacityCalculator.Calculate(new(1000, "EGP", [
            new("re_foreign", 200, "USD", RefundCapacityBucket.External)])));
    }

    [Fact]
    public void RejectsUnsupportedCurrencyAndCheckedArithmeticOverflow()
    {
        Assert.Throws<RefundCapacityException>(() => ChargeRefundCapacityCalculator.Calculate(new(1000, "USD", [])));
        Assert.Throws<RefundCapacityException>(() => ChargeRefundCapacityCalculator.Calculate(new(100_000_000, "EGP", [])));
    }
}
