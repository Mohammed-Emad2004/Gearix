using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class InventoryReservationPolicyTests
{
    private static readonly DateTime Now = new(2026, 12, 14, 10, 0, 0, DateTimeKind.Utc);
    private static AppDbContext Memory() => new(new DbContextOptionsBuilder<AppDbContext>()
        .UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);

    private static PaymentAttempt Attempt() => new()
    {
        Id = Guid.NewGuid(), Provider = "Stripe", AmountMinor = 25000, CurrencyCode = "EGP",
        UserId = "synthetic", ProviderCheckoutSessionReference = "cs_test_example"
    };

    private static GatewayCheckoutSession Session(PaymentAttempt a, string status = "expired") =>
        new(a.Provider, a.ProviderCheckoutSessionReference!, a.ProviderPaymentIntentReference, null,
            a.Id, a.AmountMinor, a.CurrencyCode, status, "unpaid", null, 0, false, Now, Now);

    private static GatewayPaymentIntent Intent(PaymentAttempt a, string status) =>
        new(a.Provider, "intent", a.Id, a.AmountMinor, 0, a.CurrencyCode, status, false, Now);

    [Fact]
    public async Task MissingSchemaFailsClosedEvenWhenPaymentsDisabled()
    {
        await using var db = Memory();
        var error = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            new OrderCheckoutRepository(db).ExpireDueOrdersAsync(Now, default));
        Assert.Equal(System.Net.HttpStatusCode.ServiceUnavailable, error.StatusCode);
    }

    [Fact]
    public async Task VerificationUnavailablePropagatesWithoutOpeningSqlConnection()
    {
        await using var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlServer(new Microsoft.Data.SqlClient.SqlConnection())
            .AddInterceptors(new RejectConnection()).Options);
        var repo = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
        await Assert.ThrowsAsync<VerificationUnavailable>(() => repo.ExpireDueOrdersAsync(Now, default));
        Assert.Equal(System.Data.ConnectionState.Closed, db.Database.GetDbConnection().State);
    }

    private sealed class VerificationUnavailable : Exception { }

    private sealed class RejectConnection : Microsoft.EntityFrameworkCore.Diagnostics.DbConnectionInterceptor
    {
        public override ValueTask<Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult> ConnectionOpeningAsync(
            System.Data.Common.DbConnection connection, Microsoft.EntityFrameworkCore.Diagnostics.ConnectionEventData eventData,
            Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult result, CancellationToken cancellationToken = default)
            => throw new VerificationUnavailable();
    }

    [Fact]
    public void CandidateFilterTranslatesToSqlServerWithoutConnecting()
    {
        using var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseSqlServer().Options);
        var sql = InventoryReservationPolicy.DueBatch(InventoryReservationPolicy.ReleasableOrders(db, true), Now)
            .ToQueryString();
        Assert.Contains("PaymentAttempts", sql);
        Assert.Contains("PaymentTransactions", sql);
        Assert.Contains("NOT EXISTS", sql);
        Assert.Contains("ORDER BY", sql);
    }

    [Theory]
    [InlineData("Created")]
    [InlineData("RequiresCustomerAction")]
    [InlineData("Processing")]
    [InlineData("Unknown")]
    [InlineData("NeedsReview")]
    [InlineData("RequiresReview")]
    [InlineData("Succeeded")]
    [InlineData("Failed")]
    [InlineData("Expired")]
    [InlineData("Canceled")]
    [InlineData("Unrecognized")]
    public async Task StatusAloneIsNotEvidence(string status)
    {
        await using var db = Memory();
        var a = Attempt();
        a.Order = new Order { UserId = a.UserId };
        a.Status = status;
        if (status is not ("Expired" or "Canceled"))
            Assert.True(PaymentAttemptStatuses.ProtectsReservation(status));
        a.LastReconciliationAtUtc = Now;
        db.PaymentAttempts.Add(a);
        await db.SaveChangesAsync();
        Assert.False(await InventoryReservationPolicy.ReleasableOrders(db, true).AnyAsync());
    }

    [Fact]
    public async Task ProtectedOrdersAreFilteredBeforeBatchLimit()
    {
        await using var db = Memory();
        for (var i = 0; i < 100; i++)
        {
            var a = Attempt();
            a.Order = new Order { Id = i + 1, UserId = a.UserId, InventoryReservationExpiresAt = Now.AddMinutes(-1) };
            db.PaymentAttempts.Add(a);
        }
        var eligible = new Order { Id = 101, UserId = "buyer", InventoryReservationExpiresAt = Now };
        db.Orders.Add(eligible);
        db.Orders.Add(new Order { Id = 102, PaymentStatus = PaymentStatuses.RequiresReview, InventoryReservationExpiresAt = Now });
        db.Orders.Add(new Order { Id = 103, InventoryReservationExpiresAt = Now.AddMinutes(1) });
        await db.SaveChangesAsync();
        var query = InventoryReservationPolicy.DueBatch(InventoryReservationPolicy.ReleasableOrders(db, true), Now);
        Assert.Equal(eligible.Id, Assert.Single(await query.ToListAsync()));
        for (var i = 0; i < 101; i++)
            db.Orders.Add(new Order { Id = 104 + i, InventoryReservationExpiresAt = Now });
        await db.SaveChangesAsync();
        var batch = await query.ToListAsync();
        Assert.Equal(100, batch.Count);
        Assert.Equal(eligible.Id, batch.First());
        Assert.Equal(batch.OrderBy(id => id), batch);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void CustomerWaitDoesNotConsumeErrorBudget(bool declinedCard)
    {
        var a = Attempt();
        if (declinedCard) a.ProviderPaymentIntentReference = "intent";
        a.ReconciliationAttempts = 3;
        for (var i = 0; i < 20; i++)
        {
            var at = Now.AddMinutes(i);
            InventoryReservationPolicy.ScheduleUnsettled(a, Session(a, "open") with { ExpiresAtUtc = Now.AddHours(1) },
                declinedCard ? Intent(a, "requires_payment_method") : null, at);
            Assert.Equal(PaymentAttemptStatuses.RequiresCustomerAction, a.Status);
            Assert.Equal(3, a.ReconciliationAttempts);
            Assert.Equal(at.AddMinutes(2), a.NextReconciliationAtUtc);
        }
    }

    [Theory]
    [InlineData("expired", false, "Expired")]
    [InlineData("expired", true, "Expired")]
    [InlineData("complete", true, "Canceled")]
    public async Task VerifiedUnpaidTerminalOutcomeAllowsReleaseUnlessLedgerDisagrees(string status, bool canceled, string expected)
    {
        await using var db = Memory();
        var a = Attempt();
        a.Order = new Order { UserId = a.UserId };
        if (canceled) a.ProviderPaymentIntentReference = "intent";
        a.LastReconciliationAtUtc = Now;
        InventoryReservationPolicy.ScheduleUnsettled(a, Session(a, status), canceled ? Intent(a, "canceled") : null, Now);
        Assert.Equal(expected, a.Status);
        db.PaymentAttempts.Add(a);
        await db.SaveChangesAsync();
        Assert.True(await InventoryReservationPolicy.ReleasableOrders(db, true).AnyAsync());
        db.PaymentTransactions.Add(new PaymentTransaction { Order = a.Order, PaymentAttempt = a,
            AmountMinor = a.AmountMinor, CurrencyCode = a.CurrencyCode, Provider = a.Provider,
            ProviderTransactionReference = "intent", Status = PaymentTransactionStatuses.Succeeded });
        await db.SaveChangesAsync();
        Assert.False(await InventoryReservationPolicy.ReleasableOrders(db, true).AnyAsync());
    }

    [Fact]
    public void ContradictoryOrIncompleteEvidenceStaysProtected()
    {
        var a = Attempt();
        a.ProviderPaymentIntentReference = "intent";
        var s = Session(a);
        var pi = Intent(a, "canceled");
        (GatewayCheckoutSession?, GatewayPaymentIntent?)[] cases =
        [
            (null, null), (s, null), (s with { PaymentIntentReference = null }, null),
            (s with { PaymentStatus = "paid" }, pi), (s with { PaymentStatus = "" }, pi),
            (s with { SessionReference = "different" }, pi), (s with { IsLiveMode = true }, pi),
            (s, pi with { AmountReceivedMinor = 1 }), (s, pi with { PaymentAttemptId = Guid.NewGuid() }),
            (s, pi with { CurrencyCode = "USD" }), (s, Intent(a, "processing")),
            (s, Intent(a, "requires_payment_method"))
        ];
        foreach (var (session, intent) in cases)
        {
            InventoryReservationPolicy.ScheduleUnsettled(a, session, intent, Now);
            Assert.True(PaymentAttemptStatuses.ProtectsReservation(a.Status));
        }
        Assert.Equal(PaymentAttemptStatuses.NeedsReview, a.Status);
    }

    private sealed class FixedClock : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => new(Now);
    }

    private sealed class UnavailableGateway : IPaymentGateway
    {
        public string Provider => "Stripe";
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string reference, CancellationToken token) =>
            throw new PaymentGatewayException("ProviderUnavailable");
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken token) =>
            throw new NotSupportedException();
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string reference, CancellationToken token) =>
            throw new NotSupportedException();
        public VerifiedPaymentWebhook VerifyWebhook(string body, string signature) => throw new NotSupportedException();
    }

    [Fact]
    public async Task TemporaryGatewayFailureSchedulesRetryWithoutRelease()
    {
        await using var db = Memory();
        var a = Attempt();
        a.Order = new Order { UserId = a.UserId };
        db.PaymentAttempts.Add(a);
        await db.SaveChangesAsync();
        var service = new PaymentService(new PaymentRepository(db), new UnavailableGateway(),
            new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, new FixedClock());
        Assert.Equal(0, await service.ReconcilePendingAsync(default));
        Assert.Equal("ProviderUnavailable", a.SafeFailureCategory);
        Assert.Equal(Now, a.LastReconciliationAtUtc);
        Assert.Equal(1, a.ReconciliationAttempts);
        Assert.Equal(PaymentAttemptStatuses.Unknown, a.Status);
        Assert.True(a.NextReconciliationAtUtc > Now);
        Assert.False(await InventoryReservationPolicy.ReleasableOrders(db, true).AnyAsync());
    }
}
