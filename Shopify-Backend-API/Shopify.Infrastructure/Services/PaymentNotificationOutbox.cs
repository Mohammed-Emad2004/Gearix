using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Infrastructure.Services;

internal static class PaymentNotificationOutbox
{
    public static async Task EnqueueAsync(AppDbContext db, Order order, PaymentPlan plan,
        string notificationType, string deduplicationKey, DateTime nowUtc, Guid? installmentId = null,
        DateTime? scheduledForUtc = null,
        CancellationToken cancellationToken = default)
    {
        var email = order.CustomerEmailSnapshot?.Trim();
        if (string.IsNullOrWhiteSpace(email) || email.Length > 256 || !email.Contains('@')) return;
        if (await db.PaymentNotifications.AnyAsync(x => x.DeduplicationKey == deduplicationKey, cancellationToken)) return;
        db.PaymentNotifications.Add(new PaymentNotification
        {
            Id = Guid.NewGuid(), OrderId = order.Id, PaymentPlanId = plan.Id, InstallmentId = installmentId,
            RecipientEmail = email, NotificationType = notificationType, DeduplicationKey = deduplicationKey,
            ScheduledForUtc = scheduledForUtc ?? nowUtc, Status = PaymentNotificationStatuses.Pending, AttemptCount = 0,
            CreatedAtUtc = nowUtc
        });
    }
}
