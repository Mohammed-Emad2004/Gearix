using System.Data.Common;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;
using Xunit.Abstractions;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
[Trait("Category", "SqlServerIntegration")]
public sealed class SqlServerPaymentBalanceShadowTests(ITestOutputHelper output)
{
    private static readonly PaymentGatewayOptions Ready = new() { SchemaReady = true };

    [SqlServerFact]
    public Task FullPaymentAgreementKeepsApiAndLedgerUnchanged() => CheckAsync("EGP");

    [SqlServerFact]
    public Task ForeignEvidenceProducesDiagnosticOnly() => CheckAsync("USD");

    private async Task CheckAsync(string currency)
    {
        var owner = SqlTestDatabase.RunPrefix + "shadow-" + Guid.NewGuid().ToString("N");
        var now = DateTime.UtcNow;
        var order = new Order { UserId = owner, OrderDate = now, CurrencyCode = "EGP", TotalAmount = 250,
            InventoryReservationExpiresAt = now.AddMinutes(30) };
        await using var setup = await SqlTestDatabase.OpenAsync();
        setup.Users.Add(new ApplicationUser { Id = owner, UserName = owner, NormalizedUserName = owner.ToUpperInvariant() });
        setup.Orders.Add(order);
        await setup.SaveChangesAsync();
        try
        {
            var log = new ShadowLog();
            var repo = new PaymentRepository(setup, Ready, log);
            // Keep the synthetic attempt invisible to the running worker until cleanup.
            var attempt = new PaymentAttempt
            {
                Id = Guid.NewGuid(), OrderId = order.Id, UserId = owner, Provider = "Stripe",
                AmountMinor = 25000, CurrencyCode = "EGP", CreatedAtUtc = now, UpdatedAtUtc = now,
                NextReconciliationAtUtc = SqlTestDatabase.Now, ClientIdempotencyKeyHash = new string('D', 64),
                RequestFingerprint = "FULL_ORDER_EGP_V1", ProviderIdempotencyKey = Guid.NewGuid().ToString("N")
            };
            setup.PaymentAttempts.Add(attempt);
            await setup.SaveChangesAsync();
            // Local evidence objects only. No provider client is constructed.
            var session = new GatewayCheckoutSession("Stripe", "cs_test_" + attempt.Id.ToString("N"), "pi_" + attempt.Id.ToString("N"),
                null, attempt.Id, 25000, "EGP", "complete", "paid", "succeeded", 25000, false, now.AddMinutes(30), now, order.Id, "payment");
            var intent = new GatewayPaymentIntent("Stripe", session.PaymentIntentReference!, attempt.Id, 25000,
                25000, currency, "succeeded", false, now, order.Id);
            await repo.ApplyVerifiedProviderStateAsync(attempt.Id, session, intent, null, now, default);
            if (currency != "EGP")
            {
                var diagnostic = Assert.Single(log.Events, x => !x.ContainsKey("Path"));
                Assert.Equal("ReferenceMismatch", diagnostic["Reason"]);
                log.Events.Remove(diagnostic);
            }
            var settlement = Assert.Single(log.Events);
            Assert.Equal(PaymentBalanceShadow.Path.Settlement, settlement["Path"]);
            Assert.Equal(currency == "EGP" ? 25000L : 0L, settlement["ProposedPaid"]);

            if (currency != "EGP")
            {
                // New writes reject foreign evidence. Seed a legacy anomaly only in the owned fixture
                // so the original Phase 1B read-side discrepancy remains covered.
                Assert.False(await setup.PaymentTransactions.AnyAsync(t => t.OrderId == order.Id));
                Assert.Equal("NeedsReview", (await setup.PaymentAttempts.AsNoTracking().SingleAsync(a => a.Id == attempt.Id)).Status);
                setup.PaymentTransactions.Add(new PaymentTransaction
                {
                    Id = Guid.NewGuid(), OrderId = order.Id, PaymentAttemptId = attempt.Id,
                    Provider = "Stripe", ProviderTransactionReference = intent.PaymentIntentReference,
                    AmountMinor = 25000, CurrencyCode = currency, VerifiedAtUtc = now, ProviderTransactionAtUtc = now
                });
                await setup.SaveChangesAsync();
            }

            var guard = new SelectOnly();
            await using var read = SqlTestDatabase.CreateContext(guard);
            var before = await State(read, order.Id);
            var legacy = new PaymentRepository(read, Ready);
            var previous = await legacy.GetHistoryAsync(owner, order.Id, default);
            Assert.NotNull(previous);
            Assert.Equal(25000, previous.ConfirmedPaidMinor);
            Assert.Equal(0, previous.RemainingMinor);
            Assert.Equal(currency == "EGP" ? "Paid" : "RequiresReview", previous.PaymentStatus);
            var reader = new PaymentRepository(read, Ready, log);
            Assert.Null(await reader.GetHistoryAsync("unauthorized", order.Id, default));
            Assert.Single(log.Events);
            var result = await reader.GetHistoryAsync(owner, order.Id, default);
            Assert.True(JsonSerializer.Serialize(previous) == JsonSerializer.Serialize(result));
            var history = log.Events.Last();
            Assert.Equal(PaymentBalanceShadow.Path.History, history["Path"]);
            Assert.Equal(currency == "EGP" ? 0L : -25000L, history["PaidDelta"]);
            Assert.Equal(currency == "EGP" ? 0L : 25000L, history["RemainingDelta"]);
            Assert.Equal(currency != "EGP", history["RequiresReview"]);

            var oldOrders = new OrderCheckoutRepository(read, Ready);
            var newOrders = new OrderCheckoutRepository(read, Ready, log);
            Assert.True(JsonSerializer.Serialize(await oldOrders.GetOrderAsync(owner, order.Id, default)) ==
                        JsonSerializer.Serialize(await newOrders.GetOrderAsync(owner, order.Id, default)));
            Assert.True(JsonSerializer.Serialize(await oldOrders.GetOrdersAsync(owner, 1, 20, default)) ==
                        JsonSerializer.Serialize(await newOrders.GetOrdersAsync(owner, 1, 20, default)));
            Assert.Equal(2, log.Events.Count(e => Equals(e["Path"], PaymentBalanceShadow.Path.Summary)));
            Assert.All(log.Events, e =>
            {
                Assert.Contains("Classification", e.Keys);
                var text = string.Join(" ", e.Values);
                Assert.False(text.Contains(owner) || text.Contains(attempt.Id.ToString()));
            });
            var broken = new PaymentRepository(read, Ready, new ShadowLog { Throw = true });
            Assert.True(JsonSerializer.Serialize(previous) ==
                        JsonSerializer.Serialize(await broken.GetHistoryAsync(owner, order.Id, default)));
            var failingQuery = new SelectOnly { FailObservation = true };
            await using var failedRead = SqlTestDatabase.CreateContext(failingQuery);
            var failures = new ShadowLog();
            var resilient = new PaymentRepository(failedRead, Ready, failures);
            var duringFailure = await resilient.GetHistoryAsync(owner, order.Id, default);
            Assert.True(JsonSerializer.Serialize(previous) == JsonSerializer.Serialize(duringFailure));
            Assert.Equal("SnapshotUnavailable", Assert.Single(failures.Events)["Reason"]);
            Assert.Equal(0, failingQuery.Writes);
            Assert.True(before == await State(read, order.Id));
            Assert.Empty(read.ChangeTracker.Entries());
            Assert.Equal(0, guard.Writes);
            output.WriteLine($"ShadowEvidence {currency} history legacy={history["LegacyPaid"]} new={history["ProposedPaid"]} delta={history["PaidDelta"]} review={history["RequiresReview"]} writes={guard.Writes}");
        }
        finally
        {
            await using var cleanup = await SqlTestDatabase.OpenAsync();
            var own = await cleanup.Orders.SingleAsync(o => o.Id == order.Id && o.UserId == owner);
            cleanup.PaymentTransactions.RemoveRange(cleanup.PaymentTransactions.Where(t => t.OrderId == own.Id));
            cleanup.PaymentAttempts.RemoveRange(cleanup.PaymentAttempts.Where(a => a.OrderId == own.Id && a.UserId == owner));
            cleanup.Orders.Remove(own);
            cleanup.Users.Remove(await cleanup.Users.SingleAsync(u => u.Id == owner));
            await cleanup.SaveChangesAsync();
        }
    }

