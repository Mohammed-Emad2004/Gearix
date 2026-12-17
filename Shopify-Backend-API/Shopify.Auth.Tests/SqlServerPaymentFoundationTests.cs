using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerPaymentFoundationTests
{
    private const string DatabaseName = "GearixCheckoutIntegrationTest";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentSameKeyRequestsPersistOneAttemptWithExactMinorUnits()
    {
        var (userId, orderId) = await CreateOrderAsync(123.45m);
        try
        {
            var barrier = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            async Task<PaymentAttemptRegistration> Run()
            {
                await using var db = await NewDbAsync();
                if (Interlocked.Increment(ref _ready) == 2) barrier.TrySetResult();
                await barrier.Task;
                return await new PaymentRepository(db).RegisterFullPaymentAttemptAsync(userId, orderId, "Stripe",
                    new string('A', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default);
            }
            _ready = 0;
            var a = Task.Run(Run);
            var b = Task.Run(Run);
            var results = await Task.WhenAll(a, b);
            Assert.Equal(results[0].Attempt.Id, results[1].Attempt.Id);
            Assert.Equal(12345L, results[0].Attempt.AmountMinor);
            await using (var db = await NewDbAsync())
            {
                var conflict = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                    new PaymentRepository(db).RegisterFullPaymentAttemptAsync(userId, orderId, "Stripe",
                        new string('A', 64), "DIFFERENT_REQUEST", SqlTestDatabase.Now, default));
                Assert.Equal(System.Net.HttpStatusCode.Conflict, conflict.StatusCode);
                Assert.Null(await new PaymentRepository(db).GetAttemptAsync("different-user", orderId, results[0].Attempt.Id, default));
            }
            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentAttempts.CountAsync(x => x.OrderId == orderId));
        }
        finally { await DeleteOrderAsync(userId, orderId); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FullPaymentIsAllowedForLegacySingleAndRejectedForPlanOrders()
    {
        var fixtures = new List<(string UserId, int OrderId)>();
        try
        {
            var legacy = await CreateOrderAsync(123m);
            fixtures.Add(legacy);
            await using (var db = await NewDbAsync())
            {
                var registration = await new PaymentRepository(db).RegisterFullPaymentAttemptAsync(
                    legacy.UserId, legacy.OrderId, "Stripe", new string('L', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default);
                Assert.Equal(12_300L, registration.Attempt.AmountMinor);
            }

            foreach (var mode in new[] { "Split", "Snpl" })
            {
                var fixture = await CreateOrderAsync(123m, mode);
                fixtures.Add(fixture);
                await using var db = await NewDbAsync();
                var exception = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                    new PaymentRepository(db).RegisterFullPaymentAttemptAsync(fixture.UserId, fixture.OrderId,
                        "Stripe", Guid.NewGuid().ToString("N").PadRight(64, 'A')[..64], "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default));
                Assert.Equal(System.Net.HttpStatusCode.Conflict, exception.StatusCode);
                Assert.Equal("payment_plan_installment_required", exception.Code);
                Assert.Empty(await db.PaymentAttempts.Where(x => x.OrderId == fixture.OrderId).ToListAsync());
            }

            var inconsistent = await CreateOrderAsync(123m, "Single");
            fixtures.Add(inconsistent);
            var planId = Guid.NewGuid();
            await using (var db = await NewDbAsync())
            {
                db.PaymentPlans.Add(new PaymentPlan
                {
                    Id = planId, OrderId = inconsistent.OrderId, UserId = inconsistent.UserId,
                    PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 12_300, CurrencyCode = "EGP", InstallmentCount = 2,
                    ExpiresAtUtc = SqlTestDatabase.Now.AddDays(2), CreatedAtUtc = SqlTestDatabase.Now,
                    UpdatedAtUtc = SqlTestDatabase.Now
                });
                await db.SaveChangesAsync();
                var order = await db.Orders.SingleAsync(x => x.Id == inconsistent.OrderId);
                order.PaymentMode = null; // Deliberately inconsistent metadata: the plan pointer still wins.
                order.ActivePaymentPlanId = planId;
                await db.SaveChangesAsync();
                var exception = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                    new PaymentRepository(db).RegisterFullPaymentAttemptAsync(inconsistent.UserId, inconsistent.OrderId,
                        "Stripe", new string('P', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default));
                Assert.Equal(System.Net.HttpStatusCode.Conflict, exception.StatusCode);
                Assert.Equal("payment_plan_installment_required", exception.Code);
                Assert.Empty(await db.PaymentAttempts.Where(x => x.OrderId == inconsistent.OrderId).ToListAsync());
            }
        }
        finally
        {
            foreach (var fixture in fixtures) await DeleteOrderAsync(fixture.UserId, fixture.OrderId);
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ActivePaymentAttemptSerializesAgainstCancellationAndKeepsReservation()
    {
        var (userId, orderId) = await CreateOrderAsync(275m);
        try
        {
            await using (var db = await NewDbAsync())
                await new PaymentRepository(db).RegisterFullPaymentAttemptAsync(userId, orderId, "Stripe",
                    new string('B', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default);
            await using var cancelDb = await NewDbAsync();
            var checkout = new OrderCheckoutRepository(cancelDb, new PaymentGatewayOptions { SchemaReady = true });
            var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
                checkout.CancelOrderAsync(userId, orderId, SqlTestDatabase.Now, default));
            Assert.Equal(System.Net.HttpStatusCode.Conflict, exception.StatusCode);
            await using var verify = await NewDbAsync();
            Assert.Equal(OrderStatuses.PendingPayment, await verify.Orders.Where(x => x.Id == orderId).Select(x => x.Status).SingleAsync());
            Assert.True(await verify.Orders.Where(x => x.Id == orderId)
                .Select(x => x.InventoryReservationExpiresAt > SqlTestDatabase.Now.AddMinutes(34)).SingleAsync());
            Assert.Equal(PaymentAttemptStatuses.Created, await verify.PaymentAttempts.Where(x => x.OrderId == orderId).Select(x => x.Status).SingleAsync());
        }
        finally { await DeleteOrderAsync(userId, orderId); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task VerifiedProviderPaymentIsRecordedOnceAndConfirmsOrderAtomically()
    {
        var (userId, orderId) = await CreateOrderAsync(45000m);
        try
        {
            PaymentAttemptRecord attempt;
            await using (var db = await NewDbAsync())
            {
                var repo = new PaymentRepository(db);
                attempt = (await repo.RegisterFullPaymentAttemptAsync(userId, orderId, "Stripe",
                    new string('C', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default)).Attempt;
                var rowVersionBefore = await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attempt.Id).Select(x => x.RowVersion).SingleAsync();
                await repo.PersistCheckoutSessionAsync(attempt.Id, new GatewayCheckoutSession("Stripe", "cs_test_" + Guid.NewGuid().ToString("N"),
                    "pi_test_" + Guid.NewGuid().ToString("N"), null, attempt.Id, attempt.AmountMinor, "EGP", "open", "unpaid",
                    null, 0, false, SqlTestDatabase.Now.AddMinutes(30), SqlTestDatabase.Now, orderId, "payment"), SqlTestDatabase.Now, default);
                var rowVersionAfter = await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attempt.Id).Select(x => x.RowVersion).SingleAsync();
                Assert.False(rowVersionBefore.SequenceEqual(rowVersionAfter));
                attempt = await repo.GetAttemptForReconciliationAsync(attempt.Id, default) ?? throw new InvalidOperationException("Attempt missing.");
                var webhook = new VerifiedPaymentWebhook("Stripe", "evt_test_" + Guid.NewGuid().ToString("N"),
                    "checkout.session.completed", "2026-09-30.endive", false,
                    attempt.CheckoutSessionReference, "checkout.session", attempt.Id);
                var firstEvent = await repo.RegisterWebhookEventAsync(webhook, SqlTestDatabase.Now, default);
                var duplicateEvent = await repo.RegisterWebhookEventAsync(webhook, SqlTestDatabase.Now, default);
                Assert.False(firstEvent.IsDuplicate);
                Assert.True(duplicateEvent.IsDuplicate);
            }

            var paymentIntent = new GatewayPaymentIntent("Stripe", attempt.PaymentIntentReference!, attempt.Id,
                attempt.AmountMinor, attempt.AmountMinor, "EGP", "succeeded", false, SqlTestDatabase.Now, orderId);
            var session = new GatewayCheckoutSession("Stripe", attempt.CheckoutSessionReference!, attempt.PaymentIntentReference,
                null, attempt.Id, attempt.AmountMinor, "EGP", "complete", "paid", "succeeded", 0, false,
                SqlTestDatabase.Now.AddMinutes(30), SqlTestDatabase.Now, orderId, "payment");
            await using (var db = await NewDbAsync())
                await new PaymentRepository(db).ApplyVerifiedProviderStateAsync(attempt.Id, session, paymentIntent, null, SqlTestDatabase.Now, default);
            await using (var db = await NewDbAsync())
                await new PaymentRepository(db).ApplyVerifiedProviderStateAsync(attempt.Id, session, paymentIntent, null, SqlTestDatabase.Now.AddSeconds(1), default);

            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == orderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == orderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(OrderStatuses.Confirmed, await verify.Orders.Where(x => x.Id == orderId).Select(x => x.Status).SingleAsync());
            var history = await new PaymentRepository(verify).GetHistoryAsync(userId, orderId, default);
            Assert.NotNull(history);
            Assert.Equal(4_500_000L, history!.ConfirmedPaidMinor);
            Assert.Equal(0L, history.RemainingMinor);
        }
        finally { await DeleteOrderAsync(userId, orderId); }
    }

    private static int _ready;

    private static async Task<(string UserId, int OrderId)> CreateOrderAsync(decimal amount, string? paymentMode = null)
    {
        await using var db = await NewDbAsync();
        var token = Guid.NewGuid().ToString("N");
        var userId = SqlTestDatabase.RunPrefix + "foundation-" + token;
        db.Users.Add(new ApplicationUser
        {
            Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
            Email = userId + "@example.invalid", NormalizedEmail = (userId + "@example.invalid").ToUpperInvariant(),
            SecurityStamp = Guid.NewGuid().ToString("N"), ConcurrencyStamp = Guid.NewGuid().ToString("N")
        });
        var order = new Order
        {
            UserId = userId, OrderDate = SqlTestDatabase.Now, Status = OrderStatuses.PendingPayment,
            PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", TotalAmount = amount,
            SubtotalAmount = amount, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
            InventoryReservationExpiresAt = SqlTestDatabase.Now.AddMinutes(30),
            PaymentMode = paymentMode,
            CustomerNameSnapshot = "Synthetic Payment Test", CustomerEmailSnapshot = userId + "@example.invalid"
        };
        db.Orders.Add(order);
        await db.SaveChangesAsync();
        return (userId, order.Id);
    }

    private static async Task DeleteOrderAsync(string userId, int orderId)
    {
        await using var db = await NewDbAsync();
        await db.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
            u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
        await db.PaymentPlanInstallments.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
        await db.PaymentPlans.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
        db.PaymentWebhookEvents.RemoveRange(db.PaymentWebhookEvents.Where(x => x.PaymentAttempt != null && x.PaymentAttempt.OrderId == orderId || db.PaymentAttempts.Any(a => a.OrderId == orderId && a.ProviderCheckoutSessionReference == x.ProviderObjectReference)));
        db.PaymentTransactions.RemoveRange(db.PaymentTransactions.Where(x => x.OrderId == orderId));
        db.PaymentAttempts.RemoveRange(db.PaymentAttempts.Where(x => x.OrderId == orderId));
        db.Orders.RemoveRange(db.Orders.Where(x => x.Id == orderId));
        db.Users.RemoveRange(db.Users.Where(x => x.Id == userId));
        await db.SaveChangesAsync();
    }

    private static Task<AppDbContext> NewDbAsync() => SqlTestDatabase.OpenAsync();
}
