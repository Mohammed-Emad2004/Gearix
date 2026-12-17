using Microsoft.EntityFrameworkCore;
using Microsoft.Data.SqlClient;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerMultiPaymentPlanTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task M4bOwnershipLegacyNullAndFilteredUniqueConstraintsAreEnforced()
    {
        var userId = SqlTestDatabase.RunPrefix + "m4b-owner";
        var now = SqlTestDatabase.Now;
        var orderIds = new List<int>();
        var planIds = Enumerable.Range(0, 3).Select(_ => Guid.NewGuid()).ToArray();
        var installmentIds = Enumerable.Range(0, 2).Select(_ => Guid.NewGuid()).ToArray();
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                db.Users.Add(new ApplicationUser
                {
                    Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
                    SecurityStamp = Guid.NewGuid().ToString("N")
                });
                var orders = Enumerable.Range(0, 4).Select(index => new Order
                {
                    UserId = userId, OrderDate = now, Status = OrderStatuses.PendingPayment,
                    PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", TotalAmount = 1_000m,
                    SubtotalAmount = 1_000m, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
                    InventoryReservationExpiresAt = now.AddMinutes(45), PaymentMode = index == 0 ? null : "Split",
                    CustomerNameSnapshot = "Synthetic M4b", CustomerEmailSnapshot = "m4b@example.invalid",
                    CustomerPhoneSnapshot = "+20000000000", ShippingStreetSnapshot = "Test Street",
                    ShippingCitySnapshot = "Cairo", ShippingGovernorateSnapshot = "Cairo",
                    IdempotencyKey = Guid.NewGuid().ToString("N"), RequestFingerprint = Guid.NewGuid().ToString("N")
                }).ToArray();
                db.Orders.AddRange(orders);
                await db.SaveChangesAsync();
                orderIds.AddRange(orders.Select(x => x.Id));

                var products = await db.EgyptianBankCardProducts.AsNoTracking()
                    .Where(x => x.IsActive && x.Bank != null && x.Bank.IsActive)
                    .OrderBy(x => x.BankId).ThenBy(x => x.Id)
                    .ToListAsync();
                var twoBanks = products.GroupBy(x => x.BankId).Select(x => x.First()).Take(2).ToArray();
                Assert.Equal(2, twoBanks.Length);

                var plans = new[]
                {
                    NewPlan(planIds[0], orderIds[1], userId, "SplitTwoCard", now),
                    NewPlan(planIds[1], orderIds[2], userId, "SplitTwoCard", now),
                    NewPlan(planIds[2], orderIds[3], userId, "SplitTwoCard", now)
                };
                db.PaymentPlans.AddRange(plans);
                await db.SaveChangesAsync();
                orders[1].ActivePaymentPlanId = planIds[0];
                orders[2].ActivePaymentPlanId = planIds[1];
                orders[3].ActivePaymentPlanId = planIds[2];
                await db.SaveChangesAsync();

                db.PaymentPlanInstallments.AddRange(
                    NewInstallment(installmentIds[0], planIds[0], orderIds[1], 1, twoBanks[0], now),
                    NewInstallment(installmentIds[1], planIds[0], orderIds[1], 2, twoBanks[1], now),
                    NewInstallment(Guid.NewGuid(), planIds[2], orderIds[3], 1, twoBanks[0], now));
                db.PaymentAttempts.Add(NewAttempt(Guid.NewGuid(), orderIds[1], userId, installmentIds[0], now));
                await db.SaveChangesAsync();
                Assert.Null(orders[0].ActivePaymentPlanId);
                Assert.Null(orders[0].PaymentMode);
            }

            await AssertConstraintViolationAsync(async db =>
                await db.Orders.Where(x => x.Id == orderIds[2]).ExecuteUpdateAsync(update =>
                    update.SetProperty(x => x.ActivePaymentPlanId, (Guid?)planIds[0])));

            await AssertConstraintViolationAsync(async db =>
            {
                var bank = await db.EgyptianBankCardProducts.AsNoTracking()
                    .Where(x => x.IsActive && x.Bank != null && x.Bank.IsActive)
                    .OrderBy(x => x.BankId).ThenBy(x => x.Id).Select(x => new { x.Id, x.BankId })
                    .FirstAsync();
                db.PaymentPlanInstallments.Add(NewInstallment(Guid.NewGuid(), planIds[0], orderIds[2],
                    1, new EgyptianBankCardProduct { Id = bank.Id, BankId = bank.BankId }, now));
                await db.SaveChangesAsync();
            });

            await AssertConstraintViolationAsync(async db =>
            {
                var bankIds = await db.EgyptianBankCardProducts.AsNoTracking()
                    .Where(x => x.IsActive && x.Bank != null && x.Bank.IsActive)
                    .OrderBy(x => x.BankId).ThenBy(x => x.Id)
                    .Select(x => new { x.Id, x.BankId }).Take(2).ToListAsync();
                Assert.Equal(2, bankIds.Select(x => x.BankId).Distinct().Count());
                db.PaymentPlanInstallments.Add(NewInstallment(Guid.NewGuid(), planIds[1], orderIds[2],
                    1, new EgyptianBankCardProduct { Id = bankIds[1].Id, BankId = bankIds[1].BankId }, now,
                    declaredBankId: bankIds[0].BankId));
                await db.SaveChangesAsync();
            });

            await AssertConstraintViolationAsync(async db =>
            {
                var sameBankProduct = await db.EgyptianBankCardProducts.AsNoTracking()
                    .Where(x => x.BankId == db.PaymentPlanInstallments.Where(i => i.Id == installmentIds[0])
                        .Select(i => i.DeclaredBankId).Single() && x.IsActive)
                    .Select(x => new { x.Id, x.BankId }).FirstAsync();
                db.PaymentPlanInstallments.Add(NewInstallment(Guid.NewGuid(), planIds[2], orderIds[3],
                    2, new EgyptianBankCardProduct { Id = sameBankProduct.Id, BankId = sameBankProduct.BankId }, now));
                await db.SaveChangesAsync();
            });

            await AssertConstraintViolationAsync(async db =>
            {
                var plan = NewPlan(Guid.NewGuid(), orderIds[1], userId, "SplitTwoCard", now);
                db.PaymentPlans.Add(plan);
                await db.SaveChangesAsync();
            });

            await AssertConstraintViolationAsync(async db =>
            {
                var attempt = NewAttempt(Guid.NewGuid(), orderIds[1], userId, installmentIds[0], now);
                db.PaymentAttempts.Add(attempt);
                await db.SaveChangesAsync();
            });
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            await cleanup.Orders.Where(x => orderIds.Contains(x.Id)).ExecuteUpdateAsync(update =>
                update.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
            var attempts = cleanup.PaymentAttempts.IgnoreQueryFilters().Where(x => orderIds.Contains(x.OrderId));
            cleanup.PaymentWebhookEvents.RemoveRange(cleanup.PaymentWebhookEvents.Where(x => x.PaymentAttempt != null &&
                orderIds.Contains(x.PaymentAttempt.OrderId)));
            cleanup.PaymentTransactions.RemoveRange(cleanup.PaymentTransactions.Where(x => orderIds.Contains(x.OrderId)));
            cleanup.PaymentAttempts.RemoveRange(await attempts.ToListAsync());
            cleanup.PaymentPlanInstallments.RemoveRange(cleanup.PaymentPlanInstallments.Where(x => orderIds.Contains(x.OrderId)));
            cleanup.PaymentPlans.RemoveRange(cleanup.PaymentPlans.Where(x => orderIds.Contains(x.OrderId)));
            cleanup.Orders.RemoveRange(cleanup.Orders.Where(x => orderIds.Contains(x.Id)));
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId));
            await cleanup.SaveChangesAsync();
        }
    }

    private static PaymentPlan NewPlan(Guid id, int orderId, string userId, string type, DateTime now) => new()
    {
        Id = id, OrderId = orderId, UserId = userId, PlanType = type, Status = PaymentPlanStatuses.Active,
        TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 2,
        ExpiresAtUtc = now.AddDays(2), CreatedAtUtc = now, UpdatedAtUtc = now
    };

    private static PaymentPlanInstallment NewInstallment(Guid id, Guid planId, int orderId, int sequence,
        EgyptianBankCardProduct product, DateTime now, int? declaredBankId = null) => new()
    {
        Id = id, PaymentPlanId = planId, OrderId = orderId, SequenceNumber = sequence, Kind = "SplitLeg",
        PlannedAmountMinor = 50_000, CurrencyCode = "EGP", DueAtUtc = now,
        Status = PaymentPlanInstallmentStatuses.Unpaid,
        DeclaredBankId = declaredBankId ?? product.BankId, DeclaredBankProductId = product.Id,
        CreatedAtUtc = now, UpdatedAtUtc = now
    };

    private static PaymentAttempt NewAttempt(Guid id, int orderId, string userId, Guid installmentId, DateTime now) => new()
    {
        Id = id, OrderId = orderId, UserId = userId, Provider = "Stripe", AmountMinor = 50_000,
        CurrencyCode = "EGP", Status = PaymentAttemptStatuses.Created,
        ClientIdempotencyKeyHash = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(Guid.NewGuid().ToByteArray())),
        RequestFingerprint = Guid.NewGuid().ToString("N"), ProviderIdempotencyKey = "m4b-" + Guid.NewGuid().ToString("N"),
        PaymentPlanInstallmentId = installmentId, CreatedAtUtc = now, UpdatedAtUtc = now,
        NextReconciliationAtUtc = now.AddMinutes(1)
    };

    private static async Task AssertConstraintViolationAsync(Func<Shopify.Infrastructure.Persistence.AppDbContext, Task> operation)
    {
        await using var db = SqlTestDatabase.CreateContext();
        try
        {
            await operation(db);
            Assert.Fail("Expected SQL Server to reject the invalid payment-plan relationship or duplicate.");
        }
        catch (Exception exception) when (exception.GetBaseException() is SqlException { Number: 547 or 2601 or 2627 })
        {
            // SQL Server's FK/CHECK and unique-key enforcement is the behavior under test.
        }
        db.ChangeTracker.Clear();
    }
}
