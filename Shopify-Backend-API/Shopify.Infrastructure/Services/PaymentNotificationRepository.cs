using System.Data;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

public sealed class PaymentNotificationRepository(AppDbContext db) : IPaymentNotificationRepository
{
    public async Task<int> EnqueueDueAndOverdueAsync(DateTime nowUtc, int limit,
        CancellationToken cancellationToken)
    {
        if (limit is < 1 or > 500) throw new ArgumentOutOfRangeException(nameof(limit));
        var eligible =
            from plan in db.PaymentPlans.AsNoTracking()
            join order in db.Orders.AsNoTracking() on plan.OrderId equals order.Id
            join installment in db.PaymentPlanInstallments.AsNoTracking() on plan.Id equals installment.PaymentPlanId
            where plan.PlanType == PaymentPlanTypes.ScheduledSnpl && plan.Status == PaymentPlanStatuses.Active &&
                  order.Status == OrderStatuses.PendingPayment &&
                  installment.Status == PaymentPlanInstallmentStatuses.Unpaid
            select new { Order = order, Plan = plan, Installment = installment };

        var reminders = await eligible.Where(x => x.Installment.DueAtUtc > nowUtc &&
                x.Installment.DueAtUtc <= nowUtc.AddHours(48) &&
                !db.PaymentNotifications.Any(n => n.InstallmentId == x.Installment.Id &&
                    n.NotificationType == PaymentNotificationTypes.InstallmentReminder))
            .OrderBy(x => x.Installment.DueAtUtc).ThenBy(x => x.Installment.Id)
            .Take(limit).ToListAsync(cancellationToken);
        var due = await eligible.Where(x => x.Installment.DueAtUtc <= nowUtc &&
                !db.PaymentNotifications.Any(n => n.InstallmentId == x.Installment.Id &&
                    n.NotificationType == PaymentNotificationTypes.InstallmentDue))
            .OrderBy(x => x.Installment.DueAtUtc).ThenBy(x => x.Installment.Id)
            .Take(limit).ToListAsync(cancellationToken);
        var overdue = await eligible.Where(x => x.Installment.GraceEndsAtUtc != null &&
                x.Installment.GraceEndsAtUtc < nowUtc &&
                !db.PaymentNotifications.Any(n => n.InstallmentId == x.Installment.Id &&
                    n.NotificationType == PaymentNotificationTypes.InstallmentOverdue))
            .OrderBy(x => x.Installment.GraceEndsAtUtc).ThenBy(x => x.Installment.Id)
            .Take(limit).ToListAsync(cancellationToken);

        var added = 0;
        foreach (var candidate in reminders)
        {
            var before = db.PaymentNotifications.Local.Count;
            await PaymentNotificationOutbox.EnqueueAsync(db, candidate.Order, candidate.Plan,
                PaymentNotificationTypes.InstallmentReminder, $"inst:{candidate.Installment.Id:N}:reminder-48h",
                nowUtc, candidate.Installment.Id, candidate.Installment.DueAtUtc.AddHours(-48), cancellationToken);
            if (db.PaymentNotifications.Local.Count > before) added++;
        }

        foreach (var candidate in due)
        {
            var before = db.PaymentNotifications.Local.Count;
            await PaymentNotificationOutbox.EnqueueAsync(db, candidate.Order, candidate.Plan,
                PaymentNotificationTypes.InstallmentDue, $"inst:{candidate.Installment.Id:N}:due",
                nowUtc, candidate.Installment.Id, candidate.Installment.DueAtUtc, cancellationToken);
            if (db.PaymentNotifications.Local.Count > before) added++;
        }

        foreach (var candidate in overdue)
        {
            var before = db.PaymentNotifications.Local.Count;
            await PaymentNotificationOutbox.EnqueueAsync(db, candidate.Order, candidate.Plan,
                PaymentNotificationTypes.InstallmentOverdue, $"inst:{candidate.Installment.Id:N}:overdue",
                nowUtc, candidate.Installment.Id, candidate.Installment.GraceEndsAtUtc, cancellationToken);
            if (db.PaymentNotifications.Local.Count > before) added++;
        }

        if (added == 0) return 0;
        try
        {
            return await db.SaveChangesAsync(cancellationToken);
        }
        catch (DbUpdateException exception) when (IsUniqueViolation(exception))
        {
            db.ChangeTracker.Clear();
            return 0;
        }
    }

