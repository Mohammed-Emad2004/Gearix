using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class RefundServiceRecoveryTests
{
    [Fact]
    public async Task LostCreateResponseRetainsUnknownReservationAndReconciliationNeverCreatesAgain()
    {
        var now = DateTime.UtcNow;
        var repository = new InMemoryRefundRepository(now);
        var gateway = new LostResponseGateway(repository.Charge);
        var options = new RefundOptions { Enabled = true, SchemaReady = true, ExpectedAccountId = "acct_test" };
        var payments = new PaymentGatewayOptions { Enabled = true, SchemaReady = true };
        var service = new RefundService(repository, gateway, options,
            new StripeSecrets { SecretKey = "sk_test_fixture" }, payments, TimeProvider.System);

        var reserved = await service.RequestAsync(new(3, repository.Charge.TransactionId, 2500,
            "CustomerCancellation", "Customer requested cancellation", "refund-key-123"), "requester", CancellationToken.None);
        Assert.Equal(RefundRequestStatuses.Reserved, reserved.Status);
        Assert.Equal(0, gateway.CreateCalls);

        var afterDispatch = await service.ApproveAndDispatchAsync(reserved.Id, "approver", CancellationToken.None);
        Assert.Equal(RefundRequestStatuses.Unknown, afterDispatch.Status);
        Assert.Equal(1, gateway.CreateCalls);

        var afterProbe = await service.ReconcileAsync(reserved.Id, CancellationToken.None);
        Assert.Equal(RefundRequestStatuses.Unknown, afterProbe.Status);
        Assert.Equal(1, gateway.CreateCalls);
    }

    private sealed class LostResponseGateway(OriginalChargeEvidence charge) : IRefundGateway
    {
        public int CreateCalls { get; private set; }
        public Task VerifyConfiguredAccountAsync(CancellationToken cancellationToken) => Task.CompletedTask;
        public Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken cancellationToken) => Task.FromResult(charge);
        public Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken cancellationToken) => throw new InvalidOperationException();
        public Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken cancellationToken) => Task.FromResult<IReadOnlyList<ProviderRefundEvidence>>([]);
        public Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken cancellationToken) => Task.FromResult(0L);
        public Task<ProviderRefundEvidence> CreateAsync(RefundRequestView request, OriginalChargeEvidence originalCharge,
            string providerIdempotencyKey, CancellationToken cancellationToken)
        {
            CreateCalls++;
            throw new HttpRequestException("Simulated lost provider response.");
        }
    }

    private sealed class InMemoryRefundRepository(DateTime now) : IRefundRepository
    {
        private RefundRequestView? _request;
        public OriginalChargeEvidence Charge { get; } = new(Guid.NewGuid(), 3, Guid.NewGuid(), "Stripe",
            "pi_test", "ch_test", 10_000, 0, "EGP", false, true, true, false);

        public Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken cancellationToken) =>
            Task.FromResult(new RefundCapacityView(originalTransactionId, 10_000, 10_000, true, false, null));
        public Task<RefundRequestRegistration> ReserveAsync(RefundCreateCommand command, string requesterId, string keyHash,
            string fingerprint, OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> providerRefunds,
            long providerAmountRefundedMinor, DateTime nowUtc, int dispatchWindowMinutes, CancellationToken cancellationToken)
        {
            _request = new(Guid.NewGuid(), command.OrderId, command.OriginalTransactionId, command.AmountMinor,
                "EGP", RefundRequestStatuses.Reserved, true, now.AddMinutes(dispatchWindowMinutes), null,
                ReasonCategory: command.ReasonCategory);
            return Task.FromResult(new RefundRequestRegistration(_request, false));
        }
        public Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken cancellationToken) => Task.FromResult(_request);
        public Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken cancellationToken) => Task.FromResult<IReadOnlyList<RefundRequestDetail>>([]);
        public Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken cancellationToken) => Task.FromResult<RefundRequestDetail?>(null);
        public Task<Guid?> FindRequestIdAsync(string refundReference, string? providerRequestId, CancellationToken cancellationToken) => Task.FromResult<Guid?>(null);
        public Task<RefundDispatchInfo> ApproveAndMarkDispatchingAsync(Guid requestId, string approverId, DateTime nowUtc,
            OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> providerRefunds, long providerAmountRefundedMinor,
            CancellationToken cancellationToken)
        {
            _request = _request! with { Status = RefundRequestStatuses.Dispatching };
            return Task.FromResult(new RefundDispatchInfo(_request, "stable-provider-key"));
        }
        public Task ApplyProviderStateAsync(Guid requestId, ProviderRefundEvidence refund, DateTime nowUtc, string triggerSource,
            CancellationToken cancellationToken, string actorType = "ReconciliationWorker", string? actorUserId = null, string? reviewNote = null) => Task.CompletedTask;
        public Task RecordUnknownAsync(Guid requestId, string safeCode, DateTime nowUtc, CancellationToken cancellationToken)
        {
            _request = _request! with { Status = RefundRequestStatuses.Unknown };
            return Task.CompletedTask;
        }
        public Task MarkNeedsReviewAsync(Guid requestId, string safeCode, DateTime nowUtc, string triggerSource, CancellationToken cancellationToken) => Task.CompletedTask;
        public Task ResolveAbsentAsync(Guid requestId, string resolverId, string reviewNote, DateTime nowUtc,
            int minAbsenceCoolingMinutes, CancellationToken cancellationToken) => Task.CompletedTask;
        public Task<IReadOnlyList<RefundRecoveryCandidate>> GetDueRecoveryCandidatesAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) => Task.FromResult<IReadOnlyList<RefundRecoveryCandidate>>([]);
        public Task RecordProbeOutcomeAsync(Guid requestId, bool found, string safeCode, DateTime nowUtc, RefundOptions options, CancellationToken cancellationToken) => Task.CompletedTask;
        public Task<int> DiscoverExternalRefundsAsync(Guid originalTransactionId, OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> refunds, long providerAmountRefundedMinor, DateTime nowUtc, CancellationToken cancellationToken) => Task.FromResult(0);
        public Task<RefundQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken cancellationToken) => Task.FromResult(new RefundQueueSnapshot(0, 0));
        public Task<long> GetSettledRefundTotalAsync(Guid originalTransactionId, CancellationToken cancellationToken) => Task.FromResult(0L);
        public Task<ExternalChargeMatch> FindCapturedChargeForRefundAsync(string? paymentIntentReference, string? chargeReference, CancellationToken cancellationToken) =>
            Task.FromResult(new ExternalChargeMatch("NotFound"));
        public Task LatchOrderRequiresReviewAsync(Guid originalTransactionId, string safeCode, DateTime nowUtc, CancellationToken cancellationToken) => Task.CompletedTask;
        public Task<IReadOnlyList<ExternalDiscoveryChargeCandidate>> GetDueExternalDiscoveryChargesAsync(DateTime? afterVerifiedAtUtc, Guid? afterTransactionId, int limit, CancellationToken cancellationToken) =>
            Task.FromResult<IReadOnlyList<ExternalDiscoveryChargeCandidate>>([]);
    }
}
