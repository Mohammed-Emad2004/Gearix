using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerPaymentTimestampPersistenceTests
{
    private const string TimestampMigration = "20261214213414_AddPaymentTimestampEvidence";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task NullableProviderTimestampsRoundTripIndependentlyAndLegacyRowsRemainReadable()
    {
        var (userId, orderId) = await CreateOrderAsync();
        try
        {
            var bothReference = "pi_test_" + Guid.NewGuid().ToString("N");
            var createdOnlyReference = "pi_test_" + Guid.NewGuid().ToString("N");
            var nullReference = "pi_test_" + Guid.NewGuid().ToString("N");
            await using (var db = await SqlTestDatabase.OpenAsync())
            {
                Assert.Contains(TimestampMigration, await db.Database.GetAppliedMigrationsAsync());
                var attempt = (await new PaymentRepository(db).RegisterFullPaymentAttemptAsync(
                    userId, orderId, "Stripe", Guid.NewGuid().ToString("N"),
                    "FULL_ORDER_EGP_V1", SqlTestDatabase.Now, default)).Attempt;
                var created = new DateTime(2026, 12, 10, 9, 15, 0, DateTimeKind.Utc);
                var collected = new DateTime(2026, 12, 10, 9, 18, 30, DateTimeKind.Utc);
                db.PaymentTransactions.AddRange(
                    Transaction(attempt, bothReference, created, collected),
                    Transaction(attempt, createdOnlyReference, created, null),
                    Transaction(attempt, nullReference, null, null));
                await db.SaveChangesAsync();
            }

            await using var verify = await SqlTestDatabase.OpenAsync();
            var rows = await verify.PaymentTransactions.AsNoTracking()
                .Where(x => x.OrderId == orderId)
                .ToDictionaryAsync(x => x.ProviderTransactionReference);
            Assert.Equal(3, rows.Count);
            Assert.Equal(new DateTime(2026, 12, 10, 9, 15, 0), rows[bothReference].ProviderCreatedAtUtc);
            Assert.Equal(new DateTime(2026, 12, 10, 9, 18, 30), rows[bothReference].ProviderCollectedAtUtc);
            Assert.NotEqual(rows[bothReference].ProviderCreatedAtUtc, rows[bothReference].ProviderCollectedAtUtc);
            Assert.Equal(rows[bothReference].ProviderCreatedAtUtc, rows[createdOnlyReference].ProviderCreatedAtUtc);
            Assert.Null(rows[createdOnlyReference].ProviderCollectedAtUtc);
            Assert.Null(rows[nullReference].ProviderCreatedAtUtc);
            Assert.Null(rows[nullReference].ProviderCollectedAtUtc);

            // A legacy-shaped row uses the pre-migration required fields, while the
            // additive nullable evidence fields remain unset and readable.
            Assert.All(rows.Values, row => Assert.NotEqual(default, row.VerifiedAtUtc));
        }
        finally
        {
            await DeleteOrderAsync(userId, orderId);
        }
    }

    private static PaymentTransaction Transaction(PaymentAttemptRecord attempt, string reference,
        DateTime? created, DateTime? collected) => new()
    {
        Id = Guid.NewGuid(), OrderId = attempt.OrderId, PaymentAttemptId = attempt.Id,
        Provider = attempt.Provider, ProviderTransactionReference = reference,
        Type = "Charge", Status = "Succeeded", AmountMinor = attempt.AmountMinor,
        CurrencyCode = attempt.CurrencyCode, ProviderTransactionAtUtc = SqlTestDatabase.Now,
        VerifiedAtUtc = SqlTestDatabase.Now, ProviderCreatedAtUtc = created,
        ProviderCollectedAtUtc = collected
    };

    private static async Task<(string UserId, int OrderId)> CreateOrderAsync()
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        var token = Guid.NewGuid().ToString("N");
        var userId = SqlTestDatabase.RunPrefix + "timestamps-" + token;
        db.Users.Add(new ApplicationUser
        {
            Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
            Email = userId + "@example.invalid", NormalizedEmail = (userId + "@example.invalid").ToUpperInvariant(),
            SecurityStamp = Guid.NewGuid().ToString("N"), ConcurrencyStamp = Guid.NewGuid().ToString("N")
        });
        var order = new Order
        {
            UserId = userId, OrderDate = SqlTestDatabase.Now, Status = OrderStatuses.PendingPayment,
            PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", TotalAmount = 100m,
            SubtotalAmount = 100m, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
            InventoryReservationExpiresAt = SqlTestDatabase.Now.AddMinutes(30),
            CustomerNameSnapshot = "Synthetic timestamp test", CustomerEmailSnapshot = userId + "@example.invalid"
        };
        db.Orders.Add(order);
        await db.SaveChangesAsync();
        return (userId, order.Id);
    }

    private static async Task DeleteOrderAsync(string userId, int orderId)
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        db.PaymentTransactions.RemoveRange(await db.PaymentTransactions.Where(x => x.OrderId == orderId).ToListAsync());
        db.PaymentWebhookEvents.RemoveRange(await db.PaymentWebhookEvents
            .Where(x => x.PaymentAttempt != null && x.PaymentAttempt.OrderId == orderId).ToListAsync());
        db.PaymentAttempts.RemoveRange(await db.PaymentAttempts.Where(x => x.OrderId == orderId).ToListAsync());
        db.Orders.RemoveRange(await db.Orders.Where(x => x.Id == orderId && x.UserId == userId).ToListAsync());
        db.Users.RemoveRange(await db.Users.Where(x => x.Id == userId).ToListAsync());
        await db.SaveChangesAsync();
    }
}
