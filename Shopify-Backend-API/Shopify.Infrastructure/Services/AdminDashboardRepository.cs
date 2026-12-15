using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class AdminDashboardRepository(AppDbContext db, IRefundRepository refundRepository)
    : IAdminDashboardRepository
{
    private static readonly IReadOnlyList<RoleMatrixEntryView> StaticRoleMatrix =
    [
        new(
            "Customer (No Role)",
            "Customer Storefront Only",
            ["Browse catalog", "Manage own cart & checkout", "View own orders"],
            ["View admin dashboard", "View other customers' orders", "View payment/refund records", "View permissions", "Create or approve refunds"]),
        new(
            "Admin (CatalogAdmin)",
            "Catalog Management Only",
            ["Manage products, restock & categories (CatalogAdmin policy)"],
            ["View financial dashboard", "View admin orders & payment records", "View refund history or external refunds", "View permissions matrix", "Create or approve refunds"]),
        new(
            "FinancialAudit",
            "Read-Only Financial Audit",
            ["Sign in to Admin Dashboard", "View dashboard KPIs & orders", "View payment attempts & transactions", "View refund history & transitions", "View external Stripe refunds", "View permissions & safe audit events"],
            ["Create refund request", "Approve or dispatch refund", "Trigger manual reconcile", "Resolve NeedsReview", "Grant or modify roles"]),
        new(
            "FinancialRefundAdmin",
            "Privileged Financial Write",
            ["All FinancialAudit read capabilities", "Request refund (subject to Refunds:Enabled & dual-control)", "Approve & dispatch separate refund request", "Reconcile & resolve NeedsReview"],
            ["Approve own refund request (dual-control blocked)", "Assign FinancialRefundAdmin via UI"])
    ];

    private static readonly IReadOnlyList<EndpointPolicyView> StaticEndpointPolicies =
    [
        new("GET", "/api/Auth/Me", "Authenticated User", "Returns authenticated user identity and server-evaluated role capabilities."),
        new("GET", "/api/admin/dashboard/overview", "FinancialRefundRead", "Read-only order, payment, and refund summary KPIs."),
        new("GET", "/api/admin/orders", "FinancialRefundRead", "Server-filtered, paginated administrative orders view."),
        new("GET", "/api/admin/orders/{orderId}", "FinancialRefundRead", "Comprehensive read-only order, payment, refund, and external refund detail."),
        new("GET", "/api/admin/orders/{orderId}/refunds", "FinancialRefundRead", "Refund requests and transition timeline for an order."),
        new("GET", "/api/admin/orders/{orderId}/external-refunds", "FinancialRefundRead", "External Stripe refunds and NeedsReview reconciliation status."),
        new("GET", "/api/admin/orders/{orderId}/refund-capacity", "FinancialRefundRead (+ Refunds:Enabled)", "Live provider-verified capacity (returns 503 while Refunds:Enabled=false)."),
        new("GET", "/api/admin/permissions", "FinancialRefundRead", "Read-only administrative users, effective roles, and policy matrix."),
        new("GET", "/api/admin/audit", "FinancialRefundRead", "Safe read-only refund transitions, external discoveries, and webhook audit events."),
        new("POST", "/api/admin/orders/{orderId}/refunds", "FinancialRefund", "Reserve a refund request (requires FinancialRefundAdmin + Refunds:Enabled)."),
        new("POST", "/api/admin/orders/{orderId}/refunds/{id}/approve-and-dispatch", "FinancialRefund", "Second-admin refund approval & dispatch (FinancialRefundAdmin only)."),
        new("POST", "/api/admin/orders/{orderId}/refunds/{id}/reconcile", "FinancialRefund", "Manual provider reconciliation trigger (FinancialRefundAdmin only)."),
        new("POST", "/api/admin/orders/{orderId}/refunds/{id}/resolve-review", "FinancialRefund", "Manual NeedsReview resolution (FinancialRefundAdmin only)."),
        new("POST", "/api/Product", "CatalogAdmin", "Create/update catalog products (Admin role only; does not grant financial access).")
    ];

    public async Task<AdminDashboardOverviewDto> GetOverviewAsync(bool refundsEnabled, DateTime nowUtc, CancellationToken ct)
    {
        var orders = db.Orders.AsNoTracking();
        var requests = db.PaymentRefundRequests.AsNoTracking();
        var external = db.ExternalProviderRefunds.AsNoTracking();

        var totalOrders = await orders.CountAsync(ct);
        var paidOrders = await orders.CountAsync(o => o.PaymentStatus == PaymentStatuses.Paid, ct);
        var unpaidOrders = await orders.CountAsync(o => o.PaymentStatus == PaymentStatuses.Unpaid || o.PaymentStatus == null, ct);
        var partiallyRefunded = await orders.CountAsync(o => o.PaymentStatus == PaymentStatuses.PartiallyRefunded, ct);
        var refundedOrders = await orders.CountAsync(o => o.PaymentStatus == PaymentStatuses.Refunded, ct);
        var requiresReviewOrders = await orders.CountAsync(o => o.PaymentStatus == PaymentStatuses.RequiresReview, ct);

        var pendingRefunds = await requests.CountAsync(r =>
            r.Status == RefundRequestStatuses.Reserved ||
            r.Status == RefundRequestStatuses.Dispatching ||
            r.Status == RefundRequestStatuses.Pending, ct);
        var unknownRefunds = await requests.CountAsync(r => r.Status == RefundRequestStatuses.Unknown, ct);
        var needsReviewRefunds = await requests.CountAsync(r => r.Status == RefundRequestStatuses.NeedsReview, ct);
        var externalNeedsReview = await external.CountAsync(e => e.ReconciliationStatus == "NeedsReview", ct);

        return new AdminDashboardOverviewDto(
            totalOrders,
            paidOrders,
            unpaidOrders,
            partiallyRefunded,
            refundedOrders,
            requiresReviewOrders,
            pendingRefunds,
            unknownRefunds,
            needsReviewRefunds,
            externalNeedsReview,
            refundsEnabled,
            nowUtc);
    }

    public async Task<AdminOrderDetailView?> GetOrderDetailAsync(int orderId, bool refundsEnabled, bool canWrite, CancellationToken ct)
    {
        var order = await db.Orders.AsNoTracking()
            .Include(o => o.OrderItems)
            .ThenInclude(i => i.Product)
            .SingleOrDefaultAsync(o => o.Id == orderId, ct);
        if (order is null) return null;

        var customer = await db.Users.AsNoTracking()
            .Where(u => u.Id == order.UserId)
            .Select(u => new { u.Email, u.FirstName, u.LastName, u.PhoneNumber })
            .SingleOrDefaultAsync(ct);

        var customerName = !string.IsNullOrWhiteSpace(order.CustomerNameSnapshot)
            ? order.CustomerNameSnapshot
            : customer is null ? null : $"{customer.FirstName} {customer.LastName}".Trim();
        if (string.IsNullOrWhiteSpace(customerName)) customerName = customer?.Email;
        var customerEmail = !string.IsNullOrWhiteSpace(order.CustomerEmailSnapshot) ? order.CustomerEmailSnapshot : customer?.Email;
        var customerPhone = !string.IsNullOrWhiteSpace(order.CustomerPhoneSnapshot) ? order.CustomerPhoneSnapshot : customer?.PhoneNumber;

        var items = order.OrderItems
            .OrderBy(i => i.Id)
            .Select(i => new AdminOrderItemView(
                i.Id,
                i.ProductId,
                i.ProductNameSnapshot ?? i.Product?.Name ?? $"Product #{i.ProductId}",
                i.Quantity,
                i.Unitprice,
                i.Unitprice * i.Quantity))
            .ToArray();

        var attempts = await db.PaymentAttempts.AsNoTracking()
            .Where(a => a.OrderId == orderId)
            .OrderByDescending(a => a.CreatedAtUtc)
            .Select(a => new AdminPaymentAttemptView(
                a.Id,
                a.Provider,
                a.AmountMinor,
                a.CurrencyCode,
                a.Status,
                a.ProviderCheckoutSessionReference,
                a.ProviderPaymentIntentReference,
                a.SafeFailureCategory,
                a.CreatedAtUtc,
                a.UpdatedAtUtc))
            .ToListAsync(ct);

        var transactions = await db.PaymentTransactions.AsNoTracking()
            .Where(t => t.OrderId == orderId)
            .OrderByDescending(t => t.ProviderTransactionAtUtc)
            .Select(t => new AdminPaymentTransactionView(
                t.Id,
                t.PaymentAttemptId,
                t.RelatedTransactionId,
                t.Provider,
                t.ProviderTransactionReference,
                t.ProviderChargeReference,
                t.Type,
                t.Status,
                t.AmountMinor,
                t.CurrencyCode,
                t.ProviderTransactionAtUtc,
                t.ProviderCreatedAtUtc,
                t.ProviderCollectedAtUtc,
                t.VerifiedAtUtc))
            .ToListAsync(ct);

        var refundRequests = await refundRepository.GetOrderRequestsAsync(orderId, ct);
        var externalRefunds = await refundRepository.GetExternalRefundsAsync(orderId, ct);

        var chargeIds = transactions
            .Where(t => t.Type == PaymentTransactionTypes.Charge &&
                        t.Status == PaymentTransactionStatuses.Succeeded &&
                        t.Provider == "Stripe" &&
                        t.RelatedTransactionId == null)
            .Select(t => t.Id)
            .ToArray();

        var capacities = new List<RefundCapacityView>(chargeIds.Length);
        foreach (var chargeId in chargeIds)
        {
            var cap = await refundRepository.GetCapacityAsync(orderId, chargeId, ct);
            if (!refundsEnabled)
            {
                cap = cap with
                {
                    CanRefund = false,
                    DiagnosticCode = cap.DiagnosticCode ?? "refunds_disabled"
                };
            }
            capacities.Add(cap);
        }

        string? capacityUnavailableReason = refundsEnabled ? null : "refunds_disabled";

        return new AdminOrderDetailView(
            order.Id,
            order.OrderDate,
            order.Status,
            order.PaymentStatus,
            order.CurrencyCode,
            order.SubtotalAmount,
            order.DiscountAmount,
            order.ShippingAmount,
            order.TaxAmount,
            order.TotalAmount,
            order.PromotionCode,
            order.UserId,
            customerName,
            customerEmail,
            customerPhone,
            order.ShippingStreetSnapshot,
            order.ShippingBuildingSnapshot,
            order.ShippingCitySnapshot,
            order.ShippingGovernorateSnapshot,
            items,
            attempts,
            transactions,
            refundRequests,
            externalRefunds,
            capacities,
            refundsEnabled,
            canWrite,
            capacityUnavailableReason);
    }

    public async Task<AdminPermissionsView> GetPermissionsAsync(string actorUserId, bool refundsEnabled, CancellationToken ct)
    {
        var roleRows = await (
            from ur in db.UserRoles.AsNoTracking()
            join r in db.Roles.AsNoTracking() on ur.RoleId equals r.Id
            select new { ur.UserId, RoleName = r.Name ?? string.Empty })
            .ToListAsync(ct);

        var rolesByUser = roleRows
            .Where(x => !string.IsNullOrWhiteSpace(x.RoleName))
            .GroupBy(x => x.UserId, StringComparer.Ordinal)
            .ToDictionary(
                g => g.Key,
                g => (IReadOnlyList<string>)g.Select(x => x.RoleName).Distinct(StringComparer.Ordinal).OrderBy(x => x, StringComparer.Ordinal).ToArray(),
                StringComparer.Ordinal);

        var targetIds = rolesByUser.Keys.Append(actorUserId).Distinct(StringComparer.Ordinal).ToArray();
        var nowOffset = DateTimeOffset.UtcNow;

        var users = await db.Users.AsNoTracking()
            .Where(u => targetIds.Contains(u.Id))
            .OrderBy(u => u.Email)
            .Select(u => new
            {
                u.Id,
                Email = u.Email ?? u.UserName ?? string.Empty,
                u.FirstName,
                u.LastName,
                u.EmailConfirmed,
                u.LockoutEnabled,
                u.LockoutEnd
            })
            .ToListAsync(ct);

        AdminUserAccessView ToAccessView(string id, string email, string firstName, string lastName,
            bool emailConfirmed, bool lockoutEnabled, DateTimeOffset? lockoutEnd)
        {
            var roles = rolesByUser.TryGetValue(id, out var found) ? found : [];
            var isLockedOut = lockoutEnabled && lockoutEnd.HasValue && lockoutEnd.Value > nowOffset;
            var canWrite = !isLockedOut && roles.Contains("FinancialRefundAdmin", StringComparer.Ordinal);
            var canReadDashboard = !isLockedOut &&
                                   (canWrite || roles.Contains("FinancialAudit", StringComparer.Ordinal));
            var permissions = BuildEffectivePermissions(roles, isLockedOut);
            var displayName = $"{firstName} {lastName}".Trim();
            if (string.IsNullOrWhiteSpace(displayName)) displayName = email;
            return new AdminUserAccessView(
                id,
                email,
                displayName,
                emailConfirmed,
                isLockedOut,
                roles,
                permissions,
                canReadDashboard,
                canWrite);
        }

        var accessViews = users
            .Select(u => ToAccessView(u.Id, u.Email, u.FirstName, u.LastName, u.EmailConfirmed, u.LockoutEnabled, u.LockoutEnd))
            .ToArray();

        var currentActor = accessViews.SingleOrDefault(u => u.UserId == actorUserId)
            ?? new AdminUserAccessView(actorUserId, string.Empty, actorUserId, false, false, [], [], false, false);

        return new AdminPermissionsView(
            currentActor,
            refundsEnabled,
            IsReadOnlyView: true,
            accessViews,
            StaticRoleMatrix,
            StaticEndpointPolicies);
    }

    public async Task<AdminAuditPage> GetAuditEventsAsync(int page, int pageSize, CancellationToken ct)
    {
        if (page < 1 || pageSize is < 1 or > 100) throw new ArgumentOutOfRangeException(nameof(page));
        var takeLimit = checked(page * pageSize);

        var transitionCount = await db.PaymentRefundTransitions.AsNoTracking().CountAsync(ct);
        var externalCount = await db.ExternalProviderRefunds.AsNoTracking().CountAsync(ct);
        var webhookCount = await db.PaymentWebhookEvents.AsNoTracking().CountAsync(ct);
        var totalCount = checked(transitionCount + externalCount + webhookCount);

        var transitionsRaw = await (
            from t in db.PaymentRefundTransitions.AsNoTracking()
            join r in db.PaymentRefundRequests.AsNoTracking() on t.RefundRequestId equals r.Id
            orderby t.CreatedAtUtc descending, t.SequenceNumber descending
            select new
            {
                r.OrderId,
                t.RefundRequestId,
                t.SequenceNumber,
                t.ActorType,
                t.ActorUserId,
                r.AmountMinor,
                r.CurrencyCode,
                t.FromStatus,
                t.ToStatus,
                t.SafeReasonCode,
                t.TriggerSource,
                t.CreatedAtUtc
            })
            .Take(takeLimit)
            .ToListAsync(ct);

        var transitions = transitionsRaw.Select(t => new AdminAuditEventView(
            "RefundTransition",
            t.OrderId,
            t.RefundRequestId.ToString("D"),
            t.ActorType,
            t.ActorUserId,
            $"Refund request #{t.SequenceNumber} ({t.AmountMinor} {t.CurrencyCode})",
            t.FromStatus,
            t.ToStatus,
            t.SafeReasonCode,
            t.TriggerSource,
            t.CreatedAtUtc));

        var externalsRaw = await db.ExternalProviderRefunds.AsNoTracking()
            .OrderByDescending(e => e.UpdatedAtUtc)
            .Take(takeLimit)
            .Select(e => new
            {
                e.OrderId,
                e.ProviderRefundReference,
                e.AmountMinor,
                e.CurrencyCode,
                e.ProviderStatus,
                e.ReconciliationStatus,
                e.Provider,
                e.UpdatedAtUtc
            })
            .ToListAsync(ct);

        var externals = externalsRaw.Select(e => new AdminAuditEventView(
            "ExternalRefundDiscovery",
            e.OrderId,
            e.ProviderRefundReference,
            "Reconciliation",
            null,
            $"External refund {e.ProviderRefundReference} ({e.AmountMinor} {e.CurrencyCode})",
            e.ProviderStatus,
            e.ReconciliationStatus,
            e.ReconciliationStatus == "NeedsReview" ? "external_refund_needs_review" : "external_refund_recorded",
            e.Provider,
            e.UpdatedAtUtc));

        var webhooksRaw = await db.PaymentWebhookEvents.AsNoTracking()
            .OrderByDescending(w => w.ReceivedAtUtc)
            .Take(takeLimit)
            .Select(w => new
            {
                w.VerifiedOrderId,
                w.ProviderEventId,
                w.EventType,
                w.ProcessingStatus,
                w.SafeDiagnosticCode,
                w.Provider,
                TimestampUtc = w.ProcessedAtUtc ?? w.ReceivedAtUtc
            })
            .ToListAsync(ct);

        var webhooks = webhooksRaw.Select(w => new AdminAuditEventView(
            "WebhookEvent",
            w.VerifiedOrderId,
            w.ProviderEventId,
            "WebhookWorker",
            null,
            $"{w.EventType} ({w.ProcessingStatus})",
            null,
            w.ProcessingStatus,
            w.SafeDiagnosticCode,
            w.Provider,
            w.TimestampUtc));

        var merged = transitions
            .Concat(externals)
            .Concat(webhooks)
            .OrderByDescending(x => x.TimestampUtc)
            .ThenBy(x => x.EventKind, StringComparer.Ordinal)
            .Skip(checked((page - 1) * pageSize))
            .Take(pageSize)
            .ToArray();

        return new AdminAuditPage(page, pageSize, totalCount, merged);
    }

    private static IReadOnlyList<string> BuildEffectivePermissions(IReadOnlyList<string> roles, bool isLockedOut)
    {
        if (isLockedOut) return ["LockedOut (No active permissions)"];
        var perms = new List<string>();
        if (roles.Contains("Admin", StringComparer.Ordinal))
            perms.Add("CatalogAdmin (Products & Categories)");
        if (roles.Contains("FinancialAudit", StringComparer.Ordinal))
            perms.AddRange(["FinancialRefundRead", "AdminDashboardRead", "AuditRead (Read-Only)"]);
        if (roles.Contains("FinancialRefundAdmin", StringComparer.Ordinal))
            perms.AddRange(["FinancialRefundRead", "AdminDashboardRead", "AuditRead", "FinancialRefund (Write + Dual-Control)"]);
        if (perms.Count == 0)
            perms.Add("CustomerStorefrontOnly");
        return perms.Distinct(StringComparer.Ordinal).ToArray();
    }
}
