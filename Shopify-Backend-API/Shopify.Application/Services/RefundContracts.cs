namespace Shopify.Application.Services;

public sealed record OriginalChargeEvidence(
    Guid TransactionId, int OrderId, Guid PaymentAttemptId, string Provider,
    string PaymentIntentReference, string ChargeReference, long CapturedAmountMinor,
    long AmountRefundedMinor, string CurrencyCode, bool IsLiveMode, bool IsDirectAccount,
    bool IsCaptured, bool IsDisputed);

public sealed record ProviderRefundEvidence(
    string RefundReference, string ChargeReference, string PaymentIntentReference,
    string? RequestId, long AmountMinor, string CurrencyCode, string Status,
    bool IsLiveMode, DateTime CreatedAtUtc, bool IsDirectAccount,
    int? OrderId = null, Guid? PaymentAttemptId = null);

public sealed record ExternalChargeMatch(
    string Outcome,
    Guid? OriginalTransactionId = null,
    int? OrderId = null,
    Guid? PaymentAttemptId = null);

public sealed record ExternalDiscoveryChargeCandidate(
    Guid TransactionId,
    int OrderId,
    DateTime VerifiedAtUtc);

public sealed record RefundCreateCommand(int OrderId, Guid OriginalTransactionId, long AmountMinor,
    string ReasonCategory, string ReasonDetail, string IdempotencyKey);

public sealed record RefundRequestView(Guid Id, int OrderId, Guid OriginalTransactionId,
    long AmountMinor, string CurrencyCode, string Status, bool RequiresSecondApproval,
    DateTime DispatchDeadlineUtc, string? SafeDiagnosticCode, string? ProviderRefundReference = null,
    int CheckAttempts = 0, string ReasonCategory = "", DateTime? CreatedAtUtc = null,
    DateTime? UpdatedAtUtc = null);
public sealed record RefundTransitionView(int SequenceNumber, string? FromStatus, string ToStatus,
    string ActorType, string? ActorUserId, string TriggerSource, string SafeReasonCode, DateTime CreatedAtUtc);
public sealed record RefundRequestDetail(RefundRequestView Request, string RequestedByUserId,
    string? ApprovedByUserId, string ReasonCategory, string ReasonDetail,
    string? ProviderRefundReference, Guid? ResultTransactionId,
    IReadOnlyList<RefundTransitionView> Transitions);

public sealed record RefundCapacityView(Guid OriginalTransactionId, long CapturedAmountMinor,
    long AvailableRefundMinor, bool CanRefund, bool RequiresReview, string? DiagnosticCode);
public sealed record RefundDispatchInfo(RefundRequestView Request, string ProviderIdempotencyKey);
public sealed record RefundRequestRegistration(RefundRequestView Request, bool IdempotentReplay);
public sealed record RefundRecoveryCandidate(Guid Id, Guid OriginalTransactionId, string Status,
    string? ProviderRefundReference, string VerifiedChargeReference, string? RequestMetadata,
    DateTime CreatedAtUtc, DateTime? NextCheckAtUtc, int CheckAttempts);
public sealed record RefundQueueSnapshot(long NeedsReview, long OldestUnknownAgeSeconds);
public sealed record AdminOrdersQuery(
    int Page = 1,
    int PageSize = 25,
    string? PaymentStatus = null,
    string? RefundStatus = null,
    int? OrderId = null,
    string? Customer = null,
    DateTime? DateFromUtc = null,
    DateTime? DateToUtc = null,
    string? FulfillmentStatus = null,
    string? PaymentProvider = null);

public sealed record AdminRefundOrderView(int OrderId, DateTime CreatedAtUtc, string FulfillmentStatus,
    string? PaymentStatus, string? Currency, decimal Total, string? RefundStatus,
    string? CustomerName = null, string? CustomerEmail = null, string? PaymentProvider = null);
public sealed record AdminRefundOrdersPage(int Page, int PageSize, int TotalCount,
    IReadOnlyList<AdminRefundOrderView> Items)
{
    public bool CanWrite { get; init; }
}
public sealed record RefundChargeView(Guid TransactionId, long CapturedAmountMinor, string CurrencyCode,
    DateTime? ProviderCollectedAtUtc);
public sealed record ExternalRefundView(string ProviderRefundReference, long AmountMinor, string CurrencyCode,
    string ProviderStatus, bool CountsAgainstCapacity, string ReconciliationStatus,
    Guid? LinkedTransactionId, DateTime DiscoveredAtUtc, DateTime UpdatedAtUtc);

public interface IGatewayRefundReader
{
    Task VerifyConfiguredAccountAsync(CancellationToken cancellationToken);
    Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken cancellationToken);
    Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken cancellationToken);
    Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken cancellationToken);
    Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken cancellationToken);
}

public interface IRefundGateway : IGatewayRefundReader
{
    Task<ProviderRefundEvidence> CreateAsync(RefundRequestView request, OriginalChargeEvidence charge,
        string providerIdempotencyKey, CancellationToken cancellationToken);
}

