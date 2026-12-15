using System.Net;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Services;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ExternalRefundDiscoveryTests
{
    private static readonly DateTime Now = new(2026, 12, 15, 12, 0, 0, DateTimeKind.Utc);
    private const string ExpectedAccount = "acct_1UijIFKF3Vpirb9i";

    [Fact]
    public async Task ExternalRefundMatchingCapturedChargeWithoutRequestDiscoversExternalRefund()
    {
        var chargeId = Guid.NewGuid();
        var attemptId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 1342, attemptId, 345_000, 100_000);
        var refund = ExternalRefund("re_ext_1", charge, 100_000, "succeeded");
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [refund], 100_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        await handler.ProcessAsync(Claim("refund.created", "re_ext_1"), CancellationToken.None);

        Assert.Equal(1, repo.DiscoverCalls);
        Assert.Single(repo.DiscoveredRefunds);
        Assert.Equal("re_ext_1", repo.DiscoveredRefunds[0].RefundReference);
        Assert.Equal(0, repo.LatchedReviewCalls);
    }

    [Fact]
    public async Task UnrelatedPaymentIntentRemainsUncorrelatedWithoutTouchingAnyOrder()
    {
        var charge = ChargeEvidence(Guid.NewGuid(), 10, Guid.NewGuid(), 50_000, 10_000);
        var refund = ExternalRefund("re_unrel_pi", charge, 10_000, "succeeded") with { PaymentIntentReference = "pi_unrelated_123" };
        var repo = new FakeRefundRepository(charge) { ForceMatch = new("NotFound") };
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_unrel_pi"), CancellationToken.None));

        Assert.Equal("RefundEvidenceUncorrelated", ex.SafeCategory);
        Assert.Equal(0, repo.DiscoverCalls);
        Assert.Equal(0, repo.LatchedReviewCalls);
    }

    [Fact]
    public async Task UnrelatedChargeMismatchLatchesReviewAndRejectsExternalDiscovery()
    {
        var chargeId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 11, Guid.NewGuid(), 50_000, 10_000);
        var refund = ExternalRefund("re_bad_ch", charge, 10_000, "succeeded") with { ChargeReference = "ch_other_999" };
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_bad_ch"), CancellationToken.None));

        Assert.Equal("RefundEvidenceMismatch", ex.SafeCategory);
        Assert.Equal(0, repo.DiscoverCalls);
        Assert.Equal(1, repo.LatchedReviewCalls);
    }

    [Fact]
    public async Task IncorrectOrderMetadataOnProviderIntentOrRefundIsRejectedAndLatched()
    {
        var chargeId = Guid.NewGuid();
        var attemptId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 12, attemptId, 50_000, 10_000);
        var refund = ExternalRefund("re_bad_order_meta", charge, 10_000, "succeeded", orderId: 999);
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_bad_order_meta"), CancellationToken.None));

        Assert.Equal("RefundEvidenceMismatch", ex.SafeCategory);
        Assert.Equal(1, repo.LatchedReviewCalls);
        Assert.Equal(0, repo.DiscoverCalls);
    }

    [Fact]
    public async Task IncorrectAttemptMetadataOnRefundOrChargeIsRejectedAndLatched()
    {
        var chargeId = Guid.NewGuid();
        var attemptId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 13, attemptId, 50_000, 10_000);
        var refund = ExternalRefund("re_bad_att_meta", charge, 10_000, "succeeded", attemptId: Guid.NewGuid());
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_bad_att_meta"), CancellationToken.None));

        Assert.Equal("RefundEvidenceMismatch", ex.SafeCategory);
        Assert.Equal(1, repo.LatchedReviewCalls);
        Assert.Equal(0, repo.DiscoverCalls);

        // Also verify StripeRefundGateway.ResolveCapturedChargeAsync rejects mismatched Charge.Metadata attempt ID.
        var txId = Guid.NewGuid();
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        db.PaymentTransactions.Add(new PaymentTransaction
        {
            Id = txId, OrderId = 13, PaymentAttemptId = attemptId, Provider = "Stripe",
            ProviderTransactionReference = "pi_" + txId.ToString("N"), Type = "Charge", Status = "Succeeded",
            AmountMinor = 50_000, CurrencyCode = "EGP", ProviderTransactionAtUtc = Now
        });
        await db.SaveChangesAsync();
        var stripeGateway = new StripeRefundGateway(db, new StripeSecrets { SecretKey = "sk_test_fixture" },
            new RefundOptions { ExpectedAccountId = ExpectedAccount },
            new StubClientFactory(new ChargeMetadataMismatchHandler(txId, 13, attemptId, Guid.NewGuid())));
        await Assert.ThrowsAsync<InvalidOperationException>(() => stripeGateway.ResolveCapturedChargeAsync(txId, CancellationToken.None));
        await db.DisposeAsync();
    }

    [Theory]
    [InlineData(0L, "EGP")]
    [InlineData(-500L, "EGP")]
    [InlineData(50_001L, "EGP")]
    [InlineData(10_000L, "USD")]
    public async Task AmountOrCurrencyMismatchIsRejectedAndLatchesReview(long badAmount, string badCurrency)
    {
        var chargeId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 14, Guid.NewGuid(), 50_000, 0);
        var refund = ExternalRefund("re_bad_amt_cur", charge, badAmount, "succeeded") with { CurrencyCode = badCurrency };
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [refund], badAmount);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_bad_amt_cur"), CancellationToken.None));

        Assert.Equal("RefundEvidenceMismatch", ex.SafeCategory);
        Assert.Equal(1, repo.LatchedReviewCalls);
        Assert.Equal(0, repo.DiscoverCalls);
    }

    [Fact]
    public async Task ProviderRetrievalFailurePropagatesForRetryWithoutReviewLatch()
    {
        var charge = ChargeEvidence(Guid.NewGuid(), 15, Guid.NewGuid(), 50_000, 10_000);
        var repo = new FakeRefundRepository(charge);
        var gateway = new FakeGateway(charge, [], 0) { ThrowOnGet = new HttpRequestException("Simulated 503") };
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        await Assert.ThrowsAsync<HttpRequestException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_transient"), CancellationToken.None));

        Assert.Equal(0, repo.DiscoverCalls);
        Assert.Equal(0, repo.LatchedReviewCalls);
    }

    [Fact]
    public async Task AmbiguousChargeCorrelationThrowsReviewExceptionWithoutDiscovering()
    {
        var charge = ChargeEvidence(Guid.NewGuid(), 16, Guid.NewGuid(), 50_000, 10_000);
        var refund = ExternalRefund("re_ambig", charge, 10_000, "succeeded");
        var repo = new FakeRefundRepository(charge) { ForceMatch = new("Ambiguous") };
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_ambig"), CancellationToken.None));

        Assert.Equal("RefundCorrelationAmbiguous", ex.SafeCategory);
        Assert.Equal(0, repo.DiscoverCalls);
    }

    [Fact]
    public async Task ExistingLocalRefundRequestCorrelationRemainsUnchanged()
    {
        var chargeId = Guid.NewGuid();
        var requestId = Guid.NewGuid();
        var charge = ChargeEvidence(chargeId, 17, Guid.NewGuid(), 50_000, 10_000);
        var refund = ExternalRefund("re_local_req", charge, 10_000, "succeeded") with { RequestId = requestId.ToString("D") };
        var repo = new FakeRefundRepository(charge) { LocalRequestId = requestId };
        var gateway = new FakeGateway(charge, [refund], 10_000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        await handler.ProcessAsync(Claim("refund.updated", "re_local_req"), CancellationToken.None);

        Assert.Equal(requestId, repo.AppliedRequestId);
        Assert.Equal(0, repo.DiscoverCalls);
    }

    [Fact]
    public async Task SyntheticCliRefundWithoutMatchingLocalChargeRemainsUnlinked()
    {
        var charge = ChargeEvidence(Guid.NewGuid(), 18, Guid.NewGuid(), 50_000, 0);
        var synthetic = new ProviderRefundEvidence("re_cli_synth", "ch_cli_synth", "pi_cli_synth",
            null, 2000, "USD", "succeeded", false, Now, true);
        var repo = new FakeRefundRepository(charge) { ForceMatch = new("NotFound") };
        var gateway = new FakeGateway(charge, [synthetic], 2000);
        var handler = new RefundWebhookHandler(repo, gateway, new FixedClock(Now));

        var ex = await Assert.ThrowsAsync<PaymentWebhookReviewException>(() =>
            handler.ProcessAsync(Claim("refund.created", "re_cli_synth"), CancellationToken.None));

        Assert.Equal("RefundEvidenceUncorrelated", ex.SafeCategory);
        Assert.Equal(0, repo.DiscoverCalls);
        Assert.Equal(0, repo.LatchedReviewCalls);
    }

    [Fact]
    public async Task PeriodicExternalDiscoveryIsBoundedByIntervalAndCursor()
    {
        var c1 = ChargeEvidence(Guid.NewGuid(), 101, Guid.NewGuid(), 10_000, 2000);
        var c2 = ChargeEvidence(Guid.NewGuid(), 102, Guid.NewGuid(), 20_000, 0);
        var r1 = ExternalRefund("re_periodic_1", c1, 2000, "succeeded");
        var repo = new FakeRefundRepository(c1)
        {
            PeriodicCharges =
            [
                new(c1.TransactionId, c1.OrderId, Now.AddMinutes(-20)),
                new(c2.TransactionId, c2.OrderId, Now.AddMinutes(-10))
            ]
        };
        var clock = new MutableClock(Now);
        var options = new RefundOptions
        {
            Enabled = true, SchemaReady = true, ExpectedAccountId = ExpectedAccount,
            ExternalDiscoveryIntervalMinutes = 15, ExternalDiscoveryBatchSize = 2
        };
        var worker = new RefundReconciliationService(new ServiceCollection().BuildServiceProvider().GetRequiredService<IServiceScopeFactory>(),
            options, clock, new PaymentLifecycleMetrics(), NullLogger<RefundReconciliationService>.Instance);
        var gateway = new FakeMultiChargeGateway(
            new Dictionary<Guid, OriginalChargeEvidence> { [c1.TransactionId] = c1, [c2.TransactionId] = c2 },
            new Dictionary<string, IReadOnlyList<ProviderRefundEvidence>> { [c1.ChargeReference] = [r1], [c2.ChargeReference] = [] },
            new Dictionary<string, long> { [c1.ChargeReference] = 2000, [c2.ChargeReference] = 0 });

        var firstCount = await worker.DiscoverExternalForDueChargesAsync(repo, gateway, CancellationToken.None);
        Assert.Equal(1, firstCount);
        Assert.Equal(2, repo.DiscoverCalls);

        // Second immediate call within the 15-minute window performs zero provider calls.
        clock.Advance(TimeSpan.FromMinutes(5));
        var skippedCount = await worker.DiscoverExternalForDueChargesAsync(repo, gateway, CancellationToken.None);
        Assert.Equal(0, skippedCount);
        Assert.Equal(2, repo.DiscoverCalls);
    }

    private static OriginalChargeEvidence ChargeEvidence(Guid txId, int orderId, Guid attemptId, long amount, long refunded) =>
        new(txId, orderId, attemptId, "Stripe", "pi_" + txId.ToString("N"), "ch_" + txId.ToString("N"),
            amount, refunded, "EGP", false, true, true, false);

    private static ProviderRefundEvidence ExternalRefund(string refundRef, OriginalChargeEvidence charge, long amount,
        string status, int? orderId = null, Guid? attemptId = null) =>
        new(refundRef, charge.ChargeReference, charge.PaymentIntentReference, null, amount,
            charge.CurrencyCode, status, false, Now, true, orderId, attemptId);

    private static WebhookEventClaim Claim(string type, string refundRef) =>
        new(Guid.NewGuid(), "Stripe", "evt_" + refundRef, type, refundRef, null, 1, [1, 2], Now.AddMinutes(2));

    private sealed class FixedClock(DateTime utc) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => new(utc);
    }

    private sealed class MutableClock(DateTime utc) : TimeProvider
    {
        private DateTime _utc = utc;
        public void Advance(TimeSpan delta) => _utc = _utc.Add(delta);
        public override DateTimeOffset GetUtcNow() => new(_utc);
    }

    private sealed class FakeGateway(OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> refunds,
        long amountRefunded) : IGatewayRefundReader
    {
        public Exception? ThrowOnGet { get; set; }
        public Task VerifyConfiguredAccountAsync(CancellationToken ct) => Task.CompletedTask;
        public Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken ct) =>
            Task.FromResult(charge);
        public Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken ct)
        {
            if (ThrowOnGet is not null) throw ThrowOnGet;
            return Task.FromResult(refunds.Single(x => x.RefundReference == refundReference));
        }
        public Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken ct) =>
            Task.FromResult(refunds);
        public Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken ct) =>
            Task.FromResult(amountRefunded);
    }

    private sealed class FakeMultiChargeGateway(
        Dictionary<Guid, OriginalChargeEvidence> charges,
        Dictionary<string, IReadOnlyList<ProviderRefundEvidence>> refundsByCharge,
        Dictionary<string, long> refundedTotals) : IGatewayRefundReader
    {
        public Task VerifyConfiguredAccountAsync(CancellationToken ct) => Task.CompletedTask;
        public Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken ct) =>
            Task.FromResult(charges[transactionId]);
        public Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken ct) => throw new NotSupportedException();
        public Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken ct) =>
            Task.FromResult(refundsByCharge[chargeReference]);
        public Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken ct) =>
            Task.FromResult(refundedTotals[chargeReference]);
    }

    private sealed class FakeRefundRepository(OriginalChargeEvidence charge) : IRefundRepository
    {
        public Guid? LocalRequestId { get; set; }
        public ExternalChargeMatch? ForceMatch { get; set; }
        public Guid? AppliedRequestId { get; private set; }
        public int DiscoverCalls { get; private set; }
        public int LatchedReviewCalls { get; private set; }
        public List<ProviderRefundEvidence> DiscoveredRefunds { get; } = [];
        public IReadOnlyList<ExternalDiscoveryChargeCandidate> PeriodicCharges { get; set; } = [];

        public Task<Guid?> FindRequestIdAsync(string refundReference, string? providerRequestId, CancellationToken ct) =>
            Task.FromResult(LocalRequestId);
        public Task ApplyProviderStateAsync(Guid requestId, ProviderRefundEvidence refund, DateTime nowUtc, string triggerSource,
            CancellationToken ct, string actorType = "ReconciliationWorker", string? actorUserId = null, string? reviewNote = null)
        { AppliedRequestId = requestId; return Task.CompletedTask; }
        public Task<ExternalChargeMatch> FindCapturedChargeForRefundAsync(string? paymentIntentReference, string? chargeReference, CancellationToken ct) =>
            Task.FromResult(ForceMatch ?? new ExternalChargeMatch("Matched", charge.TransactionId, charge.OrderId, charge.PaymentAttemptId));
        public Task LatchOrderRequiresReviewAsync(Guid originalTransactionId, string safeCode, DateTime nowUtc, CancellationToken ct)
        { LatchedReviewCalls++; return Task.CompletedTask; }
        public Task<int> DiscoverExternalRefundsAsync(Guid originalTransactionId, OriginalChargeEvidence c,
            IReadOnlyList<ProviderRefundEvidence> refunds, long providerAmountRefundedMinor, DateTime nowUtc, CancellationToken ct)
        {
            DiscoverCalls++;
            DiscoveredRefunds.AddRange(refunds);
            return Task.FromResult(refunds.Count);
        }
        public Task<IReadOnlyList<ExternalDiscoveryChargeCandidate>> GetDueExternalDiscoveryChargesAsync(
            DateTime? afterVerifiedAtUtc, Guid? afterTransactionId, int limit, CancellationToken ct) =>
            Task.FromResult(PeriodicCharges);

        public Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestRegistration> ReserveAsync(RefundCreateCommand command, string requesterId, string keyHash, string fingerprint, OriginalChargeEvidence c, IReadOnlyList<ProviderRefundEvidence> providerRefunds, long providerAmountRefundedMinor, DateTime nowUtc, int dispatchWindowMinutes, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken ct) => throw new NotImplementedException();
        public Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundDispatchInfo> ApproveAndMarkDispatchingAsync(Guid requestId, string approverId, DateTime nowUtc, OriginalChargeEvidence c, IReadOnlyList<ProviderRefundEvidence> providerRefunds, long providerAmountRefundedMinor, CancellationToken ct) => throw new NotImplementedException();
        public Task RecordUnknownAsync(Guid requestId, string safeCode, DateTime nowUtc, CancellationToken ct) => throw new NotImplementedException();
        public Task MarkNeedsReviewAsync(Guid requestId, string safeCode, DateTime nowUtc, string triggerSource, CancellationToken ct) => throw new NotImplementedException();
        public Task ResolveAbsentAsync(Guid requestId, string resolverId, string reviewNote, DateTime nowUtc, int minAbsenceCoolingMinutes, CancellationToken ct) => throw new NotImplementedException();
        public Task<IReadOnlyList<RefundRecoveryCandidate>> GetDueRecoveryCandidatesAsync(DateTime nowUtc, int limit, CancellationToken ct) => throw new NotImplementedException();
        public Task RecordProbeOutcomeAsync(Guid requestId, bool found, string safeCode, DateTime nowUtc, RefundOptions options, CancellationToken ct) => throw new NotImplementedException();
        public Task<RefundQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken ct) => throw new NotImplementedException();
        public Task<long> GetSettledRefundTotalAsync(Guid originalTransactionId, CancellationToken ct) => throw new NotImplementedException();
    }

    private sealed class StubClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false);
    }

    private sealed class ChargeMetadataMismatchHandler(Guid txId, int orderId, Guid attemptId, Guid badChargeAttemptId) : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var path = request.RequestUri!.AbsolutePath;
            var piId = "pi_" + txId.ToString("N");
            var chId = "ch_" + txId.ToString("N");
            string json;
            if (path == $"/v1/payment_intents/{piId}")
            {
                json = JsonSerializer.Serialize(new
                {
                    id = piId, @object = "payment_intent", amount = 50000, amount_received = 50000,
                    currency = "egp", livemode = false, latest_charge = chId,
                    metadata = new Dictionary<string, string>
                    {
                        ["gearix_order_id"] = orderId.ToString(),
                        ["gearix_payment_attempt_id"] = attemptId.ToString("D")
                    }
                });
            }
            else if (path == "/v1/charges")
            {
                json = JsonSerializer.Serialize(new
                {
                    @object = "list", has_more = false,
                    data = new[] { new { id = chId, @object = "charge", captured = true, paid = true, status = "succeeded", livemode = false, payment_intent = piId, amount_captured = 50000, currency = "egp" } }
                });
            }
            else
            {
                json = JsonSerializer.Serialize(new
                {
                    id = chId, @object = "charge", captured = true, paid = true, status = "succeeded",
                    livemode = false, payment_intent = piId, amount_captured = 50000, amount_refunded = 0,
                    currency = "egp", disputed = false, refunded = false,
                    metadata = new Dictionary<string, string>
                    {
                        ["gearix_order_id"] = orderId.ToString(),
                        ["gearix_payment_attempt_id"] = badChargeAttemptId.ToString("D")
                    }
                });
            }
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK) { Content = new StringContent(json) });
        }
    }
}
