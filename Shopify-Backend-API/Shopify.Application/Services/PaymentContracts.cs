using System.Net;

namespace Shopify.Application.Services;

public sealed class PaymentServiceException(HttpStatusCode statusCode, string message) : Exception(message)
{
    public HttpStatusCode StatusCode { get; } = statusCode;
}

public sealed class PaymentWebhookVerificationException : Exception
{
    public PaymentWebhookVerificationException() : base("Webhook verification failed.") { }
}

public sealed class PaymentGatewayException(string safeCategory) : Exception("Payment provider request failed.")
{
    public string SafeCategory { get; } = safeCategory;
}

public interface IPaymentService
{
    Task<PaymentAttemptResponse> CreateFullPaymentAttemptAsync(string userId, int orderId, string idempotencyKey, CancellationToken cancellationToken);
    Task<PaymentAttemptResponse?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<PaymentAttemptResponse> ReconcileAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task ProcessWebhookAsync(string rawBody, string signature, CancellationToken cancellationToken);
    Task<int> ReconcilePendingAsync(CancellationToken cancellationToken);
}

public interface IPaymentGateway
{
    string Provider { get; }
    VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature);
    Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken cancellationToken);
    Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string sessionReference, CancellationToken cancellationToken);
    Task<GatewayPaymentIntent> GetPaymentIntentAsync(string paymentIntentReference, CancellationToken cancellationToken);
}

public interface IPaymentRepository
{
    Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(
        string userId, int orderId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken);
    Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken);
    Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken);
    Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken);
    Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken);
    Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken);
    Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent,
        string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken);
    Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken);
    Task MarkWebhookEventAsync(string provider, string providerEventId, string status, Guid? attemptId,
        string? safeDiagnosticCode, DateTime nowUtc, CancellationToken cancellationToken);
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
    IReadOnlyList<PaymentTransactionResponse> Transactions);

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
    bool SuccessWebhookProcessed = false);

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
    string? SafeFailureCategory);

public sealed record GatewayCheckoutRequest(
    Guid PaymentAttemptId,
    int OrderId,
    long AmountMinor,
    string CurrencyCode,
    string ProviderIdempotencyKey,
    string SuccessUrl,
    string CancelUrl,
    DateTime ExpiresAtUtc);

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
    DateTime? ProviderUpdatedAtUtc);

public sealed record GatewayPaymentIntent(
    string Provider,
    string PaymentIntentReference,
    Guid? PaymentAttemptId,
    long AmountMinor,
    long AmountReceivedMinor,
    string CurrencyCode,
    string Status,
    bool IsLiveMode,
    DateTime? ProviderUpdatedAtUtc);

public sealed record VerifiedPaymentWebhook(
    string Provider,
    string ProviderEventId,
    string EventType,
    string ApiVersion,
    bool IsLiveMode,
    string? ProviderObjectReference,
    string? ObjectType,
    Guid? PaymentAttemptId);

public sealed record PaymentWebhookRegistration(Guid WebhookEventId, bool AlreadyProcessed, bool IsDuplicate);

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
}

public sealed class StripeSecrets
{
    public string? SecretKey { get; set; }
    public string? WebhookSecret { get; set; }
}
