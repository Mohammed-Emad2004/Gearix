using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerMultiPaymentWorkflowTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task AdminPlanCancellationReleasesReservationAtomicallyAndOnlyOnce() => UnfundedDispositionAsync(false);

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task ConcurrentExpirationWorkersReleaseUnpaidSnplOnlyOnce() => UnfundedDispositionAsync(true);

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task ConcurrentInstallmentRequestsCreateOneAttempt() => UnfundedDispositionAsync(false, duplicateRegistration: true);

    private static async Task UnfundedDispositionAsync(bool expire, bool duplicateRegistration = false)
    {
        var userId = SqlTestDatabase.RunPrefix + Guid.NewGuid().ToString("N");
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var installmentIds = new[] { Guid.NewGuid(), Guid.NewGuid() };
        var productId = 0;
        var initialStock = 0;
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var product = await db.Products.OrderBy(x => x.Id).FirstAsync();
                productId = product.Id;
                initialStock = product.StockQuantity;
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
                    IdempotencyKey = Guid.NewGuid().ToString("N"), RequestFingerprint = Guid.NewGuid().ToString("N"),
                    OrderItems = [new OrderItem { ProductId = productId, Quantity = 1, Unitprice = 1_000m, ProductNameSnapshot = product.Name }]
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                db.PaymentPlans.Add(new PaymentPlan
                {
                    Id = planId, OrderId = orderId, UserId = userId, PlanType = PaymentPlanTypes.ScheduledSnpl,
                    Status = PaymentPlanStatuses.Active, TotalAmountMinor = 100_000, CurrencyCode = "EGP",
                    InstallmentCount = 2, ExpiresAtUtc = now.AddDays(2), CreatedAtUtc = now, UpdatedAtUtc = now
                });
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.AddRange(installmentIds.Select((id, index) => new PaymentPlanInstallment
                {
                    Id = id, PaymentPlanId = planId, OrderId = orderId, SequenceNumber = index + 1,
                    Kind = index == 0 ? PaymentPlanInstallmentKinds.DownPayment : PaymentPlanInstallmentKinds.ScheduledInstallment,
                    PlannedAmountMinor = 50_000, CurrencyCode = "EGP", DueAtUtc = now.AddDays(index),
                    GraceEndsAtUtc = index == 1 ? now.AddDays(2) : null, Status = PaymentPlanInstallmentStatuses.Unpaid,
                    CreatedAtUtc = now, UpdatedAtUtc = now
                }));
                await db.SaveChangesAsync();
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                if (duplicateRegistration)
                {
                    async Task<PaymentAttemptRegistration> RegisterAsync()
                    {
                        await using var context = SqlTestDatabase.CreateContext();
                        return await new PaymentRepository(context).RegisterInstallmentPaymentAttemptAsync(userId,
                            orderId, installmentIds[0], "Stripe", "same-key", "same-fingerprint", now, default);
                    }
                    var results = await Task.WhenAll(RegisterAsync(), RegisterAsync());
                    Assert.Equal(results[0].Attempt.Id, results[1].Attempt.Id);
                    Assert.Single(results, x => x.Existing);
                    Assert.Equal(1, await db.PaymentAttempts.CountAsync(x => x.OrderId == orderId));
                    return;
                }
                if (expire)
                {
                    await using var other = SqlTestDatabase.CreateContext();
                    var worker = new OrderCheckoutRepository(other, new PaymentGatewayOptions { SchemaReady = true });
                    var results = await Task.WhenAll(repository.ExpireDueOrdersAsync(now.AddDays(3), default),
                        worker.ExpireDueOrdersAsync(now.AddDays(3), default));
                    Assert.Equal(1, results.Sum());
                    Assert.Equal(OrderStatuses.Expired, await db.Orders.Where(x => x.Id == orderId).Select(x => x.Status).SingleAsync());
                    Assert.Equal(initialStock + 1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
                    return;
                }
                var canceled = await repository.CancelPaymentPlanAsync(orderId, "Customer requested cancellation", now, default);
                Assert.NotNull(canceled);
                Assert.Equal(PaymentPlanStatuses.Canceled, canceled.Status);
                Assert.All(canceled.Installments, x => Assert.Equal(PaymentPlanInstallmentStatuses.Canceled, x.Status));
                Assert.Equal(OrderStatuses.Cancelled, await db.Orders.Where(x => x.Id == orderId).Select(x => x.Status).SingleAsync());
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                await repository.CancelPaymentPlanAsync(orderId, "Duplicate request", now, default);
                Assert.Equal(initialStock + 1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                await cleanup.PaymentAttempts.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
                await cleanup.OrderItems.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
                await cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
                await cleanup.PaymentPlans.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteDeleteAsync();
                if (productId > 0)
                    await cleanup.Products.Where(x => x.Id == productId)
                        .ExecuteUpdateAsync(u => u.SetProperty(x => x.StockQuantity, initialStock));
            }
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId));
            await cleanup.SaveChangesAsync();
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task SplitAttemptsSettleSequentiallyThroughExistingProviderReconciliationPath() => SplitLifecycleAsync(false);

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task FundedSplitExpiryBlocksFurtherCollectionAndHoldsOrder() => SplitLifecycleAsync(true);

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task LateSplitCaptureDuringExpirationRetainsBothChargesForReview() => SplitLifecycleAsync(false, late: true);

    private static async Task SplitLifecycleAsync(bool expire, bool late = false)
    {
        var userId = SqlTestDatabase.RunPrefix + "m4b-workflow";
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var firstId = Guid.NewGuid();
        var secondId = Guid.NewGuid();
        var gateway = new FakePaymentGateway();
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
                    InventoryReservationExpiresAt = now.AddMinutes(45), PaymentMode = "Split",
                    CustomerNameSnapshot = "Synthetic Split", CustomerEmailSnapshot = "split@example.invalid",
                    CustomerPhoneSnapshot = "+20000000000", ShippingStreetSnapshot = "Test Street",
                    ShippingCitySnapshot = "Cairo", ShippingGovernorateSnapshot = "Cairo",
                    IdempotencyKey = Guid.NewGuid().ToString("N"), RequestFingerprint = Guid.NewGuid().ToString("N")
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                var products = await db.EgyptianBankCardProducts.AsNoTracking().Where(x => x.IsActive)
                    .OrderBy(x => x.BankId).ThenBy(x => x.Id).ToListAsync();
                var twoBanks = products.GroupBy(x => x.BankId).Select(x => x.First()).Take(2).ToArray();
                Assert.Equal(2, twoBanks.Length);
                db.PaymentPlans.Add(new PaymentPlan
                {
                    Id = planId, OrderId = orderId, UserId = userId,
                    PlanType = PaymentPlanTypes.SplitTwoCard, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 2,
                    ExpiresAtUtc = now.AddMinutes(45), CreatedAtUtc = now, UpdatedAtUtc = now
                });
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.AddRange(
                    Installment(firstId, 1, twoBanks[0], orderId, planId, now),
                    Installment(secondId, 2, twoBanks[1], orderId, planId, now));
                await db.SaveChangesAsync();
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var service = Service(db, gateway);
                var error = await Assert.ThrowsAsync<PaymentServiceException>(() =>
                    service.CreateInstallmentPaymentAttemptAsync(userId, orderId, secondId, "leg-two-early", default));
                Assert.Equal(System.Net.HttpStatusCode.Conflict, error.StatusCode);
                Assert.Equal("split_first_leg_unpaid", error.Code);
            }

            var firstAttempt = await CreateAndSettleAsync(userId, orderId, firstId, "leg-one", gateway);
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                Assert.Equal(PaymentStatuses.PartiallyPaid, order.PaymentStatus);
                Assert.Equal(OrderStatuses.PendingPayment, order.Status);
                Assert.Equal(PaymentPlanInstallmentStatuses.Paid,
                    await db.PaymentPlanInstallments.Where(x => x.Id == firstId).Select(x => x.Status).SingleAsync());
                Assert.Equal(1, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
            }

            await using (var db = SqlTestDatabase.CreateContext())
                await db.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.InventoryReservationExpiresAt, now.AddMinutes(-1)));

            if (expire)
            {
                await using var db = SqlTestDatabase.CreateContext();
                await db.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.InventoryReservationExpiresAt, now.AddDays(1)));
                await Assert.ThrowsAsync<PaymentServiceException>(() => new PaymentRepository(db)
                    .RegisterInstallmentPaymentAttemptAsync(userId, orderId, secondId, "Stripe", "late", "late", now.AddMinutes(45), default));
                var worker = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                await worker.ExpireDueOrdersAsync(now.AddMinutes(45), default);
                Assert.Equal(PaymentPlanStatuses.NeedsReview, await db.PaymentPlans.Where(x => x.Id == planId).Select(x => x.Status).SingleAsync());
                Assert.Equal(OrderStatuses.PendingPayment, await db.Orders.Where(x => x.Id == orderId).Select(x => x.Status).SingleAsync());
                return;
            }

            PaymentAttemptResponse secondAttempt;
            await using (var registration = SqlTestDatabase.CreateContext())
                secondAttempt = await Service(registration, gateway).CreateInstallmentPaymentAttemptAsync(
                    userId, orderId, secondId, "leg-two", default);
            gateway.MarkSucceeded(secondAttempt.CheckoutSessionId!);
            await using (var settlement = SqlTestDatabase.CreateContext())
            await using (var expiration = SqlTestDatabase.CreateContext())
            {
                var worker = new OrderCheckoutRepository(expiration, new PaymentGatewayOptions { SchemaReady = true });
                var settlementClock = late ? new FixedClock(now.AddMinutes(45)) : SqlTestDatabase.Clock;
                await Task.WhenAll(Service(settlement, gateway, settlementClock).ReconcileAsync(userId, orderId, secondAttempt.PaymentAttemptId, default),
                    worker.ExpireDueOrdersAsync(now.AddMinutes(45), default));
            }
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                var plan = await db.PaymentPlans.SingleAsync(x => x.Id == planId);
                if (late)
                {
                    Assert.Equal(PaymentStatuses.RequiresReview, order.PaymentStatus);
                    Assert.Equal(OrderStatuses.PendingPayment, order.Status);
                    Assert.Equal(PaymentPlanStatuses.NeedsReview, plan.Status);
                    Assert.Equal(2, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
                    return;
                }
                Assert.Equal(PaymentStatuses.Paid, order.PaymentStatus);
                Assert.Equal(OrderStatuses.Confirmed, order.Status);
                Assert.Equal(PaymentPlanStatuses.Completed, plan.Status);
                Assert.Equal(2, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
                Assert.All(await db.PaymentPlanInstallments.Where(x => x.PaymentPlanId == planId).ToListAsync(),
                    x => Assert.Equal(PaymentPlanInstallmentStatuses.Paid, x.Status));
                Assert.NotEqual(firstAttempt.PaymentAttemptId, secondAttempt.PaymentAttemptId);

                var history = await new PaymentRepository(db).GetHistoryAsync(userId, orderId, default);
                Assert.NotNull(history);
                Assert.Equal(PaymentStatuses.Paid, history.Settlement!.SettlementStatus);
                Assert.False(history.Settlement.CanFulfill); // no successful webhook was simulated
            }

            await using (var db = SqlTestDatabase.CreateContext())
            {
                await Service(db, gateway).ReconcileAsync(userId, orderId, secondAttempt.PaymentAttemptId, default);
                Assert.Equal(2, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                await cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.SettledTransactionId, (Guid?)null));
                cleanup.PaymentWebhookEvents.RemoveRange(cleanup.PaymentWebhookEvents.Where(x =>
                    x.PaymentAttempt != null && x.PaymentAttempt.OrderId == orderId));
                cleanup.PaymentTransactions.RemoveRange(cleanup.PaymentTransactions.Where(x => x.OrderId == orderId));
                cleanup.PaymentAttempts.RemoveRange(cleanup.PaymentAttempts.Where(x => x.OrderId == orderId));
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
    public async Task SnplInstallmentsSettleIndependentlyAndCompleteOnlyAtExactNetTotal()
    {
        var userId = SqlTestDatabase.RunPrefix + "snpl-complete";
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var installmentIds = new[] { Guid.NewGuid(), Guid.NewGuid() };
        var productId = 0;
        var initialStock = 0;
        var gateway = new FakePaymentGateway();
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var product = await db.Products.OrderBy(x => x.Id).FirstAsync();
                productId = product.Id;
                initialStock = product.StockQuantity;
                Assert.True(initialStock > 0);
                product.StockQuantity--;
                db.Users.Add(new ApplicationUser { Id = userId, UserName = userId,
                    NormalizedUserName = userId.ToUpperInvariant(), SecurityStamp = Guid.NewGuid().ToString("N") });
                var order = new Order
                {
                    UserId = userId, OrderDate = now, Status = OrderStatuses.PendingPayment,
                    PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", TotalAmount = 1_000m,
                    SubtotalAmount = 1_000m, DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m,
                    InventoryReservationExpiresAt = now.AddMinutes(45), PaymentMode = "Snpl",
                    CustomerNameSnapshot = "Synthetic SNPL completion", CustomerEmailSnapshot = "snpl-complete@example.invalid",
                    CustomerPhoneSnapshot = "+20000000000", ShippingStreetSnapshot = "Test Street",
                    ShippingCitySnapshot = "Cairo", ShippingGovernorateSnapshot = "Cairo",
                    IdempotencyKey = Guid.NewGuid().ToString("N"), RequestFingerprint = Guid.NewGuid().ToString("N"),
                    OrderItems = [new OrderItem { ProductId = productId, Quantity = 1, Unitprice = 1_000m,
                        ProductNameSnapshot = product.Name }]
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                db.PaymentPlans.Add(new PaymentPlan { Id = planId, OrderId = orderId, UserId = userId,
                    PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 2,
                    ExpiresAtUtc = now.AddDays(9), CreatedAtUtc = now, UpdatedAtUtc = now });
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.AddRange(
                    new PaymentPlanInstallment { Id = installmentIds[0], PaymentPlanId = planId, OrderId = orderId,
                        SequenceNumber = 1, Kind = PaymentPlanInstallmentKinds.DownPayment, PlannedAmountMinor = 25_000,
                        CurrencyCode = "EGP", DueAtUtc = now, Status = PaymentPlanInstallmentStatuses.Unpaid,
                        CreatedAtUtc = now, UpdatedAtUtc = now },
                    new PaymentPlanInstallment { Id = installmentIds[1], PaymentPlanId = planId, OrderId = orderId,
                        SequenceNumber = 2, Kind = PaymentPlanInstallmentKinds.ScheduledInstallment, PlannedAmountMinor = 75_000,
                        CurrencyCode = "EGP", DueAtUtc = now.AddDays(7), GraceEndsAtUtc = now.AddDays(9),
                        Status = PaymentPlanInstallmentStatuses.Unpaid, CreatedAtUtc = now, UpdatedAtUtc = now });
                await db.SaveChangesAsync();
            }

            var first = await CreateAndSettleAsync(userId, orderId, installmentIds[0], "snpl-complete-first", gateway, 25_000);
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                var plan = await db.PaymentPlans.SingleAsync(x => x.Id == planId);
                Assert.Equal(OrderStatuses.PendingPayment, order.Status);
                Assert.Equal(PaymentStatuses.PartiallyPaid, order.PaymentStatus);
                Assert.Equal(PaymentPlanStatuses.Active, plan.Status);
                Assert.Equal(PaymentPlanInstallmentStatuses.Paid, await db.PaymentPlanInstallments
                    .Where(x => x.Id == installmentIds[0]).Select(x => x.Status).SingleAsync());
                Assert.Equal(first.PaymentAttemptId, await db.PaymentTransactions
                    .Where(x => x.OrderId == orderId && x.Type == "Charge")
                    .Select(x => x.PaymentAttemptId).SingleAsync());
                Assert.Equal(now.AddDays(9), order.InventoryReservationExpiresAt);
                order.InventoryReservationExpiresAt = now.AddMinutes(-1);
                await db.SaveChangesAsync();
            }

            var second = await CreateAndSettleAsync(userId, orderId, installmentIds[1], "snpl-complete-second", gateway, 75_000);
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                var plan = await db.PaymentPlans.SingleAsync(x => x.Id == planId);
                Assert.Equal(OrderStatuses.Confirmed, order.Status);
                Assert.Equal(PaymentStatuses.Paid, order.PaymentStatus);
                Assert.Equal(PaymentPlanStatuses.Completed, plan.Status);
                Assert.Equal(100_000, await db.PaymentTransactions.Where(x => x.OrderId == orderId && x.Type == "Charge")
                    .SumAsync(x => x.AmountMinor));
                Assert.Equal(2, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
                Assert.NotEqual(first.PaymentAttemptId, second.PaymentAttemptId);
                Assert.All(await db.PaymentPlanInstallments.Where(x => x.PaymentPlanId == planId).ToListAsync(),
                    x => Assert.Equal(PaymentPlanInstallmentStatuses.Paid, x.Status));
                Assert.Equal(0, await db.PaymentTransactions.Where(x => x.OrderId == orderId && x.Type == "Refund" && x.Status == "Succeeded")
                    .SumAsync(x => x.AmountMinor));
                var history = await new PaymentRepository(db).GetHistoryAsync(userId, orderId, default);
                Assert.NotNull(history);
                Assert.Equal(PaymentStatuses.Paid, history.Settlement!.SettlementStatus);
                Assert.False(history.Settlement.CanFulfill); // Fake provider verification without webhook evidence.
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                await cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.SettledTransactionId, (Guid?)null));
                cleanup.PaymentNotifications.RemoveRange(cleanup.PaymentNotifications.Where(x => x.OrderId == orderId));
                cleanup.PaymentTransactions.RemoveRange(cleanup.PaymentTransactions.Where(x => x.OrderId == orderId));
                cleanup.PaymentAttempts.RemoveRange(cleanup.PaymentAttempts.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlanInstallments.RemoveRange(cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlans.RemoveRange(cleanup.PaymentPlans.Where(x => x.OrderId == orderId));
                cleanup.OrderItems.RemoveRange(cleanup.OrderItems.Where(x => x.OrderId == orderId));
                cleanup.Orders.RemoveRange(cleanup.Orders.Where(x => x.Id == orderId));
                await cleanup.Products.Where(x => x.Id == productId)
                    .ExecuteUpdateAsync(u => u.SetProperty(x => x.StockQuantity, initialStock));
            }
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId));
            await cleanup.SaveChangesAsync();
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task FundedSnplExpiryHoldsInventoryUntilRefundResolution() => FundedRefundResolutionAsync(false);

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public Task HistoricalDefaultWithVerifiedPartialCaptureCanResolveRefundWithoutRestocking() => FundedRefundResolutionAsync(true);

    private static async Task FundedRefundResolutionAsync(bool legacy)
    {
        var userId = SqlTestDatabase.RunPrefix + Guid.NewGuid().ToString("N");
        var now = SqlTestDatabase.Now;
        var orderId = 0;
        var planId = Guid.NewGuid();
        var installmentIds = Enumerable.Range(0, 3).Select(_ => Guid.NewGuid()).ToArray();
        var productId = 0;
        var initialStock = 0;
        var gateway = new FakePaymentGateway();
        try
        {
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var product = await db.Products.OrderBy(x => x.Id).FirstAsync();
                productId = product.Id;
                initialStock = product.StockQuantity;
                Assert.True(initialStock > 0);
                product.StockQuantity--;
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
                    CustomerNameSnapshot = "Synthetic SNPL", CustomerEmailSnapshot = "snpl@example.invalid",
                    CustomerPhoneSnapshot = "+20000000000", ShippingStreetSnapshot = "Test Street",
                    ShippingCitySnapshot = "Cairo", ShippingGovernorateSnapshot = "Cairo",
                    IdempotencyKey = Guid.NewGuid().ToString("N"), RequestFingerprint = Guid.NewGuid().ToString("N"),
                    OrderItems = [new OrderItem { ProductId = productId, Quantity = 1, Unitprice = 1_000m, ProductNameSnapshot = product.Name }]
                };
                db.Orders.Add(order);
                await db.SaveChangesAsync();
                orderId = order.Id;
                db.PaymentPlans.Add(new PaymentPlan
                {
                    Id = planId, OrderId = orderId, UserId = userId,
                    PlanType = PaymentPlanTypes.ScheduledSnpl, Status = PaymentPlanStatuses.Active,
                    TotalAmountMinor = 100_000, CurrencyCode = "EGP", InstallmentCount = 3,
                    ExpiresAtUtc = now.AddDays(16), CreatedAtUtc = now, UpdatedAtUtc = now
                });
                await db.SaveChangesAsync();
                order.ActivePaymentPlanId = planId;
                db.PaymentPlanInstallments.AddRange(new long[] { 25_000, 37_500, 37_500 }
                    .Select((amount, index) => new PaymentPlanInstallment
                    {
                        Id = installmentIds[index], PaymentPlanId = planId, OrderId = orderId,
                        SequenceNumber = index + 1,
                        Kind = index == 0 ? PaymentPlanInstallmentKinds.DownPayment : PaymentPlanInstallmentKinds.ScheduledInstallment,
                        PlannedAmountMinor = amount, CurrencyCode = "EGP", DueAtUtc = now.AddDays(index * 7),
                        GraceEndsAtUtc = index == 0 ? null : now.AddDays(index * 7).AddHours(48),
                        Status = PaymentPlanInstallmentStatuses.Unpaid, CreatedAtUtc = now, UpdatedAtUtc = now
                    }));
                await db.SaveChangesAsync();
            }

            var first = await CreateAndSettleAsync(userId, orderId, installmentIds[0], "snpl-down-payment", gateway,
                expectedAmountMinor: 25_000);
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                Assert.Equal(OrderStatuses.PendingPayment, order.Status);
                Assert.Equal(PaymentStatuses.PartiallyPaid, order.PaymentStatus);
                Assert.Equal(now.AddDays(16), order.InventoryReservationExpiresAt);
                var repository = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                Assert.Equal(0, await repository.ExpireDueOrdersAsync(now.AddMinutes(46), default));
                Assert.Equal(initialStock - 1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
            }

            PaymentAttemptResponse second;
            await using (var db = SqlTestDatabase.CreateContext())
                second = await Service(db, gateway).CreateInstallmentPaymentAttemptAsync(
                    userId, orderId, installmentIds[1], "snpl-installment-two", default);
            await using (var db = SqlTestDatabase.CreateContext())
            {
                var worker = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                Assert.Equal(0, await worker.ExpireDueOrdersAsync(now.AddDays(17), default));
                Assert.Equal(PaymentPlanStatuses.Active, await db.PaymentPlans.Where(x => x.Id == planId).Select(x => x.Status).SingleAsync());
            }
            gateway.MarkExpired(second.CheckoutSessionId!);
            await using (var db = SqlTestDatabase.CreateContext())
                await Service(db, gateway).ReconcileAsync(userId, orderId, second.PaymentAttemptId, default);

            await using (var db = SqlTestDatabase.CreateContext())
            {
                var repository = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
                Assert.Equal(0, await repository.ExpireDueOrdersAsync(now.AddDays(17), default));
                var order = await db.Orders.SingleAsync(x => x.Id == orderId);
                var plan = await db.PaymentPlans.SingleAsync(x => x.Id == planId);
                Assert.Equal(OrderStatuses.PendingPayment, order.Status);
                Assert.Equal(PaymentStatuses.PartiallyPaid, order.PaymentStatus);
                Assert.Equal(PaymentPlanStatuses.NeedsReview, plan.Status);
                var installments = await db.PaymentPlanInstallments.Where(x => x.PaymentPlanId == planId)
                    .OrderBy(x => x.SequenceNumber).ToListAsync();
                Assert.Equal(PaymentPlanInstallmentStatuses.Paid, installments[0].Status);
                Assert.All(installments.Skip(1), x => Assert.Equal(PaymentPlanInstallmentStatuses.Unpaid, x.Status));
                Assert.Equal(1, await db.PaymentTransactions.CountAsync(x => x.OrderId == orderId && x.Type == "Charge"));
                Assert.Equal(initialStock - 1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
                Assert.Equal(0, await repository.ExpireDueOrdersAsync(now.AddDays(18), default));
                Assert.Equal(initialStock - 1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
                await repository.CancelPaymentPlanAsync(orderId, "Approved refund disposition", now.AddDays(18), default);
                if (legacy)
                {
                    // Reconstruct the former terminal disposition on this fixture only.
                    order.Status = OrderStatuses.Expired;
                    order.InventoryReservationExpiresAt = now.AddDays(-2);
                    plan.Status = PaymentPlanStatuses.Defaulted;
                    plan.CancellationReason = "PlanExpired";
                    await db.Products.Where(x => x.Id == productId).ExecuteUpdateAsync(u => u.SetProperty(x => x.StockQuantity, initialStock));
                }
                var approver = userId + "-approver";
                db.Users.Add(new ApplicationUser { Id = approver, UserName = approver, NormalizedUserName = approver.ToUpperInvariant() });
                await db.SaveChangesAsync();
                var resolutionTime = now.AddDays(18);
                var charge = await db.PaymentTransactions.SingleAsync(x => x.OrderId == orderId);
                var evidence = new OriginalChargeEvidence(charge.Id, orderId, charge.PaymentAttemptId, "Stripe",
                    charge.ProviderTransactionReference, "ch_fixture", charge.AmountMinor, 0, "EGP", false, true, true, false);
                var command = new RefundCreateCommand(orderId, charge.Id, charge.AmountMinor / 2,
                    "CustomerCancellation", "Synthetic refund resolution", "resolution");
                var refund = new RefundRepository(db);
                if (legacy)
                {
                    plan.CancellationReason = "UnresolvedDefault";
                    await db.SaveChangesAsync();
                    await Assert.ThrowsAsync<InvalidOperationException>(() => refund.ReserveAsync(command, userId,
                        "invalid", "invalid", evidence, [], 0, resolutionTime, 30, default));
                    plan.CancellationReason = "PlanExpired";
                    await db.SaveChangesAsync();
                }
                var failed = await refund.ReserveAsync(command, userId, "failed", "failed", evidence, [], 0, resolutionTime, 30, default);
                await refund.ApproveAndMarkDispatchingAsync(failed.Request.Id, approver, resolutionTime, evidence, [], 0, default);
                await refund.RecordUnknownAsync(failed.Request.Id, "FixtureTimeout", resolutionTime, default);
                Assert.Equal(RefundRequestStatuses.Unknown, (await refund.GetRequestAsync(failed.Request.Id, default))!.Status);
                var expectedStock = legacy ? initialStock : initialStock - 1;
                Assert.Equal(expectedStock, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
                var failedEvidence = new ProviderRefundEvidence("re_" + Guid.NewGuid().ToString("N"), evidence.ChargeReference,
                    evidence.PaymentIntentReference, failed.Request.Id.ToString("D"), command.AmountMinor, "EGP", "failed",
                    false, resolutionTime, true);
                await refund.ApplyProviderStateAsync(failed.Request.Id, failedEvidence, resolutionTime, "ReconciliationWorker", default);
                Assert.Equal(PaymentStatuses.PartiallyPaid, order.PaymentStatus);
                Assert.Equal(expectedStock, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());

                async Task<RefundRequestRegistration> ReserveFirstAsync()
                {
                    await using var context = SqlTestDatabase.CreateContext();
                    return await new RefundRepository(context).ReserveAsync(command, userId, "resolution", "resolution",
                        evidence, [], 0, resolutionTime, 30, default);
                }
                var pair = await Task.WhenAll(ReserveFirstAsync(), ReserveFirstAsync());
                Assert.Equal(pair[0].Request.Id, pair[1].Request.Id);
                Assert.Single(pair, x => x.IdempotentReplay);
                var firstRequest = pair[0].Request;
                Assert.Equal(expectedStock, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
                await refund.ApproveAndMarkDispatchingAsync(firstRequest.Id, approver, resolutionTime, evidence, [], 0, default);
                var firstRefund = new ProviderRefundEvidence("re_" + Guid.NewGuid().ToString("N"), evidence.ChargeReference,
                    evidence.PaymentIntentReference, firstRequest.Id.ToString("D"), command.AmountMinor, "EGP",
                    "succeeded", false, resolutionTime, true);
                await refund.ApplyProviderStateAsync(firstRequest.Id, firstRefund, resolutionTime, "ReconciliationWorker", default);
                Assert.Equal(PaymentStatuses.PartiallyRefunded, await db.Orders.Where(x => x.Id == orderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(expectedStock, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());

                var remainder = await refund.ReserveAsync(command, userId, "remainder", "remainder", evidence,
                    [firstRefund], command.AmountMinor, resolutionTime, 30, default);
                await refund.ApproveAndMarkDispatchingAsync(remainder.Request.Id, approver, resolutionTime,
                    evidence, [firstRefund], command.AmountMinor, default);
                var secondRefund = firstRefund with { RequestId = remainder.Request.Id.ToString("D"),
                    RefundReference = "re_" + Guid.NewGuid().ToString("N") };
                await refund.ApplyProviderStateAsync(remainder.Request.Id, secondRefund, resolutionTime, "ReconciliationWorker", default);
                await refund.ApplyProviderStateAsync(remainder.Request.Id, secondRefund, resolutionTime, "ReconciliationWorker", default);
                Assert.Equal(PaymentStatuses.Refunded, await db.Orders.Where(x => x.Id == orderId).Select(x => x.PaymentStatus).SingleAsync());
                if (!legacy)
                {
                    await repository.CancelPaymentPlanAsync(orderId, "Finalize reservation", resolutionTime, default);
                    await repository.CancelPaymentPlanAsync(orderId, "Duplicate finalize", resolutionTime, default);
                    Assert.Equal(OrderStatuses.Cancelled, order.Status);
                }
                Assert.Equal(legacy ? initialStock : initialStock - 1,
                    await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
            }
        }
        finally
        {
            await using var cleanup = SqlTestDatabase.CreateContext();
            if (orderId > 0)
            {
                await cleanup.Orders.Where(x => x.Id == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.ActivePaymentPlanId, (Guid?)null));
                await cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId).ExecuteUpdateAsync(u =>
                    u.SetProperty(x => x.SettledTransactionId, (Guid?)null));
                await cleanup.PaymentRefundTransitions.Where(x => cleanup.PaymentRefundRequests.Any(r =>
                    r.Id == x.RefundRequestId && r.OrderId == orderId)).ExecuteDeleteAsync();
                await cleanup.PaymentRefundRequests.Where(x => x.OrderId == orderId).ExecuteDeleteAsync();
                cleanup.PaymentNotifications.RemoveRange(cleanup.PaymentNotifications.Where(x => x.OrderId == orderId));
                cleanup.PaymentTransactions.RemoveRange(cleanup.PaymentTransactions.Where(x => x.OrderId == orderId));
                cleanup.PaymentAttempts.RemoveRange(cleanup.PaymentAttempts.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlanInstallments.RemoveRange(cleanup.PaymentPlanInstallments.Where(x => x.OrderId == orderId));
                cleanup.PaymentPlans.RemoveRange(cleanup.PaymentPlans.Where(x => x.OrderId == orderId));
                cleanup.OrderItems.RemoveRange(cleanup.OrderItems.Where(x => x.OrderId == orderId));
                cleanup.Orders.RemoveRange(cleanup.Orders.Where(x => x.Id == orderId));
                await cleanup.Products.Where(x => x.Id == productId)
                    .ExecuteUpdateAsync(u => u.SetProperty(x => x.StockQuantity, initialStock));
            }
            cleanup.Users.RemoveRange(cleanup.Users.Where(x => x.Id == userId || x.Id == userId + "-approver"));
            await cleanup.SaveChangesAsync();
        }
    }

    private static PaymentPlanInstallment Installment(Guid id, int sequence, EgyptianBankCardProduct product,
        int orderId, Guid planId, DateTime now) => new()
    {
        Id = id, PaymentPlanId = planId, OrderId = orderId, SequenceNumber = sequence,
        Kind = PaymentPlanInstallmentKinds.SplitLeg, PlannedAmountMinor = 50_000, CurrencyCode = "EGP",
        DueAtUtc = now, Status = PaymentPlanInstallmentStatuses.Unpaid, DeclaredBankId = product.BankId,
        DeclaredBankProductId = product.Id, CreatedAtUtc = now, UpdatedAtUtc = now
    };

    private sealed class FixedClock(DateTime now) : TimeProvider
    {
        public override DateTimeOffset GetUtcNow() => new(now);
    }

    private static PaymentService Service(Shopify.Infrastructure.Persistence.AppDbContext db, FakePaymentGateway gateway,
        TimeProvider? clock = null) =>
        new(new PaymentRepository(db), gateway,
            new PaymentGatewayOptions
            {
                Enabled = true, SchemaReady = true, SuccessUrl = "https://gearix.example/return/success",
                CancelUrl = "https://gearix.example/return/cancel"
            }, clock ?? SqlTestDatabase.Clock, multiPaymentOptions: new MultiPaymentOptions
            {
                Enabled = true, SplitEnabled = true, SnplEnabled = true
            });

    private static async Task<PaymentAttemptResponse> CreateAndSettleAsync(string userId, int orderId,
        Guid installmentId, string key, FakePaymentGateway gateway, long expectedAmountMinor = 50_000)
    {
        PaymentAttemptResponse attempt;
        await using (var db = SqlTestDatabase.CreateContext())
            attempt = await Service(db, gateway).CreateInstallmentPaymentAttemptAsync(userId, orderId, installmentId, key, default);
        Assert.Equal(expectedAmountMinor, attempt.AmountMinor);
        gateway.MarkSucceeded(attempt.CheckoutSessionId!);
        await using (var db = SqlTestDatabase.CreateContext())
            await Service(db, gateway).ReconcileAsync(userId, orderId, attempt.PaymentAttemptId, default);
        return attempt;
    }

    private sealed class FakePaymentGateway : IPaymentGateway
    {
        private readonly Dictionary<string, GatewayCheckoutSession> _sessions = [];
        private readonly Dictionary<string, GatewayPaymentIntent> _intents = [];
        public string Provider => "Stripe";
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => throw new NotSupportedException();

        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken token)
        {
            var suffix = Guid.NewGuid().ToString("N");
            var sessionId = "cs_test_" + suffix;
            var intentId = "pi_test_" + suffix;
            var session = Session(request, sessionId, intentId);
            var intent = Intent(request, intentId, succeeded: false);
            _sessions.Add(sessionId, session);
            _intents.Add(intentId, intent);
            return Task.FromResult(session);
        }

        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string reference, CancellationToken token) =>
            Task.FromResult(_sessions[reference]);

        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string reference, CancellationToken token) =>
            Task.FromResult(_intents[reference]);

        public Task<GatewayCheckoutSession?> FindCheckoutSessionForPaymentIntentAsync(string intent, CancellationToken token) =>
            Task.FromResult(_sessions.Values.SingleOrDefault(x => x.PaymentIntentReference == intent));

        public void MarkSucceeded(string sessionReference)
        {
            var current = _sessions[sessionReference];
            _sessions[sessionReference] = current with
            {
                SessionStatus = "complete", PaymentStatus = "paid", PaymentIntentStatus = "succeeded",
                AmountReceivedMinor = current.AmountTotalMinor
            };
            var intent = _intents[current.PaymentIntentReference!];
            _intents[intent.PaymentIntentReference] = intent with
            {
                Status = "succeeded", AmountReceivedMinor = intent.AmountMinor
            };
        }

        public void MarkExpired(string sessionReference)
        {
            var current = _sessions[sessionReference];
            _sessions[sessionReference] = current with
            {
                SessionStatus = "expired", PaymentStatus = "unpaid", PaymentIntentStatus = "canceled",
                AmountReceivedMinor = 0
            };
            var intent = _intents[current.PaymentIntentReference!];
            _intents[intent.PaymentIntentReference] = intent with
            {
                Status = "canceled", AmountReceivedMinor = 0
            };
        }

        private static GatewayCheckoutSession Session(GatewayCheckoutRequest request, string session, string intent) => new(
            "Stripe", session, intent, $"https://checkout.stripe.com/c/pay/{session}", request.PaymentAttemptId,
            request.AmountMinor, request.CurrencyCode, "open", "unpaid", "requires_payment_method",
            0, false, request.ExpiresAtUtc, SqlTestDatabase.Now, request.OrderId, "payment",
            PaymentPlanId: request.PaymentPlanId, PaymentPlanInstallmentId: request.PaymentPlanInstallmentId);

        private static GatewayPaymentIntent Intent(GatewayCheckoutRequest request, string intent, bool succeeded) => new(
            "Stripe", intent, request.PaymentAttemptId, request.AmountMinor, succeeded ? request.AmountMinor : 0,
            request.CurrencyCode, succeeded ? "succeeded" : "requires_payment_method", false, SqlTestDatabase.Now,
            request.OrderId, SqlTestDatabase.Now, null, request.PaymentPlanId, request.PaymentPlanInstallmentId);
    }
}
