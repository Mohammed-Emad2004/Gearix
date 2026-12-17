using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentPlanSettlementTests
{
    private static readonly DateTime Now = new(2026, 12, 16, 12, 0, 0, DateTimeKind.Utc);
    private static readonly Guid PlanId = Guid.NewGuid();
    private static readonly Guid FirstId = Guid.NewGuid();
    private static readonly Guid SecondId = Guid.NewGuid();

    [Fact]
    public void FirstSplitCaptureIsPartialAndOnlySecondLegBecomesEligible()
    {
        var order = Order(PaymentStatuses.PartiallyPaid, OrderStatuses.PendingPayment);
        var plan = Plan(PaymentPlanStatuses.Active);
        var installments = new[] { Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Unpaid) };
        var attempts = new[] { Attempt(FirstId, "pi_first", "cs_test_first") };
        var ledger = new[] { Transaction(FirstId, "pi_first") };
        var history = new[] { Response(ledger[0], "cs_test_first") };

        var decision = PaymentSettlementService.Decide(order, attempts, ledger, history, Now, plan, installments);

        Assert.Equal(PaymentStatuses.PartiallyPaid, decision.SettlementStatus);
        Assert.True(decision.ProviderPaymentVerified);
        Assert.False(decision.CanFulfill);
        Assert.True(decision.CanInitiatePayment);
        Assert.False(decision.RequiresReview);
    }

    [Fact]
    public void CompletedSplitRequiresBothVerifiedLegsAndExactNetSettlement()
    {
        var order = Order(PaymentStatuses.Paid, OrderStatuses.Confirmed);
        var plan = Plan(PaymentPlanStatuses.Completed);
        var installments = new[] { Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Paid) };
        var attempts = new[] { Attempt(FirstId, "pi_first", "cs_test_first"), Attempt(SecondId, "pi_second", "cs_test_second") };
        var ledger = new[] { Transaction(FirstId, "pi_first"), Transaction(SecondId, "pi_second") };
        var history = ledger.Select(x => Response(x, attempts.Single(a => a.Id == x.PaymentAttemptId).ProviderCheckoutSessionReference!)).ToArray();

        var decision = PaymentSettlementService.Decide(order, attempts, ledger, history, Now, plan, installments);

        Assert.Equal(PaymentStatuses.Paid, decision.SettlementStatus);
        Assert.True(decision.CanFulfill);
        Assert.False(decision.RequiresReview);
    }

    [Fact]
    public void FailedSecondLegKeepsFirstCaptureAndAllowsOnlyTheRemainingPayment()
    {
        var order = Order(PaymentStatuses.PartiallyPaid, OrderStatuses.PendingPayment);
        var plan = Plan(PaymentPlanStatuses.Active);
        var installments = new[]
        {
            Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Unpaid)
        };
        var firstAttempt = Attempt(FirstId, "pi_first", "cs_test_first");
        var failedSecondAttempt = Attempt(SecondId, "pi_second_failed", "cs_test_second_failed");
        failedSecondAttempt.Status = PaymentAttemptStatuses.Failed;
        var charge = Transaction(FirstId, "pi_first");

        var decision = PaymentSettlementService.Decide(order, [firstAttempt, failedSecondAttempt], [charge],
            [Response(charge, "cs_test_first")], Now, plan, installments);

        Assert.Equal(PaymentStatuses.PartiallyPaid, decision.SettlementStatus);
        Assert.True(decision.ProviderPaymentVerified);
        Assert.True(decision.CanInitiatePayment);
        Assert.False(decision.CanFulfill);
        Assert.False(decision.RequiresReview);
        Assert.Equal(PaymentPlanInstallmentStatuses.Paid, installments[0].Status);
        Assert.Equal(PaymentPlanInstallmentStatuses.Unpaid, installments[1].Status);
    }

    [Fact]
    public void PendingSecondLegBlocksAnotherAttemptAndFulfillment()
    {
        var order = Order(PaymentStatuses.PartiallyPaid, OrderStatuses.PendingPayment);
        var plan = Plan(PaymentPlanStatuses.Active);
        var installments = new[]
        {
            Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Unpaid)
        };
        var firstAttempt = Attempt(FirstId, "pi_first", "cs_test_first");
        var pendingSecondAttempt = Attempt(SecondId, "pi_second", "cs_test_second");
        pendingSecondAttempt.Status = PaymentAttemptStatuses.RequiresCustomerAction;
        var charge = Transaction(FirstId, "pi_first");

        var decision = PaymentSettlementService.Decide(order, [firstAttempt, pendingSecondAttempt], [charge],
            [Response(charge, "cs_test_first")], Now, plan, installments);

        Assert.Equal(PaymentStatuses.PartiallyPaid, decision.SettlementStatus);
        Assert.False(decision.CanInitiatePayment);
        Assert.False(decision.CanFulfill);
    }

    [Fact]
    public void ExpiredPlanAfterFirstCaptureRetainsPartialSettlementAndBlocksCollection()
    {
        var order = Order(PaymentStatuses.PartiallyPaid, OrderStatuses.PendingPayment);
        var plan = Plan(PaymentPlanStatuses.Active);
        plan.ExpiresAtUtc = Now.AddTicks(-1);
        var installments = new[]
        {
            Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Unpaid)
        };
        var attempt = Attempt(FirstId, "pi_first", "cs_test_first");
        var charge = Transaction(FirstId, "pi_first");

        var decision = PaymentSettlementService.Decide(order, [attempt], [charge],
            [Response(charge, "cs_test_first")], Now, plan, installments);

        Assert.Equal(PaymentStatuses.PartiallyPaid, decision.SettlementStatus);
        Assert.True(decision.ProviderPaymentVerified);
        Assert.False(decision.CanInitiatePayment);
        Assert.False(decision.CanFulfill);
        Assert.False(decision.RequiresReview);
    }

    [Fact]
    public void FullSettlementWithoutWebhookEvidenceIsPaidButNotFulfillable()
    {
        var order = Order(PaymentStatuses.Paid, OrderStatuses.Confirmed);
        var plan = Plan(PaymentPlanStatuses.Completed);
        var installments = new[]
        {
            Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Paid)
        };
        var attempts = new[]
        {
            Attempt(FirstId, "pi_first", "cs_test_first"),
            Attempt(SecondId, "pi_second", "cs_test_second")
        };
        var ledger = new[] { Transaction(FirstId, "pi_first"), Transaction(SecondId, "pi_second") };
        var history = ledger.Select(x => Response(x,
            attempts.Single(a => a.Id == x.PaymentAttemptId).ProviderCheckoutSessionReference!) with
            { SuccessWebhookProcessed = false }).ToArray();

        var decision = PaymentSettlementService.Decide(order, attempts, ledger, history, Now, plan, installments);

        Assert.Equal(PaymentStatuses.Paid, decision.SettlementStatus);
        Assert.True(decision.ProviderPaymentVerified);
        Assert.False(decision.SuccessWebhookProcessed);
        Assert.False(decision.CanFulfill);
    }

    [Fact]
    public void CrossPlanInstallmentEvidenceRequiresReview()
    {
        var order = Order(PaymentStatuses.PartiallyPaid, OrderStatuses.PendingPayment);
        var plan = Plan(PaymentPlanStatuses.Active);
        var installments = new[] { Installment(FirstId, 1, PaymentPlanInstallmentStatuses.Paid),
            Installment(SecondId, 2, PaymentPlanInstallmentStatuses.Unpaid) };
        installments[0].PaymentPlanId = Guid.NewGuid();
        var ledger = new[] { Transaction(FirstId, "pi_first") };

        var decision = PaymentSettlementService.Decide(order, [Attempt(FirstId, "pi_first", "cs_test_first")],
            ledger, [Response(ledger[0], "cs_test_first")], Now, plan, installments);

        Assert.True(decision.RequiresReview);
        Assert.False(decision.CanFulfill);
    }

    private static Order Order(string paymentStatus, string status) => new()
    {
        Id = 41, UserId = "owner", TotalAmount = 1_000m, CurrencyCode = "EGP", Status = status,
        PaymentStatus = paymentStatus, ActivePaymentPlanId = PlanId, PaymentMode = "Split"
    };

    private static PaymentPlan Plan(string status) => new()
    {
        Id = PlanId, OrderId = 41, UserId = "owner", PlanType = PaymentPlanTypes.SplitTwoCard, Status = status,
        TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 2,
        ExpiresAtUtc = Now.AddMinutes(45)
    };

    private static PaymentPlanInstallment Installment(Guid id, int sequence, string status) => new()
    {
        Id = id, PaymentPlanId = PlanId, OrderId = 41, SequenceNumber = sequence,
        Kind = PaymentPlanInstallmentKinds.SplitLeg, PlannedAmountMinor = 50_000, CurrencyCode = "EGP",
        DueAtUtc = Now, Status = status
    };

    private static PaymentAttempt Attempt(Guid id, string intent, string session) => new()
    {
        Id = id, OrderId = 41, UserId = "owner", Provider = "Stripe", AmountMinor = 50_000,
        CurrencyCode = "EGP", Status = PaymentAttemptStatuses.Succeeded,
        ProviderPaymentIntentReference = intent, ProviderCheckoutSessionReference = session,
        PaymentPlanInstallmentId = id, CreatedAtUtc = Now
    };

    private static PaymentTransaction Transaction(Guid id, string intent) => new()
    {
        Id = Guid.NewGuid(), OrderId = 41, PaymentAttemptId = id, Provider = "Stripe",
        ProviderTransactionReference = intent, Type = "Charge", Status = "Succeeded",
        AmountMinor = 50_000, CurrencyCode = "EGP", VerifiedAtUtc = Now
    };

    private static PaymentTransactionResponse Response(PaymentTransaction tx, string session) => new(
        tx.Id, tx.Type, tx.Status, tx.AmountMinor, tx.CurrencyCode, Now, Now, tx.PaymentAttemptId,
        session, SuccessWebhookProcessed: true);
}
