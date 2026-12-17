using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerPaymentNotificationTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SchedulerDrainsReminderBacklogAndCreatesDueAndOverdueEventsOnce()
    {
        var userId = SqlTestDatabase.RunPrefix + "notification-scheduler";
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var paidId = Guid.NewGuid();
        var unpaidIds = Enumerable.Range(0, 21).Select(_ => Guid.NewGuid()).ToArray();
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                db.Users.Add(new ApplicationUser
                {
                    Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
                    SecurityStamp = Guid.NewGuid().ToString("N")
                });
                var order = new Order
                {
                    UserId = userId, OrderDate = now, Status = OrderStatuses.PendingPayment,
                    PaymentStatus = PaymentStatuses.PartiallyPaid, CurrencyCode = "EGP", TotalAmount = 22m,
                    SubtotalAmount = 22m, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
                    InventoryReservationExpiresAt = now.AddDays(8), PaymentMode = "Snpl",
                    CustomerEmailSnapshot = "scheduler@example.invalid", IdempotencyKey = Guid.NewGuid().ToString("N"),
                    RequestFingerprint = Guid.NewGuid().ToString("N")
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                var plan = new PaymentPlan
                {
                    Id = planId, OrderId = orderId, UserId = userId,
                    PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 2_200, CurrencyCode = "EGP", InstallmentCount = 22,
                    ExpiresAtUtc = now.AddDays(10), CreatedAtUtc = now, UpdatedAtUtc = now
                };
                db.PaymentPlans.Add(plan);
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.Add(new PaymentPlanInstallment
                {
                    Id = paidId, PaymentPlanId = planId, OrderId = orderId, SequenceNumber = 1,
                    Kind = PaymentPlanInstallmentKinds.DownPayment, PlannedAmountMinor = 100,
                    CurrencyCode = "EGP", DueAtUtc = now.AddDays(-3), GraceEndsAtUtc = now.AddDays(-1),
                    Status = PaymentPlanInstallmentStatuses.Paid, PaidAtUtc = now.AddDays(-3),
                    CreatedAtUtc = now, UpdatedAtUtc = now
                });
                db.PaymentPlanInstallments.AddRange(unpaidIds.Select((id, index) => new PaymentPlanInstallment
                {
                    Id = id, PaymentPlanId = planId, OrderId = orderId, SequenceNumber = index + 2,
                    Kind = PaymentPlanInstallmentKinds.ScheduledInstallment, PlannedAmountMinor = 100,
                    CurrencyCode = "EGP", DueAtUtc = now.AddDays(4), GraceEndsAtUtc = now.AddDays(6),
                    Status = PaymentPlanInstallmentStatuses.Unpaid, CreatedAtUtc = now, UpdatedAtUtc = now
                }));
                await db.SaveChangesAsync();
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new PaymentNotificationRepository(db);
                Assert.Equal(10, await repository.EnqueueDueAndOverdueAsync(now.AddDays(2), 10, default));
                Assert.Equal(10, await repository.EnqueueDueAndOverdueAsync(now.AddDays(2), 10, default));
                Assert.Equal(1, await repository.EnqueueDueAndOverdueAsync(now.AddDays(2), 10, default));
                Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now.AddDays(2), 10, default));
                var reminders = await db.PaymentNotifications.AsNoTracking()
                    .Where(x => x.PaymentPlanId == planId).ToListAsync();
                Assert.Equal(21, reminders.Count);
                Assert.DoesNotContain(reminders, x => x.InstallmentId == paidId);
                Assert.All(reminders, x => Assert.Equal(PaymentNotificationTypes.InstallmentReminder, x.NotificationType));
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new PaymentNotificationRepository(db);
                Assert.Equal(21, await repository.EnqueueDueAndOverdueAsync(now.AddDays(4), 30, default));
                Assert.Equal(21, await repository.EnqueueDueAndOverdueAsync(now.AddDays(6).AddSeconds(1), 30, default));
                Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now.AddDays(7), 30, default));
                var rows = await db.PaymentNotifications.AsNoTracking()
                    .Where(x => x.PaymentPlanId == planId).ToListAsync();
                Assert.Equal(63, rows.Count);
                Assert.Equal(21, rows.Count(x => x.NotificationType == PaymentNotificationTypes.InstallmentDue));
                Assert.Equal(21, rows.Count(x => x.NotificationType == PaymentNotificationTypes.InstallmentOverdue));
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                await db.PaymentPlans.Where(x => x.Id == planId).ExecuteUpdateAsync(update =>
                    update.SetProperty(x => x.Status, PaymentPlanStatuses.Completed));
                Assert.Equal(0, await new PaymentNotificationRepository(db)
                    .EnqueueDueAndOverdueAsync(now.AddDays(8), 30, default));
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(update =>
                    update.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                cleanup.PaymentNotifications.RemoveRange(cleanup.PaymentNotifications.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlanInstallments.RemoveRange(cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlans.RemoveRange(cleanup.PaymentPlans.Where(x => x.OrderId == orderId));
                cleanup.Orders.RemoveRange(cleanup.Orders.Where(x => x.Id == orderId));
            }
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId));
            await cleanup.SaveChangesAsync();
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task DueNotificationsAreDeduplicatedAndConcurrentClaimsAreFenced()
    {
        var userId = SqlTestDatabase.RunPrefix + "notification-outbox";
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var installmentIds = new[] { Guid.NewGuid(), Guid.NewGuid() };
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                db.Users.Add(new ApplicationUser
                {
                    Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
                    SecurityStamp = Guid.NewGuid().ToString("N")
                });
                var order = new Order
                {
                    UserId = userId, OrderDate = now, Status = OrderStatuses.PendingPayment,
                    PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", TotalAmount = 1_000m,
                    SubtotalAmount = 1_000m, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
                    InventoryReservationExpiresAt = now.AddMinutes(45), PaymentMode = "Snpl",
                    CustomerEmailSnapshot = "outbox@example.invalid", IdempotencyKey = Guid.NewGuid().ToString("N"),
                    RequestFingerprint = Guid.NewGuid().ToString("N")
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                db.PaymentPlans.Add(new PaymentPlan
                {
                    Id = planId, OrderId = orderId, UserId = userId,
                    PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 2,
                    ExpiresAtUtc = now.AddDays(4), CreatedAtUtc = now, UpdatedAtUtc = now
                });
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.AddRange(
                    new PaymentPlanInstallment
                    {
                        Id = installmentIds[0], PaymentPlanId = planId, OrderId = orderId,
                        SequenceNumber = 1, Kind = PaymentPlanInstallmentKinds.DownPayment,
                        PlannedAmountMinor = 50_000, CurrencyCode = "EGP", DueAtUtc = now.AddDays(-1),
                        GraceEndsAtUtc = now.AddDays(1), Status = PaymentPlanInstallmentStatuses.Unpaid,
                        CreatedAtUtc = now, UpdatedAtUtc = now
                    },
                    new PaymentPlanInstallment
                    {
                        Id = installmentIds[1], PaymentPlanId = planId, OrderId = orderId,
                        SequenceNumber = 2, Kind = PaymentPlanInstallmentKinds.ScheduledInstallment,
                        PlannedAmountMinor = 50_000, CurrencyCode = "EGP", DueAtUtc = now.AddDays(-2),
                        GraceEndsAtUtc = now.AddDays(-1), Status = PaymentPlanInstallmentStatuses.Unpaid,
                        CreatedAtUtc = now, UpdatedAtUtc = now
                    });
                await db.SaveChangesAsync();
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new PaymentNotificationRepository(db);
                Assert.Equal(3, await repository.EnqueueDueAndOverdueAsync(now, 20, default));
                Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now, 20, default));
                var rows = await db.PaymentNotifications.AsNoTracking().Where(x => x.PaymentPlanId == planId).ToListAsync();
                Assert.Equal(3, rows.Count);
                Assert.Equal(2, rows.Count(x => x.NotificationType == PaymentNotificationTypes.InstallmentDue));
                Assert.Single(rows, x => x.NotificationType == PaymentNotificationTypes.InstallmentOverdue);
                var due = rows.Single(x => x.NotificationType == PaymentNotificationTypes.InstallmentDue &&
                    x.InstallmentId == installmentIds[0]);
                await db.PaymentPlanInstallments.Where(x => x.Id == installmentIds[0]).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.Status, PaymentPlanInstallmentStatuses.Paid));
                Assert.Null(await repository.GetContentAsync(due.Id, default));
                await db.PaymentPlanInstallments.Where(x => x.Id == installmentIds[0]).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.Status, PaymentPlanInstallmentStatuses.Unpaid));
                await db.PaymentPlans.Where(x => x.Id == planId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.Status, PaymentPlanStatuses.Canceled));
                Assert.Null(await repository.GetContentAsync(due.Id, default));
                await db.PaymentPlans.Where(x => x.Id == planId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.Status, PaymentPlanStatuses.Active));
            }

            var barrier = new Barrier(2);
            async Task<IReadOnlyList<PaymentNotificationDispatch>> ClaimConcurrently()
            {
                await using var db = SqlTestDatabase.CreateContext();
                var repository = new PaymentNotificationRepository(db);
                barrier.SignalAndWait(TimeSpan.FromSeconds(10));
                return await repository.ClaimDueAsync(now, now.AddMinutes(2), 1, default);
            }
            var claims = await Task.WhenAll(Task.Run(ClaimConcurrently), Task.Run(ClaimConcurrently));
            var claimed = claims.SelectMany(x => x).ToArray();
            Assert.InRange(claimed.Length, 1, 2);
            Assert.Equal(claimed.Length, claimed.Select(x => x.Id).Distinct().Count());
            if (claimed.Length == 1)
            {
                await using var db = SqlTestDatabase.CreateContext();
                var next = await new PaymentNotificationRepository(db).ClaimDueAsync(now,
                    now.AddMinutes(2), 1, default);
                var nextClaim = Assert.Single(next);
                Assert.NotEqual(claimed[0].Id, nextClaim.Id);
                claimed = [.. claimed, nextClaim];
            }

            var firstClaim = claimed[0];
            await using (var db = SqlTestDatabase.CreateContext())
                Assert.True(await new PaymentNotificationRepository(db).MarkFailedAsync(
                    firstClaim, now, "email_delivery_failed", 3, default));
            await using (var db = SqlTestDatabase.CreateContext())
                Assert.DoesNotContain(await new PaymentNotificationRepository(db).ClaimDueAsync(now,
                    now.AddMinutes(2), 10, default), x => x.Id == firstClaim.Id);

            PaymentNotificationDispatch retryClaim;
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var retries = await new PaymentNotificationRepository(db).ClaimDueAsync(now.AddMinutes(1),
                    now.AddMinutes(3), 10, default);
                retryClaim = Assert.Single(retries, x => x.Id == firstClaim.Id);
                Assert.Equal(2, retryClaim.AttemptCount);
            }
            await using (var db = SqlTestDatabase.CreateContext())
                Assert.False(await new PaymentNotificationRepository(db).MarkSentAsync(firstClaim,
                    now.AddMinutes(1), "stale-worker", default));
            await using (var db = SqlTestDatabase.CreateContext())
                Assert.True(await new PaymentNotificationRepository(db).MarkSentAsync(retryClaim,
                    now.AddMinutes(1), "test-provider-message", default));

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var status = await db.PaymentNotifications.Where(x => x.Id == firstClaim.Id)
                    .Select(x => new { x.Status, x.ProviderMessageId }).SingleAsync();
                Assert.Equal(PaymentNotificationStatuses.Sent, status.Status);
                Assert.Equal("test-provider-message", status.ProviderMessageId);
                var history = await new PaymentNotificationRepository(db).GetForPlanAsync(planId, 20, default);
                Assert.Equal(3, history.Count);
                Assert.All(history, row => Assert.Contains("***@", row.RecipientEmailMasked));
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                cleanup.PaymentNotifications.RemoveRange(cleanup.PaymentNotifications.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlanInstallments.RemoveRange(cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlans.RemoveRange(cleanup.PaymentPlans.Where(x => x.OrderId == orderId));
                cleanup.Orders.RemoveRange(cleanup.Orders.Where(x => x.Id == orderId));
            }
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId));
            await cleanup.SaveChangesAsync();
        }
    }
}
