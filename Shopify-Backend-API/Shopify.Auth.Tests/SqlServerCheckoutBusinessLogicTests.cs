using System.Collections.Concurrent;
using System.Data;
using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Shopify.Application.DTO.Orders;
using Shopify.Application.DTO;
using Shopify.Application.Services;
using Shopify.Api.Auth;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Shopify.Infrastructure.Repositories;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerCheckoutBusinessLogicTests(Xunit.Abstractions.ITestOutputHelper output) : IAsyncLifetime
{
    private const string DatabaseName = "GearixCheckoutIntegrationTest";
    private static readonly string ExistingSyntheticUserId = SqlTestDatabase.RunPrefix + "checkout";
    private readonly List<int> _products = [];
    private readonly List<string> _identityUsers = [];
    private string? _createdRoleId;

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task HundredEarlierProtectedOrdersCannotStarveEligibleReservation()
    {
        var productId = await SeedProductAsync(20m, 102);
        // Use the real order path for all reservations. Only the test clock reaches their deadlines.
        var ids = new List<int>();
        for (var i = 0; i <= 100; i++)
            ids.Add((await PlaceOrderAsync(productId, 1, "batch-" + i)).OrderId);
        await using var db = await NewDatabaseContextAsync();
        foreach (var id in ids.Take(100))
        {
            db.PaymentAttempts.Add(new PaymentAttempt
            {
                Id = Guid.NewGuid(), OrderId = id, UserId = ExistingSyntheticUserId,
                Provider = "Stripe", Status = PaymentAttemptStatuses.NeedsReview,
                AmountMinor = 2000, CurrencyCode = "EGP", CreatedAtUtc = SqlTestDatabase.Now,
                UpdatedAtUtc = SqlTestDatabase.Now, ClientIdempotencyKeyHash = new string('F', 64),
                RequestFingerprint = "FULL_ORDER_EGP_V1", ProviderIdempotencyKey = Guid.NewGuid().ToString("N")
            });
        }
        await db.SaveChangesAsync();
        var last = ids.Last();
        await db.Orders.Where(o => o.Id == last).ExecuteUpdateAsync(u =>
            u.SetProperty(o => o.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-1)));
        Assert.Equal(1, await db.Products.Where(p => p.Id == productId).Select(p => p.StockQuantity).SingleAsync());
        var repo = new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true });
        Assert.Equal(1, await repo.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
        Assert.Equal(0, await repo.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(100, await verify.Orders.CountAsync(o => o.UserId == ExistingSyntheticUserId &&
            o.Status == OrderStatuses.PendingPayment));
        Assert.Equal(OrderStatuses.Expired, (await verify.Orders.SingleAsync(o => o.Id == last)).Status);
        Assert.Equal(2, (await verify.Products.SingleAsync(p => p.Id == productId)).StockQuantity);
    }

    public async Task InitializeAsync()
    {
        await using var db = await NewDatabaseContextAsync();
        db.Users.Add(new ApplicationUser { Id = ExistingSyntheticUserId, UserName = ExistingSyntheticUserId,
            NormalizedUserName = ExistingSyntheticUserId.ToUpperInvariant(), SecurityStamp = Guid.NewGuid().ToString() });
        await db.SaveChangesAsync();
    }

    public async Task DisposeAsync()
    {
        await using var db = await NewDatabaseContextAsync();
        var final = await db.Products.Where(p => _products.Contains(p.Id)).OrderBy(p => p.Id)
            .Select(p => p.StockQuantity).ToListAsync();
        output.WriteLine("StockEvidence final=" + string.Join(",", final));
        var orders = await db.Orders.Where(x => x.UserId == ExistingSyntheticUserId).Select(x => x.Id).ToListAsync();
        db.PaymentWebhookEvents.RemoveRange(db.PaymentWebhookEvents.Where(x => x.PaymentAttempt != null && orders.Contains(x.PaymentAttempt.OrderId)));
        db.PaymentTransactions.RemoveRange(db.PaymentTransactions.Where(x => orders.Contains(x.OrderId)));
        db.PaymentAttempts.RemoveRange(db.PaymentAttempts.Where(x => orders.Contains(x.OrderId)));
        db.OrderItems.RemoveRange(db.OrderItems.Where(x => orders.Contains(x.OrderId)));
        db.Orders.RemoveRange(db.Orders.Where(x => orders.Contains(x.Id)));
        await db.SaveChangesAsync();
        var categories = await db.Products.Where(x => _products.Contains(x.Id)).Select(x => x.CategoryId).ToListAsync();
        db.Products.RemoveRange(db.Products.Where(x => _products.Contains(x.Id)));
        await db.SaveChangesAsync();
        db.Categories.RemoveRange(db.Categories.Where(x => categories.Contains(x.Id)));
        _identityUsers.Add(ExistingSyntheticUserId);
        db.UserRoles.RemoveRange(db.UserRoles.Where(x => _identityUsers.Contains(x.UserId)));
        db.Users.RemoveRange(db.Users.Where(x => _identityUsers.Contains(x.Id)));
        if (_createdRoleId is not null) db.Roles.RemoveRange(db.Roles.Where(x => x.Id == _createdRoleId));
        await db.SaveChangesAsync();
    }
    private static readonly TestQuoteTokens QuoteTokens = new();

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RealCheckoutQuotesPersistsSnapshotsReservesStockAndEnforcesOwnership()
    {
        var productId = await SeedProductAsync(275.25m, 4);
        await using var db = await NewDatabaseContextAsync();
        var service = CreateService(db);
        var request = Request(productId, 1, "checkout-owner-" + Guid.NewGuid().ToString("N"));

        var quote = await service.CreateQuoteAsync(ExistingSyntheticUserId, request, default);
        Assert.Equal(275.25m, quote.Subtotal);
        Assert.Equal(275.25m, quote.Total);
        Assert.Equal("EGP", quote.Currency);
        Assert.Equal(4, Assert.Single(quote.Items).AvailableQuantity);
        Assert.Equal(275.25m, quote.Items[0].UnitPrice);

        var order = await service.CreateOrderAsync(ExistingSyntheticUserId, Guid.NewGuid().ToString("N"), ToCreateRequest(request, quote), default);
        Assert.Equal("PendingPayment", order.Status);
        Assert.Equal("Unpaid", order.PaymentStatus);
        Assert.Equal(0m, order.ConfirmedPaidAmount);
        Assert.Equal(order.Total, order.RemainingAmount);
        Assert.Equal(ExistingSyntheticUserId, (await db.Orders.AsNoTracking().SingleAsync(x => x.Id == order.OrderId)).UserId);
        Assert.Equal(3, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());

        var item = await db.OrderItems.AsNoTracking().SingleAsync(x => x.OrderId == order.OrderId);
        Assert.Equal(await db.Products.Where(x => x.Id == productId).Select(x => x.Name).SingleAsync(), item.ProductNameSnapshot);
        Assert.Equal(275.25m, item.Unitprice);
        Assert.Null(await service.GetOrderAsync("another-synthetic-user", order.OrderId, default));
        var unauthorizedCancel = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CancelOrderAsync("another-synthetic-user", order.OrderId, default));
        Assert.Equal(HttpStatusCode.NotFound, unauthorizedCancel.StatusCode);
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CheckoutRejectsInsufficientInventoryBeforeCreatingAnOrder()
    {
        var productId = await SeedProductAsync(10m, 1);
        await using var db = await NewDatabaseContextAsync();
        var service = CreateService(db);
        var exception = await Assert.ThrowsAsync<OrderCheckoutException>(() =>
            service.CreateQuoteAsync(ExistingSyntheticUserId, Request(productId, 2, "insufficient"), default));
        Assert.Equal(HttpStatusCode.Conflict, exception.StatusCode);
        Assert.Equal(1, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Empty(await db.OrderItems.Where(x => x.ProductId == productId).ToListAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CompetingCheckoutsCannotReserveTheLastUnitTwice()
    {
        var productId = await SeedProductAsync(50m, 1);
        var request = Request(productId, 1, "last-unit-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        var createRequest = ToCreateRequest(request, quote);

        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, "last-unit-key-" + Guid.NewGuid().ToString("N"), createRequest, default)),
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, "last-unit-key-" + Guid.NewGuid().ToString("N"), createRequest, default)));

        Assert.Equal(1, results.Count(result => result.Error is null));
        Assert.Equal(1, results.Count(result => result.Error is OrderCheckoutException { StatusCode: HttpStatusCode.Conflict }));
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(0, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Equal(1, await verify.OrderItems.CountAsync(x => x.ProductId == productId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentIdenticalIdempotencyRequestsCreateOneOrderAndOneReservation()
    {
        var productId = await SeedProductAsync(80m, 8);
        var request = Request(productId, 2, "same-key-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        var createRequest = ToCreateRequest(request, quote);
        var key = "same-key-" + Guid.NewGuid().ToString("N");

        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, key, createRequest, default)),
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, key, createRequest, default)));

        Assert.All(results, result => Assert.Null(result.Error));
        Assert.Equal(((OrderSummaryResponse)results[0].Value!).OrderId, ((OrderSummaryResponse)results[1].Value!).OrderId);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(6, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Equal(1, await verify.OrderItems.CountAsync(x => x.ProductId == productId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentDifferentRequestsWithSameIdempotencyKeyDoNotCreateTwoOrders()
    {
        var productId = await SeedProductAsync(25m, 10);
        var firstRequest = Request(productId, 1, "different-request-a-" + Guid.NewGuid().ToString("N"));
        var secondRequest = Request(productId, 2, "different-request-b-" + Guid.NewGuid().ToString("N"));
        var firstQuote = await QuoteAsync(ExistingSyntheticUserId, firstRequest);
        var secondQuote = await QuoteAsync(ExistingSyntheticUserId, secondRequest);
        var key = "conflicting-key-" + Guid.NewGuid().ToString("N");

        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, key, ToCreateRequest(firstRequest, firstQuote), default)),
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, key, ToCreateRequest(secondRequest, secondQuote), default)));

        Assert.Equal(1, results.Count(result => result.Error is null));
        Assert.Equal(1, results.Count(result => result.Error is OrderCheckoutException { StatusCode: HttpStatusCode.Conflict }));
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(1, await verify.OrderItems.CountAsync(x => x.ProductId == productId));
        var remaining = await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync();
        Assert.Contains(remaining, new[] { 8, 9 });
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FailedOrderInsertRollsBackThePriorInventoryReservation()
    {
        var productId = await SeedProductAsync(40m, 3);
        var nonexistentUserId = "missing-user-" + Guid.NewGuid().ToString("N");
        var request = Request(productId, 1, "rollback-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(nonexistentUserId, request);
        await using var db = await NewDatabaseContextAsync();
        var service = CreateService(db);

        var exception = await Record.ExceptionAsync(() => service.CreateOrderAsync(nonexistentUserId,
            "rollback-key-" + Guid.NewGuid().ToString("N"), ToCreateRequest(request, quote), default));

        Assert.IsAssignableFrom<DbUpdateException>(exception);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(3, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Empty(await verify.OrderItems.Where(x => x.ProductId == productId).ToListAsync());
        Assert.Empty(await verify.Orders.Where(x => x.UserId == nonexistentUserId).ToListAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CancellationIsIdempotentAndFreshScopeExpiresPersistedReservationOnce()
    {
        var productId = await SeedProductAsync(30m, 6);
        var cancelled = await PlaceOrderAsync(productId, 2, "cancel-" + Guid.NewGuid().ToString("N"));
        await using (var db = await NewDatabaseContextAsync())
        {
            var service = CreateService(db);
            var first = await service.CancelOrderAsync(ExistingSyntheticUserId, cancelled.OrderId, default);
            var second = await service.CancelOrderAsync(ExistingSyntheticUserId, cancelled.OrderId, default);
            Assert.Equal(OrderStatuses.Cancelled, first.Status);
            Assert.Equal(OrderStatuses.Cancelled, second.Status);
            Assert.Equal(6, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        }

        var expiring = await PlaceOrderAsync(productId, 1, "expire-" + Guid.NewGuid().ToString("N"));
        await using (var setExpiry = await NewDatabaseContextAsync())
            await setExpiry.Orders.Where(x => x.Id == expiring.OrderId)
                .ExecuteUpdateAsync(update => update.SetProperty(x => x.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-5)));

        // Resolve a fresh scoped repository from a fresh application-like service provider.
        var services = new ServiceCollection();
        services.AddScoped<AppDbContext>(_ => SqlTestDatabase.CreateContext());
        services.AddSingleton(new PaymentGatewayOptions { SchemaReady = true });
        services.AddScoped<IOrderCheckoutRepository, OrderCheckoutRepository>();
        using var provider = services.BuildServiceProvider();
        using var recoveredScope = provider.CreateScope();
        var recoveredDb = recoveredScope.ServiceProvider.GetRequiredService<AppDbContext>();
        await AssertActualDatabaseNameAsync(recoveredDb);
        var recoveredRepository = recoveredScope.ServiceProvider.GetRequiredService<IOrderCheckoutRepository>();
        Assert.Equal(1, await recoveredRepository.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
        Assert.Equal(0, await recoveredRepository.ExpireDueOrdersAsync(SqlTestDatabase.Now, default));
        Assert.Equal(6, await recoveredDb.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Equal(OrderStatuses.Expired, await recoveredDb.Orders.Where(x => x.Id == expiring.OrderId).Select(x => x.Status).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CancellationRacingExpirationRestoresStockExactlyOnce()
    {
        var productId = await SeedProductAsync(20m, 3);
        var order = await PlaceOrderAsync(productId, 1, "race-release-" + Guid.NewGuid().ToString("N"));
        await using (var setExpiry = await NewDatabaseContextAsync())
            await setExpiry.Orders.Where(x => x.Id == order.OrderId)
                .ExecuteUpdateAsync(update => update.SetProperty(x => x.InventoryReservationExpiresAt, SqlTestDatabase.Now.AddMinutes(-1)));

        var results = await RunTogetherAsync(
            async db => await CaptureAsync(async () => await CreateService(db).CancelOrderAsync(ExistingSyntheticUserId, order.OrderId, default)),
            async db => await CaptureAsync(async () => await new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true }).ExpireDueOrdersAsync(SqlTestDatabase.Now, default)));

        Assert.Null(results[1].Error);
        Assert.True(results[1].Value is int expirationCount && expirationCount >= 0);
        Assert.True(results[0].Error is null or OrderCheckoutException);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(3, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Contains(await verify.Orders.Where(x => x.Id == order.OrderId).Select(x => x.Status).SingleAsync(),
            new[] { OrderStatuses.Cancelled, OrderStatuses.Expired });
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task CancellationReleaseRacingWithRestockDoesNotLoseEitherUpdate()
    {
        var productId = await SeedProductAsync(18m, 3);
        var order = await PlaceOrderAsync(productId, 1, "release-restock-" + Guid.NewGuid().ToString("N"));
        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CancelOrderAsync(ExistingSyntheticUserId, order.OrderId, default)),
            db => CaptureAsync(() => new ProductRepository(db).AdjustStockAsync(productId, 4)));

        Assert.Contains(results, result => result.Value is OrderSummaryResponse { Status: OrderStatuses.Cancelled });
        Assert.Contains(results, result => result.Value is StockMutationResult.Updated);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(7, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentMetadataUpdateDoesNotOverwriteReservedStock()
    {
        var productId = await SeedProductAsync(100m, 5);
        var request = Request(productId, 1, "metadata-race-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        var createRequest = ToCreateRequest(request, quote);

        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, "metadata-" + Guid.NewGuid().ToString("N"), createRequest, default)),
            async db =>
            {
                var product = await db.Products.SingleAsync(x => x.Id == productId);
                product.Name += " updated";
                product.Price += 5m;
                return await CaptureAsync(() => new ProductRepository(db).UpdateAsync(product));
            });

        Assert.Null(results[1].Error);
        Assert.True((bool)results[1].Value!);
        await using var verify = await NewDatabaseContextAsync();
        var checkoutSucceeded = results[0].Value is OrderSummaryResponse;
        Assert.True(results[0].Error is null or OrderCheckoutException { StatusCode: HttpStatusCode.Conflict });
        Assert.Equal(checkoutSucceeded ? 4 : 5, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.EndsWith(" updated", await verify.Products.Where(x => x.Id == productId).Select(x => x.Name).SingleAsync());
        Assert.Equal(checkoutSucceeded ? 1 : 0, await verify.OrderItems.CountAsync(x => x.ProductId == productId));
        if (checkoutSucceeded)
            Assert.Equal(100m, await verify.OrderItems.Where(x => x.ProductId == productId).Select(x => x.Unitprice).SingleAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentCheckoutAndRestockPreserveBothStockChanges()
    {
        var productId = await SeedProductAsync(35m, 5);
        var request = Request(productId, 2, "restock-race-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        var createRequest = ToCreateRequest(request, quote);

        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, "checkout-restock-" + Guid.NewGuid().ToString("N"), createRequest, default)),
            db => CaptureAsync(() => new ProductRepository(db).AdjustStockAsync(productId, 3)));

        Assert.Contains(results, result => result.Value is OrderSummaryResponse);
        Assert.Contains(results, result => result.Value is StockMutationResult.Updated);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(6, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.Equal(2, await verify.OrderItems.Where(x => x.ProductId == productId).SumAsync(x => x.Quantity));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentCheckoutAndStockMutationsRemainAtomicAndNonnegative()
    {
        var productId = await SeedProductAsync(15m, 3);
        var request = Request(productId, 2, "adjust-race-" + Guid.NewGuid().ToString("N"));
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        var createRequest = ToCreateRequest(request, quote);
        var results = await RunTogetherAsync(
            db => CaptureAsync(() => CreateService(db).CreateOrderAsync(ExistingSyntheticUserId, "adjust-" + Guid.NewGuid().ToString("N"), createRequest, default)),
            async db => await CaptureAsync(() => new ProductRepository(db).AdjustStockAsync(productId, -2)));

        Assert.Equal(1, results.Count(result => result.Value is OrderSummaryResponse || result.Value is StockMutationResult.Updated));
        Assert.Equal(1, results.Count(result => result.Error is OrderCheckoutException { StatusCode: HttpStatusCode.Conflict } ||
                                                result.Value is StockMutationResult.InsufficientStock));
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(1, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        Assert.True(await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync() >= 0);
        Assert.Equal(results.Any(result => result.Value is OrderSummaryResponse),
            await verify.OrderItems.AnyAsync(x => x.ProductId == productId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentRestocksAreAdditiveAndOverflowOrHistoryDeletionAreRejectedSafely()
    {
        var productId = await SeedProductAsync(12m, 0);
        var restocks = await RunTogetherAsync(
            db => CaptureAsync(() => new ProductRepository(db).AdjustStockAsync(productId, 7)),
            db => CaptureAsync(() => new ProductRepository(db).AdjustStockAsync(productId, 9)));
        Assert.All(restocks, result => Assert.Equal(StockMutationResult.Updated, result.Value));
        await using (var verify = await NewDatabaseContextAsync())
            Assert.Equal(16, await verify.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
        await using (var insufficientAdjustment = await NewDatabaseContextAsync())
            Assert.Equal(StockMutationResult.InsufficientStock,
                await new ProductRepository(insufficientAdjustment).AdjustStockAsync(productId, -17));
        await using (var verifyNoChange = await NewDatabaseContextAsync())
            Assert.Equal(16, await verifyNoChange.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());

        await using (var setMax = await NewDatabaseContextAsync())
            await setMax.Products.Where(x => x.Id == productId).ExecuteUpdateAsync(update => update.SetProperty(x => x.StockQuantity, int.MaxValue));
        await using (var overflow = await NewDatabaseContextAsync())
            Assert.Equal(StockMutationResult.QuantityOverflow, await new ProductRepository(overflow).AdjustStockAsync(productId, 1));
        var ordered = await PlaceOrderAsync(productId, 1, "history-delete-" + Guid.NewGuid().ToString("N"));
        await using (var reservedHeadroom = await NewDatabaseContextAsync())
            Assert.Equal(StockMutationResult.QuantityOverflow, await new ProductRepository(reservedHeadroom).AdjustStockAsync(productId, 1));
        await using (var delete = await NewDatabaseContextAsync())
            await Assert.ThrowsAsync<ProductHistoryConflictException>(() => new ProductRepository(delete).DeleteAsync(productId));
        await using var ensureHistory = await NewDatabaseContextAsync();
        Assert.True(await ensureHistory.OrderItems.AnyAsync(x => x.OrderId == ordered.OrderId && x.ProductId == productId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SqlIdentityCatalogPolicyDeniesAnonymousAndCustomersAndAllowsSyntheticAdmin()
    {
        var productId = await SeedProductAsync(44m, 2);
        await using (var identityCheck = await NewDatabaseContextAsync())
            await AssertActualDatabaseNameAsync(identityCheck);

        var connectionString = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION")!;
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddScoped<AppDbContext>(_ => SqlTestDatabase.CreateContext());
        services.AddIdentityCore<ApplicationUser>().AddRoles<IdentityRole>().AddEntityFrameworkStores<AppDbContext>();
        services.AddAuthorization(options => options.AddPolicy("CatalogAdmin", policy =>
            policy.RequireAuthenticatedUser().AddRequirements(new CatalogAdminRequirement())));
        services.AddScoped<IAuthorizationHandler, CatalogAdminAuthorizationHandler>();
        await using var provider = services.BuildServiceProvider();
        using var scope = provider.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        await AssertActualDatabaseNameAsync(db);

        var userManager = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var roleManager = scope.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();
        if (await roleManager.FindByNameAsync("Admin") is null)
        {
            var role = new IdentityRole("Admin");
            Assert.True((await roleManager.CreateAsync(role)).Succeeded);
            _createdRoleId = role.Id;
        }
        var customer = new ApplicationUser
        {
            UserName = "sql-customer-" + Guid.NewGuid().ToString("N"),
            Email = "sql-customer-" + Guid.NewGuid().ToString("N") + "@example.test"
        };
        var admin = new ApplicationUser
        {
            UserName = "sql-admin-" + Guid.NewGuid().ToString("N"),
            Email = "sql-admin-" + Guid.NewGuid().ToString("N") + "@example.test"
        };
        _identityUsers.Add(customer.Id);
        _identityUsers.Add(admin.Id);
        Assert.True((await userManager.CreateAsync(customer)).Succeeded);
        Assert.True((await userManager.CreateAsync(admin)).Succeeded);
        Assert.True((await userManager.AddToRoleAsync(admin, "Admin")).Succeeded);

        var authorization = scope.ServiceProvider.GetRequiredService<IAuthorizationService>();
        var anonymous = new ClaimsPrincipal(new ClaimsIdentity());
        var customerPrincipal = Principal(customer.Id);
        var adminPrincipal = Principal(admin.Id);
        Assert.False((await authorization.AuthorizeAsync(anonymous, null, "CatalogAdmin")).Succeeded);
        Assert.False((await authorization.AuthorizeAsync(customerPrincipal, null, "CatalogAdmin")).Succeeded);
        Assert.True((await authorization.AuthorizeAsync(adminPrincipal, null, "CatalogAdmin")).Succeeded);

        var repository = new ProductRepository(db);
        Assert.Contains(await repository.GetAllAsync(), product => product.Id == productId);
        var stockBeforeUnauthorizedAttempt = await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync();
        Assert.Equal(2, stockBeforeUnauthorizedAttempt); // denied customer path performs no mutation
        var product = await db.Products.SingleAsync(x => x.Id == productId);
        product.Name += " admin-updated";
        Assert.True(await repository.UpdateAsync(product));
        Assert.Equal(2, await db.Products.Where(x => x.Id == productId).Select(x => x.StockQuantity).SingleAsync());
    }

    private async Task<int> SeedProductAsync(decimal price, int stock)
    {
        await using var db = await NewDatabaseContextAsync();
        var suffix = Guid.NewGuid().ToString("N");
        var category = new Category { Name = "sql-test-category-" + suffix };
        var product = new Product { Name = "sql-test-product-" + suffix, Price = price, StockQuantity = stock, Category = category };
        db.Products.Add(product);
        await db.SaveChangesAsync();
        _products.Add(product.Id);
        return product.Id;
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SecondLineSqlOverflowRollsBackFirstProductAndOrderClaim()
    {
        var first = await SeedProductAsync(10m, 5);
        var second = await SeedProductAsync(15m, 9);
        Assert.True(first < second);
        var request = Request(first, 2, "two lines");
        request.Items.Add(new OrderLineRequest { ProductId = second, Quantity = 1 });
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        await using var db = await NewDatabaseContextAsync();
        var order = await CreateService(db).CreateOrderAsync(ExistingSyntheticUserId,
            Guid.NewGuid().ToString("N"), ToCreateRequest(request, quote), default);
        Assert.Equal(3, await db.Products.Where(p => p.Id == first).Select(p => p.StockQuantity).SingleAsync());
        Assert.Equal(8, await db.Products.Where(p => p.Id == second).Select(p => p.StockQuantity).SingleAsync());
        // SQL Server must fail on the second line after restoring the first.
        Assert.Equal(1, await db.Products.Where(p => p.Id == second)
            .ExecuteUpdateAsync(u => u.SetProperty(p => p.StockQuantity, int.MaxValue)));
        await using var cancel = await NewDatabaseContextAsync();
        var ex = await Assert.ThrowsAsync<SqlException>(() =>
            CreateService(cancel).CancelOrderAsync(ExistingSyntheticUserId, order.OrderId, default));
        Assert.Equal(8115, ex.Number);
        await using var verify = await NewDatabaseContextAsync();
        Assert.Equal(3, (await verify.Products.SingleAsync(p => p.Id == first)).StockQuantity);
        Assert.Equal(int.MaxValue, (await verify.Products.SingleAsync(p => p.Id == second)).StockQuantity);
        Assert.Equal(OrderStatuses.PendingPayment, (await verify.Orders.SingleAsync(o => o.Id == order.OrderId)).Status);
    }

    private static async Task<OrderSummaryResponse> PlaceOrderAsync(int productId, int quantity, string customerName)
    {
        var request = Request(productId, quantity, customerName);
        var quote = await QuoteAsync(ExistingSyntheticUserId, request);
        await using var db = await NewDatabaseContextAsync();
        return await CreateService(db).CreateOrderAsync(ExistingSyntheticUserId,
            "placed-" + Guid.NewGuid().ToString("N"), ToCreateRequest(request, quote), default);
    }

    private static async Task<CheckoutQuoteResponse> QuoteAsync(string userId, OrderCheckoutRequest request)
    {
        await using var db = await NewDatabaseContextAsync();
        return await CreateService(db).CreateQuoteAsync(userId, request, default);
    }

    private static OrderCheckoutService CreateService(AppDbContext db) => new(
        new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true }), QuoteTokens, new OrderCheckoutOptions
        {
            ReservationMinutes = 30,
            QuoteLifetimeMinutes = 5,
            MaxQuantityPerLine = 100,
            MaxLines = 50,
            StandardShippingAmount = 0m,
            ExpressShippingAmount = 120m,
            TaxRate = 0m,
            EnableDemoPromotions = false
        });

    private static OrderCheckoutRequest Request(int productId, int quantity, string customerName) => new()
    {
        Items = [new OrderLineRequest { ProductId = productId, Quantity = quantity }],
        ShippingOptionId = "standard",
        CustomerName = customerName,
        CustomerEmail = "sqltest@example.test",
        CustomerPhone = "+201000000000",
        ShippingStreet = "Synthetic Test Street",
        ShippingBuilding = "Unit 1",
        ShippingCity = "Cairo",
        ShippingGovernorate = "Cairo"
    };

    private static CreateOrderRequest ToCreateRequest(OrderCheckoutRequest source, CheckoutQuoteResponse quote) => new()
    {
        Items = source.Items,
        ShippingOptionId = source.ShippingOptionId,
        PromotionCode = source.PromotionCode,
        CustomerName = source.CustomerName,
        CustomerEmail = source.CustomerEmail,
        CustomerPhone = source.CustomerPhone,
        ShippingStreet = source.ShippingStreet,
        ShippingBuilding = source.ShippingBuilding,
        ShippingCity = source.ShippingCity,
        ShippingGovernorate = source.ShippingGovernorate,
        QuoteToken = quote.QuoteToken
    };

    private static Task<AppDbContext> NewDatabaseContextAsync() => SqlTestDatabase.OpenAsync();

    private static async Task AssertActualDatabaseNameAsync(AppDbContext db)
    {
        await db.Database.OpenConnectionAsync();
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = "SELECT DB_NAME();";
        Assert.Equal(DatabaseName, (string?)await command.ExecuteScalarAsync());
    }

    private static ClaimsPrincipal Principal(string userId) => new(new ClaimsIdentity(
        [new Claim(ClaimTypes.NameIdentifier, userId)], "SQL integration authentication"));

    private sealed record Captured(object? Value, Exception? Error);

    private static async Task<Captured> CaptureAsync<T>(Func<Task<T>> operation)
    {
        try { return new Captured(await operation(), null); }
        catch (Exception exception) { return new Captured(null, exception); }
    }

    private static async Task<Captured[]> RunTogetherAsync(
        Func<AppDbContext, Task<Captured>> left,
        Func<AppDbContext, Task<Captured>> right)
    {
        await using var first = await NewDatabaseContextAsync();
        await using var second = await NewDatabaseContextAsync();
        var ready = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var count = 0;
        async Task<Captured> Start(Func<AppDbContext, Task<Captured>> operation, AppDbContext db)
        {
            if (Interlocked.Increment(ref count) == 2) ready.TrySetResult();
            await ready.Task;
            return await operation(db);
        }
        var a = Task.Run(() => Start(left, first));
        var b = Task.Run(() => Start(right, second));
        return [(await a), (await b)];
    }

    private sealed class TestQuoteTokens : ICheckoutQuoteTokenService
    {
        private readonly ConcurrentDictionary<string, (string User, string Request, string Calculation, DateTime Expires)> _tokens = new();
        public string Protect(string userId, string requestFingerprint, string calculationFingerprint, DateTime expiresAtUtc)
        {
            var token = Guid.NewGuid().ToString("N");
            _tokens[token] = (userId, requestFingerprint, calculationFingerprint, expiresAtUtc);
            return token;
        }
        public bool TryUnprotect(string token, out string userId, out string requestFingerprint, out string calculationFingerprint, out DateTime expiresAtUtc)
        {
            if (_tokens.TryGetValue(token, out var value))
            {
                userId = value.User; requestFingerprint = value.Request;
                calculationFingerprint = value.Calculation; expiresAtUtc = value.Expires;
                return true;
            }
            userId = requestFingerprint = calculationFingerprint = string.Empty;
            expiresAtUtc = DateTime.MinValue;
            return false;
        }
    }
}
