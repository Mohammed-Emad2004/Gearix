using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class OrderCheckoutRepository(AppDbContext db, PaymentGatewayOptions? paymentSettings = null,
    ILogger<OrderCheckoutRepository>? logger = null) : IOrderCheckoutRepository
{
    private readonly PaymentGatewayOptions _paymentOptions = paymentSettings ?? new();
    public async Task<IReadOnlyDictionary<int, int>> GetBankProductOwnersAsync(IReadOnlyList<int> productIds,
        CancellationToken cancellationToken) => await db.EgyptianBankCardProducts.AsNoTracking()
        .Where(x => productIds.Contains(x.Id) && x.IsActive && x.Bank != null && x.Bank.IsActive)
        .ToDictionaryAsync(x => x.Id, x => x.BankId, cancellationToken);

    public async Task<PaymentPlanResponse?> GetPaymentPlanAsync(string userId, int orderId,
        CancellationToken cancellationToken)
    {
        var plan = await db.PaymentPlans.AsNoTracking()
            .Where(x => x.OrderId == orderId && x.UserId == userId &&
                        db.Orders.Any(order => order.Id == x.OrderId && order.UserId == userId && order.ActivePaymentPlanId == x.Id))
            .Include(x => x.Installments)
            .SingleOrDefaultAsync(cancellationToken);
        if (plan is null) return null;
        var now = DateTime.UtcNow;
        var firstPaid = plan.Installments.Any(x => x.SequenceNumber == 1 && x.Status == PaymentPlanInstallmentStatuses.Paid);
        var installmentIds = plan.Installments.Select(x => x.Id).ToArray();
        var activeAttempts = await db.PaymentAttempts.AsNoTracking().Where(x =>
            x.PaymentPlanInstallmentId != null && installmentIds.Contains(x.PaymentPlanInstallmentId.Value) &&
            (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
             x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown ||
             x.Status == PaymentAttemptStatuses.Succeeded || x.Status == PaymentAttemptStatuses.NeedsReview))
            .Select(x => new { x.PaymentPlanInstallmentId, x.Status }).ToListAsync(cancellationToken);
        return new PaymentPlanResponse(plan.Id, plan.OrderId,
            plan.PlanType == PaymentPlanTypes.SplitTwoCard ? "Split" : "Snpl", plan.Status,
            plan.TotalAmountMinor, plan.CurrencyCode, plan.ExpiresAtUtc,
            plan.Installments.OrderBy(x => x.SequenceNumber).Select(x =>
            {
                var active = activeAttempts.SingleOrDefault(a => a.PaymentPlanInstallmentId == x.Id);
                var splitEligible = plan.PlanType == PaymentPlanTypes.SplitTwoCard &&
                    (x.SequenceNumber == 1 || x.SequenceNumber == 2 && firstPaid);
                var canPay = plan.Status == PaymentPlanStatuses.Active &&
                    x.Status == PaymentPlanInstallmentStatuses.Unpaid && active is null &&
                    plan.ExpiresAtUtc > now &&
                    (plan.PlanType == PaymentPlanTypes.ScheduledSnpl || splitEligible);
                var display = x.Status == PaymentPlanInstallmentStatuses.Paid ? "Paid" :
                    x.Status == PaymentPlanInstallmentStatuses.Canceled ? "Canceled" :
                    x.Status == PaymentPlanInstallmentStatuses.NeedsReview ? "NeedsReview" :
                    active?.Status == PaymentAttemptStatuses.Unknown ? "Unknown" :
                    active?.Status == PaymentAttemptStatuses.NeedsReview ? "NeedsReview" :
                    active is not null ? "Processing" :
                    plan.PlanType == PaymentPlanTypes.SplitTwoCard && x.SequenceNumber == 2 && !firstPaid ? "Scheduled" :
                    plan.PlanType == PaymentPlanTypes.SplitTwoCard && plan.ExpiresAtUtc <= now ? "Expired" :
                    plan.PlanType == PaymentPlanTypes.SplitTwoCard ? "Due" :
                    x.DueAtUtc > now ? "Scheduled" : x.GraceEndsAtUtc < now ? "Overdue" : "Due";
                return new PaymentPlanInstallmentResponse(
                x.Id, x.SequenceNumber, x.Kind, x.PlannedAmountMinor, x.CurrencyCode, x.DueAtUtc,
                x.GraceEndsAtUtc, x.Status, display, x.DeclaredBankId, x.DeclaredBankProductId,
                x.PaidAtUtc, canPay, active?.Status);
            }).ToArray());
    }

    public async Task<IReadOnlyList<PaymentPlanResponse>> GetAdminPaymentPlansAsync(int limit,
        CancellationToken cancellationToken)
    {
        var keys = await db.PaymentPlans.AsNoTracking().OrderByDescending(x => x.CreatedAtUtc)
            .ThenBy(x => x.Id).Take(limit).Select(x => new { x.OrderId, x.UserId })
            .ToListAsync(cancellationToken);
        var result = new List<PaymentPlanResponse>(keys.Count);
        foreach (var key in keys)
        {
            var plan = await GetPaymentPlanAsync(key.UserId, key.OrderId, cancellationToken);
            if (plan is not null) result.Add(plan);
        }
        return result;
    }

    public async Task<PaymentPlanResponse?> CancelPaymentPlanAsync(int orderId, string reason, DateTime nowUtc,
        CancellationToken cancellationToken)
    {
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        await LockOrderRowAsync(orderId, cancellationToken);
        var order = await db.Orders.SingleOrDefaultAsync(x => x.Id == orderId, cancellationToken);
        if (order is null) throw new OrderCheckoutException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
        if (order.ActivePaymentPlanId is not Guid planId) return null;
        var plan = await db.PaymentPlans.FromSqlInterpolated(
            $"SELECT * FROM dbo.PaymentPlans WITH (UPDLOCK, HOLDLOCK) WHERE Id = {planId}")
            .SingleOrDefaultAsync(cancellationToken);
        if (plan is null || plan.OrderId != orderId)
            throw new InvalidOperationException("The active payment plan ownership is inconsistent.");
        var completeRefundDisposition = plan.Status == PaymentPlanStatuses.Canceled &&
            order.Status == OrderStatuses.PendingPayment &&
            order.PaymentStatus is PaymentStatuses.Refunded or PaymentStatuses.PartiallyRefunded;
        if (plan.Status == PaymentPlanStatuses.Canceled && !completeRefundDisposition)
        {
            await tx.CommitAsync(cancellationToken);
            return await GetPaymentPlanAsync(plan.UserId, orderId, cancellationToken);
        }
        if (plan.Status != PaymentPlanStatuses.Active && !completeRefundDisposition &&
            !(plan.Status == PaymentPlanStatuses.NeedsReview && plan.CancellationReason == PaymentPlanFinancialEvidence.FundedExpiry))
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict,
                "This plan cannot enter cancellation or refund disposition.", "payment_plan_not_active");

        var installments = await db.PaymentPlanInstallments.FromSqlInterpolated(
            $"SELECT * FROM dbo.PaymentPlanInstallments WITH (UPDLOCK, HOLDLOCK) WHERE PaymentPlanId = {planId}")
            .OrderBy(x => x.SequenceNumber).ToListAsync(cancellationToken);
        var funds = await PaymentPlanFinancialEvidence.ReadAsync(db, order, plan, cancellationToken);
        if (funds == null || await PaymentPlanFinancialEvidence.HasRefundExposureAsync(db, orderId, cancellationToken) ||
            order.Status != OrderStatuses.PendingPayment ||
            (completeRefundDisposition
                ? funds.Captured == 0 || funds.Captured != funds.Refunded ||
                  order.PaymentStatus != (funds.Captured == funds.Refunded ? PaymentStatuses.Refunded : PaymentStatuses.PartiallyRefunded)
                : funds.Refunded != 0 || order.PaymentStatus != (funds.Captured == 0 ? PaymentStatuses.Unpaid : PaymentStatuses.PartiallyPaid)))
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict,
                "Resolve all payment evidence before canceling this plan.", "payment_attempt_unresolved");

        if (!completeRefundDisposition)
        {
            foreach (var installment in installments.Where(x => x.Status == PaymentPlanInstallmentStatuses.Unpaid))
            {
                installment.Status = PaymentPlanInstallmentStatuses.Canceled;
                installment.CanceledAtUtc = nowUtc;
                installment.UpdatedAtUtc = nowUtc;
            }
            plan.Status = PaymentPlanStatuses.Canceled;
            plan.CancellationReason = reason;
            plan.CanceledAtUtc = nowUtc;
            plan.UpdatedAtUtc = nowUtc;
        }
        if (funds.Captured == funds.Refunded) order.Status = OrderStatuses.Cancelled;
        if (!completeRefundDisposition && plan.PlanType == PaymentPlanTypes.ScheduledSnpl)
            await PaymentNotificationOutbox.EnqueueAsync(db, order, plan,
                PaymentNotificationTypes.PlanCanceled, $"plan:{plan.Id:N}:canceled", nowUtc,
                cancellationToken: cancellationToken);
        if (order.Status == OrderStatuses.Cancelled)
            await RestorePlanInventoryAsync(orderId, cancellationToken);
        await db.SaveChangesAsync(cancellationToken);
        await tx.CommitAsync(cancellationToken);
        return await GetPaymentPlanAsync(plan.UserId, orderId, cancellationToken);
    }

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
        return await SummaryAsync(existing, cancellationToken);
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
                        "Price or availability changed during checkout. Request a refreshed quote.",
                        "checkout_quote_changed");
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
                InventoryReservationExpiresAt = calculation.PaymentPlan?.ExpiresAtUtc ?? reservationExpiresAtUtc,
                CustomerNameSnapshot = Normalize(request.CustomerName),
                CustomerEmailSnapshot = request.CustomerEmail.Trim().ToLowerInvariant(),
                CustomerPhoneSnapshot = Normalize(request.CustomerPhone),
                ShippingStreetSnapshot = Normalize(request.ShippingStreet),
                ShippingBuildingSnapshot = NormalizeNullable(request.ShippingBuilding),
                ShippingCitySnapshot = Normalize(request.ShippingCity),
                ShippingGovernorateSnapshot = Normalize(request.ShippingGovernorate),
                IdempotencyKey = idempotencyKey,
                RequestFingerprint = requestFingerprint,
                PaymentMode = calculation.PaymentPlan?.PlanType == "SplitTwoCard" ? "Split" :
                    calculation.PaymentPlan?.PlanType == "ScheduledSnpl" ? "Snpl" : null,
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
            if (calculation.PaymentPlan is { } planInput)
            {
                var plan = new PaymentPlan
                {
                    Id = Guid.NewGuid(), OrderId = order.Id, UserId = userId, PlanType = planInput.PlanType,
                    Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = Money.ToPaymentMinorUnits(calculation.Total, calculation.Currency),
                    CurrencyCode = calculation.Currency, InstallmentCount = planInput.InstallmentCount,
                    IntervalDays = planInput.IntervalDays, ExpiresAtUtc = planInput.ExpiresAtUtc,
                    CreatedAtUtc = nowUtc, UpdatedAtUtc = nowUtc,
                    Installments = planInput.Installments.Select(item => new PaymentPlanInstallment
                    {
                        Id = Guid.NewGuid(), OrderId = order.Id, SequenceNumber = item.SequenceNumber,
                        Kind = item.Kind, PlannedAmountMinor = item.AmountMinor, CurrencyCode = calculation.Currency,
                        DueAtUtc = item.DueAtUtc, GraceEndsAtUtc = item.GraceEndsAtUtc,
                        Status = PaymentPlanInstallmentStatuses.Unpaid, DeclaredBankId = item.DeclaredBankId,
                        DeclaredBankProductId = item.DeclaredBankProductId,
                        CreatedAtUtc = nowUtc, UpdatedAtUtc = nowUtc
                    }).ToList()
                };
                db.PaymentPlans.Add(plan);
                await db.SaveChangesAsync(cancellationToken);
                order.ActivePaymentPlanId = plan.Id;
                if (plan.PlanType == PaymentPlanTypes.ScheduledSnpl)
                    await PaymentNotificationOutbox.EnqueueAsync(db, order, plan,
                        PaymentNotificationTypes.SnplScheduleCreated, $"plan:{plan.Id:N}:schedule-created",
                        nowUtc, cancellationToken: cancellationToken);
                await db.SaveChangesAsync(cancellationToken);
            }
            await transaction.CommitAsync(cancellationToken);
            return await SummaryAsync(order, cancellationToken);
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
        var summaries = orders.Select(ToResponse).ToArray();
        if (_paymentOptions.SchemaReady)
            await PaymentBalanceShadow.ObserveAsync(db, logger, PaymentBalanceShadow.Path.Summary,
                orders.ToArray(), cancellationToken, summaries: summaries);
        return new PagedOrdersResponse(page, pageSize, total, summaries);
    }

    public async Task<OrderSummaryResponse?> GetOrderAsync(string userId, int orderId, CancellationToken cancellationToken)
    {
        var order = await db.Orders.AsNoTracking().Include(x => x.OrderItems)
            .FirstOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken);
        return order is null ? null : await SummaryAsync(order, cancellationToken);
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
            return await SummaryAsync(order, cancellationToken);
        }
        if (order.Status != OrderStatuses.PendingPayment || order.PaymentStatus != PaymentStatuses.Unpaid)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict, "This order can no longer be cancelled.");
        var eligible = ReleasableOrders().Where(x => x.Id == orderId && x.UserId == userId);
        if (!await TryReleaseAsync(eligible, orderId, OrderStatuses.Cancelled, cancellationToken))
            throw new OrderCheckoutException(System.Net.HttpStatusCode.Conflict,
                "Payment is unresolved; reconcile it before releasing this reservation.");

        await transaction.CommitAsync(cancellationToken);
        order.Status = OrderStatuses.Cancelled;
        return await SummaryAsync(order, cancellationToken);
    }

    private IQueryable<Order> ReleasableOrders() =>
        InventoryReservationPolicy.ReleasableOrders(db, _paymentOptions.SchemaReady);

    public async Task<int> ExpireDueOrdersAsync(DateTime nowUtc, CancellationToken cancellationToken)
    {
        var eligible = ReleasableOrders().Where(x => x.ActivePaymentPlanId == null);
        var ids = await InventoryReservationPolicy.DueBatch(eligible, nowUtc).ToListAsync(cancellationToken);

        var expired = 0;
        foreach (var id in ids)
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
            await LockOrderRowAsync(id, cancellationToken);
            var due = eligible.Where(o => o.Id == id && o.InventoryReservationExpiresAt <= nowUtc);
            if (await TryReleaseAsync(due, id, OrderStatuses.Expired, cancellationToken))
                expired++;
            else
                logger?.LogInformation("Reservation {OrderId} skipped after locked eligibility recheck.", id);
            await transaction.CommitAsync(cancellationToken);
        }
        expired += await ExpireDuePaymentPlansAsync(nowUtc, cancellationToken);
        return expired;
    }

    private async Task<int> ExpireDuePaymentPlansAsync(DateTime nowUtc, CancellationToken cancellationToken)
    {
        if (!_paymentOptions.SchemaReady)
            throw new OrderCheckoutException(System.Net.HttpStatusCode.ServiceUnavailable,
                "Payment verification is unavailable. Payment-plan reservations remain protected.");

        var candidates = await db.PaymentPlans.AsNoTracking()
            .Where(plan => plan.Status == PaymentPlanStatuses.Active &&
                plan.ExpiresAtUtc <= nowUtc)
            .OrderBy(plan => plan.ExpiresAtUtc).ThenBy(plan => plan.OrderId)
            .Select(plan => new { plan.OrderId, PlanId = plan.Id }).Take(100).ToListAsync(cancellationToken);

        var expired = 0;
        foreach (var candidate in candidates)
        {
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
            await LockOrderRowAsync(candidate.OrderId, cancellationToken);
            var order = await db.Orders.SingleOrDefaultAsync(x => x.Id == candidate.OrderId, cancellationToken);
            var plan = await db.PaymentPlans.FromSqlInterpolated(
                    $"SELECT * FROM [dbo].[PaymentPlans] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {candidate.PlanId}")
                .SingleOrDefaultAsync(cancellationToken);
            if (order is null || plan is null || order.ActivePaymentPlanId != plan.Id || plan.OrderId != order.Id ||
                plan.Status != PaymentPlanStatuses.Active || order.Status != OrderStatuses.PendingPayment ||
                order.PaymentStatus is not (PaymentStatuses.Unpaid or PaymentStatuses.PartiallyPaid))
            {
                await transaction.CommitAsync(cancellationToken);
                continue;
            }

            var installments = await db.PaymentPlanInstallments.FromSqlInterpolated(
                    $"SELECT * FROM [dbo].[PaymentPlanInstallments] WITH (UPDLOCK, HOLDLOCK) WHERE [PaymentPlanId] = {plan.Id} AND [OrderId] = {order.Id}")
                .OrderBy(x => x.SequenceNumber).ToListAsync(cancellationToken);
            var funds = await PaymentPlanFinancialEvidence.ReadAsync(db, order, plan, cancellationToken);
            if (funds == null || funds.Refunded != 0 || funds.Captured >= plan.TotalAmountMinor ||
                (funds.Captured == 0 && await db.PaymentAttempts.AnyAsync(x => x.OrderId == order.Id &&
                    x.PaymentPlanInstallmentId != null && (x.Status == PaymentAttemptStatuses.Unknown ||
                        x.Status == PaymentAttemptStatuses.NeedsReview || x.Status == PaymentAttemptStatuses.Processing ||
                        x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction), cancellationToken)) ||
                installments.Any(x => x.Status == PaymentPlanInstallmentStatuses.Canceled) ||
                order.PaymentStatus != (funds.Captured == 0 ? PaymentStatuses.Unpaid : PaymentStatuses.PartiallyPaid) ||
                (plan.ExpiresAtUtc > nowUtc && (funds.Captured > 0 || !(order.InventoryReservationExpiresAt <= nowUtc))) ||
                await PaymentPlanFinancialEvidence.HasRefundExposureAsync(db, order.Id, cancellationToken))
                continue;

            if (funds.Captured > 0)
            {
                plan.Status = PaymentPlanStatuses.NeedsReview;
                plan.CancellationReason = PaymentPlanFinancialEvidence.FundedExpiry;
                plan.UpdatedAtUtc = nowUtc;
                await db.SaveChangesAsync(cancellationToken);
                await transaction.CommitAsync(cancellationToken);
                continue;
            }

            foreach (var installment in installments.Where(x => x.Status == PaymentPlanInstallmentStatuses.Unpaid))
            {
                installment.Status = PaymentPlanInstallmentStatuses.Canceled;
                installment.CanceledAtUtc = nowUtc;
                installment.UpdatedAtUtc = nowUtc;
            }
            plan.Status = PaymentPlanStatuses.Defaulted;
            plan.CancellationReason = "PlanExpired";
            plan.UpdatedAtUtc = nowUtc;
            order.Status = OrderStatuses.Expired;
            await RestorePlanInventoryAsync(order.Id, cancellationToken);
            await db.SaveChangesAsync(cancellationToken);
            await transaction.CommitAsync(cancellationToken);
            expired++;
        }
        return expired;
    }

    private async Task RestorePlanInventoryAsync(int orderId, CancellationToken ct)
    {
        var lines = await db.OrderItems.AsNoTracking().Where(x => x.OrderId == orderId)
            .OrderBy(x => x.ProductId).Select(x => new { x.ProductId, x.Quantity }).ToListAsync(ct);
        if (lines.Count == 0) throw new InvalidOperationException("Missing reservation items.");
        foreach (var line in lines)
        {
            if (line.Quantity <= 0 || await db.Products.Where(x => x.Id == line.ProductId)
                .ExecuteUpdateAsync(u => u.SetProperty(x => x.StockQuantity, x => x.StockQuantity + line.Quantity), ct) != 1)
                throw new InvalidOperationException("Payment-plan inventory restoration failed.");
        }
    }

    private async Task<bool> TryReleaseAsync(IQueryable<Order> eligible, int orderId, string status, CancellationToken token)
    {
        // Repeat the entire eligibility predicate in the write under the order
        // lock shared with registration and settlement. Never trust the scan.
        var changed = await eligible.ExecuteUpdateAsync(u => u.SetProperty(o => o.Status, status), token);
        if (changed == 0) return false;
        if (changed != 1) throw new InvalidOperationException("Unexpected reservation update count.");

        var lines = await db.OrderItems.AsNoTracking().Where(i => i.OrderId == orderId)
            .OrderBy(i => i.ProductId).Select(i => new { i.ProductId, i.Quantity }).ToListAsync(token);
        if (lines.Count == 0) throw new InvalidOperationException("Missing reservation items.");
        foreach (var line in lines)
        {
            if (line.Quantity <= 0 || await db.Products.Where(p => p.Id == line.ProductId)
                .ExecuteUpdateAsync(u => u.SetProperty(p => p.StockQuantity, p => p.StockQuantity + line.Quantity), token) != 1)
                throw new InvalidOperationException("Inventory restoration failed.");
        }
        return true;
    }

    private async Task<OrderSummaryResponse> SummaryAsync(Order order, CancellationToken token)
    {
        var response = ToResponse(order);
        if (_paymentOptions.SchemaReady)
            await PaymentBalanceShadow.ObserveAsync(db, logger, PaymentBalanceShadow.Path.Summary,
                [order], token, summaries: [response]);
        return response;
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
                decimal.Round(x.Unitprice * x.Quantity, 2, MidpointRounding.AwayFromZero))).ToArray(),
            order.PaymentMode);
    }

    private static bool IsUniqueViolation(DbUpdateException exception) =>
        exception.InnerException is SqlException { Number: 2601 or 2627 };

    private async Task LockOrderRowAsync(int orderId, CancellationToken cancellationToken) =>
        _ = await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", cancellationToken);

    private static string Normalize(string value) => string.Join(' ', value.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries));
    private static string? NormalizeNullable(string? value) => string.IsNullOrWhiteSpace(value) ? null : Normalize(value);
}
