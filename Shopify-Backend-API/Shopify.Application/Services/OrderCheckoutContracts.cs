using System.Net;
using Shopify.Application.DTO.Orders;

namespace Shopify.Application.Services;

public sealed class OrderCheckoutException(HttpStatusCode statusCode, string message,
    string code = "checkout_error") : Exception(message)
{
    public HttpStatusCode StatusCode { get; } = statusCode;
    public string Code { get; } = code;
}

public interface IOrderCheckoutService
{
    Task<CheckoutQuoteResponse> CreateQuoteAsync(string userId, OrderCheckoutRequest request, CancellationToken cancellationToken);
    Task<OrderSummaryResponse> CreateOrderAsync(string userId, string idempotencyKey, CreateOrderRequest request, CancellationToken cancellationToken);
    Task<SnplPreviewResponse> PreviewSnplAsync(string userId, SnplPreviewRequest request, CancellationToken cancellationToken);
    Task<PaymentPlanResponse?> GetPaymentPlanAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<IReadOnlyList<PaymentPlanResponse>> GetAdminPaymentPlansAsync(int limit, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Administrative payment-plan listing is unavailable.");
    Task<PaymentPlanResponse?> CancelPaymentPlanAsync(int orderId, string reason, DateTime nowUtc, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Administrative payment-plan cancellation is unavailable.");
    Task<PagedOrdersResponse> GetOrdersAsync(string userId, int page, int pageSize, CancellationToken cancellationToken);
    Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<OrderSummaryResponse> CancelOrderAsync(string userId, int orderId, CancellationToken cancellationToken);
}

public sealed record CheckoutLineSnapshot(int ProductId, string ProductName, decimal UnitPrice, int Quantity, int AvailableQuantity);
public sealed record CheckoutCalculation(
    IReadOnlyList<CheckoutLineSnapshot> Lines,
    decimal Subtotal,
    decimal Discount,
    decimal Shipping,
    decimal Tax,
    decimal Total,
    string Currency,
    string? PromotionCode,
    PaymentPlanCheckout? PaymentPlan = null);

public sealed record PaymentPlanCheckout(string PlanType, int InstallmentCount, int? IntervalDays,
    DateTime ExpiresAtUtc, IReadOnlyList<PaymentPlanInstallmentCheckout> Installments);
public sealed record PaymentPlanInstallmentCheckout(int SequenceNumber, string Kind, long AmountMinor,
    DateTime DueAtUtc, DateTime? GraceEndsAtUtc, int? DeclaredBankId, int? DeclaredBankProductId);

public sealed record SnplPreviewRequest(IReadOnlyList<OrderLineRequest> Items, string ShippingOptionId,
    string? PromotionCode, int InstallmentCount, int DownPaymentPercent, int IntervalDays);
public sealed record SnplPreviewResponse(long OrderTotalMinor, string Currency,
    IReadOnlyList<ScheduledInstallmentAmount> Installments);
public sealed record PaymentPlanResponse(Guid PaymentPlanId, int OrderId, string Mode, string Status,
    long TotalAmountMinor, string Currency, DateTime ExpiresAtUtc,
    IReadOnlyList<PaymentPlanInstallmentResponse> Installments);
public sealed record PaymentPlanInstallmentResponse(Guid InstallmentId, int SequenceNumber, string Kind,
    long AmountMinor, string Currency, DateTime DueAtUtc, DateTime? GraceEndsAtUtc, string Status,
    string DisplayStatus, int? DeclaredBankId, int? DeclaredBankProductId, DateTime? PaidAtUtc,
    bool CanPay = false, string? ActiveAttemptStatus = null);

public interface ICheckoutQuoteTokenService
{
    string Protect(string userId, string requestFingerprint, string calculationFingerprint, DateTime expiresAtUtc);
    bool TryUnprotect(string token, out string userId, out string requestFingerprint, out string calculationFingerprint, out DateTime expiresAtUtc);
}

public interface IOrderCheckoutRepository
{
    Task<IReadOnlyList<CheckoutLineSnapshot>> LoadLinesAsync(IReadOnlyList<OrderLineRequest> items, CancellationToken cancellationToken);
    Task<IReadOnlyDictionary<int, int>> GetBankProductOwnersAsync(IReadOnlyList<int> productIds, CancellationToken cancellationToken);
    Task<PaymentPlanResponse?> GetPaymentPlanAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<IReadOnlyList<PaymentPlanResponse>> GetAdminPaymentPlansAsync(int limit, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Administrative payment-plan listing is unavailable.");
    Task<PaymentPlanResponse?> CancelPaymentPlanAsync(int orderId, string reason, DateTime nowUtc, CancellationToken cancellationToken) =>
        throw new NotSupportedException("Administrative payment-plan cancellation is unavailable.");
    Task<OrderSummaryResponse?> FindIdempotentOrderAsync(string userId, string idempotencyKey, string requestFingerprint, CancellationToken cancellationToken);
    Task<OrderSummaryResponse> CreateOrderAtomicallyAsync(string userId, string idempotencyKey, string requestFingerprint, CheckoutCalculation calculation, OrderCheckoutRequest request, DateTime nowUtc, DateTime reservationExpiresAtUtc, CancellationToken cancellationToken);
    Task<PagedOrdersResponse> GetOrdersAsync(string userId, int page, int pageSize, CancellationToken cancellationToken);
    Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken);
    Task<OrderSummaryResponse> CancelOrderAsync(string userId, int orderId, DateTime nowUtc, CancellationToken cancellationToken);
    Task<int> ExpireDueOrdersAsync(DateTime nowUtc, CancellationToken cancellationToken);
}

public sealed class OrderCheckoutOptions
{
    public int? ReservationMinutes { get; set; }
    public int QuoteLifetimeMinutes { get; set; } = 5;
    public int MaxQuantityPerLine { get; set; } = 100;
    public int MaxLines { get; set; } = 50;
    public decimal? StandardShippingAmount { get; set; }
    public decimal? ExpressShippingAmount { get; set; }
    public decimal? TaxRate { get; set; }
    public bool EnableDemoPromotions { get; set; }
}
