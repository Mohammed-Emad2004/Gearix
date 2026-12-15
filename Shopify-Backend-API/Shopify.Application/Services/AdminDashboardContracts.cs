namespace Shopify.Application.Services;

public sealed record AdminDashboardOverviewDto(
    int TotalOrders,
    int PaidOrders,
    int UnpaidOrders,
    int PartiallyRefundedOrders,
    int RefundedOrders,
    int RequiresReviewOrders,
    int PendingRefundRequests,
    int UnknownRefundRequests,
    int RefundRequestsRequiringReview,
    int ExternalRefundsRequiringReview,
    bool RefundsEnabled,
    DateTime GeneratedAtUtc);

public sealed record AdminOrderItemView(
    int Id,
    int ProductId,
    string ProductName,
    int Quantity,
    decimal UnitPrice,
    decimal LineTotal);

public sealed record AdminPaymentAttemptView(
    Guid Id,
    string Provider,
    long AmountMinor,
    string CurrencyCode,
    string Status,
    string? ProviderCheckoutSessionReference,
    string? ProviderPaymentIntentReference,
    string? SafeFailureCategory,
    DateTime CreatedAtUtc,
    DateTime UpdatedAtUtc);

public sealed record AdminPaymentTransactionView(
    Guid Id,
    Guid PaymentAttemptId,
    Guid? RelatedTransactionId,
    string Provider,
    string ProviderTransactionReference,
    string? ProviderChargeReference,
    string Type,
    string Status,
    long AmountMinor,
    string CurrencyCode,
    DateTime ProviderTransactionAtUtc,
    DateTime? ProviderCreatedAtUtc,
    DateTime? ProviderCollectedAtUtc,
    DateTime VerifiedAtUtc);

public sealed record AdminOrderDetailView(
    int OrderId,
    DateTime CreatedAtUtc,
    string FulfillmentStatus,
    string? PaymentStatus,
    string? Currency,
    decimal? Subtotal,
    decimal? Discount,
    decimal? Shipping,
    decimal? Tax,
    decimal Total,
    string? PromotionCode,
    string CustomerUserId,
    string? CustomerName,
    string? CustomerEmail,
    string? CustomerPhone,
    string? ShippingStreet,
    string? ShippingBuilding,
    string? ShippingCity,
    string? ShippingGovernorate,
    IReadOnlyList<AdminOrderItemView> Items,
    IReadOnlyList<AdminPaymentAttemptView> Attempts,
    IReadOnlyList<AdminPaymentTransactionView> Transactions,
    IReadOnlyList<RefundRequestDetail> RefundRequests,
    IReadOnlyList<ExternalRefundView> ExternalRefunds,
    IReadOnlyList<RefundCapacityView> ChargeCapacities,
    bool RefundsEnabled,
    bool CanWrite,
    string? CapacityUnavailableReason);

public sealed record AdminUserAccessView(
    string UserId,
    string Email,
    string DisplayName,
    bool EmailConfirmed,
    bool IsLockedOut,
    IReadOnlyList<string> Roles,
    IReadOnlyList<string> EffectivePermissions,
    bool CanReadDashboard,
    bool CanWriteRefunds);

public sealed record RoleMatrixEntryView(
    string RoleName,
    string AccessLevel,
    IReadOnlyList<string> AllowedOperations,
    IReadOnlyList<string> ForbiddenOperations);

public sealed record EndpointPolicyView(
    string Method,
    string Route,
    string Policy,
    string Description);

public sealed record AdminPermissionsView(
    AdminUserAccessView CurrentActor,
    bool RefundsEnabled,
    bool IsReadOnlyView,
    IReadOnlyList<AdminUserAccessView> Users,
    IReadOnlyList<RoleMatrixEntryView> RoleMatrix,
    IReadOnlyList<EndpointPolicyView> EndpointPolicies);

public sealed record AdminAuditEventView(
    string EventKind,
    int? OrderId,
    string? ReferenceId,
    string ActorType,
    string? ActorUserId,
    string Summary,
    string? StatusFrom,
    string? StatusTo,
    string? SafeDiagnosticCode,
    string TriggerSource,
    DateTime TimestampUtc);

public sealed record AdminAuditPage(
    int Page,
    int PageSize,
    int TotalCount,
    IReadOnlyList<AdminAuditEventView> Items);

public interface IAdminDashboardRepository
{
    Task<AdminDashboardOverviewDto> GetOverviewAsync(bool refundsEnabled, DateTime nowUtc, CancellationToken ct);
    Task<AdminOrderDetailView?> GetOrderDetailAsync(int orderId, bool refundsEnabled, bool canWrite, CancellationToken ct);
    Task<AdminPermissionsView> GetPermissionsAsync(string actorUserId, bool refundsEnabled, CancellationToken ct);
    Task<AdminAuditPage> GetAuditEventsAsync(int page, int pageSize, CancellationToken ct);
}

public interface IAdminDashboardService
{
    Task<AdminDashboardOverviewDto> GetOverviewAsync(CancellationToken ct);
    Task<AdminOrderDetailView?> GetOrderDetailAsync(int orderId, bool canWrite, CancellationToken ct);
    Task<AdminPermissionsView> GetPermissionsAsync(string actorUserId, CancellationToken ct);
    Task<AdminAuditPage> GetAuditEventsAsync(int page, int pageSize, CancellationToken ct);
}
