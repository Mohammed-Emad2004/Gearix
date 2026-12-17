using System.Net;

namespace Shopify.Application.Services;

public sealed class PaymentServiceException(HttpStatusCode statusCode, string message,
    string code = "payment_error") : Exception(message)
{
    public HttpStatusCode StatusCode { get; } = statusCode;
    public string Code { get; } = code;
}

public sealed class PaymentWebhookVerificationException : Exception
{
    public PaymentWebhookVerificationException() : base("Webhook verification failed.") { }
}

public sealed class PaymentWebhookLeaseLostException : Exception
{
    public PaymentWebhookLeaseLostException() : base("Webhook processing lease is no longer owned by this worker.") { }
}

public sealed class PaymentWebhookReviewException(string safeCategory) : Exception("Webhook evidence requires review.")
{
    public string SafeCategory { get; } = safeCategory;
    // Set only when correlation to a specific attempt was proven before the conflict was
    // detected. The worker links the event to this attempt when finalizing NeedsReview;
    // without it the event stays unlinked for manual triage.
    public Guid? PaymentAttemptId { get; init; }
}

public sealed class PaymentWebhookRetryException(string safeCategory) : Exception("Webhook evidence is not yet complete.")
{
    public string SafeCategory { get; } = safeCategory;
}

public sealed class PaymentGatewayException(string safeCategory) : Exception("Payment provider request failed.")
{
    public string SafeCategory { get; } = safeCategory;
}

public interface IPaymentService
{
    Task<PaymentAttemptResponse> CreateFullPaymentAttemptAsync(string userId, int orderId, string idempotencyKey, CancellationToken cancellationToken);
    Task<PaymentAttemptResponse> CreateInstallmentPaymentAttemptAsync(string userId, int orderId, Guid installmentId, string idempotencyKey, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Installment payment attempts are not supported by this service implementation.");
    Task<PaymentAttemptResponse?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<PaymentAttemptResponse> ReconcileAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task ProcessWebhookAsync(string rawBody, string signature, CancellationToken cancellationToken);
    Task<string> ProcessWebhookEventAsync(WebhookEventClaim claim, CancellationToken cancellationToken);
    Task<int> ReconcilePendingAsync(CancellationToken cancellationToken);
}

public interface IPaymentGateway
{
    string Provider { get; }
    VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature);
    Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken);
    Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken);
    Task<GatewayCheckoutSession?> FindCheckoutSessionForPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken) =>
        Task.FromResult<GatewayCheckoutSession?>(null);
    Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken);
}

public interface IPaymentRepository
{
    Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(
        string userId, int orderId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken);
    Task<PaymentAttemptRegistration> RegisterInstallmentPaymentAttemptAsync(
        string userId, int orderId, Guid installmentId, string provider, string keyHash, string requestFingerprint,
        DateTime nowUtc, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Installment payment attempts are not supported by this repository implementation.");
    Task<string?> GetInstallmentPlanTypeAsync(string userId, int orderId, Guid installmentId, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Installment payment plans are not supported by this repository implementation.");
    Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken);
    Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken);
    Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken);
    Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken, byte[]? expectedVersion = null);
    Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent,
        string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken,
        byte[]? expectedWebhookVersion = null);
    Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken);
}

public interface IPaymentWebhookInboxRepository
{
    Task<IReadOnlyList<WebhookEventClaim>> ClaimDueAsync(DateTime nowUtc, DateTime leaseUntilUtc, int batchSize,
        CancellationToken cancellationToken);
    Task<WebhookEventClaim?> ClaimEventAsync(Guid eventId, DateTime nowUtc, DateTime leaseUntilUtc,
        CancellationToken cancellationToken);
    Task CompleteClaimAsync(WebhookEventClaim claim, string status, Guid? attemptId, string? safeDiagnosticCode,
        DateTime nowUtc, DateTime? nextAttemptAtUtc, CancellationToken cancellationToken);
    Task<bool> IsClaimCurrentAsync(WebhookEventClaim claim, DateTime nowUtc, CancellationToken cancellationToken);
    Task<string?> GetEventStatusAsync(Guid eventId, CancellationToken cancellationToken);
    Task<WebhookQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken cancellationToken);
}

public sealed record PaymentAttemptResponse(
    Guid PaymentAttemptId,
    int OrderId,
    long AmountMinor,
    string Currency,
    string Status,
    string? HostedCheckoutUrl,
    DateTime? ExpiresAtUtc,
    string? SafeFailureCategory,
    string? CheckoutSessionId = null);

public sealed record PaymentHistoryResponse(
    int OrderId,
    long OrderTotalMinor,
    long ConfirmedPaidMinor,
    long RemainingMinor,
    string Currency,
    string PaymentStatus,
    IReadOnlyList<PaymentTransactionResponse> Transactions,
    SettlementDecision? Settlement = null);

public sealed record PaymentTransactionResponse(
    Guid TransactionId,
    string Type,
    string Status,
    long AmountMinor,
    string Currency,
    DateTime ProviderTransactionAtUtc,
    DateTime VerifiedAtUtc,
    Guid? PaymentAttemptId = null,
    string? CheckoutSessionId = null,
    bool SuccessWebhookProcessed = false,
    DateTime? ProviderCreatedAtUtc = null,
    DateTime? ProviderCollectedAtUtc = null);

