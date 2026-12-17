namespace Shopify.Application.DTO.Orders;

public sealed record CheckoutQuoteResponse(
    IReadOnlyList<OrderLineResponse> Items,
    decimal Subtotal,
    decimal Discount,
    decimal Shipping,
    decimal Tax,
    decimal Total,
    string Currency,
    DateTime ExpiresAtUtc,
    string QuoteToken);

public sealed record OrderLineResponse(
    int ProductId,
    string ProductName,
    int Quantity,
    int? AvailableQuantity,
    decimal UnitPrice,
    decimal LineTotal);

public sealed record OrderSummaryResponse(
    int OrderId,
    DateTime CreatedAtUtc,
    string Status,
    string? PaymentStatus,
    string? Currency,
    decimal? Subtotal,
    decimal? Discount,
    decimal? Shipping,
    decimal? Tax,
    decimal Total,
    decimal? ConfirmedPaidAmount,
    decimal? RemainingAmount,
    DateTime? ReservationExpiresAtUtc,
    string CustomerName,
    string CustomerEmail,
    string CustomerPhone,
    string ShippingStreet,
    string? ShippingBuilding,
    string ShippingCity,
    string ShippingGovernorate,
    IReadOnlyList<OrderLineResponse> Items,
    string? PaymentMode = null);

public sealed record PagedOrdersResponse(
    int Page,
    int PageSize,
    int TotalCount,
    IReadOnlyList<OrderSummaryResponse> Items);
