using Microsoft.Extensions.Logging;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class OrderPaymentBalanceCalculatorTests
{
    internal static readonly DateTime Now = new(2026, 12, 14, 12, 0, 0, DateTimeKind.Utc);
    private static readonly Guid A = new(1, 0, 0, new byte[8]), T = new(2, 0, 0, new byte[8]);
    private static readonly FinancialAttempt Attempt = new(A, 1, "owner-private", "Stripe", "Succeeded",
        25000, "EGP", "session-private", "intent-private", false);
    private static readonly FinancialEntry Charge = new(T, 1, A, "Stripe", "intent-private", "Charge",
        "Succeeded", 25000, "EGP", null, Now);
    private static readonly FinancialSnapshot Empty = new(1, "owner-private", 250m, "EGP", "PendingPayment",
        "Unpaid", Now.AddMinutes(30), Now, [], []);
    private static readonly FinancialSnapshot Paid = Empty with
    {
        OrderStatus = "Confirmed", PaymentStatus = "Paid", Attempts = [Attempt], Entries = [Charge]
    };

    private static FinancialEntry Refund(int id, long amount) => Charge with
    {
        Id = new Guid(id, 0, 0, new byte[8]), Reference = $"refund-{id}", Type = "Refund",
        AmountMinor = amount, OriginalId = T
    };

    private static OrderPaymentBalance Balance(FinancialSnapshot s) => OrderPaymentBalanceCalculator.Calculate(s);

    private static void Blocked(OrderPaymentBalance b)
    {
        Assert.True(b.RequiresReview);
        Assert.False(b.CanInitiatePayment);
        Assert.False(b.CanFulfill);
        Assert.NotEmpty(b.Reasons);
    }

    [Fact]
    public void OnlyProvenClosedAttemptAllowsFreshPaymentOnOpenOrder()
    {
        var a = Attempt with { Status = "Expired" };
        Blocked(Balance(Empty with { Attempts = [a] }));
        Blocked(Balance(Empty with { Attempts = [a with { VerifiedClosed = true, Session = null }] }));
        Assert.True(Balance(Empty with { Attempts = [a with { VerifiedClosed = true }] }).CanInitiatePayment);
    }

    [Fact]
    public void ShadowSkipsChangedLegacySnapshot()
    {
        var log = new ShadowLog();
        PaymentBalanceShadow.Compare(log, PaymentBalanceShadow.Path.Settlement, Paid, 50000);
        Assert.Equal("SnapshotChanged", Assert.Single(log.Events)["Reason"]);
    }

    [Fact]
    public void UnpaidIsCollectibleOnlyDuringReservation()
    {
        var b = Balance(Empty);
        Assert.Equal(25000, b.AvailableToCollectMinor);
        Assert.Equal(0, b.NetSettledMinor);
        Assert.True(b.CanInitiatePayment);
        Assert.False(b.CanFulfill);
        Assert.False(Balance(Empty with { ReservationExpiresAtUtc = Now }).CanInitiatePayment);
    }

    [Fact]
    public void FullPaymentExcludesSettledAttemptFromAllocation()
    {
        var b = Balance(Paid);
        Assert.Equal(25000, b.EligibleSuccessfulChargesMinor);
        Assert.Equal(0, b.ActiveAllocatedMinor);
        Assert.Equal(0, b.OutstandingMinor);
        Assert.Equal(0, b.AvailableToCollectMinor);
        Assert.False(b.CanInitiatePayment);
        Assert.True(b.CanFulfill);
        Assert.False(b.RequiresReview);
        Assert.False(Balance(Paid with { OrderStatus = "Delivered" }).CanFulfill);
    }

    [Fact]
    public void TwoRealChargesPreserveSignedOverpayment()
    {
        var second = Attempt with { Id = Guid.NewGuid(), Intent = "other", Session = "other-session" };
        var b = Balance(Paid with { Attempts = [Attempt, second],
            Entries = [Charge, Charge with { Id = Guid.NewGuid(), AttemptId = second.Id, Reference = "other" }] });
        Assert.Equal(50000, b.NetSettledMinor);
        Assert.Equal(-25000, b.OutstandingMinor);
        Assert.Equal(-25000, b.AvailableToCollectMinor);
        Blocked(b);
    }

    [Theory]
    [InlineData(100, 0)]
    [InlineData(200, 300)]
    [InlineData(20000, 5000)]
    public void LinkedRefundsAreOrderIndependentAndDoNotReopenCollection(int first, int second)
    {
        var sum = first + second;
        var b = Balance(Paid with { PaymentStatus = sum == 25000 ? "Refunded" : "PartiallyRefunded",
            Entries = second == 0 ? [Refund(3, first), Charge] : [Refund(3, first), Charge, Refund(4, second)] });
        Assert.Equal(sum, b.EligibleSuccessfulRefundsMinor);
        Assert.Equal(25000 - sum, b.NetSettledMinor);
        Assert.Equal(sum, b.OutstandingMinor);
        Assert.False(b.CanInitiatePayment);
        Assert.False(b.CanFulfill);
        Assert.False(b.RequiresReview);
    }

    [Fact]
    public void ExcessRefundGroupIsQuarantinedInFull()
    {
        var b = Balance(Paid with { Entries = [Charge, Refund(3, 20000), Refund(4, 5001)] });
        Assert.Equal(0, b.EligibleSuccessfulRefundsMinor);
        Assert.Equal(2, b.Evidence.Count(x => x.Reason == "RefundExcess"));
        Blocked(b);
    }

    [Fact]
    public void RefundMustLinkToOriginalCharge()
    {
        var b = Balance(Paid with { Entries = [Charge, Refund(3, 500) with { OriginalId = Guid.NewGuid() }] });
        Assert.Equal(0, b.EligibleSuccessfulRefundsMinor);
        Blocked(b);
    }

    [Fact]
    public void ForeignCurrencyIsObservedSeparately()
    {
        var b = Balance(Paid with { Entries = [Charge with { Currency = "USD" }] });
        Assert.Equal(25000, b.ObservedSuccessful["USD"].ChargesMinor);
        Assert.Equal(0, b.NetSettledMinor);
        Assert.Equal(25000, b.OutstandingMinor);
        Assert.Contains("ForeignCurrency", b.Reasons);
        Blocked(b);
    }

    [Theory]
    [InlineData("amount")]
    [InlineData("currency")]
    [InlineData("owner")]
    [InlineData("missing-owner")]
    [InlineData("order")]
    [InlineData("attempt")]
    [InlineData("provider")]
    [InlineData("reference")]
    [InlineData("blank")]
    [InlineData("bad-type")]
    [InlineData("zero")]
    [InlineData("negative")]
    [InlineData("unverified")]
    [InlineData("malformed-currency")]
    [InlineData("failed")]
    public void InconsistentEvidenceNeverCounts(string kind)
    {
        var s = kind switch
        {
            "currency" => Paid with { Attempts = [Attempt with { Currency = "USD" }] },
            "owner" => Paid with { Attempts = [Attempt with { Owner = "other" }] },
            "missing-owner" => Paid with { Owner = "" },
            "order" => Paid with { Entries = [Charge with { OrderId = 2 }] },
            "attempt" => Paid with { Entries = [Charge with { AttemptId = Guid.NewGuid() }] },
            "provider" => Paid with { Entries = [Charge with { Provider = "other" }] },
            "reference" => Paid with { Entries = [Charge with { Reference = "unrelated" }] },
            "blank" => Paid with { Entries = [Charge with { Reference = " " }] },
            "bad-type" => Paid with { Entries = [Charge with { Type = "Other" }] },
            "zero" => Paid with { Entries = [Charge with { AmountMinor = 0 }] },
            "negative" => Paid with { Entries = [Charge with { AmountMinor = -1 }] },
            "unverified" => Paid with { Entries = [Charge with { VerifiedAtUtc = default }] },
            "malformed-currency" => Paid with { Entries = [Charge with { Currency = "1" }] },
            "failed" => Paid with { Entries = [Charge with { Status = "Failed" }] },
            _ => Paid with { Entries = [Charge with { AmountMinor = 24999 }] }
        };
        var b = Balance(s);
        Assert.Equal(0, b.NetSettledMinor);
        Assert.Null(b.AvailableToCollectMinor);
        Blocked(b);
    }

    [Fact]
    public void IdenticalEvidenceAndAttemptsCountOnce()
    {
        var b = Balance(Paid with { Entries = [Charge, Charge], Attempts = [Attempt, Attempt] });
        Assert.Equal(25000, b.NetSettledMinor);
        Assert.Equal(2, b.Evidence.Count(x => x.Classification == EvidenceClass.Duplicate));
        Assert.True(b.CanFulfill);
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ConflictingRowsCannotWinByOrdering(bool sameId)
    {
        var other = Charge with { Id = sameId ? T : Guid.NewGuid(), AmountMinor = 1 };
        foreach (var entries in new[] { new[] { Charge, other }, new[] { other, Charge } })
        {
            var b = Balance(Paid with { Entries = [.. entries] });
            Assert.Equal(0, b.NetSettledMinor);
            Assert.Equal(2, b.Evidence.Count(x => x.Classification == EvidenceClass.Conflicting));
            Blocked(b);
        }
    }

    [Fact]
    public void RejectsUnsupportedCurrencyPrecisionLimitsAndOverflow()
    {
        Assert.Throws<ArgumentException>(() => Balance(Empty with { Currency = "USD" }));
        Assert.Throws<ArgumentException>(() => Balance(Empty with { Total = 1.001m }));
        Assert.Throws<ArgumentOutOfRangeException>(() => Balance(Empty with { Total = 0 }));
        Assert.Throws<ArgumentOutOfRangeException>(() => Balance(Empty with { Total = 1000000m }));
        Assert.Throws<OverflowException>(() => Balance(Empty with { Total = decimal.MaxValue }));
    }

    [Theory]
    [InlineData("Created")]
    [InlineData("Processing")]
    [InlineData("Unknown")]
    [InlineData("NeedsReview")]
    [InlineData("RequiresCustomerAction")]
    public void UnresolvedAmountIsAllocatedOnce(string status)
    {
        var a = Attempt with { Status = status };
        var b = Balance(Empty with { Attempts = [a, a] });
        Assert.Equal(25000, b.ActiveAllocatedMinor);
        Assert.Equal(0, b.AvailableToCollectMinor);
        Assert.False(b.CanInitiatePayment);
        Assert.Contains(b.Evidence, x => x.Classification == EvidenceClass.Pending);
    }

    [Fact]
    public void UnknownAmountIsNotZero()
    {
        var b = Balance(Empty with { Attempts = [Attempt with { Status = "Unknown", AmountMinor = null }] });
        Assert.Null(b.ActiveAllocatedMinor);
        Assert.Null(b.AvailableToCollectMinor);
        Blocked(b);
    }

    [Fact]
    public void ConcurrentExposuresAndSharedReferences()
    {
        var a = Attempt with { Status = "Processing" };
        var second = a with { Id = Guid.NewGuid(), Intent = "other", Session = "new-session" };
        var b = Balance(Empty with { Attempts = [a, second] });
        Assert.Equal(50000, b.ActiveAllocatedMinor);
        Assert.Equal(-25000, b.AvailableToCollectMinor);
        Blocked(b);
        var conflict = Balance(Empty with { Attempts = [a, second with { Intent = a.Intent }] });
        Assert.Null(conflict.AvailableToCollectMinor);
        Blocked(conflict);
    }

    [Theory]
    [InlineData("RequiresCustomerAction")]
    [InlineData("Processing")]
    public void WaitingDoesNotUndoSettledEvidence(string status)
    {
        var b = Balance(Paid with { Attempts = [Attempt with { Status = status }] });
        Assert.Equal(25000, b.NetSettledMinor);
        Assert.Equal(0, b.ActiveAllocatedMinor);
        Assert.True(b.CanFulfill);
    }

    [Theory]
    [InlineData("Expired")]
    [InlineData("Cancelled")]
    public void ClosedOrderPaymentIsIsolated(string status)
    {
        var b = Balance(Paid with { OrderStatus = status });
        Assert.Equal(25000, b.ObservedSuccessful["EGP"].ChargesMinor);
        Assert.Equal(0, b.NetSettledMinor);
        Assert.Contains("ClosedOrderCharge", b.Reasons);
        Blocked(b);
    }

    [Fact]
    public void PaidDisplayAloneCannotFulfill()
    {
        Blocked(Balance(Paid with { Entries = [] }));
        Blocked(Balance(Paid with { PaymentStatus = "RequiresReview" }));
    }

    [Theory]
    [InlineData("normal", 0)]
    [InlineData("foreign", -25000)]
    [InlineData("duplicate", -25000)]
    public void ShadowReportsDifferenceWithoutReferences(string scenario, long delta)
    {
        var log = new ShadowLog();
        var s = scenario switch
        {
            "foreign" => Paid with { Entries = [Charge with { Currency = "USD" }] },
            "duplicate" => Paid with { Entries = [Charge, Charge] },
            _ => Paid
        };
        PaymentBalanceShadow.Compare(log, PaymentBalanceShadow.Path.History, s);
        var fields = Assert.Single(log.Events);
        Assert.Equal(delta, fields["PaidDelta"]);
        Assert.Equal(scenario == "normal" ? "Agreement" : scenario == "foreign" ? "ForeignCurrency" : "RepeatedEvidence",
            fields["Reason"]?.ToString()?.Split(',')[0]);
        Assert.DoesNotContain("private", string.Join(" ", fields.Values));
        Assert.NotNull(fields["Timestamp"]);
        Assert.NotNull(fields["CorrelationId"]);
    }
}

internal sealed class ShadowLog : ILogger<PaymentRepository>, ILogger<OrderCheckoutRepository>
{
    public List<Dictionary<string, object?>> Events { get; } = [];
    public bool Throw { get; init; }
    public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
    public bool IsEnabled(LogLevel level) => true;
    public void Log<TState>(LogLevel level, EventId id, TState state, Exception? exception, Func<TState, Exception?, string> formatter)
    {
        if (Throw) throw new InvalidOperationException("Simulated log sink failure.");
        Events.Add(((IEnumerable<KeyValuePair<string, object?>>)(object)state!).ToDictionary(x => x.Key, x => x.Value));
    }
}