    public async Task<IReadOnlyList<PaymentNotificationDispatch>> ClaimDueAsync(DateTime nowUtc,
        DateTime leaseUntilUtc, int batchSize, CancellationToken cancellationToken, string? recipientFilter = null)
    {
        if (!db.Database.IsSqlServer())
            throw new InvalidOperationException("Notification leasing requires SQL Server locking semantics.");
        if (batchSize is < 1 or > 100 || leaseUntilUtc <= nowUtc)
            throw new ArgumentOutOfRangeException(nameof(batchSize));

        await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.ReadCommitted, cancellationToken);
        var rows = await db.PaymentNotifications.FromSqlInterpolated(
            $"SELECT TOP ({batchSize}) * FROM [dbo].[PaymentNotifications] WITH (UPDLOCK, READPAST, ROWLOCK) WHERE ([Status] IN ('Pending','Failed') OR ([Status] = 'Processing' AND [LeasedUntilUtc] <= {nowUtc})) AND [ScheduledForUtc] <= {nowUtc} AND ([NextAttemptAtUtc] IS NULL OR [NextAttemptAtUtc] <= {nowUtc}) AND ({recipientFilter} IS NULL OR [RecipientEmail] = {recipientFilter}) ORDER BY [ScheduledForUtc], [CreatedAtUtc], [Id]")
            .ToListAsync(cancellationToken);