    private static async Task<string> State(AppDbContext db, int id) => JsonSerializer.Serialize(new
    {
        Orders = await db.Orders.AsNoTracking().Where(o => o.Id == id).ToListAsync(),
        Attempts = await db.PaymentAttempts.AsNoTracking().Where(a => a.OrderId == id).ToListAsync(),
        Entries = await db.PaymentTransactions.AsNoTracking().Where(t => t.OrderId == id).ToListAsync()
    });

    [SqlServerFact]
    public async Task ExistingOrderHistoryReadOnlySurvey()
    {
        var guard = new SelectOnly();
        var connection = SqlTestDatabase.ValidateConnection(Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION"));
        await using var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlServer(connection).AddInterceptors(guard).Options);
        await db.Database.OpenConnectionAsync();
        await using var check = db.Database.GetDbConnection().CreateCommand();
        check.CommandText = "SELECT DB_NAME() WHERE SERVERPROPERTY('MachineName')=HOST_NAME() AND DATABASEPROPERTYEX(DB_NAME(),'Status')='ONLINE'";
        Assert.Equal(SqlTestDatabase.Name, await check.ExecuteScalarAsync());
        var orders = await db.Orders.AsNoTracking().Where(o => !o.UserId.StartsWith(SqlTestDatabase.RunPrefix))
            .Select(o => new { o.Id, o.UserId, o.CurrencyCode }).ToListAsync();
        var log = new ShadowLog();
        var repo = new PaymentRepository(db, Ready, log);
        foreach (var o in orders.Where(o => o.CurrencyCode != null))
        {
            var result = await repo.GetHistoryAsync(o.UserId, o.Id, default);
            output.WriteLine($"ShadowEvidence order={o.Id} settlement={result?.Settlement?.SettlementStatus} verified={result?.Settlement?.ProviderPaymentVerified} webhook={result?.Settlement?.SuccessWebhookProcessed} fulfill={result?.Settlement?.CanFulfill}");
        }
        Assert.Equal(orders.Count(o => o.CurrencyCode != null), log.Events.Count);
        foreach (var e in log.Events)
            output.WriteLine($"ShadowEvidence order={e["OrderId"]} reason={e["Reason"]} paidDelta={e.GetValueOrDefault("PaidDelta")} remainingDelta={e.GetValueOrDefault("RemainingDelta")} review={e.GetValueOrDefault("RequiresReview")}");
        Assert.Equal(0, guard.Writes);
        Assert.Empty(db.ChangeTracker.Entries());
    }

    private sealed class SelectOnly : DbCommandInterceptor
    {
        public int Writes { get; private set; }
        public bool FailObservation { get; init; }
        private void Reject()
        {
            Writes++;
            throw new InvalidOperationException("Unexpected write in read-only test.");
        }

        public override ValueTask<InterceptionResult<int>> NonQueryExecutingAsync(DbCommand command,
            CommandEventData data, InterceptionResult<int> result, CancellationToken token = default)
        {
            Reject();
            return ValueTask.FromResult(result);
        }

        public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(DbCommand command,
            CommandEventData data, InterceptionResult<DbDataReader> result, CancellationToken token = default)
        {
            if (!command.CommandText.TrimStart().StartsWith("SELECT", StringComparison.OrdinalIgnoreCase)) Reject();
            if (FailObservation && command.CommandText.Contains("SafeFailureCategory") && command.CommandText.Contains("RelatedTransactionId"))
                throw new InvalidOperationException("Simulated shadow projection failure.");
            return ValueTask.FromResult(result);
        }
    }
}
