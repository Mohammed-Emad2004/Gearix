using System.Data;
using System.Data.Common;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Storage;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

/// <summary>SQL Server refund writer. Every reservation/finalization follows Orders -> Charge -> requests -> external rows.</summary>
public sealed class RefundRepository(AppDbContext db) : IRefundRepository
{
    public Task<AdminRefundOrdersPage> GetAdminOrdersAsync(int page, int pageSize, string? paymentStatus,
        string? refundStatus, CancellationToken ct) =>
        GetAdminOrdersAsync(new AdminOrdersQuery(page, pageSize, paymentStatus, refundStatus), ct);

    public async Task<AdminRefundOrdersPage> GetAdminOrdersAsync(AdminOrdersQuery filter, CancellationToken ct)
    {
        if (filter.Page < 1 || filter.PageSize is < 1 or > 100) throw new ArgumentOutOfRangeException(nameof(filter));
        var query = db.Orders.AsNoTracking();
        if (filter.OrderId is int orderId)
            query = query.Where(o => o.Id == orderId);
        if (!string.IsNullOrWhiteSpace(filter.Customer))
        {
            var term = filter.Customer.Trim();
            query = query.Where(o =>
                (o.CustomerNameSnapshot != null && o.CustomerNameSnapshot.Contains(term)) ||
                (o.CustomerEmailSnapshot != null && o.CustomerEmailSnapshot.Contains(term)) ||
                db.Users.Any(u => u.Id == o.UserId &&
                    ((u.Email != null && u.Email.Contains(term)) ||
                     (u.FirstName + " " + u.LastName).Contains(term))));
        }
        if (filter.DateFromUtc is DateTime dateFrom)
            query = query.Where(o => o.OrderDate >= dateFrom);
        if (filter.DateToUtc is DateTime dateTo)
            query = query.Where(o => o.OrderDate <= dateTo);
        if (!string.IsNullOrWhiteSpace(filter.FulfillmentStatus) && filter.FulfillmentStatus != "All")
            query = query.Where(o => o.Status == filter.FulfillmentStatus);
        if (!string.IsNullOrWhiteSpace(filter.PaymentStatus) && filter.PaymentStatus != "All")
            query = filter.PaymentStatus == PaymentStatuses.Unpaid
                ? query.Where(x => x.PaymentStatus == PaymentStatuses.Unpaid || x.PaymentStatus == null)
                : query.Where(x => x.PaymentStatus == filter.PaymentStatus);
        if (!string.IsNullOrWhiteSpace(filter.PaymentProvider) && filter.PaymentProvider != "All")
        {
            var provider = filter.PaymentProvider;
            query = query.Where(o =>
                db.PaymentTransactions.Any(t => t.OrderId == o.Id && t.Provider == provider) ||
                db.PaymentAttempts.Any(a => a.OrderId == o.Id && a.Provider == provider));
        }
        if (!string.IsNullOrWhiteSpace(filter.RefundStatus) && filter.RefundStatus != "All")
        {
            query = filter.RefundStatus switch
            {
                "Pending" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id &&
                    (r.Status == RefundRequestStatuses.Reserved || r.Status == RefundRequestStatuses.Dispatching || r.Status == RefundRequestStatuses.Pending))),
                "Reserved" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Reserved)),
                "Dispatching" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Dispatching)),
                "Unknown" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Unknown)),
                "Succeeded" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Succeeded)),
                "Failed" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Failed)),
                "Canceled" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Canceled)),
                "NeedsReview" => query.Where(o => db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.NeedsReview) ||
                    db.ExternalProviderRefunds.Any(r => r.OrderId == o.Id && r.ReconciliationStatus == "NeedsReview")),
                _ => throw new ArgumentException("Unsupported refund status filter.", nameof(filter))
            };
        }

        var count = await query.CountAsync(ct);
        var rows = await query.OrderByDescending(o => o.OrderDate).ThenByDescending(o => o.Id)
            .Skip(checked((filter.Page - 1) * filter.PageSize)).Take(filter.PageSize)
            .Select(o => new AdminRefundOrderView(
                o.Id,
                o.OrderDate,
                o.Status,
                o.PaymentStatus,
                o.CurrencyCode,
                o.TotalAmount,
                db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.NeedsReview) ||
                db.ExternalProviderRefunds.Any(r => r.OrderId == o.Id && r.ReconciliationStatus == "NeedsReview") ? "NeedsReview" :
                db.PaymentRefundRequests.Any(r => r.OrderId == o.Id && r.Status == RefundRequestStatuses.Unknown) ? "Unknown" :
                db.PaymentRefundRequests.Any(r => r.OrderId == o.Id &&
                    (r.Status == RefundRequestStatuses.Reserved || r.Status == RefundRequestStatuses.Dispatching || r.Status == RefundRequestStatuses.Pending)) ? "Pending" :
                db.PaymentRefundRequests.Where(r => r.OrderId == o.Id).OrderByDescending(r => r.CreatedAtUtc)
                    .Select(r => r.Status).FirstOrDefault(),
                o.CustomerNameSnapshot ?? db.Users.Where(u => u.Id == o.UserId)
                    .Select(u => (u.FirstName + " " + u.LastName).Trim()).FirstOrDefault(),
                o.CustomerEmailSnapshot ?? db.Users.Where(u => u.Id == o.UserId)
                    .Select(u => u.Email).FirstOrDefault(),
                db.PaymentTransactions.Where(t => t.OrderId == o.Id).OrderByDescending(t => t.VerifiedAtUtc)
                    .Select(t => t.Provider).FirstOrDefault() ??
                db.PaymentAttempts.Where(a => a.OrderId == o.Id).OrderByDescending(a => a.CreatedAtUtc)
                    .Select(a => a.Provider).FirstOrDefault()))
            .ToListAsync(ct);
        return new AdminRefundOrdersPage(filter.Page, filter.PageSize, count, rows);
    }

    public async Task<IReadOnlyList<RefundChargeView>> GetRefundChargesAsync(int orderId, CancellationToken ct)
    {
        var exists = await db.Orders.AsNoTracking().AnyAsync(o => o.Id == orderId, ct);
        if (!exists) throw new KeyNotFoundException();
        return await db.PaymentTransactions.AsNoTracking()
            .Where(t => t.OrderId == orderId && t.Type == PaymentTransactionTypes.Charge &&
                t.Status == PaymentTransactionStatuses.Succeeded && t.Provider == "Stripe" && t.RelatedTransactionId == null)
            .OrderBy(t => t.VerifiedAtUtc)
            .Select(t => new RefundChargeView(t.Id, t.AmountMinor, t.CurrencyCode, t.ProviderCollectedAtUtc))
            .ToListAsync(ct);
    }

    public async Task<IReadOnlyList<ExternalRefundView>> GetExternalRefundsAsync(int orderId, CancellationToken ct)
    {
        if (!await db.Orders.AsNoTracking().AnyAsync(o => o.Id == orderId, ct)) throw new KeyNotFoundException();
        return await db.ExternalProviderRefunds.AsNoTracking().Where(x => x.OrderId == orderId)
            .OrderByDescending(x => x.DiscoveredAtUtc)
            .Select(x => new ExternalRefundView(x.ProviderRefundReference, x.AmountMinor, x.CurrencyCode,
                x.ProviderStatus, x.CountsAgainstCapacity, x.ReconciliationStatus, x.LinkedTransactionId,
                x.DiscoveredAtUtc, x.UpdatedAtUtc)).ToListAsync(ct);
    }

    public async Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken ct)
    {
        var orderStatus = await db.Orders.AsNoTracking().Where(x => x.Id == orderId)
            .Select(x => x.PaymentStatus).SingleOrDefaultAsync(ct);
        var charge = await db.PaymentTransactions.AsNoTracking().SingleOrDefaultAsync(x => x.Id == originalTransactionId && x.OrderId == orderId, ct)
            ?? throw new KeyNotFoundException();
        var snapshot = await LoadCapacityAsync(charge, ct);
        var calculated = ChargeRefundCapacityCalculator.Calculate(snapshot);
        if (orderStatus is null || orderStatus == PaymentStatuses.RequiresReview)
            return new(charge.Id, calculated.CapturedAmountMinor, calculated.AvailableRefundMinor,
                false, true, orderStatus is null ? "order_state_unavailable" : "order_requires_review");
        return ToView(charge.Id, calculated);
    }

    public async Task<RefundRequestRegistration> ReserveAsync(RefundCreateCommand command, string requesterId, string keyHash,
        string fingerprint, OriginalChargeEvidence providerCharge, IReadOnlyList<ProviderRefundEvidence> providerRefunds,
        long providerAmountRefundedMinor, DateTime nowUtc, int dispatchWindowMinutes, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {providerCharge.OrderId}")
            .SingleOrDefaultAsync(ct) ?? throw new KeyNotFoundException();
        await EnsurePlanRefundSafeAsync(order, nowUtc, ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {command.OriginalTransactionId}")
            .SingleOrDefaultAsync(ct) ?? throw new KeyNotFoundException();
        ValidateLocalCharge(charge, order, providerCharge);
        if (charge.ProviderChargeReference is null)
            charge.ProviderChargeReference = providerCharge.ChargeReference;

        var requests = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {charge.Id}").ToListAsync(ct);
        var externalRows = await db.ExternalProviderRefunds.FromSqlInterpolated($"SELECT * FROM dbo.ExternalProviderRefunds WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {charge.Id}").ToListAsync(ct);
        var ledgerRefunds = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE RelatedTransactionId = {charge.Id} AND Type = 'Refund' AND Status = 'Succeeded'").ToListAsync(ct);
        _ = await DiscoverExternalRefundsAsync(providerRefunds, charge, order, requests, externalRows, nowUtc, ct);
        await db.SaveChangesAsync(ct);

        var existing = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE RequestedByUserId = {requesterId} AND ClientIdempotencyKeyHash = {keyHash}")
            .SingleOrDefaultAsync(ct);
        if (existing is not null)
        {
            if (!string.Equals(existing.RequestFingerprint, fingerprint, StringComparison.Ordinal))
                throw new InvalidOperationException("Refund idempotency key was reused with different parameters.");
            await tx.CommitAsync(ct);
            return new(ToView(existing), true);
        }

        if (order.PaymentStatus == PaymentStatuses.RequiresReview)
        {
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Order requires financial review before a refund can be reserved.");
        }

        var snapshot = BuildCapacity(charge, requests, externalRows, ledgerRefunds);
        ChargeRefundCapacity capacity;
        try { capacity = ChargeRefundCapacityCalculator.Calculate(snapshot); }
        catch (RefundCapacityException)
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Refund evidence requires financial review.");
        }
        if (capacity.RequiresReview || capacity.AvailableRefundMinor < command.AmountMinor)
        {
            if (capacity.RequiresReview) order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Refund capacity is unavailable or requires review.");
        }

        var settledAndExternal = checked(capacity.SucceededRefundsMinor + externalRows
            .Where(x => x.CountsAgainstCapacity && x.LinkedTransactionId is null && x.ProviderStatus == "succeeded")
            .Aggregate(0L, (sum, item) => checked(sum + item.AmountMinor)));
        if (providerAmountRefundedMinor != settledAndExternal)
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Provider cumulative refund evidence conflicts with the local ledger.");
        }

        var request = new PaymentRefundRequest
        {
            Id = Guid.NewGuid(), OrderId = charge.OrderId, PaymentAttemptId = charge.PaymentAttemptId,
            OriginalTransactionId = charge.Id, Provider = charge.Provider, AmountMinor = command.AmountMinor,
            CurrencyCode = charge.CurrencyCode, Status = RefundRequestStatuses.Reserved,
            RequestedByUserId = requesterId, ReasonCategory = command.ReasonCategory,
            ReasonDetail = command.ReasonDetail, ClientIdempotencyKeyHash = keyHash, RequestFingerprint = fingerprint,
            ProviderIdempotencyKey = "gearix-refund-" + Guid.NewGuid().ToString("N"),
            DispatchDeadlineUtc = nowUtc.AddMinutes(dispatchWindowMinutes),
            VerifiedPaymentIntentReference = providerCharge.PaymentIntentReference,
            VerifiedChargeReference = providerCharge.ChargeReference,
            VerifiedCapturedAmountMinor = providerCharge.CapturedAmountMinor,
            CreatedAtUtc = nowUtc, UpdatedAtUtc = nowUtc
        };
        db.PaymentRefundRequests.Add(request);
        AddTransition(request.Id, null, request.Status, "AdminUser", requesterId, "ApiCreate", "ReservationCommitted", null, nowUtc);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return new(ToView(request), false);
    }

    public async Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken ct)
    {
        var entity = await db.PaymentRefundRequests.AsNoTracking().SingleOrDefaultAsync(x => x.Id == requestId, ct);
        return entity is null ? null : ToView(entity);
    }

    public async Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken ct)
    {
        if (!await db.Orders.AsNoTracking().AnyAsync(x => x.Id == orderId, ct)) throw new KeyNotFoundException();
        var rows = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.OrderId == orderId)
            .OrderByDescending(x => x.CreatedAtUtc).Take(100).ToListAsync(ct);
        var result = new List<RefundRequestDetail>(rows.Count);
        foreach (var row in rows) result.Add(await DetailAsync(row, ct));
        return result;
    }

    public async Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken ct)
    {
        var row = await db.PaymentRefundRequests.AsNoTracking().SingleOrDefaultAsync(x => x.Id == requestId && x.OrderId == orderId, ct);
        return row is null ? null : await DetailAsync(row, ct);
    }

    private async Task<RefundRequestDetail> DetailAsync(PaymentRefundRequest row, CancellationToken ct)
    {
        var transitions = await db.PaymentRefundTransitions.AsNoTracking().Where(x => x.RefundRequestId == row.Id)
            .OrderBy(x => x.SequenceNumber).Select(x => new RefundTransitionView(x.SequenceNumber, x.FromStatus,
                x.ToStatus, x.ActorType, x.ActorUserId, x.TriggerSource, x.SafeReasonCode, x.CreatedAtUtc)).ToListAsync(ct);
        return new(ToView(row), row.RequestedByUserId, row.ApprovedByUserId, row.ReasonCategory,
            row.ReasonDetail, row.ProviderRefundReference, row.ResultTransactionId, transitions);
    }

    public async Task<Guid?> FindRequestIdAsync(string refundReference, string? providerRequestId, CancellationToken ct)
    {
        var byReference = await db.PaymentRefundRequests.AsNoTracking()
            .Where(x => x.ProviderRefundReference == refundReference).Select(x => new { x.Id, x.ProviderRefundReference }).ToListAsync(ct);
        var exact = byReference.Where(x => string.Equals(x.ProviderRefundReference, refundReference, StringComparison.Ordinal)).Select(x => x.Id).Distinct().ToList();
        Guid? byMetadata = null;
        if (Guid.TryParse(providerRequestId, out var parsed) && await db.PaymentRefundRequests.AsNoTracking().AnyAsync(x => x.Id == parsed, ct))
            byMetadata = parsed;
        if (exact.Count > 1 || exact.Count == 1 && byMetadata is not null && exact[0] != byMetadata) return null;
        return exact.Count == 1 ? exact[0] : byMetadata;
    }

    public async Task<RefundDispatchInfo> ApproveAndMarkDispatchingAsync(Guid requestId, string approverId, DateTime nowUtc,
        OriginalChargeEvidence providerCharge, IReadOnlyList<ProviderRefundEvidence> providerRefunds,
        long providerAmountRefundedMinor, CancellationToken ct)
    {
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleOrDefaultAsync(ct) ?? throw new KeyNotFoundException();
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        await EnsurePlanRefundSafeAsync(order, nowUtc, ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        ValidateLocalCharge(charge, order, providerCharge);
        if (charge.ProviderChargeReference is null) charge.ProviderChargeReference = providerCharge.ChargeReference;
        var requests = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {charge.Id}").ToListAsync(ct);
        var external = await db.ExternalProviderRefunds.FromSqlInterpolated($"SELECT * FROM dbo.ExternalProviderRefunds WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {charge.Id}").ToListAsync(ct);
        var ledgerRefunds = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE RelatedTransactionId = {charge.Id} AND Type = 'Refund' AND Status = 'Succeeded'").ToListAsync(ct);
        _ = await DiscoverExternalRefundsAsync(providerRefunds, charge, order, requests, external, nowUtc, ct);
        await db.SaveChangesAsync(ct);
        if (order.PaymentStatus == PaymentStatuses.RequiresReview)
        {
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Order requires financial review before refund dispatch.");
        }
        ChargeRefundCapacity capacity;
        try { capacity = ChargeRefundCapacityCalculator.Calculate(BuildCapacity(charge, requests, external, ledgerRefunds)); }
        catch (RefundCapacityException)
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Refund evidence requires financial review.");
        }
        var verifiedRefundTotal = checked(capacity.SucceededRefundsMinor + external
            .Where(x => x.CountsAgainstCapacity && x.LinkedTransactionId is null && x.ProviderStatus == "succeeded")
            .Aggregate(0L, (sum, x) => checked(sum + x.AmountMinor)));
        if (capacity.RequiresReview || capacity.AvailableRefundMinor < 0 || providerAmountRefundedMinor != verifiedRefundTotal)
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Refund dispatch capacity or provider evidence requires review.");
        }
        if (request.Status != RefundRequestStatuses.Reserved || request.ApprovedByUserId is not null ||
            string.Equals(request.RequestedByUserId, approverId, StringComparison.Ordinal))
            throw new InvalidOperationException("A distinct second financial approver is required.");
        if (nowUtc > request.DispatchDeadlineUtc)
        {
            Transition(request, RefundRequestStatuses.NeedsReview, "AdminUser", approverId, "RecoveryTimeout", "DispatchWindowExpired", null, nowUtc);
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            throw new InvalidOperationException("Refund dispatch window expired; reservation retained for review.");
        }
        RefundStateMachine.EnsureTransition(request.Status, RefundRequestStatuses.Dispatching);
        request.ApprovedByUserId = approverId;
        Transition(request, RefundRequestStatuses.Dispatching, "AdminUser", approverId, "ApiCreate", "DistinctApproval", null, nowUtc);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return new(ToView(request), request.ProviderIdempotencyKey);
    }

    private async Task EnsurePlanRefundSafeAsync(Order order, DateTime nowUtc, CancellationToken ct)
    {
        if (order.ActivePaymentPlanId is not Guid planId) return;
        var plan = await db.PaymentPlans.FromSqlInterpolated(
            $"SELECT * FROM dbo.PaymentPlans WITH (UPDLOCK, HOLDLOCK) WHERE Id = {planId}")
            .SingleOrDefaultAsync(ct);
        var legacyExpiry = plan?.Status == PaymentPlanStatuses.Defaulted && plan.CancellationReason == "PlanExpired" &&
            plan.ExpiresAtUtc <= nowUtc && order.Status == OrderStatuses.Expired;
        if (legacyExpiry || (plan?.Status == PaymentPlanStatuses.Canceled && order.Status == OrderStatuses.PendingPayment))
        {
            var funds = await PaymentPlanFinancialEvidence.ReadAsync(db, order, plan!, ct);
            if (funds is not { Captured: > 0 } || funds.Captured >= plan!.TotalAmountMinor ||
                order.PaymentStatus != (funds.Refunded == 0 ? PaymentStatuses.PartiallyPaid :
                    funds.Refunded == funds.Captured ? PaymentStatuses.Refunded : PaymentStatuses.PartiallyRefunded))
                throw new InvalidOperationException("Partial-plan refund evidence is inconsistent.");
        }
        if (plan is null || plan.OrderId != order.Id || plan.UserId != order.UserId ||
            (!legacyExpiry && plan.Status is not (PaymentPlanStatuses.Completed or PaymentPlanStatuses.Canceled)) ||
            await db.PaymentPlanInstallments.AnyAsync(x => x.PaymentPlanId == planId &&
                (x.Status == PaymentPlanInstallmentStatuses.Unpaid ||
                 x.Status == PaymentPlanInstallmentStatuses.NeedsReview), ct) ||
            await db.PaymentAttempts.AnyAsync(x => x.OrderId == order.Id &&
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown ||
                 x.Status == PaymentAttemptStatuses.NeedsReview), ct))
            throw new InvalidOperationException(
                "Payment-plan collection exposure must be canceled or resolved before refund reservation.");
    }

    public async Task ApplyProviderStateAsync(Guid requestId, ProviderRefundEvidence refund, DateTime nowUtc,
        string triggerSource, CancellationToken ct, string actorType = "ReconciliationWorker",
        string? actorUserId = null, string? reviewNote = null)
    {
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleOrDefaultAsync(ct) ?? throw new KeyNotFoundException();
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        ValidateProviderEvidence(request, charge, refund);
        var newStatus = refund.Status switch
        {
            "succeeded" => RefundRequestStatuses.Succeeded,
            "failed" => RefundRequestStatuses.Failed,
            "canceled" => RefundRequestStatuses.Canceled,
            "pending" or "requires_action" => RefundRequestStatuses.Pending,
            _ => RefundRequestStatuses.NeedsReview
        };
        if (request.Status == newStatus && (newStatus != RefundRequestStatuses.Succeeded || request.ResultTransactionId is not null))
        {
            await tx.CommitAsync(ct);
            return;
        }
        if (request.Status == RefundRequestStatuses.NeedsReview && newStatus == RefundRequestStatuses.NeedsReview)
        {
            request.LastCheckedAtUtc = nowUtc;
            request.SafeDiagnosticCode = "ProviderRefundStatusUnsupported";
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
            await tx.CommitAsync(ct);
            return;
        }
        RefundStateMachine.EnsureTransition(request.Status, newStatus);

        await AcquireRefundReferenceLockAsync(request.Provider, refund.RefundReference, ct);
        var ledgerReferences = await db.PaymentTransactions.FromSqlInterpolated(
            $"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Provider = {request.Provider} AND ProviderTransactionReference = {refund.RefundReference}").ToListAsync(ct);
        if (ledgerReferences.Count > 0)
        {
            var sameReference = ledgerReferences.Any(x => string.Equals(x.ProviderTransactionReference, refund.RefundReference, StringComparison.Ordinal));
            throw new InvalidOperationException(sameReference
                ? "Provider refund reference is already recorded."
                : "Provider refund reference conflicts under database collation.");
        }
        var otherRequests = await db.PaymentRefundRequests.FromSqlInterpolated(
            $"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Provider = {request.Provider} AND ProviderRefundReference = {refund.RefundReference} AND Id <> {request.Id}").ToListAsync(ct);
        if (otherRequests.Count > 0)
            throw new InvalidOperationException(otherRequests.Any(x => string.Equals(x.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal))
                ? "Provider refund reference belongs to another request."
                : "Provider refund reference conflicts under database collation.");
        var externalRows = await db.ExternalProviderRefunds.FromSqlInterpolated(
            $"SELECT * FROM dbo.ExternalProviderRefunds WITH (UPDLOCK, HOLDLOCK) WHERE Provider = {request.Provider} AND ProviderRefundReference = {refund.RefundReference}").ToListAsync(ct);
        if (externalRows.Count > 1)
            throw new InvalidOperationException("External provider refund reference is ambiguous.");
        var external = externalRows.SingleOrDefault();
        if (external is not null && (!string.Equals(external.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal) ||
            external.OriginalTransactionId != charge.Id || external.OrderId != request.OrderId ||
            external.PaymentAttemptId != request.PaymentAttemptId || external.Provider != request.Provider ||
            external.AmountMinor != request.AmountMinor || external.ProviderChargeReference != request.VerifiedChargeReference ||
            external.CurrencyCode != request.CurrencyCode))
            throw new InvalidOperationException("External refund identity conflicts with this request.");

        if (newStatus == RefundRequestStatuses.Succeeded)
        {
            var ledger = new PaymentTransaction
            {
                Id = Guid.NewGuid(), OrderId = request.OrderId, PaymentAttemptId = request.PaymentAttemptId,
                Provider = request.Provider, ProviderTransactionReference = refund.RefundReference,
                ProviderChargeReference = request.VerifiedChargeReference, Type = PaymentTransactionTypes.Refund,
                Status = PaymentTransactionStatuses.Succeeded, AmountMinor = request.AmountMinor,
                CurrencyCode = request.CurrencyCode, ProviderTransactionAtUtc = refund.CreatedAtUtc,
                ProviderCreatedAtUtc = refund.CreatedAtUtc, ProviderCollectedAtUtc = null,
                VerifiedAtUtc = nowUtc, RelatedTransactionId = charge.Id
            };
            db.PaymentTransactions.Add(ledger);
            await db.SaveChangesAsync(ct);
            request.ResultTransactionId = ledger.Id;
            if (external is not null)
            {
                external.LinkedTransactionId = ledger.Id;
                external.CountsAgainstCapacity = false;
                external.ReconciliationStatus = "LedgerRecorded";
                external.UpdatedAtUtc = nowUtc;
            }
            var capturedByOrder = await db.PaymentTransactions.AsNoTracking()
                .Where(x => x.OrderId == order.Id && x.Type == PaymentTransactionTypes.Charge && x.Status == PaymentTransactionStatuses.Succeeded)
                .Select(x => new { x.AmountMinor, x.CurrencyCode }).ToListAsync(ct);
            var refundsByOrder = await db.PaymentTransactions.AsNoTracking()
                .Where(x => x.OrderId == order.Id && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded)
                .Select(x => new { x.AmountMinor, x.CurrencyCode }).ToListAsync(ct);
            if (capturedByOrder.Count == 0 || capturedByOrder.Any(x => x.CurrencyCode != charge.CurrencyCode) ||
                refundsByOrder.Any(x => x.CurrencyCode != charge.CurrencyCode))
                order.PaymentStatus = PaymentStatuses.RequiresReview;
            else
            {
                var capturedTotal = capturedByOrder.Aggregate(0L, (sum, row) => checked(sum + row.AmountMinor));
                var refundTotal = refundsByOrder.Aggregate(0L, (sum, row) => checked(sum + row.AmountMinor));
                if (refundTotal > capturedTotal) throw new InvalidOperationException("Order refund ledger exceeds captured charges.");
                if (order.PaymentStatus != PaymentStatuses.RequiresReview)
                    order.PaymentStatus = refundTotal == capturedTotal ? PaymentStatuses.Refunded : PaymentStatuses.PartiallyRefunded;
            }
        }
        else if (external is not null)
        {
            // The request itself now reserves pending/failure exposure; retire the parallel
            // external bucket so the same Stripe Refund ID is never subtracted twice.
            external.CountsAgainstCapacity = false;
            external.ReconciliationStatus = "LinkedToGearixRequest";
            external.UpdatedAtUtc = nowUtc;
        }
        request.ProviderRefundReference = refund.RefundReference;
        request.LastCheckedAtUtc = nowUtc;
        request.NextCheckAtUtc = newStatus is RefundRequestStatuses.Pending or RefundRequestStatuses.Unknown ? nowUtc.AddMinutes(2) : null;
        request.ResolvedAtUtc = newStatus is RefundRequestStatuses.Succeeded or RefundRequestStatuses.Failed or RefundRequestStatuses.Canceled ? nowUtc : null;
        Transition(request, newStatus, actorType, actorUserId, triggerSource,
            newStatus == RefundRequestStatuses.Succeeded ? "VerifiedRefundSuccess" : "VerifiedProviderState", refund.RefundReference, nowUtc, reviewNote);
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task RecordUnknownAsync(Guid requestId, string safeCode, DateTime nowUtc, CancellationToken ct)
    {
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleAsync(ct);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        _ = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        _ = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        if (request.Status != RefundRequestStatuses.Dispatching && request.Status != RefundRequestStatuses.Unknown) return;
        if (request.Status == RefundRequestStatuses.Dispatching)
        {
            request.SafeDiagnosticCode = safeCode;
            request.LastCheckedAtUtc = nowUtc;
            request.NextCheckAtUtc = nowUtc.AddMinutes(2);
            Transition(request, RefundRequestStatuses.Unknown, "System", null, "ProviderCreateResponse", safeCode, null, nowUtc);
        }
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task MarkNeedsReviewAsync(Guid requestId, string safeCode, DateTime nowUtc, string triggerSource, CancellationToken ct)
    {
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleAsync(ct);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        _ = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        order.PaymentStatus = PaymentStatuses.RequiresReview;
        if (request.Status is not (RefundRequestStatuses.Succeeded or RefundRequestStatuses.Failed or RefundRequestStatuses.Canceled) &&
            request.Status != RefundRequestStatuses.NeedsReview)
            Transition(request, RefundRequestStatuses.NeedsReview, "WebhookWorker", null, triggerSource, safeCode, request.ProviderRefundReference, nowUtc);
        request.SafeDiagnosticCode = safeCode;
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task ResolveAbsentAsync(Guid requestId, string resolverId, string reviewNote, DateTime nowUtc,
        int minAbsenceCoolingMinutes, CancellationToken ct)
    {
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleAsync(ct);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        if (request.Status != RefundRequestStatuses.NeedsReview || request.ProviderRefundReference is not null ||
            minAbsenceCoolingMinutes <= 0 || nowUtc < request.CreatedAtUtc.AddMinutes(minAbsenceCoolingMinutes))
            throw new InvalidOperationException("External absence resolution preconditions are not met.");
        var settled = await db.PaymentTransactions.Where(x => x.RelatedTransactionId == charge.Id && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded)
            .SumAsync(x => (long?)x.AmountMinor, ct) ?? 0L;
        var activeExternal = await db.ExternalProviderRefunds.Where(x => x.OriginalTransactionId == charge.Id && x.CountsAgainstCapacity && x.LinkedTransactionId == null)
            .AnyAsync(ct);
        if (activeExternal || settled > charge.AmountMinor) throw new InvalidOperationException("Local refund evidence is not consistent with proven provider absence.");
        Transition(request, RefundRequestStatuses.Failed, "AdminUser", resolverId, "ManualResolution", "ConfirmedExternalAbsence", null, nowUtc, reviewNote);
        request.ResolvedAtUtc = nowUtc;
        request.NextCheckAtUtc = null;
        // The refund request can be resolved, but this charge alone cannot reconstruct the
        // order-wide financial state. Keep the order in review until an authorized review
        // resolves all order-level evidence.
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task<IReadOnlyList<RefundRecoveryCandidate>> GetDueRecoveryCandidatesAsync(DateTime nowUtc, int limit, CancellationToken ct)
    {
        var rows = await db.PaymentRefundRequests.AsNoTracking()
            .Where(x => (x.Status == RefundRequestStatuses.Dispatching || x.Status == RefundRequestStatuses.Pending ||
                         x.Status == RefundRequestStatuses.Unknown || x.Status == RefundRequestStatuses.Reserved && x.DispatchDeadlineUtc < nowUtc) &&
                        (x.NextCheckAtUtc == null || x.NextCheckAtUtc <= nowUtc))
            .OrderBy(x => x.NextCheckAtUtc ?? x.DispatchDeadlineUtc).ThenBy(x => x.Id).Take(Math.Clamp(limit, 1, 100))
            .Select(x => new RefundRecoveryCandidate(x.Id, x.OriginalTransactionId, x.Status, x.ProviderRefundReference,
                x.VerifiedChargeReference, x.Id.ToString("D"), x.CreatedAtUtc, x.NextCheckAtUtc, x.CheckAttempts)).ToListAsync(ct);
        return rows;
    }

    public async Task RecordProbeOutcomeAsync(Guid requestId, bool found, string safeCode, DateTime nowUtc,
        RefundOptions options, CancellationToken ct)
    {
        if (found) return;
        var peek = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Id == requestId)
            .Select(x => new { x.OrderId, x.OriginalTransactionId }).SingleAsync(ct);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        _ = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OrderId}").SingleAsync(ct);
        _ = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {peek.OriginalTransactionId}").SingleAsync(ct);
        var request = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE Id = {requestId}").SingleAsync(ct);
        if (request.Status is RefundRequestStatuses.Succeeded or RefundRequestStatuses.Failed or RefundRequestStatuses.Canceled or RefundRequestStatuses.NeedsReview)
        { await tx.CommitAsync(ct); return; }
        request.CheckAttempts = checked(request.CheckAttempts + 1);
        request.LastCheckedAtUtc = nowUtc;
        var expiredReserved = request.Status == RefundRequestStatuses.Reserved && nowUtc > request.DispatchDeadlineUtc;
        var exhausted = request.CheckAttempts >= options.MaxAutoProbeAttempts ||
            request.Status == RefundRequestStatuses.Pending && nowUtc - request.CreatedAtUtc >= TimeSpan.FromHours(options.MaxPendingHours) ||
            request.Status is RefundRequestStatuses.Unknown or RefundRequestStatuses.Dispatching &&
                nowUtc - request.CreatedAtUtc >= TimeSpan.FromMinutes(options.MaxUnknownDurationMinutes);
        var target = expiredReserved || exhausted ? RefundRequestStatuses.NeedsReview :
            request.Status == RefundRequestStatuses.Dispatching ? RefundRequestStatuses.Unknown : request.Status;
        if (target != request.Status)
            Transition(request, target, "ReconciliationWorker", null, "RecoveryTimeout",
                expiredReserved ? "DispatchWindowExpired" : exhausted ? "ProbeLimitReached" : safeCode, request.ProviderRefundReference, nowUtc);
        request.SafeDiagnosticCode = expiredReserved ? "DispatchWindowExpired" : exhausted ? "ProbeLimitReached" : safeCode;
        if (target == RefundRequestStatuses.NeedsReview)
        {
            var order = await db.Orders.SingleAsync(x => x.Id == request.OrderId, ct);
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            request.NextCheckAtUtc = null;
        }
        else
        {
            var baseSeconds = Math.Min(1800, 30 * (1 << Math.Min(request.CheckAttempts - 1, 6)));
            var jitter = Random.Shared.Next(0, Math.Max(1, baseSeconds / 5));
            request.NextCheckAtUtc = nowUtc.AddSeconds(baseSeconds + jitter);
        }
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
    }

    public async Task<int> DiscoverExternalRefundsAsync(Guid originalTransactionId, OriginalChargeEvidence providerCharge,
        IReadOnlyList<ProviderRefundEvidence> refunds, long providerAmountRefundedMinor, DateTime nowUtc, CancellationToken ct)
    {
        var orderId = await db.PaymentTransactions.AsNoTracking().Where(x => x.Id == originalTransactionId).Select(x => x.OrderId).SingleAsync(ct);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {orderId}").SingleAsync(ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {originalTransactionId}").SingleAsync(ct);
        var requests = await db.PaymentRefundRequests.FromSqlInterpolated($"SELECT * FROM dbo.PaymentRefundRequests WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {originalTransactionId}").ToListAsync(ct);
        var external = await db.ExternalProviderRefunds.FromSqlInterpolated($"SELECT * FROM dbo.ExternalProviderRefunds WITH (UPDLOCK, HOLDLOCK) WHERE OriginalTransactionId = {originalTransactionId}").ToListAsync(ct);
        ValidateLocalCharge(charge, order, providerCharge);
        if (charge.ProviderChargeReference is null)
            charge.ProviderChargeReference = providerCharge.ChargeReference;
        var discovered = await DiscoverExternalRefundsAsync(refunds, charge, order, requests, external, nowUtc, ct);
        await db.SaveChangesAsync(ct);
        var refreshedExternal = await db.ExternalProviderRefunds.AsNoTracking().Where(x => x.OriginalTransactionId == charge.Id).ToListAsync(ct);
        var ledgerSettled = await db.PaymentTransactions.AsNoTracking()
            .Where(x => x.RelatedTransactionId == charge.Id && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded)
            .SumAsync(x => (long?)x.AmountMinor, ct) ?? 0L;
        var externalSettled = refreshedExternal
            .Where(x => x.ProviderStatus == "succeeded" && x.CountsAgainstCapacity && x.LinkedTransactionId == null)
            .Aggregate(0L, (sum, row) => checked(sum + row.AmountMinor));
        var capacityNeedsReview = false;
        try
        {
            var capacity = ChargeRefundCapacityCalculator.Calculate(BuildCapacity(charge, requests, refreshedExternal,
                await db.PaymentTransactions.AsNoTracking().Where(x => x.RelatedTransactionId == charge.Id && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded).ToListAsync(ct)));
            capacityNeedsReview = capacity.RequiresReview || capacity.AvailableRefundMinor < 0;
        }
        catch (RefundCapacityException) { capacityNeedsReview = true; }
        if (capacityNeedsReview || providerAmountRefundedMinor != checked(ledgerSettled + externalSettled))
            order.PaymentStatus = PaymentStatuses.RequiresReview;
        await db.SaveChangesAsync(ct);
        await tx.CommitAsync(ct);
        return discovered;
    }

    public async Task<ExternalChargeMatch> FindCapturedChargeForRefundAsync(string? paymentIntentReference, string? chargeReference, CancellationToken ct)
    {
        var hasPi = !string.IsNullOrWhiteSpace(paymentIntentReference);
        var hasCharge = !string.IsNullOrWhiteSpace(chargeReference);
        if (!hasPi && !hasCharge) return new("NotFound");

        var candidates = await db.PaymentTransactions.AsNoTracking()
            .Where(x => x.Provider == "Stripe" && x.Type == PaymentTransactionTypes.Charge &&
                        x.Status == PaymentTransactionStatuses.Succeeded && x.RelatedTransactionId == null &&
                        ((hasPi && x.ProviderTransactionReference == paymentIntentReference) ||
                         (hasCharge && x.ProviderChargeReference != null && x.ProviderChargeReference == chargeReference)))
            .Select(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.ProviderTransactionReference, x.ProviderChargeReference })
            .Take(4)
            .ToListAsync(ct);

        var ordinalMatches = candidates.Where(x =>
            (hasPi && string.Equals(x.ProviderTransactionReference, paymentIntentReference, StringComparison.Ordinal)) ||
            (hasCharge && x.ProviderChargeReference is not null && string.Equals(x.ProviderChargeReference, chargeReference, StringComparison.Ordinal)))
            .ToList();

        if (ordinalMatches.Count == 0) return new("NotFound");
        if (ordinalMatches.Count > 1) return new("Ambiguous");

        var matched = ordinalMatches[0];
        var piMatches = hasPi && string.Equals(matched.ProviderTransactionReference, paymentIntentReference, StringComparison.Ordinal);
        var chargeMatches = matched.ProviderChargeReference is null ||
            (hasCharge && string.Equals(matched.ProviderChargeReference, chargeReference, StringComparison.Ordinal));
        if (!piMatches || !chargeMatches)
            return new("Conflict", matched.Id, matched.OrderId, matched.PaymentAttemptId);

        return new("Matched", matched.Id, matched.OrderId, matched.PaymentAttemptId);
    }

    public async Task LatchOrderRequiresReviewAsync(Guid originalTransactionId, string safeCode, DateTime nowUtc, CancellationToken ct)
    {
        var orderId = await db.PaymentTransactions.AsNoTracking().Where(x => x.Id == originalTransactionId)
            .Select(x => (int?)x.OrderId).SingleOrDefaultAsync(ct);
        if (orderId is null) return;
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, ct);
        var order = await db.Orders.FromSqlInterpolated($"SELECT * FROM dbo.Orders WITH (UPDLOCK, HOLDLOCK) WHERE Id = {orderId.Value}").SingleOrDefaultAsync(ct);
        var charge = await db.PaymentTransactions.FromSqlInterpolated($"SELECT * FROM dbo.PaymentTransactions WITH (UPDLOCK, HOLDLOCK) WHERE Id = {originalTransactionId}").SingleOrDefaultAsync(ct);
        if (order is not null && charge is not null && charge.OrderId == order.Id)
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            await db.SaveChangesAsync(ct);
        }
        await tx.CommitAsync(ct);
    }

    public async Task<IReadOnlyList<ExternalDiscoveryChargeCandidate>> GetDueExternalDiscoveryChargesAsync(
        DateTime? afterVerifiedAtUtc, Guid? afterTransactionId, int limit, CancellationToken ct)
    {
        var clamped = Math.Clamp(limit, 1, 10);
        var query = from tx in db.PaymentTransactions.AsNoTracking()
                    join order in db.Orders.AsNoTracking() on tx.OrderId equals order.Id
                    where tx.Provider == "Stripe" &&
                          tx.Type == PaymentTransactionTypes.Charge &&
                          tx.Status == PaymentTransactionStatuses.Succeeded &&
                          tx.RelatedTransactionId == null &&
                          (order.PaymentStatus == PaymentStatuses.Paid || order.PaymentStatus == PaymentStatuses.PartiallyRefunded)
                    select new { tx.Id, tx.OrderId, tx.VerifiedAtUtc };

        if (afterVerifiedAtUtc is DateTime afterDate && afterTransactionId is Guid afterId)
        {
            query = query.Where(x => x.VerifiedAtUtc > afterDate ||
                (x.VerifiedAtUtc == afterDate && x.Id.CompareTo(afterId) > 0));
        }

        return await query.OrderBy(x => x.VerifiedAtUtc).ThenBy(x => x.Id).Take(clamped)
            .Select(x => new ExternalDiscoveryChargeCandidate(x.Id, x.OrderId, x.VerifiedAtUtc))
            .ToListAsync(ct);
    }

    public async Task<RefundQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken ct)
    {
        var needsReview = await db.PaymentRefundRequests.AsNoTracking().LongCountAsync(x => x.Status == RefundRequestStatuses.NeedsReview, ct);
        var oldestUnknown = await db.PaymentRefundRequests.AsNoTracking().Where(x => x.Status == RefundRequestStatuses.Unknown)
            .Select(x => (DateTime?)x.CreatedAtUtc).MinAsync(ct);
        var age = oldestUnknown.HasValue ? Math.Max(0, (long)(nowUtc - oldestUnknown.Value).TotalSeconds) : 0;
        return new(needsReview, age);
    }

    public async Task<long> GetSettledRefundTotalAsync(Guid originalTransactionId, CancellationToken ct)
    {
        var internalTotal = await db.PaymentTransactions.AsNoTracking()
            .Where(x => x.RelatedTransactionId == originalTransactionId && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded)
            .SumAsync(x => (long?)x.AmountMinor, ct) ?? 0L;
        var externalTotal = await db.ExternalProviderRefunds.AsNoTracking()
            .Where(x => x.OriginalTransactionId == originalTransactionId && x.ProviderStatus == "succeeded" && x.CountsAgainstCapacity && x.LinkedTransactionId == null)
            .SumAsync(x => (long?)x.AmountMinor, ct) ?? 0L;
        return checked(internalTotal + externalTotal);
    }

    private async Task<ChargeRefundSnapshot> LoadCapacityAsync(PaymentTransaction charge, CancellationToken ct)
    {
        var ledger = await db.PaymentTransactions.AsNoTracking().Where(x => x.RelatedTransactionId == charge.Id && x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded).ToListAsync(ct);
        var requests = await db.PaymentRefundRequests.AsNoTracking()
            .Where(x => x.OriginalTransactionId == charge.Id && x.ResultTransactionId == null &&
                        (x.Status == RefundRequestStatuses.Reserved || x.Status == RefundRequestStatuses.Dispatching ||
                         x.Status == RefundRequestStatuses.Pending || x.Status == RefundRequestStatuses.Unknown ||
                         x.Status == RefundRequestStatuses.NeedsReview))
            .ToListAsync(ct);
        var external = await db.ExternalProviderRefunds.AsNoTracking().Where(x => x.OriginalTransactionId == charge.Id && x.CountsAgainstCapacity && x.LinkedTransactionId == null).ToListAsync(ct);
        var entries = new List<RefundCapacityEvidence>();
        entries.AddRange(ledger.Select(x => new RefundCapacityEvidence(x.ProviderTransactionReference, x.AmountMinor, x.CurrencyCode, RefundCapacityBucket.Succeeded)));
        entries.AddRange(requests.Select(x => new RefundCapacityEvidence(x.ProviderRefundReference ?? "request:" + x.Id.ToString("N"), x.AmountMinor, x.CurrencyCode,
            x.Status == RefundRequestStatuses.Unknown || x.Status == RefundRequestStatuses.NeedsReview ? RefundCapacityBucket.Unknown : RefundCapacityBucket.Pending)));
        entries.AddRange(external.Select(x => new RefundCapacityEvidence(x.ProviderRefundReference, x.AmountMinor, x.CurrencyCode, RefundCapacityBucket.External)));
        return new(charge.AmountMinor, charge.CurrencyCode, entries);
    }

    private static ChargeRefundSnapshot BuildCapacity(PaymentTransaction charge, IReadOnlyList<PaymentRefundRequest> requests,
        IReadOnlyList<ExternalProviderRefund> external, IReadOnlyList<PaymentTransaction> ledgerRefunds)
    {
        var entries = new List<RefundCapacityEvidence>();
        entries.AddRange(ledgerRefunds.Select(x => new RefundCapacityEvidence(x.ProviderTransactionReference,
            x.AmountMinor, x.CurrencyCode, RefundCapacityBucket.Succeeded)));
        entries.AddRange(requests.Where(x => x.ResultTransactionId == null && RefundRequestStatuses.HoldsCapacity(x.Status))
            .Select(x => new RefundCapacityEvidence(x.ProviderRefundReference ?? "request:" + x.Id.ToString("N"), x.AmountMinor, x.CurrencyCode,
                x.Status is RefundRequestStatuses.Unknown or RefundRequestStatuses.NeedsReview ? RefundCapacityBucket.Unknown : RefundCapacityBucket.Pending)));
        entries.AddRange(external.Where(x => x.CountsAgainstCapacity && x.LinkedTransactionId is null)
            .Select(x => new RefundCapacityEvidence(x.ProviderRefundReference, x.AmountMinor, x.CurrencyCode, RefundCapacityBucket.External)));
        return new(charge.AmountMinor, charge.CurrencyCode, entries);
    }

    private async Task<int> DiscoverExternalRefundsAsync(IReadOnlyList<ProviderRefundEvidence> refunds, PaymentTransaction charge, Order order,
        IReadOnlyList<PaymentRefundRequest> requests, IReadOnlyList<ExternalProviderRefund> existing, DateTime nowUtc, CancellationToken ct)
    {
        var discovered = 0;
        foreach (var refund in refunds.OrderBy(x => x.RefundReference, StringComparer.Ordinal))
        {
            if (refund.IsLiveMode || !refund.IsDirectAccount || string.IsNullOrWhiteSpace(refund.RefundReference) ||
                !refund.RefundReference.StartsWith("re_", StringComparison.Ordinal) ||
                charge.ProviderChargeReference is null || !string.Equals(refund.ChargeReference, charge.ProviderChargeReference, StringComparison.Ordinal) ||
                !string.Equals(refund.PaymentIntentReference, charge.ProviderTransactionReference, StringComparison.Ordinal) ||
                refund.AmountMinor <= 0 || !string.Equals(refund.CurrencyCode, charge.CurrencyCode, StringComparison.Ordinal) ||
                (refund.OrderId is int metaOrderId && metaOrderId != charge.OrderId) ||
                (refund.PaymentAttemptId is Guid metaAttemptId && metaAttemptId != charge.PaymentAttemptId) ||
                string.IsNullOrWhiteSpace(refund.Status))
            {
                order.PaymentStatus = PaymentStatuses.RequiresReview;
                continue;
            }
            await AcquireRefundReferenceLockAsync(charge.Provider, refund.RefundReference, ct);
            var request = requests.FirstOrDefault(x =>
                string.Equals(x.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal) ||
                string.Equals(x.Id.ToString("D"), refund.RequestId, StringComparison.Ordinal));
            if (request is not null)
            {
                if (request.OriginalTransactionId != charge.Id || request.OrderId != charge.OrderId ||
                    request.PaymentAttemptId != charge.PaymentAttemptId || request.Provider != charge.Provider ||
                    request.AmountMinor != refund.AmountMinor || request.CurrencyCode != refund.CurrencyCode ||
                    !string.Equals(request.VerifiedChargeReference, refund.ChargeReference, StringComparison.Ordinal) ||
                    !string.Equals(request.VerifiedPaymentIntentReference, refund.PaymentIntentReference, StringComparison.Ordinal) ||
                    refund.RequestId is not null && !string.Equals(request.Id.ToString("D"), refund.RequestId, StringComparison.Ordinal))
                    order.PaymentStatus = PaymentStatuses.RequiresReview;
                continue;
            }
            var persistedReferences = await db.PaymentTransactions.AsNoTracking()
                .Where(x => x.Provider == charge.Provider && x.ProviderTransactionReference == refund.RefundReference)
                .Select(x => new { x.ProviderTransactionReference, x.Type, x.Status, x.RelatedTransactionId, x.AmountMinor, x.CurrencyCode }).ToListAsync(ct);
            if (persistedReferences.Count > 0)
            {
                if (!persistedReferences.Any(x => string.Equals(x.ProviderTransactionReference, refund.RefundReference, StringComparison.Ordinal) &&
                    x.Type == PaymentTransactionTypes.Refund && x.Status == PaymentTransactionStatuses.Succeeded &&
                    x.RelatedTransactionId == charge.Id && x.AmountMinor == refund.AmountMinor && x.CurrencyCode == refund.CurrencyCode))
                    order.PaymentStatus = PaymentStatuses.RequiresReview;
                continue;
            }
            var matchingExisting = existing.FirstOrDefault(x => x.Provider == charge.Provider &&
                string.Equals(x.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal));
            if (matchingExisting is not null)
            {
                if (matchingExisting.OriginalTransactionId != charge.Id || matchingExisting.AmountMinor != refund.AmountMinor ||
                    matchingExisting.CurrencyCode != refund.CurrencyCode ||
                    !string.Equals(matchingExisting.ProviderChargeReference, refund.ChargeReference, StringComparison.Ordinal))
                    order.PaymentStatus = PaymentStatuses.RequiresReview;
                else
                {
                    if (matchingExisting.LinkedTransactionId is null && matchingExisting.ReconciliationStatus == "NeedsReview")
                    {
                        var normalizedStatus = NormalizeProviderRefundStatus(refund.Status);
                        var counts = refund.Status is not ("failed" or "canceled");
                        if (!string.Equals(matchingExisting.ProviderStatus, normalizedStatus, StringComparison.Ordinal) ||
                            matchingExisting.CountsAgainstCapacity != counts)
                        {
                            matchingExisting.ProviderStatus = normalizedStatus;
                            matchingExisting.CountsAgainstCapacity = counts;
                            matchingExisting.UpdatedAtUtc = nowUtc;
                        }
                    }
                    if (matchingExisting.CountsAgainstCapacity && matchingExisting.LinkedTransactionId is null)
                        order.PaymentStatus = PaymentStatuses.RequiresReview;
                }
                continue;
            }
            var otherExternal = await db.ExternalProviderRefunds.AsNoTracking()
                .Where(x => x.Provider == charge.Provider && x.ProviderRefundReference == refund.RefundReference)
                .Select(x => new { x.ProviderRefundReference, x.OriginalTransactionId, x.AmountMinor, x.CurrencyCode, x.ProviderChargeReference }).ToListAsync(ct);
            if (otherExternal.Count > 0)
            {
                if (!otherExternal.Any(x => string.Equals(x.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal) &&
                    x.OriginalTransactionId == charge.Id && x.AmountMinor == refund.AmountMinor && x.CurrencyCode == refund.CurrencyCode &&
                    string.Equals(x.ProviderChargeReference, refund.ChargeReference, StringComparison.Ordinal)))
                    order.PaymentStatus = PaymentStatuses.RequiresReview;
                continue;
            }
            var external = new ExternalProviderRefund
            {
                Id = Guid.NewGuid(), OriginalTransactionId = charge.Id, OrderId = charge.OrderId,
                PaymentAttemptId = charge.PaymentAttemptId, Provider = charge.Provider,
                ProviderChargeReference = refund.ChargeReference, ProviderRefundReference = refund.RefundReference,
                AmountMinor = refund.AmountMinor, CurrencyCode = refund.CurrencyCode,
                ProviderStatus = NormalizeProviderRefundStatus(refund.Status), CountsAgainstCapacity = refund.Status is not ("failed" or "canceled"),
                ReconciliationStatus = "NeedsReview", DiscoveredAtUtc = nowUtc, UpdatedAtUtc = nowUtc
            };
            db.ExternalProviderRefunds.Add(external);
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            discovered++;
        }
        return discovered;
    }

    private async Task AcquireRefundReferenceLockAsync(string provider, string refundReference, CancellationToken ct)
    {
        var transaction = db.Database.CurrentTransaction
            ?? throw new InvalidOperationException("Refund reference fencing requires an active SQL transaction.");
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.Transaction = transaction.GetDbTransaction();
        command.CommandText = "DECLARE @lockResult int; EXEC @lockResult = sys.sp_getapplock @Resource = @resource, @LockMode = 'Exclusive', @LockOwner = 'Transaction', @LockTimeout = 10000; SELECT @lockResult;";
        var parameter = command.CreateParameter();
        parameter.ParameterName = "@resource";
        parameter.DbType = DbType.String;
        parameter.Size = 255;
        parameter.Value = "GearixRefund:" + provider + ":" + refundReference;
        command.Parameters.Add(parameter);
        var result = await command.ExecuteScalarAsync(ct);
        if (result is null || Convert.ToInt32(result, System.Globalization.CultureInfo.InvariantCulture) < 0)
            throw new InvalidOperationException("Refund reference could not be exclusively fenced.");
    }

    private static string NormalizeProviderRefundStatus(string status) => status is
        "pending" or "requires_action" or "succeeded" or "failed" or "canceled" ? status : "unknown";

    private static void ValidateLocalCharge(PaymentTransaction charge, Order order, OriginalChargeEvidence provider)
    {
        if (charge.Type != PaymentTransactionTypes.Charge || charge.Status != PaymentTransactionStatuses.Succeeded ||
            charge.RelatedTransactionId is not null || order.Id != charge.OrderId || charge.Provider != "Stripe" ||
            provider.Provider != "Stripe" || provider.IsLiveMode || !provider.IsDirectAccount || !provider.IsCaptured || provider.IsDisputed ||
            provider.TransactionId != charge.Id || provider.OrderId != charge.OrderId || provider.PaymentAttemptId != charge.PaymentAttemptId ||
            provider.CapturedAmountMinor != charge.AmountMinor || provider.CurrencyCode != charge.CurrencyCode || provider.ChargeReference.Length == 0 ||
            !provider.PaymentIntentReference.StartsWith("pi_", StringComparison.Ordinal) ||
            !provider.ChargeReference.StartsWith("ch_", StringComparison.Ordinal) || charge.CurrencyCode != "EGP" || charge.AmountMinor <= 0 ||
            !string.Equals(charge.ProviderTransactionReference, provider.PaymentIntentReference, StringComparison.Ordinal) ||
            charge.ProviderChargeReference is not null && !string.Equals(charge.ProviderChargeReference, provider.ChargeReference, StringComparison.Ordinal))
            throw new InvalidOperationException("Original charge evidence failed local correlation.");
    }

    private static void ValidateProviderEvidence(PaymentRefundRequest request, PaymentTransaction charge, ProviderRefundEvidence refund)
    {
        if (refund.IsLiveMode || !refund.IsDirectAccount || !refund.RefundReference.StartsWith("re_", StringComparison.Ordinal) ||
            refund.ChargeReference != request.VerifiedChargeReference || refund.PaymentIntentReference != request.VerifiedPaymentIntentReference ||
            refund.AmountMinor != request.AmountMinor || refund.CurrencyCode != request.CurrencyCode ||
            request.ProviderRefundReference is not null && !string.Equals(request.ProviderRefundReference, refund.RefundReference, StringComparison.Ordinal) ||
            refund.RequestId is not null && refund.RequestId != request.Id.ToString("D") ||
            charge.OrderId != request.OrderId || charge.PaymentAttemptId != request.PaymentAttemptId || charge.Provider != request.Provider)
            throw new InvalidOperationException("Provider refund evidence is conflicting.");
    }

    private void Transition(PaymentRefundRequest request, string to, string actorType, string? actorId,
        string source, string code, string? providerRef, DateTime nowUtc, string? reviewNote = null)
    {
        RefundStateMachine.EnsureTransition(request.Status, to);
        var from = request.Status;
        request.Status = to;
        request.UpdatedAtUtc = nowUtc;
        AddTransition(request.Id, from, to, actorType, actorId, source, code, providerRef, nowUtc, reviewNote);
    }

    private void AddTransition(Guid id, string? from, string to, string actorType, string? actorId,
        string source, string code, string? providerRef, DateTime nowUtc, string? reviewNote = null)
    {
        var persistedMax = db.PaymentRefundTransitions.AsNoTracking().Where(x => x.RefundRequestId == id)
            .Select(x => (int?)x.SequenceNumber).Max() ?? 0;
        var localMax = db.PaymentRefundTransitions.Local.Where(x => x.RefundRequestId == id)
            .Select(x => x.SequenceNumber).DefaultIfEmpty(0).Max();
        var sequence = checked(Math.Max(persistedMax, localMax) + 1);
        db.PaymentRefundTransitions.Add(new PaymentRefundTransition { Id = Guid.NewGuid(), RefundRequestId = id,
            SequenceNumber = sequence, FromStatus = from, ToStatus = to, ActorType = actorType, ActorUserId = actorId,
            TriggerSource = source, SafeReasonCode = code, CorrelationId = System.Diagnostics.Activity.Current?.TraceId.ToString() ?? Guid.NewGuid().ToString("N"),
            ProviderRefundReference = providerRef, ReviewNote = reviewNote, CreatedAtUtc = nowUtc });
    }

    private static RefundCapacityView ToView(Guid id, ChargeRefundCapacity capacity) =>
        new(id, capacity.CapturedAmountMinor, capacity.AvailableRefundMinor, capacity.CanRefund, capacity.RequiresReview, capacity.DiagnosticCode);

    private static RefundRequestView ToView(PaymentRefundRequest request) => new(request.Id, request.OrderId,
        request.OriginalTransactionId, request.AmountMinor, request.CurrencyCode, request.Status,
        request.ApprovedByUserId is null, request.DispatchDeadlineUtc, request.SafeDiagnosticCode,
        request.ProviderRefundReference, request.CheckAttempts, request.ReasonCategory,
        request.CreatedAtUtc, request.UpdatedAtUtc);
}
