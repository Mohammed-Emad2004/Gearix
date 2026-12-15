using System.Net;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Services;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerPaymentLifecycleTests(Xunit.Abstractions.ITestOutputHelper output)
{
    private const string DatabaseName = "GearixCheckoutIntegrationTest";

    private static OrderCheckoutRepository Reservations(AppDbContext db) =>
        new(db, new PaymentGatewayOptions { SchemaReady = true });

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task TwoExpirationWorkersRestoreOneUnitOnce()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var deadline = SqlTestDatabase.Now.AddHours(1);
            var count = 0;
            async Task Run(AppDbContext db) =>
                Interlocked.Add(ref count, await Reservations(db).ExpireDueOrdersAsync(deadline, default));
            var results = await RunTogetherAsync(Run, Run);
            Assert.All(results, r => Assert.Null(r.Error));
            Assert.Equal(1, count);
            await using var db = await NewDbAsync();
            Assert.Equal(4, (await db.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
            Assert.Equal(OrderStatuses.Expired, (await db.Orders.SingleAsync(o => o.Id == f.OrderId)).Status);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RechecksProtectionWhenAttemptAppearsBetweenScanAndOrderLock()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var hook = new ReleaseInterceptor
            {
                BeforeLock = async () =>
                {
                    await using var concurrent = await NewDbAsync();
                    await new PaymentRepository(concurrent).RegisterFullPaymentAttemptAsync(
                        f.UserId, f.OrderId, "Stripe", new string('A', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default);
                }
            };
            await using var db = await SqlTestDatabase.OpenAsync(hook);
            Assert.Equal(0, await Reservations(db).ExpireDueOrdersAsync(SqlTestDatabase.Now.AddHours(1), default));
            Assert.True(await db.PaymentAttempts.AnyAsync(a => a.OrderId == f.OrderId));
            Assert.Equal(3, (await db.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
            Assert.Equal(OrderStatuses.PendingPayment, (await db.Orders.SingleAsync(o => o.Id == f.OrderId)).Status);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task PaymentQueryFailureAndFailureAfterStockUpdateRollbackCancellation()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            foreach (var failQuery in new[] { true, false })
            {
                await using var db = await SqlTestDatabase.OpenAsync(new ReleaseInterceptor
                    { FailPaymentCheck = failQuery, FailAfterStock = !failQuery });
                await Assert.ThrowsAsync<InjectedReleaseFailure>(() =>
                    Reservations(db).CancelOrderAsync(f.UserId, f.OrderId, SqlTestDatabase.Now, default));
                await using var verify = await NewDbAsync();
                Assert.Equal(3, (await verify.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
                Assert.Equal(OrderStatuses.PendingPayment, (await verify.Orders.SingleAsync(o => o.Id == f.OrderId)).Status);
            }
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SchemaDisabledAndUnverifiedAttemptsBlockBothReleasePaths()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var deadline = SqlTestDatabase.Now.AddHours(1);
            await using var db = await NewDbAsync();
            var unavailable = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = false });
            var blocked = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
                unavailable.CancelOrderAsync(f.UserId, f.OrderId, deadline, default));
            Assert.Equal(HttpStatusCode.ServiceUnavailable, blocked.StatusCode);
            await Assert.ThrowsAsync<OrderCheckoutException>(() => unavailable.ExpireDueOrdersAsync(deadline, default));

            foreach (var status in new[] { "RequiresCustomerAction", "Processing", "Unknown", "NeedsReview", "Failed", "Expired", "Canceled" })
            {
                DateTime? next = status is "Expired" or "Failed" or "Canceled" or "NeedsReview"
                    ? null : SqlTestDatabase.Now.AddHours(1);
                Assert.Equal(1, await db.PaymentAttempts.Where(a => a.Id == f.AttemptId)
                    .ExecuteUpdateAsync(u => u.SetProperty(a => a.Status, status)
                        .SetProperty(a => a.LastReconciliationAtUtc, SqlTestDatabase.Now)
                        .SetProperty(a => a.NextReconciliationAtUtc, next)));
                var repo = Reservations(db);
                var error = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
                    repo.CancelOrderAsync(f.UserId, f.OrderId, deadline, default));
                Assert.Equal(HttpStatusCode.Conflict, error.StatusCode);
                Assert.Equal(0, await repo.ExpireDueOrdersAsync(deadline, default));
                Assert.Equal(3, await db.Products.Where(p => p.Id == f.ProductId).Select(p => p.StockQuantity).SingleAsync());
                Assert.Equal(OrderStatuses.PendingPayment, await db.Orders.Where(o => o.Id == f.OrderId).Select(o => o.Status).SingleAsync());
            }
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CustomerWaitAndVerificationFailureLeaveStockProtected()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            for (var i = 0; i < 15; i++)
            {
                await using var db = await NewDbAsync();
                await new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, f.Session, f.Intent,
                    null, SqlTestDatabase.Now.AddMinutes(i), default);
            }
            await using var check = await NewDbAsync();
            var attempt = await check.PaymentAttempts.AsNoTracking().SingleAsync(a => a.Id == f.AttemptId);
            Assert.Equal(0, attempt.ReconciliationAttempts);
            Assert.Equal(PaymentAttemptStatuses.RequiresCustomerAction, attempt.Status);
            await new PaymentRepository(check).MarkAttemptUnknownAsync(f.AttemptId, "ProviderUnavailable",
                SqlTestDatabase.Now.AddMinutes(16), default);
            var unknown = await check.PaymentAttempts.AsNoTracking().SingleAsync(a => a.Id == f.AttemptId);
            Assert.Equal(1, unknown.ReconciliationAttempts);
            Assert.Equal(PaymentAttemptStatuses.Unknown, unknown.Status);
            Assert.Equal(0, await Reservations(check).ExpireDueOrdersAsync(SqlTestDatabase.Now.AddHours(1), default));
            Assert.Equal(3, (await check.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task OrderLockBlocksCompetingUpdateAndStaleExpirationLosesToCancellation()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            await using var contender = await NewDbAsync();
            var observed = false;
            var probe = new ReleaseInterceptor
            {
                AfterLock = async () =>
                {
                    await using var command = contender.Database.GetDbConnection().CreateCommand();
                    command.CommandText = "SELECT Id FROM dbo.Orders WITH (UPDLOCK,NOWAIT) WHERE Id = @id";
                    command.Parameters.Add(new SqlParameter("@id", f.OrderId));
                    var blocked = await Assert.ThrowsAsync<SqlException>(() => command.ExecuteScalarAsync());
                    Assert.Equal(1222, blocked.Number);
                    observed = true;
                }
            };
            var race = new ReleaseInterceptor
            {
                BeforeLock = async () =>
                {
                    await using var winner = await SqlTestDatabase.OpenAsync(probe);
                    await Reservations(winner).CancelOrderAsync(f.UserId, f.OrderId, SqlTestDatabase.Now, default);
                }
            };
            await using var loser = await SqlTestDatabase.OpenAsync(race);
            Assert.Equal(0, await Reservations(loser).ExpireDueOrdersAsync(SqlTestDatabase.Now.AddHours(1), default));
            Assert.True(observed);
            Assert.Equal(OrderStatuses.Cancelled, (await contender.Orders.SingleAsync(o => o.Id == f.OrderId)).Status);
            Assert.Equal(4, (await contender.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RegistrationAndCancellationHaveOnlyOneWinner()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var result = await RunTogetherAsync(
                db => new PaymentRepository(db).RegisterFullPaymentAttemptAsync(f.UserId, f.OrderId,
                    "Stripe", new string('B', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default),
                db => Reservations(db).CancelOrderAsync(f.UserId, f.OrderId, SqlTestDatabase.Now, default));
            Assert.Single(result, r => r.Error == null);
            await using var verify = await NewDbAsync();
            var order = await verify.Orders.SingleAsync(o => o.Id == f.OrderId);
            var stock = await verify.Products.Where(p => p.Id == f.ProductId).Select(p => p.StockQuantity).SingleAsync();
            var attempts = await verify.PaymentAttempts.CountAsync(a => a.OrderId == f.OrderId);
            if (result[0].Error == null)
            {
                Assert.Equal(HttpStatusCode.Conflict, Assert.IsType<OrderCheckoutException>(result[1].Error).StatusCode);
                Assert.Equal((OrderStatuses.PendingPayment, 3, 1), (order.Status, stock, attempts));
            }
            else
            {
                Assert.Equal(HttpStatusCode.Conflict, Assert.IsType<PaymentServiceException>(result[0].Error).StatusCode);
                Assert.Equal((OrderStatuses.Cancelled, 4, 0), (order.Status, stock, attempts));
            }
            output.WriteLine($"StockEvidence registration race stock={stock} status={order.Status} attempts={attempts}");
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task VerifiedExpiryWithoutIntentReleasesOnlyOnce()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            await using var db = await NewDbAsync();
            var repo = new PaymentRepository(db);
            var a = (await repo.RegisterFullPaymentAttemptAsync(f.UserId, f.OrderId,
                "Stripe", new string('C', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default)).Attempt;
            var open = f.OpenSession() with { PaymentAttemptId = a.Id, PaymentIntentReference = null,
                SessionReference = "cs_test_" + a.Id.ToString("N") };
            await repo.PersistCheckoutSessionAsync(a.Id, open, SqlTestDatabase.Now, default);
            var due = SqlTestDatabase.Now.AddHours(1);
            await repo.ApplyVerifiedProviderStateAsync(a.Id, open with { SessionStatus = "expired" }, null, null, due, default);
            Assert.Equal(1, await Reservations(db).ExpireDueOrdersAsync(due, default));
            Assert.Equal(0, await Reservations(db).ExpireDueOrdersAsync(due, default));
            await using var verify = await NewDbAsync();
            Assert.Equal(4, (await verify.Products.SingleAsync(p => p.Id == f.ProductId)).StockQuantity);
            Assert.Equal(OrderStatuses.Expired, (await verify.Orders.SingleAsync(o => o.Id == f.OrderId)).Status);
        }
        finally { await f.DisposeAsync(output); }
    }

    private sealed class InjectedReleaseFailure : Exception { }

    private sealed class ReleaseInterceptor : Microsoft.EntityFrameworkCore.Diagnostics.DbCommandInterceptor
    {
        public Func<Task>? BeforeLock { get; init; }
        public Func<Task>? AfterLock { get; init; }
        public bool FailPaymentCheck { get; init; }
        public bool FailAfterStock { get; init; }

        public override async ValueTask<Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult<int>> NonQueryExecutingAsync(
            System.Data.Common.DbCommand command, Microsoft.EntityFrameworkCore.Diagnostics.CommandEventData eventData,
            Microsoft.EntityFrameworkCore.Diagnostics.InterceptionResult<int> result, CancellationToken cancellationToken = default)
        {
            if (BeforeLock != null && command.CommandText.Contains("UPDLOCK")) await BeforeLock();
            if (FailPaymentCheck && command.CommandText.Contains("PaymentAttempts")) throw new InjectedReleaseFailure();
            return result;
        }

        public override async ValueTask<int> NonQueryExecutedAsync(System.Data.Common.DbCommand command,
            Microsoft.EntityFrameworkCore.Diagnostics.CommandExecutedEventData eventData, int result,
            CancellationToken cancellationToken = default)
        {
            if (FailAfterStock && command.CommandText.Contains("StockQuantity")) throw new InjectedReleaseFailure();
            if (AfterLock != null && command.CommandText.Contains("UPDLOCK"))
            {
                Assert.Contains("HOLDLOCK", command.CommandText);
                Assert.Equal(System.Data.IsolationLevel.Serializable, command.Transaction!.IsolationLevel);
                await AfterLock();
            }
            return result;
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var success = f.SuccessState();
            var gateway = new TestGateway();
            gateway.AddEvent("success", f.Event("evt_success", "payment_intent.succeeded"));
            gateway.AddEvent("old", f.Event("evt_old", "payment_intent.processing"));
            gateway.Session = success.Session;
            gateway.Intent = success.Intent;
            await f.DeliverWebhookAsync(gateway, "success");
            await f.Service(gateway).ProcessWebhookAsync("{}", "success", default);
            await f.DeliverWebhookAsync(gateway, "old");

            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
            Assert.Equal(2, await verify.PaymentWebhookEvents.CountAsync(x => x.PaymentAttemptId == f.AttemptId && x.ProcessingStatus == PaymentWebhookStatuses.Processed));
            Assert.Equal(PaymentWebhookStatuses.Processed, await verify.PaymentWebhookEvents.Where(x => x.ProviderEventId == f.EventId("evt_success")).Select(x => x.ProcessingStatus).SingleAsync());

            // C1 out-of-order policy: the verified older event is acknowledged as stale —
            // linked to the settled attempt, labelled, and finished on the first claim with
            // no retry loop, no second settlement and no inventory movement.
            var stale = await verify.PaymentWebhookEvents.SingleAsync(x => x.ProviderEventId == f.EventId("evt_old"));
            Assert.Equal(PaymentWebhookStatuses.Processed, stale.ProcessingStatus);
            Assert.Equal("StaleProviderEvent", stale.SafeDiagnosticCode);
            Assert.Equal(f.AttemptId, stale.PaymentAttemptId);
            Assert.Equal(1, stale.ProcessingAttempts);
            Assert.NotNull(stale.ProcessedAtUtc);
            Assert.Null(stale.NextAttemptAtUtc);
            var settled = await verify.PaymentAttempts.SingleAsync(x => x.Id == f.AttemptId);
            Assert.Equal(PaymentAttemptStatuses.Succeeded, settled.Status);
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task OutOfOrderEventWithoutProviderConfirmationNeedsReviewAndNeverRegressesSuccess()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            var gateway = new TestGateway { Session = paid.Session, Intent = paid.Intent };
            gateway.AddEvent("success", f.Event("evt_settle", "payment_intent.succeeded"));
            await f.DeliverWebhookAsync(gateway, "success");

            // The older event's identifiers match the settled attempt, but the authoritative
            // provider state no longer confirms success: identity is proven while the evidence
            // conflicts, so the event is retained for review instead of acknowledged as stale.
            gateway.Session = f.OpenSession();
            gateway.Intent = f.IntentState("processing");
            gateway.AddEvent("conflict", f.Event("evt_stale_conflict", "payment_intent.payment_failed"));
            await f.Service(gateway).ProcessWebhookAsync("{}", "conflict", default);
            var ev = await ProcessWithRealWorkerAsync(gateway, f.EventId("evt_stale_conflict"),
                PaymentWebhookStatuses.NeedsReview);
            Assert.Equal(f.AttemptId, ev.PaymentAttemptId);
            Assert.Equal("ProviderStateMismatch", ev.SafeDiagnosticCode);
            Assert.Equal(1, ev.ProcessingAttempts);

            await using var verify = await NewDbAsync();
            // The confirmed payment is never regressed, duplicated or released.
            Assert.Equal(PaymentAttemptStatuses.Succeeded, await verify.PaymentAttempts
                .Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId)
                .Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
            Assert.Equal(0, gateway.CreateCalls);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview()
    {
        var live = await Fixture.CreateAsync();
        try
        {
            var gateway = new TestGateway();
            gateway.AddEvent("live", live.Event("evt_live", "payment_intent.succeeded", isLive: true));
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() => live.Service(gateway).ProcessWebhookAsync("{}", "live", default));
            Assert.Equal(HttpStatusCode.BadRequest, error.StatusCode);
            await using var db = await NewDbAsync();
            Assert.False(await db.PaymentWebhookEvents.AnyAsync(x => x.ProviderEventId == live.EventId("evt_live")));
        }
        finally { await live.DisposeAsync(output); }

        foreach (var mismatch in new[] { "amount", "currency" })
        {
            var f = await Fixture.CreateAsync();
            try
            {
                var expectedCategory = mismatch == "amount" ? "ProviderAmountMismatch" : "ProviderCurrencyMismatch";
                var state = f.SuccessState();
                f.SetProviderState(state.Session, state.Intent with
                {
                    AmountReceivedMinor = mismatch == "amount" ? state.Intent.AmountReceivedMinor - 1 : state.Intent.AmountReceivedMinor,
                    CurrencyCode = mismatch == "currency" ? "USD" : state.Intent.CurrencyCode
                });
                var gateway = new TestGateway();
                gateway.Session = f.Session;
                gateway.Intent = f.Intent;

                // (1) Service-thrown: the mismatched success event settles nothing. The service
                // moves the correlated attempt and order into review atomically, then surfaces
                // the review exception to its caller instead of swallowing it. The claim itself
                // is left for the worker to finalize.
                gateway.AddEvent("direct", f.Event("evt_direct_" + mismatch, "payment_intent.succeeded"));
                await f.Service(gateway).ProcessWebhookAsync("{}", "direct", default);
                var thrown = await ClaimExpectingReviewAsync(gateway, f.EventId("evt_direct_" + mismatch));
                Assert.Equal(expectedCategory, thrown.SafeCategory);
                Assert.Equal(f.AttemptId, thrown.PaymentAttemptId);
                await using (var directVerify = await NewDbAsync())
                {
                    Assert.Equal(PaymentWebhookStatuses.Processing, await directVerify.PaymentWebhookEvents
                        .Where(x => x.ProviderEventId == f.EventId("evt_direct_" + mismatch))
                        .Select(x => x.ProcessingStatus).SingleAsync());
                    Assert.Equal(PaymentAttemptStatuses.NeedsReview, await directVerify.PaymentAttempts
                        .Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
                    Assert.Equal(PaymentStatuses.RequiresReview, await directVerify.Orders
                        .Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                    Assert.False(await directVerify.PaymentTransactions.AnyAsync(x => x.OrderId == f.OrderId));
                }

                // (2) Worker-caught and finalized: the real PaymentWebhookRetryService catches the
                // review exception, finalizes NeedsReview linked to the proven attempt on the first
                // claim (no retry loop), and leaves the same consistent attempt/order review state.
                gateway.AddEvent("worker", f.Event("evt_worker_" + mismatch, "payment_intent.succeeded"));
                await f.Service(gateway).ProcessWebhookAsync("{}", "worker", default);
                var finalized = await ProcessWithRealWorkerAsync(gateway, f.EventId("evt_worker_" + mismatch),
                    PaymentWebhookStatuses.NeedsReview);
                Assert.Equal(expectedCategory, finalized.SafeDiagnosticCode);
                Assert.Equal(f.AttemptId, finalized.PaymentAttemptId);
                Assert.Equal(1, finalized.ProcessingAttempts);
                Assert.Null(finalized.NextAttemptAtUtc);

                await using var verify = await NewDbAsync();
                Assert.Equal(PaymentAttemptStatuses.NeedsReview, await verify.PaymentAttempts
                    .Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
                Assert.Equal(PaymentStatuses.RequiresReview, await verify.Orders.Where(x => x.Id == f.OrderId)
                    .Select(x => x.PaymentStatus).SingleAsync());
                Assert.NotEqual(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.False(await verify.PaymentTransactions.AnyAsync(x => x.OrderId == f.OrderId));
                Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
                Assert.Equal(0, gateway.CreateCalls);
            }
            finally { await f.DisposeAsync(output); }
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FailedCardInOpenSessionCanBeRetriedAndExpiredCanceledSessionReleasesOnce()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            f.SetProviderState(f.OpenSession(), f.IntentState("requires_payment_method"));
            var gateway = new TestGateway { Session = f.Session, Intent = f.Intent };
            gateway.AddEvent("failed", f.Event("evt_failed", "payment_intent.payment_failed"));
            await f.DeliverWebhookAsync(gateway, "failed");
            await using (var verify = await NewDbAsync())
            {
                Assert.Equal(PaymentAttemptStatuses.RequiresCustomerAction, await verify.PaymentAttempts.Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
                Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
            }

            f.SetProviderState(f.ExpiredSession(), f.IntentState("canceled"));
            gateway.Session = f.Session; gateway.Intent = f.Intent;
            await using (var due = await NewDbAsync())
                await due.PaymentAttempts.Where(x => x.Id == f.AttemptId)
                    .ExecuteUpdateAsync(x => x.SetProperty(a => a.NextReconciliationAtUtc, SqlTestDatabase.Now.AddMinutes(-1)));
            Assert.Equal(1, await f.Service(gateway).ReconcilePendingAsync(default)); // abandoned Checkout Session discovered by reconciliation
            gateway.AddEvent("expired", f.Event("evt_expired", "checkout.session.expired"));
            await f.DeliverWebhookAsync(gateway, "expired");
            await using (var db = await NewDbAsync())
                await db.Orders.Where(x => x.Id == f.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-1)));
            await using (var expiry = await NewDbAsync())
            {
                var repo = new OrderCheckoutRepository(expiry, new PaymentGatewayOptions { SchemaReady = true });
                Assert.True(await repo.ExpireDueOrdersAsync(SqlTestDatabase.Now, default) >= 1);
                Assert.Equal(0, await repo.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
                Assert.Equal(4, await expiry.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
                Assert.Equal(OrderStatuses.Expired, await expiry.Orders.Where(x => x.Id == f.OrderId).Select(x => x.Status).SingleAsync());
            }
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ExpiredSessionWithProcessingIntentKeepsInventoryReserved()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            f.SetProviderState(f.ExpiredSession(), f.IntentState("processing"));
            await using (var db = await NewDbAsync())
                await new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, f.Session, f.Intent, null, SqlTestDatabase.Now, default);
            await using (var setDue = await NewDbAsync())
                await setDue.Orders.Where(x => x.Id == f.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-1)));
            await using (var expire = await NewDbAsync())
            {
                var repo = new OrderCheckoutRepository(expire, new PaymentGatewayOptions { SchemaReady = true });
                Assert.Equal(0, await repo.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
            }
            await using var verify = await NewDbAsync();
            Assert.Equal(PaymentAttemptStatuses.Processing, await verify.PaymentAttempts.Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
            Assert.Equal(OrderStatuses.PendingPayment, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.Status).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ProviderTimeoutRemainsUnknownAndReconciliationNeverCreatesReplacementSession()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var timeoutGateway = new TestGateway { CreateException = new OperationCanceledException() };
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() => f.Service(timeoutGateway)
                .CreateFullPaymentAttemptAsync(f.UserId, f.OrderId, "timeout-key", default));
            Assert.Equal(HttpStatusCode.GatewayTimeout, error.StatusCode);
            Assert.Equal(1, timeoutGateway.CreateCalls);
            PaymentAttempt attempt;
            await using (var db = await NewDbAsync())
            {
                attempt = await db.PaymentAttempts.SingleAsync(x => x.OrderId == f.OrderId);
                Assert.Equal(PaymentAttemptStatuses.Unknown, attempt.Status);
                await db.PaymentAttempts.Where(x => x.Id == attempt.Id)
                    .ExecuteUpdateAsync(x => x.SetProperty(a => a.NextReconciliationAtUtc, SqlTestDatabase.Now.AddMinutes(-1)));
            }

            var recovered = f.OpenSession("pi_recovered_" + Guid.NewGuid().ToString("N")) with { PaymentAttemptId = attempt.Id };
            var recoveryGateway = new TestGateway { CreateSession = recovered, Session = recovered,
                Intent = f.IntentState("processing", recovered.PaymentIntentReference) with { PaymentAttemptId = attempt.Id } };
            var services = new ServiceCollection();
            services.AddScoped<AppDbContext>(_ => SqlTestDatabase.CreateContext());
            services.AddScoped<IPaymentRepository>(sp => new PaymentRepository(sp.GetRequiredService<AppDbContext>(), new PaymentGatewayOptions { SchemaReady = true }));
            services.AddScoped<IPaymentGateway>(_ => recoveryGateway);
            services.AddScoped<IPaymentService>(sp => new PaymentService(sp.GetRequiredService<IPaymentRepository>(),
                sp.GetRequiredService<IPaymentGateway>(), new PaymentGatewayOptions { Enabled = true, SchemaReady = true,
                    SuccessUrl = "http://localhost/success", CancelUrl = "http://localhost/cancel" }, SqlTestDatabase.Clock));
            using var provider = services.BuildServiceProvider();
            await using var scope = provider.CreateAsyncScope();
            Assert.Equal(1, await scope.ServiceProvider.GetRequiredService<IPaymentService>().ReconcilePendingAsync(default));
            Assert.Equal(0, recoveryGateway.CreateCalls);

            await using var verify = await NewDbAsync();
            Assert.Equal(PaymentAttemptStatuses.Unknown, await verify.PaymentAttempts.Where(x => x.Id == attempt.Id).Select(x => x.Status).SingleAsync());
            Assert.Null(await verify.PaymentAttempts.Where(x => x.Id == attempt.Id).Select(x => x.ProviderCheckoutSessionReference).SingleAsync());
            Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Empty(await verify.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());

            // A signed provider event with matching metadata may recover the lost local reference.
            var expiredRecovered = recovered with { SessionStatus = "expired", PaymentStatus = "unpaid" };
            f.SetProviderState(expiredRecovered, f.IntentState("canceled", recovered.PaymentIntentReference) with { PaymentAttemptId = attempt.Id });
            recoveryGateway.Session = expiredRecovered;
            recoveryGateway.Intent = f.Intent;
            recoveryGateway.AddEvent("late-expired", f.Event("evt_late_expired", "checkout.session.expired"));
            await f.DeliverWebhookAsync(recoveryGateway, "late-expired");
            Assert.Equal(0, recoveryGateway.CreateCalls);
            await using var recoveredDb = await NewDbAsync();
            var recoveredAttempt = await recoveredDb.PaymentAttempts.SingleAsync(x => x.Id == attempt.Id);
            Assert.Equal(recovered.SessionReference, recoveredAttempt.ProviderCheckoutSessionReference);
            Assert.Equal(PaymentWebhookStatuses.Processed, await recoveredDb.PaymentWebhookEvents
                .Where(x => x.ProviderEventId == f.EventId("evt_late_expired")).Select(x => x.ProcessingStatus).SingleAsync());

            // Re-delivering the same signed event must not create another inbox event or session.
            await f.DeliverWebhookAsync(recoveryGateway, "late-expired");
            Assert.Equal(0, recoveryGateway.CreateCalls);
            await using var duplicateVerify = await NewDbAsync();
            Assert.Equal(1, await duplicateVerify.PaymentWebhookEvents.CountAsync(x =>
                x.ProviderEventId == f.EventId("evt_late_expired")));
            Assert.Equal(1, await duplicateVerify.PaymentAttempts.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Empty(await duplicateVerify.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
            Assert.Equal(3, await duplicateVerify.Products.Where(x => x.Id == f.ProductId)
                .Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RecoveryRejectsSessionWithConflictingOrderMetadataAndRetainsEventForReview()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var timeoutGateway = new TestGateway { CreateException = new OperationCanceledException() };
            await Assert.ThrowsAsync<PaymentServiceException>(() => f.Service(timeoutGateway)
                .CreateFullPaymentAttemptAsync(f.UserId, f.OrderId, "c2-conflict-key", default));
            PaymentAttempt attempt;
            await using (var read = await NewDbAsync())
                attempt = await read.PaymentAttempts.SingleAsync(x => x.OrderId == f.OrderId);

            var conflictingSession = f.OpenSession("pi_c2_conflict_" + Guid.NewGuid().ToString("N")) with
            {
                SessionReference = "cs_test_c2_conflict_" + Guid.NewGuid().ToString("N"),
                PaymentAttemptId = attempt.Id,
                OrderId = f.OrderId + 100000,
                SessionStatus = "expired",
                PaymentStatus = "unpaid"
            };
            var intent = f.IntentState("canceled", conflictingSession.PaymentIntentReference) with
            {
                PaymentAttemptId = attempt.Id,
                OrderId = f.OrderId
            };
            f.SetProviderState(conflictingSession, intent);
            var gateway = new TestGateway { Session = conflictingSession, Intent = intent };
            gateway.AddEvent("c2-conflict", f.Event("evt_c2_conflict", "checkout.session.expired") with
            {
                PaymentAttemptId = attempt.Id,
                OrderId = f.OrderId
            });

            await DeliverWebhookToReviewAsync(f, gateway, "c2-conflict");

            await using var verify = await NewDbAsync();
            var persistedEvent = await verify.PaymentWebhookEvents.SingleAsync(x =>
                x.ProviderEventId == f.EventId("evt_c2_conflict"));
            Assert.Equal(PaymentWebhookStatuses.NeedsReview, persistedEvent.ProcessingStatus);
            Assert.Null(persistedEvent.PaymentAttemptId);
            var persistedAttempt = await verify.PaymentAttempts.SingleAsync(x => x.Id == attempt.Id);
            Assert.Equal(PaymentAttemptStatuses.Unknown, persistedAttempt.Status);
            Assert.Null(persistedAttempt.ProviderCheckoutSessionReference);
            Assert.Null(persistedAttempt.ProviderPaymentIntentReference);
            Assert.Equal(OrderStatuses.PendingPayment, await verify.Orders.Where(x => x.Id == f.OrderId)
                .Select(x => x.Status).SingleAsync());
            Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId)
                .Select(x => x.PaymentStatus).SingleAsync());
            Assert.Empty(await verify.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId)
                .Select(x => x.StockQuantity).SingleAsync());
            Assert.Equal(0, gateway.CreateCalls);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentSessionReferenceRecoveryIsIdempotentAndRejectsAConflictingReference()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            await using (var reset = await NewDbAsync())
                await reset.PaymentAttempts.Where(x => x.Id == f.AttemptId).ExecuteUpdateAsync(update => update
                    .SetProperty(x => x.ProviderCheckoutSessionReference, (string?)null)
                    .SetProperty(x => x.ProviderPaymentIntentReference, (string?)null)
                    .SetProperty(x => x.Status, PaymentAttemptStatuses.Unknown));

            PaymentAttemptRecord attempt;
            await using (var read = await NewDbAsync())
                attempt = (await new PaymentRepository(read).GetAttemptForReconciliationAsync(f.AttemptId, default))!;
            var recoveredSession = f.OpenSession("pi_c2_original_" + Guid.NewGuid().ToString("N")) with
            {
                SessionReference = "cs_test_c2_original_" + Guid.NewGuid().ToString("N"),
                PaymentAttemptId = f.AttemptId,
                OrderId = f.OrderId,
                ExpectedVersion = attempt.Version
            };

            var concurrent = await RunTogetherAsync(
                db => new PaymentRepository(db).PersistCheckoutSessionAsync(f.AttemptId, recoveredSession,
                    SqlTestDatabase.Now, default),
                db => new PaymentRepository(db).PersistCheckoutSessionAsync(f.AttemptId, recoveredSession,
                    SqlTestDatabase.Now, default));
            Assert.All(concurrent, result => Assert.Null(result.Error));

            await using (var verify = await NewDbAsync())
            {
                var stored = await verify.PaymentAttempts.SingleAsync(x => x.Id == f.AttemptId);
                Assert.Equal(recoveredSession.SessionReference, stored.ProviderCheckoutSessionReference);
                Assert.Equal(recoveredSession.PaymentIntentReference, stored.ProviderPaymentIntentReference);
                Assert.Equal(1, await verify.PaymentAttempts.CountAsync(x => x.OrderId == f.OrderId));
                Assert.Empty(await verify.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
                Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId)
                    .Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId)
                    .Select(x => x.StockQuantity).SingleAsync());
            }

            PaymentAttemptRecord current;
            await using (var read = await NewDbAsync())
                current = (await new PaymentRepository(read).GetAttemptForReconciliationAsync(f.AttemptId, default))!;
            var conflictingSession = recoveredSession with
            {
                SessionReference = "cs_test_c2_conflicting_" + Guid.NewGuid().ToString("N"),
                PaymentIntentReference = "pi_c2_conflicting_" + Guid.NewGuid().ToString("N"),
                ExpectedVersion = current.Version
            };
            await using (var conflictDb = await NewDbAsync())
            {
                var conflict = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                    new PaymentRepository(conflictDb).PersistCheckoutSessionAsync(f.AttemptId,
                        conflictingSession, SqlTestDatabase.Now, default));
                Assert.Equal(HttpStatusCode.Conflict, conflict.StatusCode);
            }

            await using var final = await NewDbAsync();
            Assert.Equal(recoveredSession.SessionReference, await final.PaymentAttempts.Where(x => x.Id == f.AttemptId)
                .Select(x => x.ProviderCheckoutSessionReference).SingleAsync());
            Assert.Empty(await final.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var state = f.SuccessState();
            var results = await RunTogetherAsync(
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, SqlTestDatabase.Now, default),
                db => new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true })
                    .CancelOrderAsync(f.UserId, f.OrderId, SqlTestDatabase.Now, default));
            Assert.Contains(results, r => r.Error is null);
            Assert.Contains(results, r => r.Error is OrderCheckoutException { StatusCode: HttpStatusCode.Conflict });

            // Run a separate independent-connection race against the due-reservation worker.
            var f2 = await Fixture.CreateAsync();
            try
            {
                var state2 = f2.SuccessState();
                await using (var due = await NewDbAsync())
                    await due.Orders.Where(x => x.Id == f2.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-1)));
                var race = await RunTogetherAsync(
                    db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f2.AttemptId, state2.Session, state2.Intent, null, SqlTestDatabase.Now, default),
                    async db => { await new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true }).ExpireDueOrdersAsync(SqlTestDatabase.Now, default); });
                Assert.All(race, r => Assert.Null(r.Error));
                await using var verify2 = await NewDbAsync();
                Assert.Equal(1, await verify2.PaymentTransactions.CountAsync(x => x.OrderId == f2.OrderId));
                Assert.Equal(PaymentStatuses.Paid, await verify2.Orders.Where(x => x.Id == f2.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(3, await verify2.Products.Where(x => x.Id == f2.ProductId).Select(x => x.StockQuantity).SingleAsync());
            }
            finally { await f2.DisposeAsync(output); }

            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var state = f.SuccessState();
            var confirmations = await RunTogetherAsync(
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, SqlTestDatabase.Now, default),
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, SqlTestDatabase.Now, default));
            Assert.All(confirmations, r => Assert.Null(r.Error));
            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task StaleScopeCannotRegressSuccessOrReplaceReferences()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            await using var stale = await NewDbAsync();
            var cached = await stale.PaymentAttempts.SingleAsync(x => x.Id == f.AttemptId);
            var version = cached.RowVersion;
            var paid = f.SuccessState();
            await using var fresh = await NewDbAsync();
            var winner = new PaymentRepository(fresh);
            await winner.ApplyVerifiedProviderStateAsync(f.AttemptId, paid.Session, paid.Intent, null, SqlTestDatabase.Now, default);
            var loser = new PaymentRepository(stale);
            var old = f.OpenSession() with { ExpectedVersion = version };
            await loser.ApplyVerifiedProviderStateAsync(f.AttemptId, old, f.IntentState("processing"), null, SqlTestDatabase.Now, default);
            await loser.MarkAttemptUnknownAsync(f.AttemptId, "Timeout", SqlTestDatabase.Now, default, version);
            await loser.PersistCheckoutSessionAsync(f.AttemptId, old, SqlTestDatabase.Now, default);
            await loser.ApplyVerifiedProviderStateAsync(f.AttemptId, paid.Session with { SessionReference = "cs_test_other" },
                paid.Intent, null, SqlTestDatabase.Now, default);
            foreach (var type in new[] { "payment_intent.payment_failed", "checkout.session.expired" })
            {
                var expired = type == "checkout.session.expired";
                var gateway = new TestGateway { Session = expired ? f.ExpiredSession() : f.OpenSession(),
                    Intent = f.IntentState(expired ? "canceled" : "requires_payment_method") };
                gateway.AddEvent(type, f.Event(type, type));
                await f.DeliverWebhookAsync(gateway, type);
            }
            await using var verify = await NewDbAsync();
            var a = await verify.PaymentAttempts.SingleAsync(x => x.Id == f.AttemptId);
            Assert.Equal("Succeeded", a.Status);
            Assert.Equal(paid.Session.SessionReference, a.ProviderCheckoutSessionReference);
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            var h = (await new PaymentRepository(verify).GetHistoryAsync(f.UserId, f.OrderId, default))!;
            Assert.Equal("Paid", h.PaymentStatus);
            Assert.True(h.Settlement!.ProviderPaymentVerified);
            Assert.False(h.Settlement.CanFulfill);
            Assert.False(h.Settlement.SuccessWebhookProcessed);
            Assert.False(h.Settlement.CanInitiatePayment);
            await Assert.ThrowsAsync<PaymentServiceException>(() => winner.RegisterFullPaymentAttemptAsync(
                f.UserId, f.OrderId, "Stripe", new string('A', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default));
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task WebhookRacesReconciliationAndDeliveryIsIdempotent()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            var gateway = new TestGateway { Session = paid.Session, Intent = paid.Intent };
            gateway.AddEvent("signed", f.Event("complete", "checkout.session.completed"));
            PaymentService Service(AppDbContext db) => new(new PaymentRepository(db), gateway,
                new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock);
            var outcomes = await RunTogetherAsync(
                db => Service(db).ReconcileAsync(f.UserId, f.OrderId, f.AttemptId, default),
                db => Service(db).ProcessWebhookAsync("{}", "signed", default));
            Assert.All(outcomes, x => Assert.Null(x.Error));
            await f.DeliverWebhookAsync(gateway, "signed");
            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(t => t.OrderId == f.OrderId));
            var ev = await verify.PaymentWebhookEvents.SingleAsync(x => x.PaymentAttemptId == f.AttemptId);
            Assert.Equal("Processed", ev.ProcessingStatus);
            Assert.Equal(1, ev.ProcessingAttempts);
            var repo = new PaymentRepository(verify);
            var order = await verify.Orders.SingleAsync(o => o.Id == f.OrderId);
            foreach (var status in new[] { "Confirmed", "Processing", "Shipped", "Delivered" })
            {
                if (status == "Confirmed") Assert.Equal(status, order.Status);
                else { order.Status = status; await verify.SaveChangesAsync(); }
                var h = (await repo.GetHistoryAsync(f.UserId, f.OrderId, default))!;
                var decision = h.Settlement!;
                Assert.Equal("Paid", decision.SettlementStatus);
                Assert.True(decision.SuccessWebhookProcessed);
                Assert.True(decision.ProviderPaymentVerified);
                Assert.Equal(status == "Confirmed", decision.CanFulfill);
                Assert.Equal(f.AttemptId, decision.PaymentAttemptId);
                var json = System.Text.Json.JsonSerializer.SerializeToElement(h, System.Text.Json.JsonSerializerOptions.Web);
                Assert.True(json.GetProperty("settlement").GetProperty("providerPaymentVerified").GetBoolean());
            }
            // Existing reversal evidence must not be undone by a replay. No refund operation is invoked.
            order.PaymentStatus = PaymentStatuses.Refunded;
            await verify.SaveChangesAsync();
            await repo.ApplyVerifiedProviderStateAsync(f.AttemptId, paid.Session, paid.Intent, null, SqlTestDatabase.Now, default);
            var after = (await repo.GetHistoryAsync(f.UserId, f.OrderId, default))!;
            Assert.Equal("Refunded", after.PaymentStatus);
            Assert.False(after.Settlement!.CanFulfill);
            Assert.True(after.Settlement.RequiresReview);
            Assert.Single(after.Transactions);
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task AmbiguousEventAndMismatchedReuseCannotSettle()
    {
        var f = await Fixture.CreateAsync();
        var other = await Fixture.CreateAsync();
        try
        {
            var gateway = new TestGateway { Session = f.OpenSession() with { OrderId = other.OrderId }, Intent = f.Intent };
            var ambiguous = f.Event("ambiguous", "payment_intent.succeeded") with { PaymentAttemptId = other.AttemptId };
            gateway.AddEvent("ambiguous", ambiguous);
            await f.Service(gateway).ProcessWebhookAsync("{}", "ambiguous", default);
            // The real worker finalizes the review without guessing ownership: the conflicting
            // attempt identifier keeps the event unlinked while the signature-verified metadata
            // is preserved on the row as correlation evidence for manual triage.
            var ev = await ProcessWithRealWorkerAsync(gateway, ambiguous.ProviderEventId, PaymentWebhookStatuses.NeedsReview);
            Assert.Equal("NeedsReview", ev.ProcessingStatus);
            Assert.Null(ev.PaymentAttemptId);
            Assert.Equal("MetadataAttemptConflict", ev.SafeDiagnosticCode);
            Assert.Equal(other.AttemptId, ev.VerifiedPaymentAttemptId);
            Assert.Equal(f.OrderId, ev.VerifiedOrderId);
            Assert.Equal(f.Session.PaymentIntentReference, ev.VerifiedIntentReference);
            await using var verify = await NewDbAsync();
            Assert.Null((await verify.PaymentWebhookEvents.SingleAsync(e => e.ProviderEventId == ambiguous.ProviderEventId)).PaymentAttemptId);
            var hash = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(
                System.Text.Encoding.UTF8.GetBytes(f.UserId + "\n" + f.OrderId + "\nreuse")));
            await verify.PaymentAttempts.Where(a => a.Id == f.AttemptId)
                .ExecuteUpdateAsync(u => u.SetProperty(a => a.ClientIdempotencyKeyHash, hash));
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() => f.Service(gateway)
                .CreateFullPaymentAttemptAsync(f.UserId, f.OrderId, "reuse", default));
            Assert.Equal(HttpStatusCode.Conflict, error.StatusCode);
            Assert.Equal("NeedsReview", await verify.PaymentAttempts.Where(a => a.Id == f.AttemptId).Select(a => a.Status).SingleAsync());
            Assert.False(await verify.PaymentTransactions.AnyAsync(t => t.OrderId == f.OrderId || t.OrderId == other.OrderId));
        }
        finally { await f.DisposeAsync(output); await other.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConflictingOrderMetadataOnSignedEventIsRejectedAndRetainedAsEvidence()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            var gateway = new TestGateway { Session = paid.Session, Intent = paid.Intent };
            var conflicting = f.Event("evt_order_conflict", "payment_intent.succeeded") with { OrderId = f.OrderId + 1 };
            gateway.AddEvent("conflict", conflicting);
            await f.Service(gateway).ProcessWebhookAsync("{}", "conflict", default);
            var ev = await ProcessWithRealWorkerAsync(gateway, conflicting.ProviderEventId,
                PaymentWebhookStatuses.NeedsReview);
            // Conflicting identifiers are rejected before any association is made: the event
            // stays unlinked while the verified metadata is preserved as evidence only.
            Assert.Null(ev.PaymentAttemptId);
            Assert.Equal("MetadataOrderConflict", ev.SafeDiagnosticCode);
            Assert.Equal(f.OrderId + 1, ev.VerifiedOrderId);
            Assert.Equal(f.AttemptId, ev.VerifiedPaymentAttemptId);
            await using var verify = await NewDbAsync();
            // Nothing settled, nothing released, and no attempt state was guessed from the conflict.
            Assert.False(await verify.PaymentTransactions.AnyAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId)
                .Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal("RequiresCustomerAction", await verify.PaymentAttempts.Where(x => x.Id == f.AttemptId)
                .Select(x => x.Status).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task MissingCorrelationMetadataStillSettlesWhenProviderResourceMatches()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            var gateway = new TestGateway { Session = paid.Session, Intent = paid.Intent };
            var bare = f.Event("evt_bare", "payment_intent.succeeded") with { PaymentAttemptId = null, OrderId = null };
            gateway.AddEvent("bare", bare);
            // Missing metadata is not a conflict: correlation is proven by the retrieved
            // provider resource and the local attempt, so the strict delivery must not throw.
            await f.DeliverWebhookAsync(gateway, "bare");
            await using var verify = await NewDbAsync();
            var ev = await verify.PaymentWebhookEvents.SingleAsync(x => x.ProviderEventId == bare.ProviderEventId);
            Assert.Equal(PaymentWebhookStatuses.Processed, ev.ProcessingStatus);
            Assert.Null(ev.VerifiedPaymentAttemptId);
            Assert.Null(ev.VerifiedOrderId);
            Assert.Equal(f.AttemptId, ev.PaymentAttemptId);
            Assert.Equal(PaymentAttemptStatuses.Succeeded, await verify.PaymentAttempts
                .Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId)
                .Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(output); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task StaleProviderFetchCompletesAfterConcurrentWebhook()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            var gateway = new TestGateway { Session = paid.Session, Intent = paid.Intent };
            gateway.AddEvent("success", f.Event("success", "payment_intent.succeeded"));
            var observed = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            var committed = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            var results = await RunTogetherAsync(async old =>
            {
                var repo = new PaymentRepository(old);
                var before = await repo.GetAttemptForReconciliationAsync(f.AttemptId, default);
                var stale = f.OpenSession() with { ExpectedVersion = before!.Version };
                observed.SetResult();
                await committed.Task.WaitAsync(TimeSpan.FromSeconds(20));
                await repo.ApplyVerifiedProviderStateAsync(f.AttemptId, stale, f.IntentState("processing"),
                    null, SqlTestDatabase.Now.AddMinutes(1), default);
                await repo.MarkAttemptUnknownAsync(f.AttemptId, "Timeout", SqlTestDatabase.Now, default, before.Version);
            }, async current =>
            {
                await observed.Task.WaitAsync(TimeSpan.FromSeconds(20));
                var service = new PaymentService(new PaymentRepository(current), gateway,
                    new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock);
                await service.ProcessWebhookAsync("{}", "success", default);
                await ProcessPersistedWebhookAsync(current, service, gateway, "success");
                committed.SetResult();
            });
            Assert.All(results, result => Assert.Null(result.Error));
            await using var verify = await NewDbAsync();
            var result = (await new PaymentRepository(verify).GetHistoryAsync(f.UserId, f.OrderId, default))!;
            Assert.True(result.Settlement!.CanFulfill);
            Assert.Equal("Paid", result.Settlement.SettlementStatus);
            Assert.Single(result.Transactions);
        }
        finally { await f.DisposeAsync(output); }
    }

    private sealed class FailAfterSave : Microsoft.EntityFrameworkCore.Diagnostics.SaveChangesInterceptor
    {
        public override ValueTask<int> SavedChangesAsync(Microsoft.EntityFrameworkCore.Diagnostics.SaveChangesCompletedEventData eventData,
            int result, CancellationToken token = default) => throw new InjectedReleaseFailure();
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SettlementRollbackAfterSqlFlushLeavesNoPartialWrites()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var paid = f.SuccessState();
            await using var failing = await SqlTestDatabase.OpenAsync(new FailAfterSave());
            await Assert.ThrowsAsync<InjectedReleaseFailure>(() => new PaymentRepository(failing)
                .ApplyVerifiedProviderStateAsync(f.AttemptId, paid.Session, paid.Intent, null, SqlTestDatabase.Now, default));
            await using var verify = await NewDbAsync();
            Assert.Equal("RequiresCustomerAction", await verify.PaymentAttempts.Where(a => a.Id == f.AttemptId).Select(a => a.Status).SingleAsync());
            var order = await verify.Orders.SingleAsync(o => o.Id == f.OrderId);
            Assert.Equal("PendingPayment", order.Status);
            Assert.Equal("Unpaid", order.PaymentStatus);
            Assert.False(await verify.PaymentTransactions.AnyAsync(t => t.OrderId == f.OrderId));
        }
        finally { await f.DisposeAsync(output); }
    }

    private static Task<AppDbContext> NewDbAsync() => SqlTestDatabase.OpenAsync();

    private static async Task<Captured[]> RunTogetherAsync(Func<AppDbContext, Task> a, Func<AppDbContext, Task> b)
    {
        await using var first = await NewDbAsync();
        await using var second = await NewDbAsync();
        var gate = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var ready = 0;
        async Task<Captured> Run(Func<AppDbContext, Task> action, AppDbContext db)
        {
            if (Interlocked.Increment(ref ready) == 2) gate.TrySetResult();
            await gate.Task;
            return await Capture(() => action(db));
        }
        return await Task.WhenAll(Task.Run(() => Run(a, first)), Task.Run(() => Run(b, second)));
    }

    private static async Task<Captured> Capture(Func<Task> action)
    {
        try { await action(); return new(null); } catch (Exception e) { return new(e); }
    }
    private sealed record Captured(Exception? Error);

    private static async Task ProcessPersistedWebhookAsync(AppDbContext db, PaymentService service,
        TestGateway gateway, string signature)
    {
        var providerEventId = gateway.GetEvent(signature).ProviderEventId;
        var row = await db.PaymentWebhookEvents.SingleAsync(x => x.ProviderEventId == providerEventId);
        var now = SqlTestDatabase.Now;
        var claim = await new PaymentRepository(db).ClaimEventAsync(row.Id, now, now.AddSeconds(90), default);
        if (claim is not null) await service.ProcessWebhookEventAsync(claim, default);
    }

    // Mirrors PaymentWebhookRetryService's review finalization for this focused service/repository test.
    private static async Task DeliverWebhookToReviewAsync(Fixture fixture, TestGateway gateway, string signature)
    {
        await fixture.Service(gateway).ProcessWebhookAsync("{}", signature, default);
        await using var db = await NewDbAsync();
        var repository = new PaymentRepository(db);
        var providerEventId = gateway.GetEvent(signature).ProviderEventId;
        var eventId = await db.PaymentWebhookEvents.Where(x => x.ProviderEventId == providerEventId)
            .Select(x => x.Id).SingleAsync();
        var now = SqlTestDatabase.Now;
        var claim = await repository.ClaimEventAsync(eventId, now, now.AddSeconds(90), default);
        Assert.NotNull(claim);
        var service = new PaymentService(repository, gateway,
            new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock);
        var review = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            service.ProcessWebhookEventAsync(claim!, default));
        await repository.CompleteClaimAsync(claim!, PaymentWebhookStatuses.NeedsReview,
            claim!.PaymentAttemptId ?? review.PaymentAttemptId, review.SafeCategory, now, null, default);
    }

    // Claims the persisted event and invokes the service directly, returning the review the
    // service throws. Lets a test distinguish a service-thrown exception (this helper) from a
    // worker-caught one and from the final persisted NeedsReview state (ProcessWithRealWorkerAsync).
    private static async Task<PaymentWebhookReviewException> ClaimExpectingReviewAsync(
        TestGateway gateway, string providerEventId)
    {
        await using var db = await NewDbAsync();
        var row = await db.PaymentWebhookEvents.SingleAsync(x => x.ProviderEventId == providerEventId);
        var now = SqlTestDatabase.Now;
        var claim = await new PaymentRepository(db).ClaimEventAsync(row.Id, now, now.AddSeconds(90), default);
        Assert.NotNull(claim);
        var service = new PaymentService(new PaymentRepository(db), gateway,
            new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock);
        return await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            service.ProcessWebhookEventAsync(claim!, default));
    }

    // Runs the real PaymentWebhookRetryService against the isolated database until the event
    // reaches the expected status, then stops it. This is the production claim -> process ->
    // finalize path, including the worker's review-exception catch and its linking rule.
    private static async Task<PaymentWebhookEvent> ProcessWithRealWorkerAsync(TestGateway gateway,
        string providerEventId, string expectedStatus)
    {
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddSingleton<TimeProvider>(SqlTestDatabase.Clock);
        var metrics = new PaymentLifecycleMetrics();
        services.AddSingleton(metrics);
        services.AddScoped(_ => SqlTestDatabase.CreateContext());
        services.AddScoped<PaymentRepository>();
        services.AddScoped<IPaymentRepository>(sp => sp.GetRequiredService<PaymentRepository>());
        services.AddScoped<IPaymentWebhookInboxRepository>(sp => sp.GetRequiredService<PaymentRepository>());
        services.AddScoped<IPaymentGateway>(_ => gateway);
        services.AddScoped<IPaymentService>(sp => new PaymentService(sp.GetRequiredService<IPaymentRepository>(),
            sp.GetRequiredService<IPaymentGateway>(), new PaymentGatewayOptions { Enabled = true, SchemaReady = true,
                SuccessUrl = "http://localhost/success", CancelUrl = "http://localhost/cancel" }, SqlTestDatabase.Clock));
        var options = new PaymentGatewayOptions
        {
            Enabled = true,
            SchemaReady = true,
            RequestTimeoutSeconds = 3,
            WebhookPollIntervalSeconds = 1,
            WebhookBatchSize = 5,
            WebhookLeaseSeconds = 30
        };
        await using var provider = services.BuildServiceProvider(validateScopes: true);
        var worker = new PaymentWebhookRetryService(provider.GetRequiredService<IServiceScopeFactory>(), options,
            metrics, SqlTestDatabase.Clock, NullLogger<PaymentWebhookRetryService>.Instance);
        await worker.StartAsync(CancellationToken.None);
        try
        {
            var deadline = DateTime.UtcNow.AddSeconds(20);
            while (DateTime.UtcNow < deadline)
            {
                await using var db = await NewDbAsync();
                var ev = await db.PaymentWebhookEvents.AsNoTracking()
                    .SingleOrDefaultAsync(x => x.ProviderEventId == providerEventId);
                if (ev is not null && ev.ProcessingStatus == expectedStatus) return ev;
                await Task.Delay(100);
            }
            Assert.Fail($"Webhook event {providerEventId} did not reach {expectedStatus} within 20 seconds.");
            throw new InvalidOperationException("unreachable");
        }
        finally
        {
            using var stop = new CancellationTokenSource(TimeSpan.FromSeconds(5));
            await worker.StopAsync(stop.Token);
            worker.Dispose();
        }
    }

    private sealed class TestGateway : IPaymentGateway
    {
        private readonly Dictionary<string, VerifiedPaymentWebhook> _events = new(StringComparer.Ordinal);
        public string Provider => "Stripe";
        public GatewayCheckoutSession? Session { get; set; }
        public GatewayPaymentIntent? Intent { get; set; }
        public GatewayCheckoutSession? CreateSession { get; set; }
        public Exception? CreateException { get; set; }
        public int CreateCalls { get; private set; }
        public void AddEvent(string signature, VerifiedPaymentWebhook webhook) => _events.Add(signature, webhook);
        public VerifiedPaymentWebhook GetEvent(string signature) => _events[signature];
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => _events[signature];
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken token)
        {
            CreateCalls++;
            return CreateException is not null ? Task.FromException<GatewayCheckoutSession>(CreateException) : Task.FromResult(CreateSession ?? Session!);
        }
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string reference, CancellationToken token) => Task.FromResult(Session!);
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string reference, CancellationToken token) => Task.FromResult(Intent!);
    }

    private sealed class Fixture
    {
        public required string UserId { get; init; }
        public required int OrderId { get; init; }
        public required int ProductId { get; init; }
        public Guid AttemptId { get; private set; }
        public required int CategoryId { get; init; }
        public GatewayCheckoutSession Session { get; private set; } = null!;
        public GatewayPaymentIntent Intent { get; private set; } = null!;

        public static async Task<Fixture> CreateAsync(bool withAttempt = true)
        {
            var token = Guid.NewGuid().ToString("N");
            var userId = SqlTestDatabase.RunPrefix + "lifecycle-" + token;
            await using var db = await NewDbAsync();
            db.Users.Add(new ApplicationUser { Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
                Email = userId + "@example.invalid", NormalizedEmail = (userId + "@example.invalid").ToUpperInvariant(),
                SecurityStamp = Guid.NewGuid().ToString("N"), ConcurrencyStamp = Guid.NewGuid().ToString("N") });
            var category = new Category { Name = "payment-lifecycle-category-" + token };
            var product = new Product { Name = "payment-lifecycle-product-" + token, Price = 100m, StockQuantity = 3, Category = category };
            var order = new Order { UserId = userId, OrderDate = SqlTestDatabase.Now, Status = OrderStatuses.PendingPayment,
                PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", SubtotalAmount = 100m, TotalAmount = 100m,
                DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m, InventoryReservationExpiresAt = SqlTestDatabase.Now.AddMinutes(30),
                CustomerNameSnapshot = "Synthetic", CustomerEmailSnapshot = userId + "@example.invalid" };
            order.OrderItems.Add(new OrderItem { Product = product, Quantity = 1, Unitprice = 100m, ProductNameSnapshot = product.Name });
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            var fixture = new Fixture { UserId = userId, OrderId = order.Id, ProductId = product.Id, CategoryId = product.CategoryId };
            if (withAttempt)
            {
                var attempt = (await new PaymentRepository(db, new PaymentGatewayOptions { SessionLifetimeMinutes = 31, ResolutionGraceMinutes = 5 })
                    .RegisterFullPaymentAttemptAsync(userId, order.Id, "Stripe", new string('F', 64), "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default)).Attempt;
                fixture.AttemptId = attempt.Id;
                var session = fixture.OpenSession();
                fixture.SetProviderState(session, fixture.IntentState("requires_payment_method"));
                await new PaymentRepository(db).PersistCheckoutSessionAsync(attempt.Id, session, SqlTestDatabase.Now, default);
            }
            return fixture;
        }

        public PaymentService Service(IPaymentGateway gateway) => new(PaymentRepositoryFromEnvironment(), gateway,
            new PaymentGatewayOptions { Enabled = true, SchemaReady = true,
                SuccessUrl = "http://localhost/success", CancelUrl = "http://localhost/cancel" }, SqlTestDatabase.Clock);

        public async Task DeliverWebhookAsync(TestGateway gateway, string signature)
        {
            await Service(gateway).ProcessWebhookAsync("{}", signature, default);
            await using var db = await NewDbAsync();
            var service = new PaymentService(new PaymentRepository(db), gateway,
                new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock);
            await ProcessPersistedWebhookAsync(db, service, gateway, signature);
        }

        private IPaymentRepository PaymentRepositoryFromEnvironment() => new ScopedPaymentRepository();

        private sealed class ScopedPaymentRepository : IPaymentRepository
        {
            private readonly string _connection = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION")!;
            public Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(string userId, int orderId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.RegisterFullPaymentAttemptAsync(userId, orderId, provider, keyHash, requestFingerprint, nowUtc, cancellationToken));
            public Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => Invoke(r => r.GetAttemptAsync(userId, orderId, attemptId, cancellationToken));
            public Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) => Invoke(r => r.GetAttemptForReconciliationAsync(attemptId, cancellationToken));
            public Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken) => Invoke(r => r.FindAttemptForWebhookAsync(attemptId, checkoutSessionReference, paymentIntentReference, cancellationToken));
            public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken) => Invoke(r => r.GetHistoryAsync(userId, orderId, cancellationToken));
            public Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) => Invoke(r => r.GetDueAttemptIdsAsync(nowUtc, limit, cancellationToken));
            public Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.PersistCheckoutSessionAsync(attemptId, session, nowUtc, cancellationToken));
            public Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedVersion = null) => Invoke(r => r.MarkAttemptUnknownAsync(attemptId, safeFailureCategory, nowUtc, cancellationToken, expectedVersion));
            public Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedWebhookVersion = null) => Invoke(r => r.ApplyVerifiedProviderStateAsync(attemptId, session, paymentIntent, webhookProviderEventId, nowUtc, cancellationToken, expectedWebhookVersion));
            public Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.RegisterWebhookEventAsync(webhook, nowUtc, cancellationToken));
            private async Task<T> Invoke<T>(Func<PaymentRepository, Task<T>> action) { await using var db = await NewDbAsync(); return await action(new PaymentRepository(db)); }
            private async Task Invoke(Func<PaymentRepository, Task> action) { await using var db = await NewDbAsync(); await action(new PaymentRepository(db)); }
        }

        public void SetProviderState(GatewayCheckoutSession session, GatewayPaymentIntent intent) { Session = session; Intent = intent; }
        public GatewayCheckoutSession OpenSession(string? pi = null) => new("Stripe", "cs_test_" + AttemptId.ToString("N"), pi ?? "pi_test_" + AttemptId.ToString("N"), null, AttemptId, 10000, "EGP", "open", "unpaid", null, 0, false, SqlTestDatabase.Now.AddMinutes(25), SqlTestDatabase.Now, OrderId, "payment");
        public GatewayCheckoutSession ExpiredSession() => OpenSession() with { SessionStatus = "expired", PaymentStatus = "unpaid" };
        public GatewayPaymentIntent IntentState(string status, string? reference = null) => new("Stripe", reference ?? "pi_test_" + AttemptId.ToString("N"), AttemptId, 10000, status == "succeeded" ? 10000 : 0, "EGP", status, false, SqlTestDatabase.Now, OrderId);
        public (GatewayCheckoutSession Session, GatewayPaymentIntent Intent) SuccessState()
        {
            var s = OpenSession() with { SessionStatus = "complete", PaymentStatus = "paid", PaymentIntentStatus = "succeeded" };
            return (s, IntentState("succeeded", s.PaymentIntentReference));
        }
        public string EventId(string id) => id + "_" + UserId;
        public VerifiedPaymentWebhook Event(string id, string type, bool isLive = false)
        {
            var checkout = type.StartsWith("checkout.");
            var status = type.Split('.').Last() switch
            {
                "payment_failed" => "requires_payment_method", "completed" => "complete", var other => other
            };
            return new("Stripe", EventId(id), type, "2026-09-30.endive", isLive,
                checkout ? Session.SessionReference : Session.PaymentIntentReference,
                checkout ? "checkout.session" : "payment_intent", AttemptId, OrderId, null,
                Session.PaymentIntentReference, 10000, "EGP", status, status == "complete" ? "paid" : "unpaid",
                status == "succeeded" ? 10000 : 0);
        }
        public async ValueTask DisposeAsync(Xunit.Abstractions.ITestOutputHelper log)
        {
            await using var db = await NewDbAsync();
            var final = await db.Products.Where(x => x.Id == ProductId).Select(x => x.StockQuantity).SingleAsync();
            log.WriteLine($"StockEvidence reserved=3 final={final}");
            db.PaymentWebhookEvents.RemoveRange(db.PaymentWebhookEvents.Where(x => x.PaymentAttemptId == AttemptId || x.ProviderEventId.EndsWith("_" + UserId)));
            db.PaymentTransactions.RemoveRange(db.PaymentTransactions.Where(x => x.OrderId == OrderId));
            db.PaymentAttempts.RemoveRange(db.PaymentAttempts.Where(x => x.OrderId == OrderId));
            db.OrderItems.RemoveRange(db.OrderItems.Where(x => x.OrderId == OrderId));
            db.Orders.RemoveRange(db.Orders.Where(x => x.Id == OrderId));
            db.Products.RemoveRange(db.Products.Where(x => x.Id == ProductId));
            await db.SaveChangesAsync();
            db.Categories.RemoveRange(db.Categories.Where(x => x.Id == CategoryId));
            db.Users.RemoveRange(db.Users.Where(x => x.Id == UserId));
            await db.SaveChangesAsync();
        }
    }
}
