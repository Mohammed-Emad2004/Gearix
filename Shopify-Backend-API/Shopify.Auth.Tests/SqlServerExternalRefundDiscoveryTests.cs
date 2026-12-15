using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Shopify.Api.Services;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerExternalRefundDiscoveryTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ExternalRefundWebhookLifecycle_CreatedPendingThenUpdatedSucceeded_ConvergesToOneExternalRecordAndRequiresReview()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000);
        var refundRef = "re_ext_flow_" + fixture.Token;
        var pendingRefund = fixture.Refund(refundRef, 4000, "pending");
        var succeededRefund = fixture.Refund(refundRef, 4000, "succeeded");
        var gateway = new ScriptedGateway(fixture.Evidence);

        // 1. refund.created (pending) without any local PaymentRefundRequest
        gateway.CurrentRefund = pendingRefund;
        gateway.Listed = [pendingRefund];
        gateway.AmountRefunded = 0;
        var ev1Id = await fixture.SeedWebhookEventAsync("evt_1_" + fixture.Token, "refund.created", refundRef);
        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var claim = await new PaymentRepository(db).ClaimEventAsync(ev1Id, SqlTestDatabase.Now, SqlTestDatabase.Now.AddMinutes(2), CancellationToken.None);
            Assert.NotNull(claim);
            var status = await fixture.CreatePaymentService(db, gateway).ProcessWebhookEventAsync(claim!, CancellationToken.None);
            Assert.Equal(PaymentWebhookStatuses.Processed, status);
        }

        await using (var check1 = await SqlTestDatabase.OpenAsync())
        {
            var ext = await check1.ExternalProviderRefunds.SingleAsync(x => x.ProviderRefundReference == refundRef);
            Assert.Equal("pending", ext.ProviderStatus);
            Assert.True(ext.CountsAgainstCapacity);
            Assert.Equal("NeedsReview", ext.ReconciliationStatus);
            var cap = await new RefundRepository(check1).GetCapacityAsync(fixture.OrderId, fixture.ChargeId, CancellationToken.None);
            Assert.Equal(6000, cap.AvailableRefundMinor);
            Assert.False(cap.CanRefund);
            Assert.True(cap.RequiresReview);
        }

        // 2. refund.updated (succeeded) updates existing ExternalProviderRefund cleanly without duplicating
        gateway.CurrentRefund = succeededRefund;
        gateway.Listed = [succeededRefund];
        gateway.AmountRefunded = 4000;
        var ev2Id = await fixture.SeedWebhookEventAsync("evt_2_" + fixture.Token, "refund.updated", refundRef);
        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var claim = await new PaymentRepository(db).ClaimEventAsync(ev2Id, SqlTestDatabase.Now.AddMinutes(1), SqlTestDatabase.Now.AddMinutes(3), CancellationToken.None);
            var status = await fixture.CreatePaymentService(db, gateway).ProcessWebhookEventAsync(claim!, CancellationToken.None);
            Assert.Equal(PaymentWebhookStatuses.Processed, status);
        }

        // 3. Duplicate delivery of same refund.updated event ID returns duplicate at inbox & keeps 1 row
        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var reg = await new PaymentRepository(db).RegisterWebhookEventAsync(
                new VerifiedPaymentWebhook("Stripe", "evt_2_" + fixture.Token, "refund.updated", "2026-11-18.endive",
                    false, refundRef, "refund", null, IntentReference: fixture.Evidence.PaymentIntentReference,
                    Amount: 4000, Currency: "EGP", ObjectStatus: "succeeded"),
                SqlTestDatabase.Now.AddMinutes(2), CancellationToken.None);
            Assert.True(reg.IsDuplicate);
            Assert.True(reg.AlreadyProcessed);
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        var finalExt = await verify.ExternalProviderRefunds.SingleAsync(x => x.ProviderRefundReference == refundRef);
        Assert.Equal("succeeded", finalExt.ProviderStatus);
        Assert.True(finalExt.CountsAgainstCapacity);
        Assert.Equal(PaymentStatuses.RequiresReview, await verify.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
        Assert.Equal(0, await verify.PaymentTransactions.CountAsync(x => x.OrderId == fixture.OrderId && x.Type == PaymentTransactionTypes.Refund));
        Assert.Equal(0, await verify.PaymentRefundRequests.CountAsync(x => x.OrderId == fixture.OrderId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task MultipleExternalRefundsAndCapacityExhaustionTrackCumulativeBalanceAndFailClosed()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000);
        var r1 = fixture.Refund("re_multi_1_" + fixture.Token, 6000, "succeeded");
        var r2 = fixture.Refund("re_multi_2_" + fixture.Token, 4000, "succeeded");
        var r3 = fixture.Refund("re_multi_3_" + fixture.Token, 1000, "succeeded");

        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var repo = new RefundRepository(db);
            Assert.Equal(2, await repo.DiscoverExternalRefundsAsync(fixture.ChargeId, fixture.Evidence, [r1, r2], 10_000, SqlTestDatabase.Now, CancellationToken.None));
            var cap = await repo.GetCapacityAsync(fixture.OrderId, fixture.ChargeId, CancellationToken.None);
            Assert.Equal(0, cap.AvailableRefundMinor);
            Assert.False(cap.CanRefund);
            Assert.True(cap.RequiresReview);

            // Excess third external refund pushes capacity negative without clamping to 0.
            Assert.Equal(1, await repo.DiscoverExternalRefundsAsync(fixture.ChargeId, fixture.Evidence, [r1, r2, r3], 11_000, SqlTestDatabase.Now.AddMinutes(1), CancellationToken.None));
            var overCap = await repo.GetCapacityAsync(fixture.OrderId, fixture.ChargeId, CancellationToken.None);
            Assert.Equal(-1000, overCap.AvailableRefundMinor);
            Assert.False(overCap.CanRefund);
            Assert.True(overCap.RequiresReview);
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentExternalDiscoveryCreatesExactlyOneExternalRecord()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000);
        var ext = fixture.Refund("re_conc_" + fixture.Token, 3000, "succeeded");
        using var barrier = new Barrier(2);

        async Task<int> RunDiscover()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            barrier.SignalAndWait();
            return await new RefundRepository(db).DiscoverExternalRefundsAsync(fixture.ChargeId, fixture.Evidence,
                [ext], 3000, SqlTestDatabase.Now, CancellationToken.None);
        }

        var counts = await Task.WhenAll(Task.Run(RunDiscover), Task.Run(RunDiscover));
        Assert.Equal(1, counts.Sum());
        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(1, await verify.ExternalProviderRefunds.CountAsync(x => x.ProviderRefundReference == ext.RefundReference));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task UnrelatedSyntheticRefundWebhookDoesNotCreateExternalRecordOrAlterOrder()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000);
        var synthetic = new ProviderRefundEvidence("re_cli_" + fixture.Token, "ch_cli_" + fixture.Token, "pi_cli_" + fixture.Token,
            null, 10_000, "EGP", "succeeded", false, SqlTestDatabase.Now, true);
        var gateway = new ScriptedGateway(fixture.Evidence)
        {
            CurrentRefund = synthetic,
            Listed = [synthetic],
            AmountRefunded = 10_000
        };
        var evId = await fixture.SeedWebhookEventAsync("evt_cli_" + fixture.Token, "refund.created", synthetic.RefundReference);

        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var repo = new PaymentRepository(db);
            var claim = await repo.ClaimEventAsync(evId, SqlTestDatabase.Now, SqlTestDatabase.Now.AddMinutes(2), CancellationToken.None);
            await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
                fixture.CreatePaymentService(db, gateway).ProcessWebhookEventAsync(claim!, CancellationToken.None));
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(0, await verify.ExternalProviderRefunds.CountAsync(x => x.OrderId == fixture.OrderId));
        Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ExistingLocalRefundRequestWebhookCompletesInboxAndWritesLedgerTransaction()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000, withApprover: true);
        var req = await fixture.ReserveAndDispatchAsync(2500, "local-req");
        var refundRef = "re_local_" + fixture.Token;
        var gateway = new ScriptedGateway(fixture.Evidence)
        {
            CurrentRefund = fixture.Refund(refundRef, 2500, "succeeded", req.Id.ToString("D")),
            Listed = [fixture.Refund(refundRef, 2500, "succeeded", req.Id.ToString("D"))],
            AmountRefunded = 2500
        };
        var evId = await fixture.SeedWebhookEventAsync("evt_local_" + fixture.Token, "refund.updated", refundRef);

        await using (var db = await SqlTestDatabase.OpenAsync())
        {
            var claim = await new PaymentRepository(db).ClaimEventAsync(evId, SqlTestDatabase.Now, SqlTestDatabase.Now.AddMinutes(2), CancellationToken.None);
            var status = await fixture.CreatePaymentService(db, gateway).ProcessWebhookEventAsync(claim!, CancellationToken.None);
            Assert.Equal(PaymentWebhookStatuses.Processed, status);
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(PaymentWebhookStatuses.Processed, await verify.PaymentWebhookEvents.Where(x => x.Id == evId).Select(x => x.ProcessingStatus).SingleAsync());
        Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.ProviderTransactionReference == refundRef && x.Type == PaymentTransactionTypes.Refund));
        Assert.Equal(0, await verify.ExternalProviderRefunds.CountAsync(x => x.ProviderRefundReference == refundRef));
        Assert.Equal(PaymentStatuses.PartiallyRefunded, await verify.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task PeriodicExternalDiscoveryCursorQueriesPaidAndPartiallyRefundedChargesWithoutSqlTranslationError()
    {
        await using var fixture = await ExternalFixture.CreateAsync(10_000);
        await using var db = await SqlTestDatabase.OpenAsync();
        var repo = new RefundRepository(db);
        var batch = await repo.GetDueExternalDiscoveryChargesAsync(SqlTestDatabase.Now.AddSeconds(-1), Guid.Empty, 10, CancellationToken.None);
        Assert.Contains(batch, x => x.TransactionId == fixture.ChargeId && x.OrderId == fixture.OrderId);
    }

    private sealed class ExternalFixture : IAsyncDisposable
    {
        public string Token { get; } = Guid.NewGuid().ToString("N");
        public string RequesterId => SqlTestDatabase.RunPrefix + "ext-user-" + Token;
        public string? ApproverId { get; private set; }
        public Guid AttemptId { get; } = Guid.NewGuid();
        public Guid ChargeId { get; } = Guid.NewGuid();
        public int OrderId { get; private set; }
        public long AmountMinor { get; private set; }
        public List<Guid> SeededEventIds { get; } = [];
        public OriginalChargeEvidence Evidence => new(ChargeId, OrderId, AttemptId, "Stripe", "pi_" + Token,
            "ch_" + Token, AmountMinor, 0, "EGP", false, true, true, false);

        public static async Task<ExternalFixture> CreateAsync(long amountMinor, bool withApprover = false)
        {
            var f = new ExternalFixture { AmountMinor = amountMinor };
            if (withApprover) f.ApproverId = SqlTestDatabase.RunPrefix + "ext-approver-" + f.Token;
            await using var db = await SqlTestDatabase.OpenAsync();
            db.Users.Add(new ApplicationUser { Id = f.RequesterId, UserName = f.RequesterId, NormalizedUserName = f.RequesterId.ToUpperInvariant() });
            if (f.ApproverId is not null)
                db.Users.Add(new ApplicationUser { Id = f.ApproverId, UserName = f.ApproverId, NormalizedUserName = f.ApproverId.ToUpperInvariant() });
            var order = new Order { UserId = f.RequesterId, OrderDate = SqlTestDatabase.Now, TotalAmount = amountMinor / 100m,
                CurrencyCode = "EGP", PaymentStatus = PaymentStatuses.Paid, Status = OrderStatuses.Confirmed };
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            f.OrderId = order.Id;
            db.PaymentAttempts.Add(new PaymentAttempt { Id = f.AttemptId, OrderId = f.OrderId, UserId = f.RequesterId,
                Provider = "Stripe", AmountMinor = amountMinor, CurrencyCode = "EGP", Status = PaymentAttemptStatuses.Succeeded,
                ClientIdempotencyKeyHash = Hash(f.Token + "client"), RequestFingerprint = "FULL_ORDER_EGP_V1",
                ProviderIdempotencyKey = "ext-fixture-" + f.Token, CreatedAtUtc = SqlTestDatabase.Now, UpdatedAtUtc = SqlTestDatabase.Now });
            db.PaymentTransactions.Add(new PaymentTransaction { Id = f.ChargeId, OrderId = f.OrderId,
                PaymentAttemptId = f.AttemptId, Provider = "Stripe", ProviderTransactionReference = "pi_" + f.Token,
                Type = PaymentTransactionTypes.Charge, Status = PaymentTransactionStatuses.Succeeded,
                AmountMinor = amountMinor, CurrencyCode = "EGP", ProviderTransactionAtUtc = SqlTestDatabase.Now,
                ProviderCreatedAtUtc = SqlTestDatabase.Now, ProviderCollectedAtUtc = SqlTestDatabase.Now,
                VerifiedAtUtc = SqlTestDatabase.Now });
            await db.SaveChangesAsync();
            return f;
        }

        public ProviderRefundEvidence Refund(string refundRef, long amount, string status, string? requestId = null) =>
            new(refundRef, Evidence.ChargeReference, Evidence.PaymentIntentReference, requestId, amount,
                "EGP", status, false, SqlTestDatabase.Now, true);

        public async Task<Guid> SeedWebhookEventAsync(string providerEventId, string eventType, string refundRef)
        {
            var id = Guid.NewGuid();
            SeededEventIds.Add(id);
            await using var db = await SqlTestDatabase.OpenAsync();
            db.PaymentWebhookEvents.Add(new PaymentWebhookEvent
            {
                Id = id, Provider = "Stripe", ProviderEventId = providerEventId, EventType = eventType,
                ProviderObjectReference = refundRef, ReceivedAtUtc = SqlTestDatabase.Now,
                ProcessingStatus = PaymentWebhookStatuses.Received, ProcessingAttempts = 0
            });
            await db.SaveChangesAsync();
            return id;
        }

        public async Task<RefundRequestView> ReserveAndDispatchAsync(long amount, string key)
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            var repo = new RefundRepository(db);
            var cmd = new RefundCreateCommand(OrderId, ChargeId, amount, "CustomerCancellation", "Customer requested refund for this order", key);
            var fp = RefundIdempotencyFingerprint.Request(ChargeId, OrderId, amount, "EGP", cmd.ReasonCategory, cmd.ReasonDetail);
            var reserved = await repo.ReserveAsync(cmd, RequesterId, Hash(Token + key), fp, Evidence, [], 0, SqlTestDatabase.Now, 15, CancellationToken.None);
            var dispatched = await repo.ApproveAndMarkDispatchingAsync(reserved.Request.Id, ApproverId!, SqlTestDatabase.Now.AddSeconds(10),
                Evidence, [], 0, CancellationToken.None);
            return dispatched.Request;
        }

        public PaymentService CreatePaymentService(Infrastructure.Persistence.AppDbContext db, IGatewayRefundReader gateway)
        {
            var paymentRepo = new PaymentRepository(db);
            var handler = new RefundWebhookHandler(new RefundRepository(db), gateway, SqlTestDatabase.Clock);
            return new PaymentService(paymentRepo, new NoOpPaymentGateway(),
                new PaymentGatewayOptions { Enabled = true, SchemaReady = true }, SqlTestDatabase.Clock, null, handler);
        }

        private static string Hash(string text) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text)));

        public async ValueTask DisposeAsync()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            if (SeededEventIds.Count > 0)
                await db.PaymentWebhookEvents.Where(x => SeededEventIds.Contains(x.Id)).ExecuteDeleteAsync();
            var orderIds = await db.Orders.IgnoreQueryFilters().Where(x => x.UserId == RequesterId).Select(x => x.Id).ToListAsync();
            var requestIds = await db.PaymentRefundRequests.Where(x => orderIds.Contains(x.OrderId)).Select(x => x.Id).ToListAsync();
            await db.PaymentRefundTransitions.Where(x => requestIds.Contains(x.RefundRequestId)).ExecuteDeleteAsync();
            await db.ExternalProviderRefunds.Where(x => orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentRefundRequests.Where(x => orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentTransactions.Where(x => orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.PaymentAttempts.IgnoreQueryFilters().Where(x => orderIds.Contains(x.OrderId)).ExecuteDeleteAsync();
            await db.Orders.IgnoreQueryFilters().Where(x => orderIds.Contains(x.Id)).ExecuteDeleteAsync();
            await db.Users.Where(x => x.Id == RequesterId || x.Id == ApproverId).ExecuteDeleteAsync();
        }
    }

    private sealed class ScriptedGateway(OriginalChargeEvidence charge) : IGatewayRefundReader
    {
        public ProviderRefundEvidence CurrentRefund { get; set; } = null!;
        public IReadOnlyList<ProviderRefundEvidence> Listed { get; set; } = [];
        public long AmountRefunded { get; set; }
        public Task VerifyConfiguredAccountAsync(CancellationToken ct) => Task.CompletedTask;
        public Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken ct) => Task.FromResult(charge);
        public Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken ct) => Task.FromResult(CurrentRefund);
        public Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken ct) => Task.FromResult(Listed);
        public Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken ct) => Task.FromResult(AmountRefunded);
    }

    private sealed class NoOpPaymentGateway : IPaymentGateway
    {
        public string Provider => "Stripe";
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new NotSupportedException();
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken ct) => throw new NotSupportedException();
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken ct) => throw new NotSupportedException();
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken ct) => throw new NotSupportedException();
    }
}
