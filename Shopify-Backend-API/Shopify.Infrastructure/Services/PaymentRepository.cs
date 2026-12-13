using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class PaymentRepository(AppDbContext db, PaymentGatewayOptions? paymentSettings = null) : IPaymentRepository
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
            var order = await db.Orders.Include(x => x.OrderItems).SingleOrDefaultAsync(x => x.Id == orderId && x.UserId == userId, cancellationToken)
                ?? throw new PaymentServiceException(System.Net.HttpStatusCode.NotFound, "Order was not found.");
            var prior = await db.PaymentAttempts.SingleOrDefaultAsync(x => x.OrderId == orderId && x.ClientIdempotencyKeyHash == keyHash, cancellationToken);
            if (prior is not null)
            {
                if (prior.RequestFingerprint != requestFingerprint)
                    throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key was already used with a different request.");
                await tx.CommitAsync(cancellationToken);
                return new(ToRecord(prior), true);
            }
            if (order.Status != OrderStatuses.PendingPayment || order.PaymentStatus != PaymentStatuses.Unpaid ||
                order.InventoryReservationExpiresAt is null || order.InventoryReservationExpiresAt <= nowUtc)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order is not eligible for payment.");
            if (!string.Equals(order.CurrencyCode, "EGP", StringComparison.OrdinalIgnoreCase))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order currency is not supported for payment.");
            if (await db.PaymentAttempts.AnyAsync(x => x.OrderId == orderId &&
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown ||
                 x.Status == PaymentAttemptStatuses.NeedsReview), cancellationToken))
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "An unresolved payment attempt already exists for this order.");

            long amount;
            try { amount = Money.ToMinorUnits(order.TotalAmount); }
            catch (Exception e) when (e is OverflowException or ArgumentException)
            { throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order amount is invalid for payment."); }
            if (amount is <= 0 or > 99_999_999)
                throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Order amount is outside the supported EGP range.");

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
            if (winner.RequestFingerprint != requestFingerprint) throw new PaymentServiceException(System.Net.HttpStatusCode.Conflict, "Idempotency-Key conflict.");
            return new(ToRecord(winner), true);
        }
    }

    public async Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attemptId && x.OrderId == orderId && x.UserId == userId)
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory)).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attemptId)
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory)).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? session, string? intent, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x => (attemptId != null && x.Id == attemptId) ||
            (session != null && x.ProviderCheckoutSessionReference == session) ||
            (intent != null && x.ProviderPaymentIntentReference == intent))
            .Select(x => new PaymentAttemptRecord(x.Id, x.OrderId, x.UserId, x.Provider, x.AmountMinor, x.CurrencyCode, x.Status,
                x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey, x.ProviderCheckoutSessionReference,
                x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc, x.NextReconciliationAtUtc,
                x.ReconciliationAttempts, x.SafeFailureCategory)).SingleOrDefaultAsync(cancellationToken);

    public async Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken)
    {
        var order = await db.Orders.AsNoTracking().Where(x => x.Id == orderId && x.UserId == userId)
            .Select(x => new { x.TotalAmount, x.CurrencyCode, x.PaymentStatus }).SingleOrDefaultAsync(cancellationToken);
        if (order is null || order.CurrencyCode is null) return null;
        var txs = await db.PaymentTransactions.AsNoTracking().Where(x => x.OrderId == orderId && x.Status == PaymentTransactionStatuses.Succeeded)
            .OrderBy(x => x.VerifiedAtUtc)
            .Select(x => new PaymentTransactionResponse(x.Id, x.Type, x.Status, x.AmountMinor, x.CurrencyCode,
                x.ProviderTransactionAtUtc, x.VerifiedAtUtc, x.PaymentAttemptId, x.PaymentAttempt.ProviderCheckoutSessionReference,
                db.PaymentWebhookEvents.Any(e => e.Provider == x.Provider && e.PaymentAttemptId == x.PaymentAttemptId &&
                    e.ProcessingStatus == PaymentWebhookStatuses.Processed &&
                    ((e.EventType == "payment_intent.succeeded" && e.ProviderObjectReference == x.ProviderTransactionReference) ||
                     (e.EventType == "checkout.session.completed" && e.ProviderObjectReference != null &&
                      e.ProviderObjectReference == x.PaymentAttempt.ProviderCheckoutSessionReference)))))
            .ToListAsync(cancellationToken);
        var paid = txs.Sum(x => x.Type == PaymentTransactionTypes.Refund ? -x.AmountMinor : x.AmountMinor);
        var total = Money.ToMinorUnits(order.TotalAmount);
        return new(orderId, total, paid, Math.Max(0, total - paid), order.CurrencyCode, order.PaymentStatus ?? PaymentStatuses.Unpaid,
            txs);
    }

    public async Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) =>
        await db.PaymentAttempts.AsNoTracking().Where(x =>
                (x.Status == PaymentAttemptStatuses.Created || x.Status == PaymentAttemptStatuses.RequiresCustomerAction ||
                 x.Status == PaymentAttemptStatuses.Processing || x.Status == PaymentAttemptStatuses.Unknown) &&
                (x.NextReconciliationAtUtc == null || x.NextReconciliationAtUtc <= nowUtc))
            .OrderBy(x => x.NextReconciliationAtUtc).Select(x => x.Id).Take(Math.Clamp(limit, 1, 200))
            .ToListAsync(cancellationToken);

    public async Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken)
    {
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        var attempt = await db.PaymentAttempts.SingleAsync(x => x.Id == attemptId, cancellationToken);
        attempt.ProviderCheckoutSessionReference = session.SessionReference;
        attempt.ProviderPaymentIntentReference = session.PaymentIntentReference;
        attempt.Status = session.PaymentStatus == "paid" ? PaymentAttemptStatuses.Processing : PaymentAttemptStatuses.RequiresCustomerAction;
        attempt.UpdatedAtUtc = nowUtc;
        attempt.NextReconciliationAtUtc = nowUtc.AddMinutes(1);
        await db.SaveChangesAsync(cancellationToken); await tx.CommitAsync(cancellationToken);
    }

    public async Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var attempt = await db.PaymentAttempts.SingleOrDefaultAsync(x => x.Id == attemptId, cancellationToken);
        if (attempt is null || attempt.Status == PaymentAttemptStatuses.Succeeded) return;
        attempt.Status = attempt.ReconciliationAttempts >= 11 ? PaymentAttemptStatuses.NeedsReview : PaymentAttemptStatuses.Unknown;
        attempt.SafeFailureCategory = attempt.Status == PaymentAttemptStatuses.NeedsReview ? "ReconciliationLimitReached" : safeFailureCategory;
        attempt.UpdatedAtUtc = nowUtc; attempt.LastReconciliationAtUtc = nowUtc;
        attempt.ReconciliationAttempts++;
        attempt.NextReconciliationAtUtc = attempt.Status == PaymentAttemptStatuses.NeedsReview ? null :
            nowUtc.AddSeconds(Math.Min(3600, 30 * (int)Math.Pow(2, Math.Min(attempt.ReconciliationAttempts, 7))));
        await db.SaveChangesAsync(cancellationToken);
    }

    public async Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session,
        GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken)
    {
        // PaymentAttempt.OrderId is immutable; read it before the serializable transaction so
        // competing confirmations acquire the order update lock before locking the attempt row.
        var orderId = await db.PaymentAttempts.AsNoTracking().Where(x => x.Id == attemptId)
            .Select(x => x.OrderId).SingleAsync(cancellationToken);
        await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable, cancellationToken);
        _ = await db.Database.ExecuteSqlInterpolatedAsync(
            $"SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = {orderId}", cancellationToken);
        var attempt = await db.PaymentAttempts.SingleAsync(x => x.Id == attemptId, cancellationToken);
        var order = await db.Orders.SingleAsync(x => x.Id == attempt.OrderId, cancellationToken);
        var intent = paymentIntent;
        if (session is not null)
        {
            attempt.ProviderCheckoutSessionReference = session.SessionReference;
            attempt.ProviderPaymentIntentReference = session.PaymentIntentReference ?? attempt.ProviderPaymentIntentReference;
        }
        if (intent is not null)
            attempt.ProviderPaymentIntentReference = intent.PaymentIntentReference;
        attempt.LastReconciliationAtUtc = nowUtc; attempt.UpdatedAtUtc = nowUtc; attempt.ReconciliationAttempts++;
        attempt.NextReconciliationAtUtc = attempt.ReconciliationAttempts >= 12 ? null : nowUtc.AddMinutes(2);

        var providerSuccessLinked = intent is { Status: "succeeded", IsLiveMode: false } && session is { IsLiveMode: false } &&
                    session.PaymentAttemptId == attempt.Id && attempt.ProviderCheckoutSessionReference == session.SessionReference &&
                    intent.PaymentIntentReference == session.PaymentIntentReference;
        var paid = (providerSuccessLinked && intent!.PaymentAttemptId == attempt.Id && session!.PaymentStatus == "paid" &&
                    intent.AmountMinor == attempt.AmountMinor && intent.AmountReceivedMinor == attempt.AmountMinor &&
                    session.AmountTotalMinor == attempt.AmountMinor &&
                    intent.CurrencyCode.Equals(attempt.CurrencyCode, StringComparison.OrdinalIgnoreCase) &&
                    session.CurrencyCode.Equals(attempt.CurrencyCode, StringComparison.OrdinalIgnoreCase) &&
                    intent.PaymentIntentReference == session.PaymentIntentReference &&
                    (attempt.ProviderCheckoutSessionReference == session.SessionReference) && order.CurrencyCode == attempt.CurrencyCode &&
                    Money.ToMinorUnits(order.TotalAmount) == attempt.AmountMinor);
        if (paid)
        {
            var reference = intent!.PaymentIntentReference;
            attempt.Status = PaymentAttemptStatuses.Succeeded; attempt.SafeFailureCategory = null;
            var existingReference = await db.PaymentTransactions.AsNoTracking().SingleOrDefaultAsync(
                x => x.Provider == attempt.Provider && x.ProviderTransactionReference == reference, cancellationToken);
            var alreadyRecorded = existingReference is not null;
            if (existingReference is not null && (existingReference.OrderId != attempt.OrderId || existingReference.PaymentAttemptId != attempt.Id ||
                existingReference.AmountMinor != attempt.AmountMinor || existingReference.CurrencyCode != attempt.CurrencyCode))
            {
                order.PaymentStatus = PaymentStatuses.RequiresReview;
                attempt.Status = PaymentAttemptStatuses.NeedsReview;
                attempt.SafeFailureCategory = "TransactionAssociationMismatch";
            }
            var existing = await db.PaymentTransactions.Where(x => x.OrderId == order.Id && x.Status == PaymentTransactionStatuses.Succeeded)
                .Select(x => new { x.Type, x.AmountMinor }).ToListAsync(cancellationToken);
            var netPaid = existing.Sum(x => x.Type == PaymentTransactionTypes.Refund ? -x.AmountMinor : x.AmountMinor) +
                (alreadyRecorded ? 0 : attempt.AmountMinor);
            if (!alreadyRecorded)
            {
                db.PaymentTransactions.Add(new PaymentTransaction
                {
                    Id = Guid.NewGuid(), OrderId = attempt.OrderId, PaymentAttemptId = attempt.Id, Provider = attempt.Provider,
                    ProviderTransactionReference = reference, Type = PaymentTransactionTypes.Charge,
                    Status = PaymentTransactionStatuses.Succeeded, AmountMinor = attempt.AmountMinor, CurrencyCode = attempt.CurrencyCode,
                    ProviderTransactionAtUtc = intent!.ProviderUpdatedAtUtc ?? nowUtc, VerifiedAtUtc = nowUtc
                });
            }
            if (order.Status is OrderStatuses.Cancelled or OrderStatuses.Expired)
            {
                order.PaymentStatus = PaymentStatuses.RequiresReview;
                attempt.SafeFailureCategory = "LateProviderSuccess";
            }
            else if (order.PaymentStatus == PaymentStatuses.RequiresReview)
            {
                // Preserve evidence for review and keep the order out of fulfillment.
            }
            else if (netPaid == Money.ToMinorUnits(order.TotalAmount))
            {
                order.PaymentStatus = PaymentStatuses.Paid;
                if (order.Status == OrderStatuses.PendingPayment) order.Status = OrderStatuses.Confirmed;
            }
            else order.PaymentStatus = netPaid > Money.ToMinorUnits(order.TotalAmount) ? PaymentStatuses.RequiresReview : PaymentStatuses.PartiallyPaid;
        }
        else if (providerSuccessLinked)
        {
            var reference = intent!.PaymentIntentReference;
            var existingReference = await db.PaymentTransactions.AsNoTracking().SingleOrDefaultAsync(
                x => x.Provider == attempt.Provider && x.ProviderTransactionReference == reference, cancellationToken);
            if (existingReference is null && intent.AmountReceivedMinor is > 0 and <= 99_999_999 &&
                intent.CurrencyCode.Length == 3 && intent.CurrencyCode.All(char.IsAsciiLetter))
            {
                db.PaymentTransactions.Add(new PaymentTransaction
                {
                    Id = Guid.NewGuid(), OrderId = attempt.OrderId, PaymentAttemptId = attempt.Id, Provider = attempt.Provider,
                    ProviderTransactionReference = reference, Type = PaymentTransactionTypes.Charge,
                    Status = PaymentTransactionStatuses.Succeeded, AmountMinor = intent.AmountReceivedMinor,
                    CurrencyCode = intent.CurrencyCode.ToUpperInvariant(),
                    ProviderTransactionAtUtc = intent.ProviderUpdatedAtUtc ?? nowUtc, VerifiedAtUtc = nowUtc
                });
            }
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            attempt.Status = PaymentAttemptStatuses.NeedsReview;
            attempt.SafeFailureCategory = existingReference is not null ? "TransactionAssociationMismatch" : "SuccessfulPaymentMismatch";
            attempt.NextReconciliationAtUtc = null;
        }
        else if ((intent is { IsLiveMode: true }) || (session is { IsLiveMode: true }))
        {
            order.PaymentStatus = PaymentStatuses.RequiresReview;
            attempt.Status = PaymentAttemptStatuses.Unknown; attempt.SafeFailureCategory = "LiveModeMismatch";
        }
        else if (intent?.Status == "processing") attempt.Status = PaymentAttemptStatuses.Processing;
        else if (intent?.Status == "requires_payment_method")
        {
            attempt.Status = session?.SessionStatus == "expired" ? PaymentAttemptStatuses.Expired : PaymentAttemptStatuses.RequiresCustomerAction;
            if (attempt.Status == PaymentAttemptStatuses.Expired) attempt.NextReconciliationAtUtc = null;
        }
        else if (intent?.Status == "canceled" && session?.SessionStatus is "expired" or "complete")
        {
            attempt.Status = session.SessionStatus == "expired" ? PaymentAttemptStatuses.Expired : PaymentAttemptStatuses.Canceled;
            attempt.NextReconciliationAtUtc = null;
        }
        else if (session?.SessionStatus == "expired" && session.PaymentStatus != "paid" && intent is null)
        {
            attempt.Status = PaymentAttemptStatuses.Expired; attempt.NextReconciliationAtUtc = null;
        }
        else if (session?.SessionStatus == "open")
        {
            attempt.Status = PaymentAttemptStatuses.RequiresCustomerAction;
        }
        else
        {
            attempt.Status = attempt.ReconciliationAttempts >= 12 ? PaymentAttemptStatuses.NeedsReview : PaymentAttemptStatuses.Unknown;
            attempt.SafeFailureCategory = attempt.Status == PaymentAttemptStatuses.NeedsReview ? "ReconciliationLimitReached" : "ProviderStateUnresolved";
        }
        if (attempt.ReconciliationAttempts >= 12 && PaymentAttemptStatuses.ProtectsReservation(attempt.Status))
        {
            attempt.Status = PaymentAttemptStatuses.NeedsReview;
            attempt.SafeFailureCategory = "ReconciliationLimitReached";
            attempt.NextReconciliationAtUtc = null;
        }
        if (webhookProviderEventId is not null)
        {
            var webhook = await db.PaymentWebhookEvents.SingleOrDefaultAsync(x => x.Provider == attempt.Provider &&
                x.ProviderEventId == webhookProviderEventId, cancellationToken);
            if (webhook is not null)
            {
                webhook.PaymentAttemptId = attempt.Id;
                webhook.ProcessingStatus = PaymentWebhookStatuses.Processed;
                webhook.ProcessedAtUtc = nowUtc;
                webhook.NextAttemptAtUtc = null;
                webhook.SafeDiagnosticCode = order.PaymentStatus == PaymentStatuses.RequiresReview ? "ProviderPaymentNeedsReview" : null;
                webhook.ProcessingAttempts++;
            }
        }
        await db.SaveChangesAsync(cancellationToken); await tx.CommitAsync(cancellationToken);
    }

    public async Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var existing = await db.PaymentWebhookEvents.AsNoTracking().SingleOrDefaultAsync(x => x.Provider == webhook.Provider && x.ProviderEventId == webhook.ProviderEventId, cancellationToken);
        if (existing is not null) return new(existing.Id, existing.ProcessingStatus == PaymentWebhookStatuses.Processed, true);
        var entity = new PaymentWebhookEvent
        {
            Id = Guid.NewGuid(), Provider = webhook.Provider, ProviderEventId = webhook.ProviderEventId,
            EventType = webhook.EventType, ProviderObjectReference = webhook.ProviderObjectReference,
            ReceivedAtUtc = nowUtc, ProcessingStatus = PaymentWebhookStatuses.Received, ProcessingAttempts = 0,
            PaymentAttemptId = webhook.PaymentAttemptId
        };
        db.PaymentWebhookEvents.Add(entity);
        try { await db.SaveChangesAsync(cancellationToken); }
        catch (DbUpdateException ex) when (ex.GetBaseException() is SqlException { Number: 2601 or 2627 })
        {
            db.ChangeTracker.Clear();
            existing = await db.PaymentWebhookEvents.AsNoTracking().SingleAsync(x => x.Provider == webhook.Provider && x.ProviderEventId == webhook.ProviderEventId, cancellationToken);
            return new(existing.Id, existing.ProcessingStatus == PaymentWebhookStatuses.Processed, true);
        }
        return new(entity.Id, false, false);
    }

    public async Task MarkWebhookEventAsync(string provider, string providerEventId, string status, Guid? attemptId,
        string? safeDiagnosticCode, DateTime nowUtc, CancellationToken cancellationToken)
    {
        var ev = await db.PaymentWebhookEvents.SingleOrDefaultAsync(x => x.Provider == provider && x.ProviderEventId == providerEventId, cancellationToken);
        if (ev is null) return;
        ev.PaymentAttemptId = attemptId; ev.ProcessingStatus = status; ev.SafeDiagnosticCode = safeDiagnosticCode;
        ev.ProcessingAttempts++; ev.ProcessedAtUtc = status == PaymentWebhookStatuses.Processed ? nowUtc : null;
        ev.NextAttemptAtUtc = status == PaymentWebhookStatuses.Retry ? nowUtc.AddMinutes(Math.Min(30, ev.ProcessingAttempts)) : null;
        await db.SaveChangesAsync(cancellationToken);
    }

    private static PaymentAttemptRecord ToRecord(PaymentAttempt x) => new(x.Id, x.OrderId, x.UserId, x.Provider,
        x.AmountMinor, x.CurrencyCode, x.Status, x.ClientIdempotencyKeyHash, x.RequestFingerprint, x.ProviderIdempotencyKey,
        x.ProviderCheckoutSessionReference, x.ProviderPaymentIntentReference, x.CreatedAtUtc, x.LastReconciliationAtUtc,
        x.NextReconciliationAtUtc, x.ReconciliationAttempts, x.SafeFailureCategory);
}
