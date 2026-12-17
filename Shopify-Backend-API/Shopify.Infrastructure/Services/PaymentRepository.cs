using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class PaymentRepository(AppDbContext db, PaymentGatewayOptions? paymentSettings = null,
    ILogger<PaymentRepository>? logger = null) : IPaymentRepository, IPaymentWebhookInboxRepository
{
    private readonly PaymentGatewayOptions _paymentOptions = paymentSettings ?? new();
    public async Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(string userId, int orderId, string provider,
        string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken)
    {
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        try
        {
            _ = await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", cancellationToken);
            var order = await db.Orders.SingleOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken)
                ?? throw new PaymentServiceException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
            await db.Entry(order).ReloadAsync(cancellationToken);
            if (order.ActivePaymentPlanId is not null ||
                order.PaymentMode is not (null or "Single"))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict,
                    "This order requires a payment-plan installment.", "payment_plan_installment_required");
            var prior = await db.PaymentAttempts.AsNoTracking().SingleOrDefaultAsync(x => x.OrderId == orderId && x.ClientIdempotencyKeyHash == keyHash, cancellationToken);
            if (prior is not null)
            {
                if (!PaymentStateMachine.Closed(prior.Status) &&
                    (order.Status != "PendingPayment" || order.PaymentStatus != "Unpaid" ||
                     await db.PaymentTransactions.AnyAsync(t => t.OrderId == orderId && t.Status == "Succeeded", cancellationToken)))
                    throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order is not eligible for payment.");
                if (!Bound(order, prior) || prior.Provider != provider || prior.RequestFingerprint != requestFingerprint)
                    throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key was already used with a different request.");
                await tx.CommitAsync(cancellationToken);
                return new(ToRecord(prior), true);
            }
            if (order.Status != OrderStatuses.PendingPayment || order.PaymentStatus != PaymentStatuses.Unpaid ||
                order.InventoryReservationExpiresAt is null || order.InventoryReservationExpiresAt <= nowUtc)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order is not eligible for payment.");
            if (!string.Equals(order.CurrencyCode, "EGP", StringComparison.OrdinalIgnoreCase))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order currency is not supported for payment.");
            if (await db.PaymentTransactions.AnyAsync(t => t.OrderId == orderId && t.Status == "Succeeded", cancellationToken) ||
                await db.PaymentAttempts.AnyAsync(x => x.OrderId == orderId &&
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown ||
                 x.Status == PaymentAttemptStatuses.Succeeded || x.Status == PaymentAttemptStatuses.NeedsReview), cancellationToken))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "An unresolved payment attempt already exists for this order.");

            long amount;
            try { amount = Money.ToPaymentMinorUnits(order.TotalAmount, order.CurrencyCode ?? string.Empty); }
            catch (Exception e) when (e is OverflowException or ArgumentException)
            { throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order amount is invalid for payment."); }

            var protectedUntil = nowUtc.AddMinutes(_paymentOptions.SessionLifetimeMinutes + _paymentOptions.ResolutionGraceMinutes);
            if (order.InventoryReservationExpiresAt < protectedUntil)
                order.InventoryReservationExpiresAt = protectedUntil;

            var attempt = new PaymentAttempt
            {
                Id = Guid.NewGuid(), OrderId = orderId, UserId = userId, Provider = provider, AmountMinor = amount,
                CurrencyCode = "EGP", Status = PaymentAttemptStatuses.Created, ClientIdempotencyKeyHash = keyHash,
                RequestFingerprint = requestFingerprint, ProviderIdempotencyKey = "gearix-payment-" + Guid.NewGuid().ToString("N"),
                CreatedAtUtc = nowUtc, UpdatedAtUtc = nowUtc, NextReconciliationAtUtc = nowUtc.AddSeconds(30)
            };
            db.PaymentAttempts.Add(attempt);
            await db.SaveChangesAsync(cancellationToken);
            await tx.CommitAsync(cancellationToken);
            return new(ToRecord(attempt), false);
        }
        catch (DbUpdateException ex) when (ex.GetBaseException() is SqlException { Number: 2601 or 2627 })
        {
            await tx.RollbackAsync(cancellationToken); db.ChangeTracker.Clear();
            var winner = await db.PaymentAttempts.AsNoTracking().SingleOrDefaultAsync(x => x.OrderId == orderId && x.ClientIdempotencyKeyHash == keyHash, cancellationToken);
            if (winner is null) throw;
            if (winner.UserId != userId || winner.Provider != provider || winner.RequestFingerprint != requestFingerprint) throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key conflict.");
            return new(ToRecord(winner), true);
        }
    }

    public async Task<PaymentAttemptRegistration> RegisterInstallmentPaymentAttemptAsync(string userId, int orderId,
        Guid installmentId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc,
        CancellationToken cancellationToken)
    {
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        try
        {
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", cancellationToken);
            var order = await db.Orders.SingleOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken)
                ?? throw new PaymentServiceException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
            await db.Entry(order).ReloadAsync(cancellationToken);
            if (order.ActivePaymentPlanId is not Guid activePlanId || order.PaymentMode is not ("Split" or "Snpl") ||
                order.Status != OrderStatuses.PendingPayment || order.PaymentStatus is not (PaymentStatuses.Unpaid or PaymentStatuses.PartiallyPaid) ||
                order.InventoryReservationExpiresAt is null)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order is not eligible for an installment payment.");

            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[PaymentPlans] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {activePlanId}", cancellationToken);
            var plan = await db.PaymentPlans.SingleOrDefaultAsync(x => x.Id == activePlanId && x.OrderId == orderId && x.UserId == userId, cancellationToken)
                ?? throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Payment plan ownership could not be verified.");
            await db.Entry(plan).ReloadAsync(cancellationToken);
            if (plan.Status != PaymentPlanStatuses.Active || plan.ExpiresAtUtc <= nowUtc || plan.TotalAmountMinor != Money.ToPaymentMinorUnits(order.TotalAmount, order.CurrencyCode ?? ""))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Payment plan is not active.");

            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[PaymentPlanInstallments] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {installmentId}", cancellationToken);
            var installment = await db.PaymentPlanInstallments.SingleOrDefaultAsync(x => x.Id == installmentId &&
                x.PaymentPlanId == plan.Id && x.OrderId == orderId, cancellationToken)
                ?? throw new PaymentServiceException(System.Net.HttpStatusCode.NotFound, "Installment was not found.");
            await db.Entry(installment).ReloadAsync(cancellationToken);
            if (installment.Status != PaymentPlanInstallmentStatuses.Unpaid || installment.PlannedAmountMinor is <= 0 or > 99_999_999 ||
                installment.CurrencyCode != order.CurrencyCode)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Installment is not payable.");
            if (plan.PlanType == PaymentPlanTypes.SplitTwoCard && installment.SequenceNumber == 2 &&
                !await db.PaymentPlanInstallments.AnyAsync(x => x.PaymentPlanId == plan.Id && x.SequenceNumber == 1 &&
                    x.Status == PaymentPlanInstallmentStatuses.Paid, cancellationToken))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "The first Split payment must be verified before the second leg.", "split_first_leg_unpaid");
            if (plan.PlanType == PaymentPlanTypes.ScheduledSnpl && installment.DueAtUtc > plan.ExpiresAtUtc)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Installment is outside the plan window.");

            var prior = await db.PaymentAttempts.SingleOrDefaultAsync(x => x.OrderId == orderId &&
                x.ClientIdempotencyKeyHash == keyHash, cancellationToken);
            if (prior is not null)
            {
                if (prior.PaymentPlanInstallmentId != installmentId || prior.Provider != provider || prior.RequestFingerprint != requestFingerprint)
                    throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key was already used for another payment.");
                await tx.CommitAsync(cancellationToken);
                return new(ToRecord(prior) with { PaymentPlanInstallmentId = installmentId, PaymentPlanId = plan.Id }, true);
            }
            if (order.PaymentStatus == PaymentStatuses.PartiallyPaid || order.InventoryReservationExpiresAt <= nowUtc)
            {
                var funds = await PaymentPlanFinancialEvidence.ReadAsync(db, order, plan, cancellationToken);
                if (order.PaymentStatus != PaymentStatuses.PartiallyPaid || funds is not { Captured: > 0, Refunded: 0 } ||
                    funds.Captured >= plan.TotalAmountMinor ||
                    await PaymentPlanFinancialEvidence.HasRefundExposureAsync(db, orderId, cancellationToken))
                    throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Funded reservation evidence is unavailable or inconsistent.");
            }

            if (await db.PaymentAttempts.AnyAsync(x => x.PaymentPlanInstallmentId == installmentId &&
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown ||
                 x.Status == PaymentAttemptStatuses.Succeeded || x.Status == PaymentAttemptStatuses.NeedsReview), cancellationToken))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "An active payment attempt already exists for this installment.");

            var attempt = new PaymentAttempt
            {
                Id = Guid.NewGuid(), OrderId = orderId, UserId = userId, Provider = provider,
                PaymentPlanInstallmentId = installment.Id, AmountMinor = installment.PlannedAmountMinor,
                CurrencyCode = installment.CurrencyCode, Status = PaymentAttemptStatuses.Created,
                ClientIdempotencyKeyHash = keyHash, RequestFingerprint = requestFingerprint,
                ProviderIdempotencyKey = "gearix-installment-" + Guid.NewGuid().ToString("N"),
                CreatedAtUtc = nowUtc, UpdatedAtUtc = nowUtc, NextReconciliationAtUtc = nowUtc.AddSeconds(30)
            };
            db.PaymentAttempts.Add(attempt);
            await db.SaveChangesAsync(cancellationToken);
            await tx.CommitAsync(cancellationToken);
            return new(ToRecord(attempt) with { PaymentPlanInstallmentId = installment.Id, PaymentPlanId = plan.Id }, false);
        }
        catch (DbUpdateException ex) when (ex.GetBaseException() is SqlException { Number: 2601 or 2627 })
        {
            await tx.RollbackAsync(cancellationToken);
            db.ChangeTracker.Clear();
            var winner = await db.PaymentAttempts.SingleOrDefaultAsync(x => x.OrderId == orderId &&
                x.PaymentPlanInstallmentId == installmentId && x.ClientIdempotencyKeyHash == keyHash, cancellationToken);
            if (winner is null) throw;
            if (winner.UserId != userId || winner.Provider != provider || winner.RequestFingerprint != requestFingerprint)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key conflict.");
            return new(ToRecord(winner) with { PaymentPlanInstallmentId = installmentId }, true);
        }
    }

    public Task<string?> GetInstallmentPlanTypeAsync(string userId, int orderId, Guid installmentId,
        CancellationToken cancellationToken) => db.PaymentPlans.AsNoTracking()
        .Where(plan => plan.OrderId == orderId && plan.UserId == userId &&
            db.Orders.Any(order => order.Id == orderId && order.UserId == userId && order.ActivePaymentPlanId == plan.Id) &&
            db.PaymentPlanInstallments.Any(installment => installment.Id == installmentId &&
                installment.PaymentPlanId == plan.Id && installment.OrderId == orderId))
        .Select(plan => plan.PlanType).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attemptId && x.OrderId == orderId && x.UserId == userId && x.Order.UserId == userId)
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory, x.RowVersion, x.PaymentPlanInstallmentId,
                x.PaymentPlanInstallmentId == null ? (Guid?)null : db.PaymentPlanInstallments.Where(i => i.Id == x.PaymentPlanInstallmentId).Select(i => (Guid?)i.PaymentPlanId).FirstOrDefault())).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attemptId)
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory, x.RowVersion, x.PaymentPlanInstallmentId,
                x.PaymentPlanInstallmentId == null ? (Guid?)null : db.PaymentPlanInstallments.Where(i => i.Id == x.PaymentPlanInstallmentId).Select(i => (Guid?)i.PaymentPlanId).FirstOrDefault())).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? session, string? intent, CancellationToken cancellationToken)
    {
        var candidates = await db.PaymentAttempts.AsNoTracking().Where(x => (attemptId != null && x.Id == attemptId) ||
            (session != null && x.ProviderCheckoutSessionReference == session) ||
            (intent != null && x.ProviderPaymentIntentReference == intent))
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory, x.RowVersion, x.PaymentPlanInstallmentId,
                x.PaymentPlanInstallmentId == null ? (Guid?)null : db.PaymentPlanInstallments.Where(i => i.Id == x.PaymentPlanInstallmentId).Select(i => (Guid?)i.PaymentPlanId).FirstOrDefault())).Take(2).ToListAsync(cancellationToken);
        if (candidates.Count != 1) return null;
        var a = candidates[0];
        return a.Id == attemptId && (session == null || a.CheckoutSessionReference == null ||
            string.Equals(session, a.CheckoutSessionReference, StringComparison.Ordinal)) &&
            (intent == null || a.PaymentIntentReference == null || intent == a.PaymentIntentReference) ? a : null;
    }

    public async Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken)
    {
        await using var read = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken) : null;
        var order = await db.Orders.AsNoTracking().Where(x => x.Id == orderId && x.UserId == userId)
            .Select(x => new Order { Id = x.Id, UserId = x.UserId, Status = x.Status, RowVersion = x.RowVersion,
                InventoryReservationExpiresAt = x.InventoryReservationExpiresAt,
                TotalAmount = x.TotalAmount, CurrencyCode = x.CurrencyCode, PaymentStatus = x.PaymentStatus,
                ActivePaymentPlanId = x.ActivePaymentPlanId, PaymentMode = x.PaymentMode })
            .SingleOrDefaultAsync(cancellationToken);
        if (order is null || order.CurrencyCode is null) return null;
        var attempts = await db.PaymentAttempts.AsNoTracking().Where(x => x.OrderId == orderId).ToListAsync(cancellationToken);
        var ledger = await db.PaymentTransactions.AsNoTracking().Where(x => x.OrderId == orderId && x.Status == "Succeeded")
            .ToListAsync(cancellationToken);
        var proofs = await db.PaymentWebhookEvents.AsNoTracking()
            .Where(e => e.PaymentAttempt != null && e.PaymentAttempt.OrderId == orderId &&
                e.ProcessingStatus == PaymentWebhookStatuses.Processed &&
                (e.EventType == "payment_intent.succeeded" || e.EventType == "checkout.session.completed"))
            .Select(e => new { e.Provider, e.PaymentAttemptId, e.EventType, e.ProviderObjectReference })
            .ToListAsync(cancellationToken);
        if (read != null) await read.CommitAsync(cancellationToken);
        // Provider identifiers are case sensitive even on a case-insensitive SQL Server database.
        var txs = ledger.OrderBy(x => x.VerifiedAtUtc).Select(x =>
        {
            var session = attempts.SingleOrDefault(a => a.Id == x.PaymentAttemptId)?.ProviderCheckoutSessionReference;
            var delivered = proofs.Any(e => e.Provider == x.Provider && e.PaymentAttemptId == x.PaymentAttemptId &&
                ((e.EventType == "payment_intent.succeeded" && e.ProviderObjectReference == x.ProviderTransactionReference) ||
                 (e.EventType == "checkout.session.completed" && session != null && e.ProviderObjectReference == session)));
            return new PaymentTransactionResponse(x.Id, x.Type, x.Status, x.AmountMinor, x.CurrencyCode,
                x.ProviderTransactionAtUtc, x.VerifiedAtUtc, x.PaymentAttemptId, session, delivered,
                x.ProviderCreatedAtUtc, x.ProviderCollectedAtUtc);
        }).ToList();
        PaymentPlan? activePlan = null;
        IReadOnlyList<PaymentPlanInstallment>? planInstallments = null;
        if (order.ActivePaymentPlanId is Guid planId)
        {
            activePlan = await db.PaymentPlans.AsNoTracking().SingleOrDefaultAsync(x => x.Id == planId &&
                x.OrderId == orderId && x.UserId == userId, cancellationToken);
            if (activePlan != null)
                planInstallments = await db.PaymentPlanInstallments.AsNoTracking()
                    .Where(x => x.PaymentPlanId == planId && x.OrderId == orderId)
                    .OrderBy(x => x.SequenceNumber).ToListAsync(cancellationToken);
        }
        var decision = PaymentSettlementService.Decide(order, attempts, ledger, txs, DateTime.UtcNow,
            activePlan, planInstallments);
        var paid = txs.Sum(x => x.Type == PaymentTransactionTypes.Refund ? -x.AmountMinor : x.AmountMinor);
        var total = Money.ToMinorUnits(order.TotalAmount);
        var response = new PaymentHistoryResponse(orderId, total, paid, Math.Max(0, total - paid),
            order.CurrencyCode, order.PaymentStatus ?? PaymentStatuses.Unpaid, txs, decision);
        await PaymentBalanceShadow.ObserveAsync(db, logger, PaymentBalanceShadow.Path.History,
            [order], cancellationToken, history: response);
        return response;
    }

    public async Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x =>
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown) &&
                (x.NextReconciliationAtUtc == null || x.NextReconciliationAtUtc <= nowUtc))
            .OrderBy(x => x.NextReconciliationAtUtc).Select(x => x.Id).Take(Math.Clamp(limit, 1, 200))
            .ToListAsync(cancellationToken);

    // Resolve the immutable parent key outside Serializable. Otherwise a competing reader
    // can hold a shared child lock while waiting for this writer's order lock.
    private Task<int> OrderIdAsync(Guid id, CancellationToken token) =>
        db.PaymentAttempts.AsNoTracking().Where(x => x.Id == id).Select(x => x.OrderId).SingleAsync(token);

    private async Task<(Order Order, PaymentAttempt Attempt)> LockedAsync(Guid id, int orderId, CancellationToken token)
    {
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", token);
        // The installment and plan references are immutable after attempt creation. Read them
        // without taking locks, then acquire update locks in the approved order hierarchy.
        var installmentId = await db.Database.SqlQuery<Guid?>($"SELECT [PaymentPlanInstallmentId] AS [Value] FROM [dbo].[PaymentAttempts] WITH (READUNCOMMITTED) WHERE [Id] = {id}")
            .SingleOrDefaultAsync(token);
        if (installmentId is Guid childId)
        {
            var planId = await db.Database.SqlQuery<Guid>($"SELECT [PaymentPlanId] AS [Value] FROM [dbo].[PaymentPlanInstallments] WITH (READUNCOMMITTED) WHERE [Id] = {childId}")
                .SingleAsync(token);
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[PaymentPlans] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {planId}", token);
            await db.Database.ExecuteSqlInterpolatedAsync(
                $"SELECT [Id] FROM [dbo].[PaymentPlanInstallments] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {childId}", token);
        }
        await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT [Id] FROM [dbo].[PaymentAttempts] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {id}", token);
        var order = await db.Orders.SingleAsync(x => x.Id == orderId, token);
        var attempt = await db.PaymentAttempts.SingleAsync(x => x.Id == id, token);
        // The same scope may still track a pre-provider observation.
        await db.Entry(order).ReloadAsync(token);
        await db.Entry(attempt).ReloadAsync(token);
        if (attempt.OrderId != order.Id) throw new DbUpdateConcurrencyException();
        return (order, attempt);
    }

    private static bool Bound(Order o, PaymentAttempt a) => a.OrderId == o.Id && a.UserId == o.UserId &&
        a.CurrencyCode == o.CurrencyCode && (a.PaymentPlanInstallmentId is null
            ? a.AmountMinor == Money.ToMinorUnits(o.TotalAmount)
            : a.AmountMinor is > 0 and <= 99_999_999 && o.ActivePaymentPlanId is not null &&
              o.PaymentMode is "Split" or "Snpl");

    private static bool CanObservePayment(Order order, PaymentAttempt attempt) =>
        attempt.PaymentPlanInstallmentId is null
            ? order.PaymentStatus == PaymentStatuses.Unpaid
            : order.PaymentStatus is PaymentStatuses.Unpaid or PaymentStatuses.PartiallyPaid;

    private async Task<bool> CollisionAsync(PaymentAttempt a, GatewayCheckoutSession s, CancellationToken token) =>
        await db.PaymentAttempts.AsNoTracking().AnyAsync(x => x.Id != a.Id &&
            (x.ProviderCheckoutSessionReference == s.SessionReference ||
             s.PaymentIntentReference != null && x.ProviderPaymentIntentReference == s.PaymentIntentReference), token);

    private void Diagnostic(Guid id, string reason) =>
        logger?.LogWarning("Settlement observation rejected {AttemptId} {Reason}", id, reason);

    private static void Review(PaymentAttempt a, Order o)
    {
        if (PaymentStateMachine.Allows(a.Status, PaymentAttemptStatuses.NeedsReview))
        {
            a.Status = PaymentAttemptStatuses.NeedsReview;
            a.SafeFailureCategory = "ReferenceMismatch";
            a.NextReconciliationAtUtc = null;
        }
        if (!PaymentStateMachine.Closed(a.Status) && o.PaymentStatus is (PaymentStatuses.Unpaid or PaymentStatuses.PartiallyPaid))
            o.PaymentStatus = PaymentStatuses.RequiresReview;
    }

    public async Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var parentId = await OrderIdAsync(attemptId, cancellationToken);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        var (order, a) = await LockedAsync(attemptId, parentId, cancellationToken);
        if (a.ProviderCheckoutSessionReference is { } existingSession &&
            !string.Equals(existingSession, session.SessionReference, StringComparison.Ordinal))
            throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict,
                "Payment attempt already has a different Checkout Session reference.");
        var next = session.SessionStatus == "open" ? "RequiresCustomerAction" : "Processing";
        if (!PaymentStateMachine.Allows(a.Status, next) || !CanObservePayment(order, a) ||
            session.ExpectedVersion != null && !session.ExpectedVersion.SequenceEqual(a.RowVersion))
        {
            Diagnostic(a.Id, "StaleSession");
            return;
        }
        if (!Bound(order, a) || !StripePaymentReferenceValidator.Session(await ToRecordAsync(a, cancellationToken), session) ||
            await CollisionAsync(a, session, cancellationToken))
        {
            Review(a, order);
            Diagnostic(a.Id, "ReferenceMismatch");
        }
        else
        {
            a.ProviderCheckoutSessionReference = session.SessionReference;
            a.ProviderPaymentIntentReference = session.PaymentIntentReference;
            a.Status = next;
            a.UpdatedAtUtc = nowUtc;
            a.NextReconciliationAtUtc = nowUtc.AddMinutes(1);
        }
        await db.SaveChangesAsync(cancellationToken);
        await tx.CommitAsync(cancellationToken);
    }

    public async Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc,
        CancellationToken cancellationToken, byte[]? expectedVersion = null)
    {
        var parentId = await OrderIdAsync(attemptId, cancellationToken);
        await using var tx = db.Database.IsRelational()
            ? await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken) : null;
        var (order, a) = tx != null ? await LockedAsync(attemptId, parentId, cancellationToken) :
            (await db.Orders.SingleAsync(o => o.Id == parentId, cancellationToken),
             await db.PaymentAttempts.SingleAsync(x => x.Id == attemptId, cancellationToken));
        if (PaymentStateMachine.Closed(a.Status) || a.Status == "NeedsReview" ||
            !CanObservePayment(order, a) ||
            expectedVersion != null && !expectedVersion.SequenceEqual(a.RowVersion))
        {
            Diagnostic(a.Id, "StaleFailure");
            return;
        }
        if (safeFailureCategory == "ReferenceMismatch") Review(a, order);
        else
        {
            var next = a.ReconciliationAttempts >= 11 ? "NeedsReview" : "Unknown";
            if (PaymentStateMachine.Allows(a.Status, next)) a.Status = next;
            a.SafeFailureCategory = a.Status == "NeedsReview" ? "ReconciliationLimitReached" : safeFailureCategory;
            a.LastReconciliationAtUtc = a.UpdatedAtUtc = nowUtc;
            a.ReconciliationAttempts++;
            a.NextReconciliationAtUtc = a.Status == "NeedsReview" ? null :
                nowUtc.AddSeconds(Math.Min(3600, 30 * (1 << Math.Min(a.ReconciliationAttempts, 7))));
        }
        await db.SaveChangesAsync(cancellationToken);
        if (tx != null) await tx.CommitAsync(cancellationToken);
    }

    public async Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session,
        GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken,
        byte[]? expectedWebhookVersion = null)
    {
        var parentId = await OrderIdAsync(attemptId, cancellationToken);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        var (order, a) = await LockedAsync(attemptId, parentId, cancellationToken);
        var record = await ToRecordAsync(a, cancellationToken);
        var e = session?.Event;
        PaymentWebhookEvent? webhook = null;
        if (webhookProviderEventId != null)
        {
            webhook = await db.PaymentWebhookEvents.SingleAsync(x => x.Provider == a.Provider &&
                x.ProviderEventId == webhookProviderEventId, cancellationToken);
            await db.Entry(webhook).ReloadAsync(cancellationToken);
            if (expectedWebhookVersion is not null &&
                (webhook.ProcessingStatus != PaymentWebhookStatuses.Processing || !webhook.NextAttemptAtUtc.HasValue ||
                 webhook.NextAttemptAtUtc <= nowUtc || !expectedWebhookVersion.SequenceEqual(webhook.RowVersion)))
                throw new PaymentWebhookLeaseLostException();
            if (webhook.ProcessingStatus is PaymentWebhookStatuses.Processed or PaymentWebhookStatuses.NeedsReview) return;
        }

        var valid = session != null && Bound(order, a) &&
            StripePaymentReferenceValidator.Matches(record, session, paymentIntent) &&
            !await CollisionAsync(a, session, cancellationToken);
        var success = valid && paymentIntent?.Status == "succeeded";
        var conflict = webhook != null && (e == null || e.ProviderEventId != webhookProviderEventId ||
            webhook.EventType != e.EventType || webhook.ProviderObjectReference != e.ProviderObjectReference ||
            webhook.PaymentAttemptId != null && webhook.PaymentAttemptId != a.Id ||
            !StripePaymentReferenceValidator.Event(record, e) ||
            e.IntentReference != null && e.IntentReference != session?.PaymentIntentReference ||
            e.EventType is "payment_intent.succeeded" or "checkout.session.completed" && !success);
        long? legacySettlement = null;
        string? reason = null;
        if (!success && session?.ExpectedVersion != null && !session.ExpectedVersion.SequenceEqual(a.RowVersion))
            reason = conflict || !valid ? "StaleReferenceMismatch" : "StaleProviderObservation";
        else if (conflict || !valid)
        {
            reason = "ReferenceMismatch";
            if (!conflict || !valid) Review(a, order);
        }
        else if (success)
        {
            var pi = paymentIntent!;
            var prior = await db.PaymentTransactions.AsNoTracking().SingleOrDefaultAsync(
                x => x.Provider == a.Provider && x.ProviderTransactionReference == pi.PaymentIntentReference, cancellationToken);
            if (prior != null && (prior.ProviderTransactionReference != pi.PaymentIntentReference || prior.OrderId != a.OrderId || prior.PaymentAttemptId != a.Id ||
                prior.AmountMinor != a.AmountMinor || prior.CurrencyCode != a.CurrencyCode ||
                prior.Type != "Charge" || prior.Status != "Succeeded"))
            {
                Review(a, order);
                reason = "TransactionAssociationMismatch";
            }
            else if (a.Status == "Succeeded" && prior != null)
            {
                // A later correlated webhook can complete delivery without reapplying a collection.
                if (e?.EventType is "payment_intent.payment_failed" or "checkout.session.expired")
                    reason = "StaleProviderObservation";
            }
            else if (!PaymentStateMachine.Allows(a.Status, "Succeeded") || PaymentStateMachine.Reversed(order.PaymentStatus))
                reason = "ReviewExistingSettlement";
            else
            {
                var previous = await db.PaymentTransactions.AsNoTracking().Where(x => x.OrderId == order.Id &&
                    x.Status == "Succeeded").ToListAsync(cancellationToken);
                var installment = a.PaymentPlanInstallmentId is Guid installmentKey
                    ? await db.PaymentPlanInstallments.SingleOrDefaultAsync(x => x.Id == installmentKey && x.OrderId == order.Id, cancellationToken)
                    : null;
                var plan = installment is null ? null : await db.PaymentPlans.SingleOrDefaultAsync(
                    x => x.Id == installment.PaymentPlanId && x.OrderId == order.Id && x.UserId == order.UserId, cancellationToken);
                var planEvidenceValid = a.PaymentPlanInstallmentId is null ||
                    installment is not null && plan is not null && order.ActivePaymentPlanId == plan.Id &&
                    plan.Status == PaymentPlanStatuses.Active && installment.Status == PaymentPlanInstallmentStatuses.Unpaid &&
                    installment.PlannedAmountMinor == a.AmountMinor && installment.CurrencyCode == a.CurrencyCode &&
                    plan.TotalAmountMinor == Money.ToMinorUnits(order.TotalAmount) &&
                    (plan.PlanType != PaymentPlanTypes.SplitTwoCard || installment.SequenceNumber == 1 ||
                     installment.SequenceNumber == 2 && await db.PaymentPlanInstallments.AnyAsync(x =>
                         x.PaymentPlanId == plan.Id && x.SequenceNumber == 1 && x.Status == PaymentPlanInstallmentStatuses.Paid,
                         cancellationToken));
                if (!planEvidenceValid)
                {
                    Review(a, order);
                    if (installment is not null) installment.Status = PaymentPlanInstallmentStatuses.NeedsReview;
                    if (plan is not null) plan.Status = PaymentPlanStatuses.NeedsReview;
                    reason = "InstallmentAssociationMismatch";
                }
                var late = PaymentStateMachine.Closed(a.Status) || order.Status is "Cancelled" or "Expired" ||
                    plan is not null && (plan.Status != PaymentPlanStatuses.Active || plan.ExpiresAtUtc <= nowUtc);
                if (reason is null)
                {
                a.Status = "Succeeded";
                a.ProviderCheckoutSessionReference = session!.SessionReference;
                a.ProviderPaymentIntentReference = pi.PaymentIntentReference;
                a.SafeFailureCategory = late ? "LateProviderSuccess" : null;
                a.LastReconciliationAtUtc = a.UpdatedAtUtc = nowUtc;
                a.NextReconciliationAtUtc = null;
                PaymentTransaction? newTransaction = null;
                if (prior == null)
                {
                    newTransaction = new PaymentTransaction
                    {
                        Id = Guid.NewGuid(), OrderId = order.Id, PaymentAttemptId = a.Id, Provider = a.Provider,
                        ProviderTransactionReference = pi.PaymentIntentReference, Type = "Charge", Status = "Succeeded",
                        AmountMinor = a.AmountMinor, CurrencyCode = a.CurrencyCode,
                        // Legacy non-null field retained for compatibility; collection truth is
                        // exclusively ProviderCollectedAtUtc and remains null without evidence.
                        ProviderTransactionAtUtc = pi.ProviderCollectedAtUtc ?? nowUtc,
                        ProviderCreatedAtUtc = pi.ProviderCreatedAtUtc,
                        ProviderCollectedAtUtc = pi.ProviderCollectedAtUtc,
                        VerifiedAtUtc = nowUtc
                    };
                    db.PaymentTransactions.Add(newTransaction);
                }
                legacySettlement = checked(previous.Sum(x => x.Type == "Refund" ? -x.AmountMinor : x.AmountMinor)
                    + (prior == null ? a.AmountMinor : 0));
                if (installment is null)
                {
                    order.PaymentStatus = PaymentStateMachine.AfterCollection(order.Status, order.PaymentStatus, late,
                        previous.All(x => x.Id == prior?.Id) && legacySettlement == a.AmountMinor);
                    if (order.PaymentStatus == PaymentStatuses.Paid && order.Status == OrderStatuses.PendingPayment)
                        order.Status = OrderStatuses.Confirmed;
                }
                else if (late)
                {
                    installment.Status = PaymentPlanInstallmentStatuses.NeedsReview;
                    installment.UpdatedAtUtc = nowUtc;
                    if (plan is not null) { plan.Status = PaymentPlanStatuses.NeedsReview; plan.UpdatedAtUtc = nowUtc; }
                    order.PaymentStatus = PaymentStatuses.RequiresReview;
                    reason = "LateInstallmentCollection";
                }
                else
                {
                    installment.Status = PaymentPlanInstallmentStatuses.Paid;
                    installment.SettledTransactionId = newTransaction?.Id ?? prior!.Id;
                    installment.PaidAtUtc = installment.UpdatedAtUtc = nowUtc;
                    var allInstallmentsPaid = await db.PaymentPlanInstallments.Where(x => x.PaymentPlanId == plan!.Id)
                        .AllAsync(x => x.Id == installment.Id || x.Status == PaymentPlanInstallmentStatuses.Paid, cancellationToken);
                    var captured = checked(previous.Where(x => x.Type == "Charge").Sum(x => x.AmountMinor) +
                        (prior is null ? a.AmountMinor : 0));
                    var refunded = previous.Where(x => x.Type == "Refund").Sum(x => x.AmountMinor);
                    var net = checked(captured - refunded);
                    if (captured > plan!.TotalAmountMinor || refunded > captured || net < 0)
                    {
                        Review(a, order);
                        installment.Status = PaymentPlanInstallmentStatuses.NeedsReview;
                        plan.Status = PaymentPlanStatuses.NeedsReview;
                        order.PaymentStatus = PaymentStatuses.RequiresReview;
                        reason = "InstallmentFinancialMismatch";
                    }
                    else
                    {
                        if (installment.SequenceNumber == 1 && net > 0 &&
                            order.InventoryReservationExpiresAt < plan!.ExpiresAtUtc)
                            order.InventoryReservationExpiresAt = plan.ExpiresAtUtc;

                        if (refunded > 0)
                            order.PaymentStatus = net == 0 ? PaymentStatuses.RequiresReview : PaymentStatuses.PartiallyRefunded;
                        else if (net == plan.TotalAmountMinor && allInstallmentsPaid)
                        {
                            order.PaymentStatus = PaymentStatuses.Paid;
                            order.Status = OrderStatuses.Confirmed;
                            plan.Status = PaymentPlanStatuses.Completed;
                            plan.CompletedAtUtc = nowUtc;
                        }
                        else if (net > 0) order.PaymentStatus = PaymentStatuses.PartiallyPaid;
                        else order.PaymentStatus = PaymentStatuses.Unpaid;

                        if (plan.PlanType == PaymentPlanTypes.ScheduledSnpl && newTransaction is not null)
                            await PaymentNotificationOutbox.EnqueueAsync(db, order, plan,
                                PaymentNotificationTypes.InstallmentPaidReceipt,
                                $"inst:{installment.Id:N}:paid:{newTransaction.Id:N}", nowUtc,
                                installment.Id, cancellationToken: cancellationToken);
                    }
                    plan.UpdatedAtUtc = nowUtc;
                }
                }
            }
        }
        else if (PaymentStateMachine.Closed(a.Status) || !CanObservePayment(order, a))
            reason = "StaleProviderObservation";
        else
        {
            var candidate = (PaymentAttempt)db.Entry(a).CurrentValues.ToObject();
            InventoryReservationPolicy.ScheduleUnsettled(candidate, session, paymentIntent, nowUtc);
            if (!PaymentStateMachine.Allows(a.Status, candidate.Status) && a.Status != candidate.Status)
                reason = "StaleProviderObservation";
            else
            {
                db.Entry(a).CurrentValues.SetValues(candidate);
                a.ProviderPaymentIntentReference ??= paymentIntent?.PaymentIntentReference;
                a.LastReconciliationAtUtc = a.UpdatedAtUtc = nowUtc;
            }
        }

        if (reason != null) Diagnostic(a.Id, reason);
        if (webhook != null)
        {
            var review = reason != null && reason != "StaleProviderObservation";
            if (!review) webhook.PaymentAttemptId = a.Id;
            webhook.ProcessingStatus = review ? PaymentWebhookStatuses.NeedsReview : PaymentWebhookStatuses.Processed;
            webhook.ProcessedAtUtc = review ? null : nowUtc;
            webhook.NextAttemptAtUtc = null;
            webhook.SafeDiagnosticCode = reason;
        }
        try
        {
            await db.SaveChangesAsync(cancellationToken);
            await tx.CommitAsync(cancellationToken);
        }
        catch
        {
            db.ChangeTracker.Clear();
            throw;
        }
        await PaymentBalanceShadow.ObserveAsync(db, logger, PaymentBalanceShadow.Path.Settlement,
            [order], cancellationToken, settlement: legacySettlement);
    }

    public async Task<IReadOnlyList<WebhookEventClaim>> ClaimDueAsync(DateTime nowUtc, DateTime leaseUntilUtc,
        int batchSize, CancellationToken cancellationToken)
    {
        if (batchSize is < 1 or > 100 || leaseUntilUtc <= nowUtc)
            throw new ArgumentOutOfRangeException(nameof(batchSize));
        if (!db.Database.IsSqlServer())
            throw new InvalidOperationException("Durable webhook claiming requires SQL Server row-version semantics.");

        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        var ids = await db.Database.SqlQuery<Guid>($"""
            ;WITH due AS
            (
                SELECT TOP ({batchSize}) *
                FROM [dbo].[PaymentWebhookEvents] WITH (UPDLOCK, READPAST, ROWLOCK)
                WHERE ([ProcessingStatus] IN ('Received','Retry') AND ([NextAttemptAtUtc] IS NULL OR [NextAttemptAtUtc] <= {nowUtc}))
                   OR ([ProcessingStatus] = 'Processing' AND ([NextAttemptAtUtc] IS NULL OR [NextAttemptAtUtc] <= {nowUtc}))
                ORDER BY COALESCE([NextAttemptAtUtc], [ReceivedAtUtc]), [Id]
            )
            UPDATE due
            SET [ProcessingStatus] = 'Processing', [NextAttemptAtUtc] = {leaseUntilUtc},
                [ProcessingAttempts] = [ProcessingAttempts] + 1, [ProcessedAtUtc] = NULL
            OUTPUT inserted.[Id] AS [Value];
            """).ToListAsync(cancellationToken);
        var rows = await db.PaymentWebhookEvents.AsNoTracking().Where(x => ids.Contains(x.Id))
            .Select(x => new WebhookEventClaim(x.Id, x.Provider, x.ProviderEventId, x.EventType,
                x.ProviderObjectReference, x.PaymentAttemptId, x.ProcessingAttempts, x.RowVersion,
                x.NextAttemptAtUtc!.Value, x.VerifiedPaymentAttemptId, x.VerifiedOrderId, x.VerifiedIntentReference))
            .ToListAsync(cancellationToken);
        await tx.CommitAsync(cancellationToken);
        return rows.OrderBy(x => x.LeaseUntilUtc).ThenBy(x => x.Id).ToArray();
    }

    public async Task<WebhookEventClaim?> ClaimEventAsync(Guid eventId, DateTime nowUtc, DateTime leaseUntilUtc,
        CancellationToken cancellationToken)
    {
        if (!db.Database.IsSqlServer()) throw new InvalidOperationException("Durable webhook claiming requires SQL Server row-version semantics.");
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        var claimed = await db.Database.SqlQuery<Guid>($"""
            UPDATE [dbo].[PaymentWebhookEvents] WITH (UPDLOCK, ROWLOCK)
            SET [ProcessingStatus] = 'Processing', [NextAttemptAtUtc] = {leaseUntilUtc},
                [ProcessingAttempts] = [ProcessingAttempts] + 1, [ProcessedAtUtc] = NULL
            OUTPUT inserted.[Id] AS [Value]
            WHERE [Id] = {eventId} AND
              (([ProcessingStatus] IN ('Received','Retry') AND ([NextAttemptAtUtc] IS NULL OR [NextAttemptAtUtc] <= {nowUtc}))
                OR ([ProcessingStatus] = 'Processing' AND ([NextAttemptAtUtc] IS NULL OR [NextAttemptAtUtc] <= {nowUtc})));
            """).ToListAsync(cancellationToken);
        if (claimed.Count == 0) { await tx.CommitAsync(cancellationToken); return null; }
        var row = await db.PaymentWebhookEvents.AsNoTracking().Where(x => x.Id == eventId)
            .Select(x => new WebhookEventClaim(x.Id, x.Provider, x.ProviderEventId, x.EventType,
                x.ProviderObjectReference, x.PaymentAttemptId, x.ProcessingAttempts, x.RowVersion,
                x.NextAttemptAtUtc!.Value, x.VerifiedPaymentAttemptId, x.VerifiedOrderId, x.VerifiedIntentReference)).SingleAsync(cancellationToken);
        await tx.CommitAsync(cancellationToken);
        return row;
    }

    public async Task CompleteClaimAsync(WebhookEventClaim claim, string status, Guid? attemptId,
        string? safeDiagnosticCode, DateTime nowUtc, DateTime? nextAttemptAtUtc, CancellationToken cancellationToken)
    {
        if (status is not ("Processed" or "Retry" or "NeedsReview"))
            throw new ArgumentOutOfRangeException(nameof(status));
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        var changed = await db.Database.ExecuteSqlInterpolatedAsync($"""
            UPDATE [dbo].[PaymentWebhookEvents]
            SET [ProcessingStatus] = {status}, [PaymentAttemptId] = {attemptId},
                [SafeDiagnosticCode] = {safeDiagnosticCode}, [ProcessedAtUtc] = {(status == "Processed" ? nowUtc : (DateTime?)null)},
                [NextAttemptAtUtc] = {nextAttemptAtUtc}
            WHERE [Id] = {claim.Id} AND [ProcessingStatus] = 'Processing'
              AND [RowVersion] = {claim.RowVersion} AND [NextAttemptAtUtc] > {nowUtc};
            """, cancellationToken);
        if (changed != 1) throw new PaymentWebhookLeaseLostException();
        await tx.CommitAsync(cancellationToken);
    }

    public async Task<bool> IsClaimCurrentAsync(WebhookEventClaim claim, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var row = await db.PaymentWebhookEvents.AsNoTracking().Where(x => x.Id == claim.Id &&
                x.ProcessingStatus == PaymentWebhookStatuses.Processing && x.NextAttemptAtUtc > nowUtc)
            .Select(x => x.RowVersion).SingleOrDefaultAsync(cancellationToken);
        return row is not null && row.SequenceEqual(claim.RowVersion);
    }

    public Task<string?> GetEventStatusAsync(Guid eventId, CancellationToken cancellationToken) =>
        db.PaymentWebhookEvents.AsNoTracking().Where(x => x.Id == eventId)
            .Select(x => (string?)x.ProcessingStatus).SingleOrDefaultAsync(cancellationToken);

    public async Task<WebhookQueueSnapshot> GetQueueSnapshotAsync(DateTime nowUtc, CancellationToken cancellationToken)
    {
        var rows = await db.PaymentWebhookEvents.AsNoTracking()
            .Where(x => x.ProcessingStatus != PaymentWebhookStatuses.Processed)
            .Select(x => new { x.ProcessingStatus, x.ReceivedAtUtc, x.NextAttemptAtUtc })
            .ToListAsync(cancellationToken);
        return new(rows.LongCount(x => x.ProcessingStatus == PaymentWebhookStatuses.Received),
            rows.LongCount(x => x.ProcessingStatus == PaymentWebhookStatuses.Retry),
            rows.LongCount(x => x.ProcessingStatus == PaymentWebhookStatuses.Processing),
            await db.PaymentWebhookEvents.LongCountAsync(x => x.ProcessingStatus == PaymentWebhookStatuses.NeedsReview, cancellationToken),
            rows.Where(x => x.ProcessingStatus is PaymentWebhookStatuses.Received or PaymentWebhookStatuses.Retry)
                .Select(x => (long?)Math.Max(0, (nowUtc - x.ReceivedAtUtc).TotalSeconds)).Max() ?? 0,
            rows.Where(x => x.ProcessingStatus == PaymentWebhookStatuses.Retry)
                .Select(x => (long?)Math.Max(0, (nowUtc - x.ReceivedAtUtc).TotalSeconds)).Max() ?? 0,
            rows.Select(x => (long?)Math.Max(0, (nowUtc - x.ReceivedAtUtc).TotalSeconds)).Max() ?? 0,
            rows.LongCount(x => x.ProcessingStatus == PaymentWebhookStatuses.Processing && (!x.NextAttemptAtUtc.HasValue || x.NextAttemptAtUtc <= nowUtc)));
    }

    public async Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var existing = await db.PaymentWebhookEvents.AsNoTracking().SingleOrDefaultAsync(x => x.Provider == webhook.Provider && x.ProviderEventId == webhook.ProviderEventId, cancellationToken);
        if (existing is not null) return DuplicateResult(existing, webhook);
        var entity = new PaymentWebhookEvent
        {
            Id = Guid.NewGuid(), Provider = webhook.Provider, ProviderEventId = webhook.ProviderEventId,
            EventType = webhook.EventType, ProviderObjectReference = webhook.ProviderObjectReference,
            // Correlation evidence from the verified payload. Kept without a foreign key and
            // re-validated against the retrieved provider resource during processing.
            VerifiedPaymentAttemptId = webhook.PaymentAttemptId,
            VerifiedOrderId = webhook.OrderId,
            VerifiedIntentReference = webhook.IntentReference,
            ReceivedAtUtc = nowUtc, ProcessingStatus = PaymentWebhookStatuses.Received, ProcessingAttempts = 0,
            PaymentAttemptId = null
        };
        db.PaymentWebhookEvents.Add(entity);
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateException ex) when (ex.GetBaseException() is SqlException { Number: 2601 or 2627 })
        {
            db.ChangeTracker.Clear();
            existing = await db.PaymentWebhookEvents.AsNoTracking().SingleAsync(x => x.Provider == webhook.Provider && x.ProviderEventId == webhook.ProviderEventId, cancellationToken);
            return DuplicateResult(existing, webhook);
        }
        return new(entity.Id, false, false);
    }

    private static PaymentWebhookRegistration DuplicateResult(PaymentWebhookEvent existing, VerifiedPaymentWebhook incoming) =>
        new(existing.Id, existing.ProcessingStatus == PaymentWebhookStatuses.Processed, true,
            existing.EventType != incoming.EventType || existing.ProviderObjectReference != incoming.ProviderObjectReference ||
            MetadataConflicts(existing.VerifiedPaymentAttemptId, incoming.PaymentAttemptId) ||
            MetadataConflicts(existing.VerifiedOrderId, incoming.OrderId) ||
            MetadataConflicts(existing.VerifiedIntentReference, incoming.IntentReference));

    // Only disagreement between two present identifiers is a conflict; missing metadata on a
    // legacy row never rejects a replay of the same signed event.
    private static bool MetadataConflicts<T>(T? persisted, T? incoming) where T : class =>
        persisted is not null && incoming is not null && !EqualityComparer<T>.Default.Equals(persisted, incoming);

    private static bool MetadataConflicts(int? persisted, int? incoming) =>
        persisted is not null && incoming is not null && persisted != incoming;

    private static bool MetadataConflicts(Guid? persisted, Guid? incoming) =>
        persisted is not null && incoming is not null && persisted != incoming;

    private async Task<PaymentAttemptRecord> ToRecordAsync(PaymentAttempt x, CancellationToken cancellationToken)
    {
        var result = ToRecord(x);
        if (x.PaymentPlanInstallmentId is not Guid installmentId) return result;
        var planId = await db.PaymentPlanInstallments.AsNoTracking().Where(i => i.Id == installmentId)
            .Select(i => (Guid?)i.PaymentPlanId).SingleOrDefaultAsync(cancellationToken);
        return result with { PaymentPlanInstallmentId = installmentId, PaymentPlanId = planId };
    }

    private static PaymentAttemptRecord ToRecord(PaymentAttempt x) => new(x.Id, x.OrderId, x.UserId, x.Provider,
        x.AmountMinor, x.CurrencyCode, x.Status, x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey,
        x.ProviderCheckoutSessionReference, x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc,
        x.NextReconciliationAtUtc, x.ReconciliationAttempts, x.SafeFailureCategory, x.RowVersion, x.PaymentPlanInstallmentId);
}
