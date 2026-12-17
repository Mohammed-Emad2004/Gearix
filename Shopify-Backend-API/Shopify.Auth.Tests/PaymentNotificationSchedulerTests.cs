using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentNotificationSchedulerTests
{
    [Fact]
    public async Task BacklogBeyondBatchIsDrainedAndPaidInstallmentsAreSuppressed()
    {
        var now = new DateTime(2026, 12, 17, 12, 0, 0, DateTimeKind.Utc);
        await using var db = CreateContext();
        var (order, plan) = CreateOrderAndPlan(now, 61);
        db.AddRange(order, plan);
        for (var sequence = 1; sequence <= 61; sequence++)
        {
            db.PaymentPlanInstallments.Add(new PaymentPlanInstallment
            {
                Id = Guid.NewGuid(), OrderId = order.Id, PaymentPlanId = plan.Id,
                SequenceNumber = sequence, Kind = sequence == 1 ? PaymentPlanInstallmentKinds.DownPayment : PaymentPlanInstallmentKinds.ScheduledInstallment,
                PlannedAmountMinor = 100, CurrencyCode = "EGP", DueAtUtc = now.AddHours(24),
                GraceEndsAtUtc = now.AddHours(72),
                Status = sequence == 1 ? PaymentPlanInstallmentStatuses.Paid : PaymentPlanInstallmentStatuses.Unpaid,
                PaidAtUtc = sequence == 1 ? now : null, CreatedAtUtc = now, UpdatedAtUtc = now
            });
        }
        await db.SaveChangesAsync();

        var repository = new PaymentNotificationRepository(db);
        Assert.Equal(25, await repository.EnqueueDueAndOverdueAsync(now, 25, default));
        Assert.Equal(25, await repository.EnqueueDueAndOverdueAsync(now, 25, default));
        Assert.Equal(10, await repository.EnqueueDueAndOverdueAsync(now, 25, default));
        Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now, 25, default));

        var reminders = await db.PaymentNotifications.AsNoTracking().ToListAsync();
        Assert.Equal(60, reminders.Count);
        Assert.All(reminders, row =>
        {
            Assert.Equal(PaymentNotificationTypes.InstallmentReminder, row.NotificationType);
            Assert.Equal(now.AddHours(-24), row.ScheduledForUtc);
            Assert.EndsWith(":reminder-48h", row.DeduplicationKey);
        });
    }

    [Fact]
    public async Task MissedPollingCreatesDueAndOverdueOnceAndCompletedPlanIsSuppressed()
    {
        var now = new DateTime(2026, 12, 17, 12, 0, 0, DateTimeKind.Utc);
        await using var db = CreateContext();
        var (order, plan) = CreateOrderAndPlan(now, 2);
        db.AddRange(order, plan);
        var overdueInstallment = new PaymentPlanInstallment
        {
            Id = Guid.NewGuid(), OrderId = order.Id, PaymentPlanId = plan.Id, SequenceNumber = 1,
            Kind = PaymentPlanInstallmentKinds.DownPayment, PlannedAmountMinor = 500,
            CurrencyCode = "EGP", DueAtUtc = now.AddDays(-2), GraceEndsAtUtc = now.AddDays(-1),
            Status = PaymentPlanInstallmentStatuses.Unpaid, CreatedAtUtc = now, UpdatedAtUtc = now
        };
        db.PaymentPlanInstallments.Add(overdueInstallment);
        await db.SaveChangesAsync();

        var repository = new PaymentNotificationRepository(db);
        Assert.Equal(2, await repository.EnqueueDueAndOverdueAsync(now, 10, default));
        Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now, 10, default));
        var rows = await db.PaymentNotifications.AsNoTracking().OrderBy(x => x.NotificationType).ToListAsync();
        Assert.Equal(2, rows.Count);
        Assert.Equal(overdueInstallment.DueAtUtc,
            rows.Single(x => x.NotificationType == PaymentNotificationTypes.InstallmentDue).ScheduledForUtc);
        Assert.Equal(overdueInstallment.GraceEndsAtUtc,
            rows.Single(x => x.NotificationType == PaymentNotificationTypes.InstallmentOverdue).ScheduledForUtc);

        plan.Status = PaymentPlanStatuses.Completed;
        overdueInstallment.Status = PaymentPlanInstallmentStatuses.Unpaid;
        overdueInstallment.DueAtUtc = now.AddDays(-5);
        overdueInstallment.GraceEndsAtUtc = now.AddDays(-3);
        await db.SaveChangesAsync();
        Assert.Equal(0, await repository.EnqueueDueAndOverdueAsync(now.AddDays(1), 10, default));
        Assert.Equal(2, await db.PaymentNotifications.CountAsync());
    }

    private static AppDbContext CreateContext() => new(new DbContextOptionsBuilder<AppDbContext>()
        .UseInMemoryDatabase(Guid.NewGuid().ToString("N")).Options);

    private static (Order Order, PaymentPlan Plan) CreateOrderAndPlan(DateTime now, int count)
    {
        var planId = Guid.NewGuid();
        var order = new Order
        {
            Id = Random.Shared.Next(100_000, 2_000_000), UserId = "scheduler-test-user",
            OrderDate = now, Status = OrderStatuses.PendingPayment, PaymentStatus = PaymentStatuses.PartiallyPaid,
            CurrencyCode = "EGP", TotalAmount = count, SubtotalAmount = count, DiscountAmount = 0m,
            ShippingAmount = 0m, TaxAmount = 0m, PaymentMode = "Snpl", ActivePaymentPlanId = planId,
            CustomerEmailSnapshot = "schedule@example.invalid", IdempotencyKey = Guid.NewGuid().ToString("N"),
            RequestFingerprint = Guid.NewGuid().ToString("N")
        };
        var plan = new PaymentPlan
        {
            Id = planId, OrderId = order.Id, UserId = order.UserId,
            PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
            TotalAmountMinor = count * 100L, CurrencyCode = "EGP", InstallmentCount = count,
            ExpiresAtUtc = now.AddDays(15), CreatedAtUtc = now, UpdatedAtUtc = now
        };
        return (order, plan);
    }
}
