using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public class PaymentStateMachineTests
{
    [Theory]
    [InlineData("Processing")]
    [InlineData("Created")]
    [InlineData("RequiresCustomerAction")]
    [InlineData("Unknown")]
    [InlineData("Failed")]
    [InlineData("Expired")]
    [InlineData("Refunded")]
    [InlineData("Reversed")]
    public void SuccessfulCollectionCannotBeReplacedByObservation(string next) =>
        Assert.False(PaymentStateMachine.Allows("Succeeded", next));

    [Fact]
    public void LatePaymentAndPriorRefundAreNeverNormalCollections()
    {
        Assert.Equal("RequiresReview", PaymentStateMachine.AfterCollection("Expired", "Unpaid", true, true));
        Assert.Equal("Refunded", PaymentStateMachine.AfterCollection("Confirmed", "Refunded", false, true));
        Assert.False(PaymentStateMachine.Allows("Processing", "RequiresCustomerAction"));
    }
}
