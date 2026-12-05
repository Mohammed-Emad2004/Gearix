using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class OrderCheckoutRepository(AppDbContext db, PaymentGatewayOptions? paymentSettings = null) : IOrderCheckoutRepository
{
    private readonly PaymentGatewayOptions _paymentOptions = paymentSettings ?? new();
    public async Task<IReadOnlyList<CheckoutLineSnapshot>> LoadLinesAsync(
        IReadOnlyList<OrderLineRequest> items, CancellationToken cancellationToken)
    {
        var ids = items.Select(x => x.ProductId).Distinct().ToArray();
        var products = await db.Products.AsNoTracking()
            .Where(x => ids.Contains(x.Id))
            .Select(x => new { x.Id, x.Name, x.Price, x.StockQuantity })
            .ToListAsync(cancellationToken);
        var quantities = items.ToDictionary(x => x.ProductId, x => x.Quantity);
        return products.Select(x => new CheckoutLineSnapshot(
            x.Id, x.Name, x.Price, quantities[x.Id], x.StockQuantity)).ToArray();
    }

    public async Task<OrderSummaryResponse?> FindIdempotentOrderAsync(
        string userId, string idempotencyKey, string requestFingerprint, CancellationToken cancellationToken)
    {
        var existing = await db.Orders.AsNoTracking()
            .Include(x => x.OrderItems)
            .FirstOrDefaultAsync(x => x.UserId == userId && x.IdempotencyKey == idempotencyKey, cancellationToken);
        if (existing is null) return null;
        if (!string.Equals(existing.RequestFingerprint, requestFingerprint, StringComparison.Ordinal))
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict,
                "Idempotency-Key was already used with a different checkout request.");
        return ToResponse(existing);
    }

    public async Task<OrderSummaryResponse> CreateOrderAtomicallyAsync(
        string userId, string idempotencyKey, string requestFingerprint, CheckoutCalculation calculation,
        OrderCheckoutRequest request, DateTime nowUtc, DateTime reservationExpiresAtUtc,
        CancellationToken cancellationToken)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        try
        {
            var prior = await FindIdempotentOrderAsync(userId, idempotencyKey, requestFingerprint, cancellationToken);
            if (prior is not null)
            {
                await transaction.CommitAsync(cancellationToken);
                return prior;
            }

            foreach (var line in calculation.Lines)
            {
                var changed = await db.Products
                    .Where(product => product.Id == line.ProductId && product.StockQuantity >= line.Quantity &&
                                      product.Price == line.UnitPrice && product.Name == line.ProductName)
                    .ExecuteUpdateAsync(update => update.SetProperty(
                        product => product.StockQuantity, product => product.StockQuantity - line.Quantity), cancellationToken);
                if (changed != 1)
                    throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict,
                        "Price or availability changed during checkout. Request a refreshed quote.");
            }

            var order = new Order
            {
                UserId = userId,
                OrderDate = nowUtc,
                Status = OrderStatuses.PendingPayment,
                PaymentStatus = PaymentStatuses.Unpaid,
                CurrencyCode = calculation.Currency,
                SubtotalAmount = calculation.Subtotal,
                DiscountAmount = calculation.Discount,
                ShippingAmount = calculation.Shipping,
                TaxAmount = calculation.Tax,
                TotalAmount = calculation.Total,
                PromotionCode = calculation.PromotionCode,
                InventoryReservationExpiresAt = reservationExpiresAtUtc,
                CustomerNameSnapshot = Normalize(request.CustomerName),
                CustomerEmailSnapshot = request.CustomerEmail.Trim().ToLowerInvariant(),
                CustomerPhoneSnapshot = Normalize(request.CustomerPhone),
                ShippingStreetSnapshot = Normalize(request.ShippingStreet),
                ShippingBuildingSnapshot = NormalizeNullable(request.ShippingBuilding),
                ShippingCitySnapshot = Normalize(request.ShippingCity),
                ShippingGovernorateSnapshot = Normalize(request.ShippingGovernorate),
                IdempotencyKey = idempotencyKey,
                RequestFingerprint = requestFingerprint,
                OrderItems = calculation.Lines.Select(line => new OrderItem
                {
                    ProductId = line.ProductId,
                    ProductNameSnapshot = line.ProductName,
                    Quantity = line.Quantity,
                    Unitprice = line.UnitPrice
                }).ToList()
            };
            db.Orders.Add(order);
            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            return ToResponse(order);
        }
        catch (DbUpdateException exception) when (IsUniqueViolation(exception))
        {
            await transaction.RollbackAsync(cancellationToken);
            db.ChangeTracker.Clear();
            var existing = await FindIdempotentOrderAsync(userId, idempotencyKey, requestFingerprint, cancellationToken);
            if (existing is not null) return existing;
            throw;
        }
        catch
        {
            await transaction.RollbackAsync(cancellationToken);
            throw;
        }
    }

    public async Task<PagedOrdersResponse> GetOrdersAsync(string userId, int page, int pageSize, CancellationToken cancellationToken)
    {
        if ((long)(page - 1) * pageSize > int.MaxValue)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.BadRequest, "Requested page is too large.");
        var query = db.Orders.AsNoTracking().Where(x => x.UserId == userId);
        var total = await query.CountAsync(cancellationToken);
        var orders = await query.OrderByDescending(x => x.OrderDate).ThenByDescending(x => x.Id)
            .Skip((page - 1) * pageSize).Take(pageSize)
            .Include(x => x.OrderItems).ToListAsync(cancellationToken);
        return new PagedOrdersResponse(page, pageSize, total, orders.Select(ToResponse).ToArray());
    }

    public async Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken)
    {
        var order = await db.Orders.AsNoTracking().Include(x => x.OrderItems)
            .FirstOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken);
        return order is null ? null : ToResponse(order);
    }

    public async Task<OrderSummaryResponse> CancelOrderAsync(string userId, int orderId, DateTime nowUtc, CancellationToken cancellationToken)
    {
        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        await LockOrderRowAsync(orderId, cancellationToken);
        var order = await db.Orders.AsNoTracking().Include(x => x.OrderItems)
            .FirstOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken);
        if (order is null)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
        if (order.Status == OrderStatuses.Cancelled)
        {
            await transaction.CommitAsync(cancellationToken);
            return ToResponse(order);
        }
        if (order.Status != OrderStatuses.PendingPayment || order.PaymentStatus != PaymentStatuses.Unpaid)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict, "This order can no longer be cancelled.");
        if (await HasPaymentThatMayCompleteAsync(orderId, cancellationToken))
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict, "Payment is unresolved; reconcile it before releasing this reservation.");

        var cancellationQuery = db.Orders.Where(x => x.Id == orderId && x.UserId == userId &&
                    x.Status == OrderStatuses.PendingPayment && x.PaymentStatus == PaymentStatuses.Unpaid);
        if (_paymentOptions.SchemaReady)
            cancellationQuery = cancellationQuery.Where(x => !db.PaymentAttempts.Any(a => a.OrderId == x.Id &&
                (a.Status == PaymentAttemptStatuses.Created || a.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 a.Status == PaymentAttemptStatuses.Processing || a.Status == PaymentAttemptStatuses.Unknown ||
                 a.Status == PaymentAttemptStatuses.NeedsReview)));
        var changed = await cancellationQuery.ExecuteUpdateAsync(update => update.SetProperty(x => x.Status, OrderStatuses.Cancelled), cancellationToken);
        if (changed == 1)
        {
            foreach (var line in order.OrderItems)
                await db.Products.Where(x => x.Id == line.ProductId)
                    .ExecuteUpdateAsync(update => update.SetProperty(x => x.StockQuantity, x => x.StockQuantity + line.Quantity), cancellationToken);
        }
        else
        {
            var currentStatus = await db.Orders.AsNoTracking()
                .Where(x => x.Id == orderId && x.UserId == userId)
                .Select(x => x.Status)
                .FirstOrDefaultAsync(cancellationToken);
            if (currentStatus != OrderStatuses.Cancelled)
                throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict, "This order can no longer be cancelled.");
        }
        await transaction.CommitAsync(cancellationToken);
        return await GetOrderAsync(userId, orderId, cancellationToken)
            ?? throw new OrderCheckoutException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
    }

    public async Task<int> ExpireDueOrdersAsync(DateTime nowUtc, CancellationToken cancellationToken)
    {
        var ids = await db.Orders.AsNoTracking()
            .Where(x => x.Status == OrderStatuses.PendingPayment && x.PaymentStatus == PaymentStatuses.Unpaid &&
                        x.InventoryReservationExpiresAt <= nowUtc)
            .OrderBy(x => x.InventoryReservationExpiresAt).Select(x => x.Id).Take(100).ToListAsync(cancellationToken);
        var expired = 0;
        foreach (var id in ids)
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
            await LockOrderRowAsync(id, cancellationToken);
            var order = await db.Orders.AsNoTracking().Include(x => x.OrderItems)
                .FirstOrDefaultAsync(x => x.Id == id, cancellationToken);
            if (order is null || order.Status != OrderStatuses.PendingPayment ||
                order.PaymentStatus != PaymentStatuses.Unpaid || order.InventoryReservationExpiresAt > nowUtc)
            {
                await transaction.CommitAsync(cancellationToken);
                continue;
            }
            if (await HasPaymentThatMayCompleteAsync(id, cancellationToken))
            {
                await transaction.CommitAsync(cancellationToken);
                continue;
            }
            var expirationQuery = db.Orders.Where(x => x.Id == id && x.Status == OrderStatuses.PendingPayment &&
                    x.PaymentStatus == PaymentStatuses.Unpaid && x.InventoryReservationExpiresAt <= nowUtc);
            if (_paymentOptions.SchemaReady)
                expirationQuery = expirationQuery.Where(x => !db.PaymentAttempts.Any(a => a.OrderId == x.Id &&
                        (a.Status == PaymentAttemptStatuses.Created || a.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                         a.Status == PaymentAttemptStatuses.Processing || a.Status == PaymentAttemptStatuses.Unknown ||
                         a.Status == PaymentAttemptStatuses.NeedsReview)));
            var changed = await expirationQuery.ExecuteUpdateAsync(update => update.SetProperty(x => x.Status, OrderStatuses.Expired), cancellationToken);
            if (changed == 1)
            {
                foreach (var line in order.OrderItems)
                    await db.Products.Where(x => x.Id == line.ProductId)
                        .ExecuteUpdateAsync(update => update.SetProperty(x => x.StockQuantity, x => x.StockQuantity + line.Quantity), cancellationToken);
                expired++;
            }
            await transaction.CommitAsync(cancellationToken);
        }
        return expired;
    }

    private static OrderSummaryResponse ToResponse(Order order)
    {
        var total = order.TotalAmount;
        return new OrderSummaryResponse(
            order.Id, DateTime.SpecifyKind(order.OrderDate, DateTimeKind.Utc), order.Status,
            order.PaymentStatus, order.CurrencyCode, order.SubtotalAmount,
            order.DiscountAmount, order.ShippingAmount, order.TaxAmount,
            total, order.PaymentStatus is PaymentStatuses.Unpaid ? 0m :
                order.PaymentStatus is PaymentStatuses.Paid ? total : null,
            order.PaymentStatus is PaymentStatuses.Unpaid ? total :
                order.PaymentStatus is PaymentStatuses.Paid ? 0m : null,
            order.InventoryReservationExpiresAt is { } expiresAt
                ? DateTime.SpecifyKind(expiresAt, DateTimeKind.Utc)
                : null,
            order.CustomerNameSnapshot ?? "", order.CustomerEmailSnapshot ?? "", order.CustomerPhoneSnapshot ?? "",
            order.ShippingStreetSnapshot ?? "", order.ShippingBuildingSnapshot,
            order.ShippingCitySnapshot ?? "", order.ShippingGovernorateSnapshot ?? "",
            order.OrderItems.OrderBy(x => x.Id).Select(x => new OrderLineResponse(
                x.ProductId, x.ProductNameSnapshot ?? "", x.Quantity, null, x.Unitprice,
                decimal.Round(x.Unitprice * x.Quantity, 2, MidpointRounding.AwayFromZero))).ToArray());
    }

    private static bool IsUniqueViolation(DbUpdateException exception) =>
        exception.InnerException is SqlException { Number: 2601 or 2627 };

    private async Task LockOrderRowAsync(int orderId, CancellationToken cancellationToken) =>
        _ = await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", cancellationToken);

    private Task<bool> HasPaymentThatMayCompleteAsync(int orderId, CancellationToken cancellationToken) =>
        !_paymentOptions.SchemaReady ? Task.FromResult(false) : db.PaymentAttempts.AnyAsync(a => a.OrderId == orderId &&
            (a.Status == PaymentAttemptStatuses.Created || a.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
             a.Status == PaymentAttemptStatuses.Processing || a.Status == PaymentAttemptStatuses.Unknown ||
             a.Status == PaymentAttemptStatuses.NeedsReview), cancellationToken);

    private static string Normalize(string value) => string.Join(' ', value.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries));
    private static string? NormalizeNullable(string? value) => string.IsNullOrWhiteSpace(value) ? null : Normalize(value);
}