        foreach (var row in rows)
        {
            row.Status = PaymentNotificationStatuses.Processing;
            row.LeasedUntilUtc = leaseUntilUtc;
            row.AttemptCount = checked(row.AttemptCount + 1);
            row.NextAttemptAtUtc = null;
        }
        await db.SaveChangesAsync(cancellationToken);
        await transaction.CommitAsync(cancellationToken);
        return rows.Select(row => new PaymentNotificationDispatch(row.Id, row.PaymentPlanId, row.OrderId,
            row.InstallmentId, row.RecipientEmail, row.NotificationType, row.AttemptCount,
            row.RowVersion.ToArray())).ToArray();
    }

    public async Task<PaymentNotificationContent?> GetContentAsync(Guid notificationId,
        CancellationToken cancellationToken)
    {
        var notification = await db.PaymentNotifications.AsNoTracking()
            .Where(x => x.Id == notificationId)
            .Select(x => new { x.OrderId, x.PaymentPlanId, x.InstallmentId, x.NotificationType })
            .SingleOrDefaultAsync(cancellationToken);
        if (notification is null) return null;
        var plan = await db.PaymentPlans.AsNoTracking()
            .Where(x => x.Id == notification.PaymentPlanId && x.OrderId == notification.OrderId)
            .Select(x => new { x.PlanType, x.Status, x.TotalAmountMinor, x.CurrencyCode })
            .SingleOrDefaultAsync(cancellationToken);
        if (plan is null) return null;
        if ((notification.NotificationType is PaymentNotificationTypes.InstallmentReminder or PaymentNotificationTypes.InstallmentDue or
                PaymentNotificationTypes.InstallmentOverdue) &&
            (plan.Status != PaymentPlanStatuses.Active || notification.InstallmentId is not Guid installmentId ||
             await db.Orders.AsNoTracking().Where(x => x.Id == notification.OrderId)
                 .Select(x => x.Status).SingleOrDefaultAsync(cancellationToken) != OrderStatuses.PendingPayment ||
             !await db.PaymentPlanInstallments.AsNoTracking().AnyAsync(x => x.Id == installmentId &&
                 x.PaymentPlanId == notification.PaymentPlanId && x.OrderId == notification.OrderId &&
                 x.Status == PaymentPlanInstallmentStatuses.Unpaid, cancellationToken)))
            return null;
        var installments = await db.PaymentPlanInstallments.AsNoTracking()
            .Where(x => x.PaymentPlanId == notification.PaymentPlanId && x.OrderId == notification.OrderId)
            .OrderBy(x => x.SequenceNumber)
            .Select(x => new PaymentNotificationInstallmentContent(x.SequenceNumber, x.Kind,
                x.PlannedAmountMinor, x.CurrencyCode, x.DueAtUtc, x.Status))
            .ToListAsync(cancellationToken);
        return new PaymentNotificationContent(notification.OrderId, plan.PlanType,
            plan.TotalAmountMinor, plan.CurrencyCode, installments);
    }

    public async Task<bool> MarkCanceledAsync(PaymentNotificationDispatch claim, DateTime nowUtc,
        string safeReasonCode, CancellationToken cancellationToken)
    {
        var affected = await db.PaymentNotifications.Where(x => x.Id == claim.Id &&
                x.Status == PaymentNotificationStatuses.Processing && x.RowVersion == claim.RowVersion)
            .ExecuteUpdateAsync(update => update
                .SetProperty(x => x.Status, PaymentNotificationStatuses.Canceled)
                .SetProperty(x => x.SafeErrorCode, safeReasonCode)
                .SetProperty(x => x.LeasedUntilUtc, (DateTime?)null)
                .SetProperty(x => x.NextAttemptAtUtc, (DateTime?)null), cancellationToken);
        return affected == 1;
    }

    public async Task<bool> MarkSentAsync(PaymentNotificationDispatch claim, DateTime nowUtc,
        string? providerMessageId, CancellationToken cancellationToken)
    {
        var affected = await db.PaymentNotifications.Where(x => x.Id == claim.Id &&
                x.Status == PaymentNotificationStatuses.Processing && x.RowVersion == claim.RowVersion)
            .ExecuteUpdateAsync(update => update
                .SetProperty(x => x.Status, PaymentNotificationStatuses.Sent)
                .SetProperty(x => x.SentAtUtc, nowUtc)
                .SetProperty(x => x.ProviderMessageId, providerMessageId)
                .SetProperty(x => x.SafeErrorCode, (string?)null)
                .SetProperty(x => x.LeasedUntilUtc, (DateTime?)null)
                .SetProperty(x => x.NextAttemptAtUtc, (DateTime?)null), cancellationToken);
        return affected == 1;
    }

    public async Task<bool> MarkFailedAsync(PaymentNotificationDispatch claim, DateTime nowUtc,
        string safeErrorCode, int maximumAttempts, CancellationToken cancellationToken)
    {
        var deadLetter = PaymentNotificationRetryPolicy.IsDeadLetter(claim.AttemptCount, maximumAttempts);
        var nextAttempt = deadLetter ? (DateTime?)null : PaymentNotificationRetryPolicy.GetNextAttemptUtc(nowUtc, claim.AttemptCount);
        var affected = await db.PaymentNotifications.Where(x => x.Id == claim.Id &&
                x.Status == PaymentNotificationStatuses.Processing && x.RowVersion == claim.RowVersion)
            .ExecuteUpdateAsync(update => update
                .SetProperty(x => x.Status, deadLetter ? PaymentNotificationStatuses.DeadLetter : PaymentNotificationStatuses.Failed)
                .SetProperty(x => x.SafeErrorCode, safeErrorCode)
                .SetProperty(x => x.NextAttemptAtUtc, nextAttempt)
                .SetProperty(x => x.LeasedUntilUtc, (DateTime?)null), cancellationToken);
        return affected == 1;
    }

    public async Task<IReadOnlyList<AdminPaymentNotificationView>> GetForPlanAsync(Guid paymentPlanId,
        int limit, CancellationToken cancellationToken)
    {
        if (limit is < 1 or > 100) throw new ArgumentOutOfRangeException(nameof(limit));
        var rows = await db.PaymentNotifications.AsNoTracking().Where(x => x.PaymentPlanId == paymentPlanId)
            .OrderByDescending(x => x.CreatedAtUtc).ThenByDescending(x => x.Id).Take(limit)
            .Select(x => new { x.Id, x.OrderId, x.PaymentPlanId, x.InstallmentId, x.NotificationType,
                x.Status, x.AttemptCount, x.ScheduledForUtc, x.CreatedAtUtc, x.SentAtUtc,
                x.SafeErrorCode, x.ProviderMessageId, x.RecipientEmail })
            .ToListAsync(cancellationToken);
        return rows.Select(x => new AdminPaymentNotificationView(x.Id, x.OrderId, x.PaymentPlanId,
            x.InstallmentId, x.NotificationType, x.Status, x.AttemptCount, x.ScheduledForUtc,
            x.CreatedAtUtc, x.SentAtUtc, x.SafeErrorCode, x.ProviderMessageId,
            MaskEmail(x.RecipientEmail))).ToArray();
    }

    public async Task<bool> EnqueueAdminResendAsync(Guid notificationId, string actorUserId,
        DateTime nowUtc, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(actorUserId)) return false;
        var original = await (from notification in db.PaymentNotifications.AsNoTracking()
                              join plan in db.PaymentPlans.AsNoTracking()
                                  on new { notification.PaymentPlanId, notification.OrderId } equals new { PaymentPlanId = plan.Id, plan.OrderId }
                              join order in db.Orders.AsNoTracking() on notification.OrderId equals order.Id
                              where notification.Id == notificationId && plan.PlanType == PaymentPlanTypes.ScheduledSnpl
                              select new { notification, plan, order }).SingleOrDefaultAsync(cancellationToken);
        if (original is null) return false;
        db.PaymentNotifications.Add(new PaymentNotification
        {
            Id = Guid.NewGuid(), OrderId = original.order.Id, PaymentPlanId = original.plan.Id,
            InstallmentId = original.notification.InstallmentId,
            RecipientEmail = original.notification.RecipientEmail,
            NotificationType = PaymentNotificationTypes.AdminResentNotification,
            DeduplicationKey = $"admin-resend:{notificationId:N}:{Guid.NewGuid():N}",
            ScheduledForUtc = nowUtc, Status = PaymentNotificationStatuses.Pending,
            AttemptCount = 0, RequestedByUserId = actorUserId, CreatedAtUtc = nowUtc
        });
        await db.SaveChangesAsync(cancellationToken);
        return true;
    }

    private static string MaskEmail(string email)
    {
        var at = email.IndexOf('@');
        if (at <= 0) return "***";
        var local = email[..at];
        return $"{local[..1]}***{email[at..]}";
    }

    private static bool IsUniqueViolation(DbUpdateException exception) =>
        exception.InnerException is SqlException { Number: 2601 or 2627 };
}
