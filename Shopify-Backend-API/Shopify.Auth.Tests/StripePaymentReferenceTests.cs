using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class StripePaymentReferenceTests
{
    private static readonly Guid Id = Guid.NewGuid();
    private static readonly PaymentAttemptRecord Attempt = new(Id, 42, "test", "Stripe", 100, "EGP",
        "Processing", "", "", "", "cs_test_session", "pi_one", default, null, null, 0, null);
    private static readonly GatewayCheckoutSession Session = new("Stripe", "cs_test_session", "pi_one", null,
        Id, 100, "EGP", "complete", "paid", null, 0, false, null, null, 42, "payment");
    private static readonly GatewayPaymentIntent Intent = new("Stripe", "pi_one", Id, 100, 100, "EGP",
        "succeeded", false, null, 42);

    [Fact]
    public void AllSessionReferencesAndMetadataMustAgree()
    {
        Assert.True(StripePaymentReferenceValidator.Matches(Attempt, Session, Intent));
        foreach (var invalid in new[]
        {
            Session with { OrderId = 43 }, Session with { OrderId = null },
            Session with { PaymentAttemptId = Guid.NewGuid() }, Session with { PaymentAttemptId = null },
            Session with { SessionReference = "cs_test_other" }, Session with { PaymentIntentReference = "pi_two" },
            Session with { CurrencyCode = "USD" }, Session with { IsLiveMode = true },
            Session with { AmountTotalMinor = 101 }, Session with { Mode = "subscription" },
            Session with { SessionStatus = "open" }, Session with { PaymentStatus = "unpaid" },
            Session with { HostedUrl = "https://checkout.stripe.com/g/pay/cs_test_wrong" }
        }) Assert.False(StripePaymentReferenceValidator.Matches(Attempt, invalid, Intent));
    }

    [Fact]
    public void MismatchedOrUnprovenIntentIsRejected()
    {
        foreach (var invalid in new[]
        {
            Intent with { PaymentAttemptId = Guid.NewGuid() }, Intent with { PaymentAttemptId = null },
            Intent with { OrderId = null }, Intent with { OrderId = 43 }, Intent with { PaymentIntentReference = "pi_other" },
            Intent with { IsLiveMode = true }, Intent with { AmountMinor = 1 }, Intent with { AmountReceivedMinor = 1 },
            Intent with { CurrencyCode = "USD" }, Intent with { Status = "processing" }
        }) Assert.False(StripePaymentReferenceValidator.Matches(Attempt, Session, invalid));
    }

    [Fact]
    public void U6_TestBoundary_RejectsLiveSessionAndPaymentIntentEvidence()
    {
        Assert.False(StripePaymentReferenceValidator.Session(Attempt, Session with { IsLiveMode = true }));
        Assert.False(StripePaymentReferenceValidator.Matches(Attempt, Session, Intent with { IsLiveMode = true }));
    }

    [Fact]
    public void DirectAccountOnlyAndCompleteSignedMetadata()
    {
        var e = new VerifiedPaymentWebhook("Stripe", "evt_test", "checkout.session.completed", "test", false,
            "cs_test_session", "checkout.session", Id, 42, null, "pi_one", 100, "EGP", "complete", "paid");
        Assert.True(StripePaymentReferenceValidator.Event(Attempt, e));
        foreach (var bad in new[]
        {
            e with { Account = "acct_other" }, e with { OrderId = 43 }, e with { PaymentAttemptId = null },
            e with { IntentReference = "pi_other" }, e with { PaymentStatus = "unpaid" }, e with { Amount = 1 },
            e with { Currency = "USD" }, e with { IsLiveMode = true }, e with { ObjectType = "payment_intent" }
        }) Assert.False(StripePaymentReferenceValidator.Event(Attempt, bad));
    }
}