public interface IRefundRepository
{
    Task<AdminRefundOrdersPage> GetAdminOrdersAsync(AdminOrdersQuery query, CancellationToken cancellationToken) =>
        GetAdminOrdersAsync(query.Page, query.PageSize, query.PaymentStatus, query.RefundStatus, cancellationToken);
    Task<AdminRefundOrdersPage> GetAdminOrdersAsync(int page, int pageSize, string? paymentStatus,
        string? refundStatus, CancellationToken cancellationToken) =>
        Task.FromException<AdminRefundOrdersPage>(new NotSupportedException());
    Task<IReadOnlyList<RefundChargeView>> GetRefundChargesAsync(int orderId, CancellationToken cancellationToken) =>
        Task.FromException<IReadOnlyList<RefundChargeView>>(new NotSupportedException());
    Task<IReadOnlyList<ExternalRefundView>> GetExternalRefundsAsync(int orderId, CancellationToken cancellationToken) =>
        Task.FromException<IReadOnlyList<ExternalRefundView>>(new NotSupportedException());
    Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken cancellationToken);
    Task<RefundRequestRegistration> ReserveAsync(RefundCreateCommand command, string requesterId, string keyHash,
        string fingerprint, OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> providerRefunds,
        long providerAmountRefundedMinor, DateTime nowUtc, int dispatchWindowMinutes, CancellationToken cancellationToken);
    Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken cancellationToken);
    Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken cancellationToken);
    Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken cancellationToken);
    Task<Guid?> FindRequestIdAsync(string refundReference, string? providerRequestId, CancellationToken cancellationToken);
    Task<RefundDispatchInfo> ApproveAndMarkDispatchingAsync(Guid requestId, string approverId, DateTime nowUtc,
        OriginalChargeEvidence charge, IReadOnlyList<ProviderRefundEvidence> providerRefunds,
        long providerAmountRefundedMinor, CancellationToken cancellationToken);
    Task ApplyProviderStateAsync(Guid requestId, ProviderRefundEvidence refund, DateTime nowUtc,
        string triggerSource, CancellationToken cancellationToken, string actorType = "ReconciliationWorker",
        string? actorUserId = null, string? reviewNote = null);
    Task RecordUnknownAsync(Guid requestId, string safeCode, DateTime nowUtc, CancellationToken cancellationToken);
    Task MarkNeedsReviewAsync(Guid requestId, string safeCode, DateTime nowUtc, string triggerSource, CancellationToken cancellationToken);
    Task ResolveAbsentAsync(Guid requestId, string resolverId, string reviewNote, DateTime nowUtc,
        int minAbsenceCoolingMinutes, CancellationToken cancellationToken);
    Task<IReadOnlyList<RefundRecoveryCandidate>> GetDueRecoveryCandidatesAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken);
    Task RecordProbeOutcomeAsync(Guid requestId, bool found, string safeCode, DateTime nowUtc,
        RefundOptions options, CancellationToken cancellationToken);
    Task<int> DiscoverExternalRefundsAsync(Guid originalTransactionId, OriginalChargeEvidence charge,
        IReadOnlyList<ProviderRefundEvidence> refunds, long providerAmountRefundedMinor,
        DateTime nowUtc, CancellationToken cancellationToken);
    Task<RefundQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken cancellationToken);
    Task<long> GetSettledRefundTotalAsync(Guid originalTransactionId, CancellationToken cancellationToken);
    Task<ExternalChargeMatch> FindCapturedChargeForRefundAsync(string? paymentIntentReference, string? chargeReference, CancellationToken cancellationToken);
    Task LatchOrderRequiresReviewAsync(Guid originalTransactionId, string safeCode, DateTime nowUtc, CancellationToken cancellationToken);
    Task<IReadOnlyList<ExternalDiscoveryChargeCandidate>> GetDueExternalDiscoveryChargesAsync(DateTime? afterVerifiedAtUtc, Guid? afterTransactionId, int limit, CancellationToken cancellationToken);
}

public interface IRefundWebhookHandler
{
    Task ProcessAsync(WebhookEventClaim claim, CancellationToken cancellationToken);
}

public interface IRefundService
{
    Task<AdminRefundOrdersPage> GetAdminOrdersAsync(AdminOrdersQuery query, CancellationToken cancellationToken) =>
        GetAdminOrdersAsync(query.Page, query.PageSize, query.PaymentStatus, query.RefundStatus, cancellationToken);
    Task<AdminRefundOrdersPage> GetAdminOrdersAsync(int page, int pageSize, string? paymentStatus,
        string? refundStatus, CancellationToken cancellationToken);
    Task<IReadOnlyList<RefundChargeView>> GetRefundChargesAsync(int orderId, CancellationToken cancellationToken);
    Task<IReadOnlyList<ExternalRefundView>> GetExternalRefundsAsync(int orderId, CancellationToken cancellationToken);
    Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken cancellationToken);
    Task<RefundRequestView> RequestAsync(RefundCreateCommand command, string actorUserId, CancellationToken cancellationToken);
    Task<RefundRequestView> ApproveAndDispatchAsync(Guid requestId, string actorUserId, CancellationToken cancellationToken);
    Task<RefundRequestView> ReconcileAsync(Guid requestId, CancellationToken cancellationToken);
    Task<RefundRequestView> ResolveReviewAsync(Guid requestId, string actorUserId, string action, string reviewNote, CancellationToken cancellationToken);
    Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken cancellationToken);
    Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken cancellationToken);
    Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken cancellationToken);
}
