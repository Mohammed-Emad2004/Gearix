using System.Data;
using System.Reflection;
using System.Security.Cryptography;
using System.Text;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerRefundFoundationTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task C6_ParallelReservationsCannotExceedCapturedCharge()
    {
        await using var fixture = await RefundFixture.CreateAsync();
        using var barrier = new Barrier(2);
        async Task<RefundRequestRegistration?> Reserve(int amount, int attempt)
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            barrier.SignalAndWait();
            try
            {
                var service = new RefundRepository(db);
                var command = fixture.Command(amount, $"parallel-{attempt}");
                return await service.ReserveAsync(command, fixture.RequesterId, fixture.KeyHash($"parallel-{attempt}"),
                    fixture.Fingerprint(command), fixture.Evidence, [], 0, SqlTestDatabase.Now,
                    15, CancellationToken.None);
            }
            catch (InvalidOperationException) { return null; }
        }

        var results = await Task.WhenAll(Task.Run(() => Reserve(7000, 1)), Task.Run(() => Reserve(7000, 2)));
        Assert.Single(results, x => x is not null);
        await using var verify = await SqlTestDatabase.OpenAsync();
        var reserved = await verify.PaymentRefundRequests.Where(x => x.OriginalTransactionId == fixture.ChargeId)
            .SumAsync(x => (long?)x.AmountMinor) ?? 0;
        Assert.InRange(reserved, 1, fixture.AmountMinor);
        Assert.Equal(1, await verify.PaymentRefundRequests.CountAsync(x => x.OriginalTransactionId == fixture.ChargeId && x.Status == RefundRequestStatuses.Reserved));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SqlServerRollbackLeavesNoRefundLedgerOrPartialState()
    {
        await using var fixture = await RefundFixture.CreateAsync(withApprover: true);
        RefundRequestRegistration registration;
        await using (var seed = await SqlTestDatabase.OpenAsync())
        {
            var command = fixture.Command(2500, "rollback");
            registration = await new RefundRepository(seed).ReserveAsync(command, fixture.RequesterId,
                fixture.KeyHash("rollback"), fixture.Fingerprint(command), fixture.Evidence, [], 0,
                SqlTestDatabase.Now, 15, CancellationToken.None);
        }
        await using (var approve = await SqlTestDatabase.OpenAsync())
        {
            await new RefundRepository(approve).ApproveAndMarkDispatchingAsync(registration.Request.Id,
                fixture.ApproverId!, SqlTestDatabase.Now.AddMinutes(1), fixture.Evidence, [], 0, CancellationToken.None);
        }
        int transitionsBeforeFailure;
        await using (var before = await SqlTestDatabase.OpenAsync())
            transitionsBeforeFailure = await before.PaymentRefundTransitions.CountAsync(x => x.RefundRequestId == registration.Request.Id);

        var failSecondSave = new FailOnNthSaveChangesInterceptor(2);
        await using (var failing = await SqlTestDatabase.OpenAsync(failSecondSave))
        {
            var refund = new ProviderRefundEvidence("re_" + fixture.Token, fixture.Evidence.ChargeReference,
                fixture.Evidence.PaymentIntentReference, registration.Request.Id.ToString("D"), 2500,
                "EGP", "succeeded", false, SqlTestDatabase.Now, true);
            await Assert.ThrowsAsync<InjectedSaveFailure>(() => new RefundRepository(failing).ApplyProviderStateAsync(
                registration.Request.Id, refund, SqlTestDatabase.Now.AddMinutes(2), "ProviderPoll", CancellationToken.None));
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(0, await verify.PaymentTransactions.CountAsync(x => x.ProviderTransactionReference == "re_" + fixture.Token));
        Assert.Equal(RefundRequestStatuses.Dispatching, await verify.PaymentRefundRequests.Where(x => x.Id == registration.Request.Id).Select(x => x.Status).SingleAsync());
        Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
        Assert.Equal(transitionsBeforeFailure, await verify.PaymentRefundTransitions.CountAsync(x => x.RefundRequestId == registration.Request.Id));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RefundTransitionsUsePersistedAndPendingLocalMaximums()
    {
        await using var fixture = await RefundFixture.CreateAsync(withApprover: true);
        var request = await fixture.ReserveAsync(2500, "transition-order");
        await using (var approve = await SqlTestDatabase.OpenAsync())
            await new RefundRepository(approve).ApproveAndMarkDispatchingAsync(request.Id, fixture.ApproverId!,
                SqlTestDatabase.Now.AddMinutes(1), fixture.Evidence, [], 0, CancellationToken.None);

        await using (var pending = await SqlTestDatabase.OpenAsync())
        {
            var repository = new RefundRepository(pending);
            var addTransition = typeof(RefundRepository).GetMethod("AddTransition", BindingFlags.Instance | BindingFlags.NonPublic);
            Assert.NotNull(addTransition);
            addTransition!.Invoke(repository, [request.Id, RefundRequestStatuses.Dispatching, RefundRequestStatuses.Pending,
                "Test", null, "SequenceTest", "FirstLocal", null, SqlTestDatabase.Now.AddMinutes(2), null]);
            addTransition.Invoke(repository, [request.Id, RefundRequestStatuses.Pending, RefundRequestStatuses.Unknown,
                "Test", null, "SequenceTest", "SecondLocal", null, SqlTestDatabase.Now.AddMinutes(3), null]);
            await pending.SaveChangesAsync();
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        var transitions = await verify.PaymentRefundTransitions.AsNoTracking()
            .Where(x => x.RefundRequestId == request.Id).OrderBy(x => x.SequenceNumber)
            .Select(x => x.SequenceNumber).ToListAsync();
        Assert.Equal(new[] { 1, 2, 3, 4 }, transitions);
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RefundTransitionSequenceOverflowRollsBackTheStateChange()
    {
        await using var fixture = await RefundFixture.CreateAsync(withApprover: true);
        var request = await fixture.ReserveAsync(2500, "transition-overflow");
        await using (var seed = await SqlTestDatabase.OpenAsync())
        {
            seed.PaymentRefundTransitions.Add(new PaymentRefundTransition
            {
                Id = Guid.NewGuid(), RefundRequestId = request.Id, SequenceNumber = int.MaxValue,
                FromStatus = RefundRequestStatuses.Reserved, ToStatus = RefundRequestStatuses.NeedsReview,
                ActorType = "Test", TriggerSource = "OverflowTest", SafeReasonCode = "SequenceOverflow",
                CorrelationId = Guid.NewGuid().ToString("N"), CreatedAtUtc = SqlTestDatabase.Now
            });
            await seed.SaveChangesAsync();
        }

        await using (var approve = await SqlTestDatabase.OpenAsync())
            await Assert.ThrowsAsync<OverflowException>(() => new RefundRepository(approve).ApproveAndMarkDispatchingAsync(
                request.Id, fixture.ApproverId!, SqlTestDatabase.Now.AddMinutes(1), fixture.Evidence, [], 0, CancellationToken.None));

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(RefundRequestStatuses.Reserved,
            await verify.PaymentRefundRequests.Where(x => x.Id == request.Id).Select(x => x.Status).SingleAsync());
        Assert.Null(await verify.PaymentRefundRequests.Where(x => x.Id == request.Id).Select(x => x.ApprovedByUserId).SingleAsync());
        Assert.Equal(2, await verify.PaymentRefundTransitions.CountAsync(x => x.RefundRequestId == request.Id));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentDuplicateSuccessKeepsRefundTransitionSequencesUnique()
    {
        await using var fixture = await RefundFixture.CreateAsync(withApprover: true);
        var request = await fixture.ReserveAsync(2500, "concurrent-transition");
        await using (var approve = await SqlTestDatabase.OpenAsync())
            await new RefundRepository(approve).ApproveAndMarkDispatchingAsync(request.Id, fixture.ApproverId!,
                SqlTestDatabase.Now.AddMinutes(1), fixture.Evidence, [], 0, CancellationToken.None);
        var evidence = new ProviderRefundEvidence("re_" + fixture.Token, fixture.Evidence.ChargeReference,
            fixture.Evidence.PaymentIntentReference, request.Id.ToString("D"), 2500,
            "EGP", "succeeded", false, SqlTestDatabase.Now, true);
        using var barrier = new Barrier(2);
        async Task Apply()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            barrier.SignalAndWait();
            await new RefundRepository(db).ApplyProviderStateAsync(request.Id, evidence,
                SqlTestDatabase.Now.AddMinutes(2), "ConcurrentDuplicate", CancellationToken.None);
        }

        await Task.WhenAll(Task.Run(Apply), Task.Run(Apply));
        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(new[] { 1, 2, 3 }, await verify.PaymentRefundTransitions.AsNoTracking()
            .Where(x => x.RefundRequestId == request.Id).OrderBy(x => x.SequenceNumber)
            .Select(x => x.SequenceNumber).ToArrayAsync());
        Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.ProviderTransactionReference == evidence.RefundReference));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CorrelatedDuplicateSuccessCreatesExactlyOneRefundLedgerRow()
    {
        await using var fixture = await RefundFixture.CreateAsync(withApprover: true);
        var request = await fixture.ReserveAsync(2500, "dedup");
        await using (var approve = await SqlTestDatabase.OpenAsync())
            await new RefundRepository(approve).ApproveAndMarkDispatchingAsync(request.Id, fixture.ApproverId!,
                SqlTestDatabase.Now.AddMinutes(1), fixture.Evidence, [], 0, CancellationToken.None);
        var evidence = new ProviderRefundEvidence("re_" + fixture.Token, fixture.Evidence.ChargeReference,
            fixture.Evidence.PaymentIntentReference, request.Id.ToString("D"), 2500,
            "EGP", "succeeded", false, SqlTestDatabase.Now, true);
        await using (var first = await SqlTestDatabase.OpenAsync())
            await new RefundRepository(first).ApplyProviderStateAsync(request.Id, evidence,
                SqlTestDatabase.Now.AddMinutes(2), "ProviderPoll", CancellationToken.None);
        await using (var duplicate = await SqlTestDatabase.OpenAsync())
            await new RefundRepository(duplicate).ApplyProviderStateAsync(request.Id, evidence,
                SqlTestDatabase.Now.AddMinutes(3), "DuplicateWebhook", CancellationToken.None);

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.ProviderTransactionReference == evidence.RefundReference));
        Assert.Equal(RefundRequestStatuses.Succeeded,
            await verify.PaymentRefundRequests.Where(x => x.Id == request.Id).Select(x => x.Status).SingleAsync());
        Assert.Equal(PaymentStatuses.PartiallyRefunded,
            await verify.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task UncorrelatedExternalRefundIsPersistedAndLatchesFinancialReview()
    {
        await using var fixture = await RefundFixture.CreateAsync();
        var external = new ProviderRefundEvidence("re_external_" + fixture.Token, fixture.Evidence.ChargeReference,
            fixture.Evidence.PaymentIntentReference, null, 1500, "EGP", "succeeded", false, SqlTestDatabase.Now, true);
        await using var db = await SqlTestDatabase.OpenAsync();
        var repository = new RefundRepository(db);
        Assert.Equal(1, await repository.DiscoverExternalRefundsAsync(fixture.ChargeId, fixture.Evidence,
            [external], 1500, SqlTestDatabase.Now, CancellationToken.None));
        Assert.Equal(0, await repository.DiscoverExternalRefundsAsync(fixture.ChargeId, fixture.Evidence,
            [external], 1500, SqlTestDatabase.Now.AddMinutes(1), CancellationToken.None));
        Assert.Equal(1, await db.ExternalProviderRefunds.CountAsync(x => x.ProviderRefundReference == external.RefundReference));
        Assert.Equal(PaymentStatuses.RequiresReview,
            await db.Orders.Where(x => x.Id == fixture.OrderId).Select(x => x.PaymentStatus).SingleAsync());
        Assert.Equal(0, await db.PaymentTransactions.CountAsync(x => x.ProviderTransactionReference == external.RefundReference));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RefundResultAndExternalLinkMustMatchFullTransactionIdentity()
    {
        await using var fixture = await RefundFixture.CreateAsync();
        var secondAttemptId = Guid.NewGuid();
        var secondChargeId = Guid.NewGuid();
        await using (var seed = await SqlTestDatabase.OpenAsync())
        {
            seed.PaymentAttempts.Add(new PaymentAttempt
            {
                Id = secondAttemptId, OrderId = fixture.OrderId, UserId = fixture.RequesterId,
                Provider = "Stripe", AmountMinor = fixture.AmountMinor, CurrencyCode = "EGP",
                Status = PaymentAttemptStatuses.Succeeded, ClientIdempotencyKeyHash = fixture.ClientHash("other-client"),
                RequestFingerprint = "FULL_ORDER_EGP_V1", ProviderIdempotencyKey = "other-" + fixture.Token,
                CreatedAtUtc = SqlTestDatabase.Now, UpdatedAtUtc = SqlTestDatabase.Now
            });
            seed.PaymentTransactions.Add(new PaymentTransaction
            {
                Id = secondChargeId, OrderId = fixture.OrderId, PaymentAttemptId = secondAttemptId,
                Provider = "Stripe", ProviderTransactionReference = "pi_other_" + fixture.Token,
                ProviderChargeReference = "ch_other_" + fixture.Token, Type = PaymentTransactionTypes.Charge,
                Status = PaymentTransactionStatuses.Succeeded, AmountMinor = fixture.AmountMinor,
                CurrencyCode = "EGP", ProviderTransactionAtUtc = SqlTestDatabase.Now,
                ProviderCreatedAtUtc = SqlTestDatabase.Now, ProviderCollectedAtUtc = SqlTestDatabase.Now,
                VerifiedAtUtc = SqlTestDatabase.Now
            });
            await seed.SaveChangesAsync();
        }

        var request = await fixture.ReserveAsync(2500, "composite-result-fk");
        await using (var badResult = await SqlTestDatabase.OpenAsync())
        {
            var row = await badResult.PaymentRefundRequests.SingleAsync(x => x.Id == request.Id);
            row.ResultTransactionId = secondChargeId;
            await Assert.ThrowsAsync<DbUpdateException>(() => badResult.SaveChangesAsync());
        }

        await using (var badExternalLink = await SqlTestDatabase.OpenAsync())
        {
            badExternalLink.ExternalProviderRefunds.Add(new ExternalProviderRefund
            {
                Id = Guid.NewGuid(), OriginalTransactionId = fixture.ChargeId, OrderId = fixture.OrderId,
                PaymentAttemptId = fixture.AttemptId, Provider = "Stripe", ProviderChargeReference = fixture.Evidence.ChargeReference,
                ProviderRefundReference = "re_link_" + fixture.Token, AmountMinor = 1000, CurrencyCode = "EGP",
                ProviderStatus = "succeeded", CountsAgainstCapacity = false, ReconciliationStatus = "LedgerRecorded",
                LinkedTransactionId = secondChargeId, DiscoveredAtUtc = SqlTestDatabase.Now, UpdatedAtUtc = SqlTestDatabase.Now
            });
            await Assert.ThrowsAsync<DbUpdateException>(() => badExternalLink.SaveChangesAsync());
        }
    }

    private sealed class RefundFixture : IAsyncDisposable
    {
        public string Token { get; } = Guid.NewGuid().ToString("N");
        public string RequesterId => SqlTestDatabase.RunPrefix + "refund-user-" + Token;
        public string? ApproverId { get; private set; }
        public Guid AttemptId { get; } = Guid.NewGuid();
        public Guid ChargeId { get; } = Guid.NewGuid();
        public int OrderId { get; private set; }
        public long AmountMinor => 10000;
        public OriginalChargeEvidence Evidence => new(ChargeId, OrderId, AttemptId, "Stripe", "pi_" + Token,
            "ch_" + Token, AmountMinor, 0, "EGP", false, true, true, false);

        public static async Task<RefundFixture> CreateAsync(bool withApprover = false)
        {
            var f = new RefundFixture();
            if (withApprover) f.ApproverId = SqlTestDatabase.RunPrefix + "refund-approver-" + f.Token;
            await using var db = await SqlTestDatabase.OpenAsync();
            db.Users.Add(new ApplicationUser { Id = f.RequesterId, UserName = f.RequesterId, NormalizedUserName = f.RequesterId.ToUpperInvariant() });
            if (f.ApproverId is not null)
                db.Users.Add(new ApplicationUser { Id = f.ApproverId, UserName = f.ApproverId, NormalizedUserName = f.ApproverId.ToUpperInvariant() });
            var order = new Order { UserId = f.RequesterId, OrderDate = SqlTestDatabase.Now, TotalAmount = 100m,
                CurrencyCode = "EGP", PaymentStatus = PaymentStatuses.Paid, Status = OrderStatuses.Confirmed };
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            f.OrderId = order.Id;
            db.PaymentAttempts.Add(new PaymentAttempt { Id = f.AttemptId, OrderId = f.OrderId, UserId = f.RequesterId,
                Provider = "Stripe", AmountMinor = f.AmountMinor, CurrencyCode = "EGP", Status = PaymentAttemptStatuses.Succeeded,
                ClientIdempotencyKeyHash = f.Hash("client"), RequestFingerprint = "FULL_ORDER_EGP_V1",
                ProviderIdempotencyKey = "refund-fixture-" + f.Token, CreatedAtUtc = SqlTestDatabase.Now, UpdatedAtUtc = SqlTestDatabase.Now });
            db.PaymentTransactions.Add(new PaymentTransaction { Id = f.ChargeId, OrderId = f.OrderId,
                PaymentAttemptId = f.AttemptId, Provider = "Stripe", ProviderTransactionReference = "pi_" + f.Token,
                Type = PaymentTransactionTypes.Charge, Status = PaymentTransactionStatuses.Succeeded,
                AmountMinor = f.AmountMinor, CurrencyCode = "EGP", ProviderTransactionAtUtc = SqlTestDatabase.Now,
                ProviderCreatedAtUtc = SqlTestDatabase.Now, ProviderCollectedAtUtc = SqlTestDatabase.Now,
                VerifiedAtUtc = SqlTestDatabase.Now });
            await db.SaveChangesAsync();
            return f;
        }

        public RefundCreateCommand Command(long amount, string key) => new(OrderId, ChargeId, amount,
            "CustomerCancellation", "Customer requested refund for this order", key);
        public async Task<RefundRequestView> ReserveAsync(long amount, string key)
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            var command = Command(amount, key);
            return (await new RefundRepository(db).ReserveAsync(command, RequesterId, KeyHash(key),
                Fingerprint(command), Evidence, [], 0, SqlTestDatabase.Now, 15, CancellationToken.None)).Request;
        }
        public string KeyHash(string key) => Hash("key\n" + key);
        public string ClientHash(string key) => Hash("client\n" + key);
        public string Fingerprint(RefundCreateCommand command) => RefundIdempotencyFingerprint.Request(ChargeId,
            OrderId, command.AmountMinor, "EGP", command.ReasonCategory, command.ReasonDetail);
        private string Hash(string text) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(Token + text)));

        public async ValueTask DisposeAsync()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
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

    private sealed class FailOnNthSaveChangesInterceptor(int target) : SaveChangesInterceptor
    {
        private int _count;
        public override ValueTask<int> SavedChangesAsync(SaveChangesCompletedEventData eventData, int result,
            CancellationToken cancellationToken = default) =>
            Interlocked.Increment(ref _count) == target
                ? ValueTask.FromException<int>(new InjectedSaveFailure())
                : ValueTask.FromResult(result);
    }

    private sealed class InjectedSaveFailure : Exception;
}