public sealed record PaymentAttemptRegistration(PaymentAttemptRecord Attempt, bool Existing);

public sealed record PaymentAttemptRecord(
    Guid Id,
    int OrderId,
    string UserId,
    string Provider,
    long AmountMinor,
    string CurrencyCode,
    string Status,
    string ClientIdempotencyKeyHash,
    string RequestFingerprint,
    string ProviderIdempotencyKey,
    string? CheckoutSessionReference,
    string? PaymentIntentReference,
    DateTime CreatedAtUtc,
    DateTime? LastReconciliationAtUtc,
    DateTime? NextReconciliationAtUtc,
    int ReconciliationAttempts,
    string? SafeFailureCategory, byte[]? Version = null, Guid? PaymentPlanInstallmentId = null,
    Guid? PaymentPlanId = null);

public sealed record GatewayCheckoutRequest(
    Guid PaymentAttemptId,
    int OrderId,
    long AmountMinor,
    string CurrencyCode,
    string ProviderIdempotencyKey,
    string SuccessUrl,
    string CancelUrl,
    DateTime ExpiresAtUtc,
    Guid? PaymentPlanId = null,
    Guid? PaymentPlanInstallmentId = null);

public sealed record GatewayCheckoutSession(
    string Provider,
    string SessionReference,
    string? PaymentIntentReference,
    string? HostedUrl,
    Guid? PaymentAttemptId,
    long AmountTotalMinor,
    string CurrencyCode,
    string SessionStatus,
    string PaymentStatus,
    string? PaymentIntentStatus,
    long AmountReceivedMinor,
    bool IsLiveMode,
    DateTime? ExpiresAtUtc,
    DateTime? ProviderUpdatedAtUtc, int? OrderId = null, string? Mode = null,
    byte[]? ExpectedVersion = null, VerifiedPaymentWebhook? Event = null,
    Guid? PaymentPlanId = null, Guid? PaymentPlanInstallmentId = null);

public sealed record GatewayPaymentIntent(
    string Provider,
    string PaymentIntentReference,
    Guid? PaymentAttemptId,
    long AmountMinor,
    long AmountReceivedMinor,
    string CurrencyCode,
    string Status,
    bool IsLiveMode,
    DateTime? ProviderUpdatedAtUtc, int? OrderId = null,
    DateTime? ProviderCreatedAtUtc = null,
    DateTime? ProviderCollectedAtUtc = null,
    Guid? PaymentPlanId = null, Guid? PaymentPlanInstallmentId = null);

public sealed record VerifiedPaymentWebhook(
    string Provider,
    string ProviderEventId,
    string EventType,
    string ApiVersion,
    bool IsLiveMode,
    string? ProviderObjectReference,
    string? ObjectType,
    Guid? PaymentAttemptId, int? OrderId = null, string? Account = null,
    string? IntentReference = null, long? Amount = null, string? Currency = null,
    string? ObjectStatus = null, string? PaymentStatus = null, long? Received = null,
    string? RefundRequestId = null, Guid? PaymentPlanId = null,
    Guid? PaymentPlanInstallmentId = null);

public sealed record PaymentWebhookRegistration(Guid WebhookEventId, bool AlreadyProcessed, bool IsDuplicate, bool IsConflict = false);
// VerifiedPaymentAttemptId/OrderId/IntentReference are the correlation metadata preserved
// from the signature-verified event at registration. They are evidence for correlation
// only: processing always revalidates them against the retrieved provider resource.
public sealed record WebhookEventClaim(Guid Id, string Provider, string ProviderEventId, string EventType,
    string? ProviderObjectReference, Guid? PaymentAttemptId, int ProcessingAttempts, byte[] RowVersion,
    DateTime LeaseUntilUtc, Guid? VerifiedPaymentAttemptId = null, int? VerifiedOrderId = null,
    string? VerifiedIntentReference = null);
public sealed record WebhookQueueSnapshot(long Received, long Retry, long Processing, long NeedsReview,
    long OldestPendingAgeSeconds, long OldestRetryAgeSeconds, long MaximumPendingAgeSeconds, long ExpiredLeases);

public sealed class PaymentGatewayOptions
{
    public bool Enabled { get; set; }
    public bool SchemaReady { get; set; }
    public string Provider { get; set; } = "Stripe";
    public string? SuccessUrl { get; set; }
    public string? CancelUrl { get; set; }
    public int RequestTimeoutSeconds { get; set; } = 15;
    public int SessionLifetimeMinutes { get; set; } = 31;
    public int ResolutionGraceMinutes { get; set; } = 5;
    public int WebhookToleranceSeconds { get; set; } = 300;
    public int ReconciliationIntervalSeconds { get; set; } = 30;
    public int ReconciliationBatchSize { get; set; } = 50;
    public int WebhookBatchSize { get; set; } = 25;
    public int WebhookPollIntervalSeconds { get; set; } = 5;
    public int WebhookLeaseSeconds { get; set; } = 90;
}

public sealed class StripeSecrets
{
    public string? SecretKey { get; set; }
    public string? WebhookSecret { get; set; }
}
