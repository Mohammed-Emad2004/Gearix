using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class RefundPolicyTests
{
    [Fact]
    public void TerminalRefundStatesCannotRegressAndUnknownCannotReleaseCapacity()
    {
        Assert.False(RefundStateMachine.CanTransition("Succeeded", "NeedsReview"));
        Assert.False(RefundStateMachine.CanTransition("Failed", "Dispatching"));
        Assert.False(RefundStateMachine.CanTransition("Canceled", "Reserved"));
        Assert.True(RefundStateMachine.CanTransition("Unknown", "Failed")); // Repository transition requires retrieved terminal provider evidence.
        Assert.True(RefundStateMachine.CanTransition("Unknown", "NeedsReview"));
        Assert.True(RefundStateMachine.CanTransition("NeedsReview", "Succeeded"));
    }

    [Fact]
    public void ReasonMustUseApprovedCategoryAndNormalizedLength()
    {
        Assert.True(RefundReasonValidator.TryNormalize("DamagedOrDefective", "  item   arrived damaged ", out var normalized));
        Assert.Equal("item arrived damaged", normalized);
        Assert.False(RefundReasonValidator.TryNormalize("Other", "This is a long enough explanation", out _));
        Assert.False(RefundReasonValidator.TryNormalize("CustomerCancellation", "short", out _));
        Assert.False(RefundReasonValidator.TryNormalize("CustomerCancellation", "This\ncontains control", out _));
    }

    [Fact]
    public void FingerprintsAreDeterministicAndSensitiveToCanonicalParameters()
    {
        var id = Guid.Parse("10000000-0000-0000-0000-000000000001");
        var first = RefundIdempotencyFingerprint.Request(id, 5, 1200, "EGP", "CustomerCancellation", "duplicate order");
        Assert.Equal(first, RefundIdempotencyFingerprint.Request(id, 5, 1200, "EGP", "CustomerCancellation", "duplicate order"));
        Assert.NotEqual(first, RefundIdempotencyFingerprint.Request(id, 5, 1201, "EGP", "CustomerCancellation", "duplicate order"));
    }
}
