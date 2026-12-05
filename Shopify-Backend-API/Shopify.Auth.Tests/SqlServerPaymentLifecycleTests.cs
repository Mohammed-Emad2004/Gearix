using System.Net;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerPaymentLifecycleTests
{
    private const string DatabaseName = "GearixCheckoutIntegrationTest";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var success = f.SuccessState();
            var gateway = new TestGateway();
            gateway.AddEvent("success", f.Event("evt_success", "payment_intent.succeeded"));
            gateway.AddEvent("old", f.Event("evt_old", "payment_intent.processing"));
            gateway.Session = success.Session;
            gateway.Intent = success.Intent;
            var service = f.Service(gateway);

            await service.ProcessWebhookAsync("{}", "success", default);
            await service.ProcessWebhookAsync("{}", "success", default);
            await service.ProcessWebhookAsync("{}", "old", default);

            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
            Assert.Equal(2, await verify.PaymentWebhookEvents.CountAsync(x => x.PaymentAttemptId == f.AttemptId && x.ProcessingStatus == PaymentWebhookStatuses.Processed));
            Assert.Equal(PaymentWebhookStatuses.Processed, await verify.PaymentWebhookEvents.Where(x => x.ProviderEventId == "evt_success").Select(x => x.ProcessingStatus).SingleAsync());
        }
        finally { await f.DisposeAsync(); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview()
    {
        var live = await Fixture.CreateAsync();
        try
        {
            var gateway = new TestGateway();
            gateway.AddEvent("live", live.Event("evt_live", "payment_intent.succeeded", isLive: true));
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() => live.Service(gateway).ProcessWebhookAsync("{}", "live", default));
            Assert.Equal(HttpStatusCode.BadRequest, error.StatusCode);
            await using var db = await NewDbAsync();
            Assert.False(await db.PaymentWebhookEvents.AnyAsync(x => x.ProviderEventId == "evt_live"));
        }
        finally { await live.DisposeAsync(); }

        foreach (var mismatch in new[] { "amount", "currency" })
        {
            var f = await Fixture.CreateAsync();
            try
            {
                var state = f.SuccessState();
                f.SetProviderState(state.Session, state.Intent with
                {
                    AmountReceivedMinor = mismatch == "amount" ? state.Intent.AmountReceivedMinor - 1 : state.Intent.AmountReceivedMinor,
                    CurrencyCode = mismatch == "currency" ? "USD" : state.Intent.CurrencyCode
                });
                var gateway = new TestGateway();
                gateway.AddEvent("mismatch", f.Event("evt_mismatch_" + mismatch, "payment_intent.succeeded"));
                gateway.Session = f.Session;
                gateway.Intent = f.Intent;
                await f.Service(gateway).ProcessWebhookAsync("{}", "mismatch", default);
                await using var verify = await NewDbAsync();
                Assert.Equal(PaymentStatuses.RequiresReview, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.NotEqual(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            }
            finally { await f.DisposeAsync(); }
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task FailedCardInOpenSessionCanBeRetriedAndExpiredCanceledSessionReleasesOnce()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            f.SetProviderState(f.OpenSession(), f.IntentState("requires_payment_method"));
            var gateway = new TestGateway { Session = f.Session, Intent = f.Intent };
            gateway.AddEvent("failed", f.Event("evt_failed", "payment_intent.payment_failed"));
            await f.Service(gateway).ProcessWebhookAsync("{}", "failed", default);
            await using (var verify = await NewDbAsync())
            {
                Assert.Equal(PaymentAttemptStatuses.RequiresCustomerAction, await verify.PaymentAttempts.Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
                Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
            }

            f.SetProviderState(f.ExpiredSession(), f.IntentState("canceled"));
            gateway.Session = f.Session; gateway.Intent = f.Intent;
            await using (var due = await NewDbAsync())
                await due.PaymentAttempts.Where(x => x.Id == f.AttemptId)
                    .ExecuteUpdateAsync(x => x.SetProperty(a => a.NextReconciliationAtUtc, DateTime.UtcNow.AddMinutes(-1)));
            Assert.Equal(1, await f.Service(gateway).ReconcilePendingAsync(default)); // abandoned Checkout Session discovered by reconciliation
            gateway.AddEvent("expired", f.Event("evt_expired", "checkout.session.expired"));
            await f.Service(gateway).ProcessWebhookAsync("{}", "expired", default);
            await using (var db = await NewDbAsync())
                await db.Orders.Where(x => x.Id == f.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, DateTime.UtcNow.AddMinutes(-1)));
            await using (var expiry = await NewDbAsync())
            {
                var repo = new OrderCheckoutRepository(expiry, new PaymentGatewayOptions { SchemaReady = true });
                Assert.True(await repo.ExpireDueOrdersAsync(DateTime.UtcNow, default) >= 1);
                Assert.Equal(0, await repo.ExpireDueOrdersAsync(DateTime.UtcNow, default));
                Assert.Equal(4, await expiry.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
                Assert.Equal(OrderStatuses.Expired, await expiry.Orders.Where(x => x.Id == f.OrderId).Select(x => x.Status).SingleAsync());
            }
        }
        finally { await f.DisposeAsync(); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ExpiredSessionWithProcessingIntentKeepsInventoryReserved()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            f.SetProviderState(f.ExpiredSession(), f.IntentState("processing"));
            await using (var db = await NewDbAsync())
                await new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, f.Session, f.Intent, null, DateTime.UtcNow, default);
            await using (var setDue = await NewDbAsync())
                await setDue.Orders.Where(x => x.Id == f.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, DateTime.UtcNow.AddMinutes(-1)));
            await using (var expire = await NewDbAsync())
            {
                var repo = new OrderCheckoutRepository(expire, new PaymentGatewayOptions { SchemaReady = true });
                Assert.Equal(0, await repo.ExpireDueOrdersAsync(DateTime.UtcNow, default));
            }
            await using var verify = await NewDbAsync();
            Assert.Equal(PaymentAttemptStatuses.Processing, await verify.PaymentAttempts.Where(x => x.Id == f.AttemptId).Select(x => x.Status).SingleAsync());
            Assert.Equal(OrderStatuses.PendingPayment, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.Status).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ProviderTimeoutRemainsUnknownAndFreshScopeCanReconcile()
    {
        var f = await Fixture.CreateAsync(withAttempt: false);
        try
        {
            var timeoutGateway = new TestGateway { CreateException = new OperationCanceledException() };
            var error = await Assert.ThrowsAsync<PaymentServiceException>(() => f.Service(timeoutGateway)
                .CreateFullPaymentAttemptAsync(f.UserId, f.OrderId, "timeout-key", default));
            Assert.Equal(HttpStatusCode.GatewayTimeout, error.StatusCode);
            PaymentAttempt attempt;
            await using (var db = await NewDbAsync())
            {
                attempt = await db.PaymentAttempts.SingleAsync(x => x.OrderId == f.OrderId);
                Assert.Equal(PaymentAttemptStatuses.Unknown, attempt.Status);
                await db.PaymentAttempts.Where(x => x.Id == attempt.Id)
                    .ExecuteUpdateAsync(x => x.SetProperty(a => a.NextReconciliationAtUtc, DateTime.UtcNow.AddMinutes(-1)));
            }

            var recovered = f.OpenSession("pi_recovered_" + Guid.NewGuid().ToString("N")) with { PaymentAttemptId = attempt.Id };
            var recoveryGateway = new TestGateway { CreateSession = recovered, Session = recovered,
                Intent = f.IntentState("processing", recovered.PaymentIntentReference) with { PaymentAttemptId = attempt.Id } };
            var services = new ServiceCollection();
            services.AddDbContext<AppDbContext>(o => o.UseSqlServer(Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION")));
            services.AddScoped<IPaymentRepository>(sp => new PaymentRepository(sp.GetRequiredService<AppDbContext>(), new PaymentGatewayOptions { SchemaReady = true }));
            services.AddScoped<IPaymentGateway>(_ => recoveryGateway);
            services.AddScoped<IPaymentService>(sp => new PaymentService(sp.GetRequiredService<IPaymentRepository>(),
                sp.GetRequiredService<IPaymentGateway>(), new PaymentGatewayOptions { Enabled = true, SchemaReady = true,
                    SuccessUrl = "http://localhost/success", CancelUrl = "http://localhost/cancel" }));
            using var provider = services.BuildServiceProvider();
            using var scope = provider.CreateScope();
            Assert.Equal(1, await scope.ServiceProvider.GetRequiredService<IPaymentService>().ReconcilePendingAsync(default));

            await using var verify = await NewDbAsync();
            Assert.Equal(PaymentAttemptStatuses.Processing, await verify.PaymentAttempts.Where(x => x.Id == attempt.Id).Select(x => x.Status).SingleAsync());
            Assert.Equal(PaymentStatuses.Unpaid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Empty(await verify.PaymentTransactions.Where(x => x.OrderId == f.OrderId).ToListAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var state = f.SuccessState();
            var results = await RunTogetherAsync(
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, DateTime.UtcNow, default),
                db => new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true })
                    .CancelOrderAsync(f.UserId, f.OrderId, DateTime.UtcNow, default));
            Assert.Contains(results, r => r.Error is null);
            Assert.Contains(results, r => r.Error is OrderCheckoutException { StatusCode: HttpStatusCode.Conflict });

            // Run a separate independent-connection race against the due-reservation worker.
            var f2 = await Fixture.CreateAsync();
            try
            {
                var state2 = f2.SuccessState();
                await using (var due = await NewDbAsync())
                    await due.Orders.Where(x => x.Id == f2.OrderId).ExecuteUpdateAsync(x => x.SetProperty(o => o.InventoryReservationExpiresAt, DateTime.UtcNow.AddMinutes(-1)));
                var race = await RunTogetherAsync(
                    db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f2.AttemptId, state2.Session, state2.Intent, null, DateTime.UtcNow, default),
                    async db => { await new OrderCheckoutRepository(db, new PaymentGatewayOptions { SchemaReady = true }).ExpireDueOrdersAsync(DateTime.UtcNow, default); });
                Assert.All(race, r => Assert.Null(r.Error));
                await using var verify2 = await NewDbAsync();
                Assert.Equal(1, await verify2.PaymentTransactions.CountAsync(x => x.OrderId == f2.OrderId));
                Assert.Equal(PaymentStatuses.Paid, await verify2.Orders.Where(x => x.Id == f2.OrderId).Select(x => x.PaymentStatus).SingleAsync());
                Assert.Equal(3, await verify2.Products.Where(x => x.Id == f2.ProductId).Select(x => x.StockQuantity).SingleAsync());
            }
            finally { await f2.DisposeAsync(); }

            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(); }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction()
    {
        var f = await Fixture.CreateAsync();
        try
        {
            var state = f.SuccessState();
            var confirmations = await RunTogetherAsync(
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, DateTime.UtcNow, default),
                db => new PaymentRepository(db).ApplyVerifiedProviderStateAsync(f.AttemptId, state.Session, state.Intent, null, DateTime.UtcNow, default));
            Assert.All(confirmations, r => Assert.Null(r.Error));
            await using var verify = await NewDbAsync();
            Assert.Equal(1, await verify.PaymentTransactions.CountAsync(x => x.OrderId == f.OrderId));
            Assert.Equal(PaymentStatuses.Paid, await verify.Orders.Where(x => x.Id == f.OrderId).Select(x => x.PaymentStatus).SingleAsync());
            Assert.Equal(3, await verify.Products.Where(x => x.Id == f.ProductId).Select(x => x.StockQuantity).SingleAsync());
        }
        finally { await f.DisposeAsync(); }
    }

    private static async Task<AppDbContext> NewDbAsync()
    {
        var raw = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION");
        Assert.False(string.IsNullOrWhiteSpace(raw));
        var cs = new SqlConnectionStringBuilder(raw);
        Assert.Equal(DatabaseName, cs.InitialCatalog);
        Assert.True(cs.IntegratedSecurity && cs.Encrypt && cs.TrustServerCertificate);
        var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>().UseSqlServer(cs.ConnectionString).Options);
        await db.Database.OpenConnectionAsync();
        await using var cmd = db.Database.GetDbConnection().CreateCommand();
        cmd.CommandText = "SELECT DB_NAME()";
        Assert.Equal(DatabaseName, (string?)await cmd.ExecuteScalarAsync());
        Assert.Contains("20261204222301_AddSecurePaymentFoundation", await db.Database.GetAppliedMigrationsAsync());
        return db;
    }

    private static async Task<Captured[]> RunTogetherAsync(Func<AppDbContext, Task> a, Func<AppDbContext, Task> b)
    {
        await using var first = await NewDbAsync();
        await using var second = await NewDbAsync();
        var gate = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var ready = 0;
        async Task<Captured> Run(Func<AppDbContext, Task> action, AppDbContext db)
        {
            if (Interlocked.Increment(ref ready) == 2) gate.TrySetResult();
            await gate.Task;
            return await Capture(() => action(db));
        }
        return await Task.WhenAll(Task.Run(() => Run(a, first)), Task.Run(() => Run(b, second)));
    }

    private static async Task<Captured> Capture(Func<Task> action)
    {
        try { await action(); return new(null); } catch (Exception e) { return new(e); }
    }
    private sealed record Captured(Exception? Error);

    private sealed class TestGateway : IPaymentGateway
    {
        private readonly Dictionary<string, VerifiedPaymentWebhook> _events = new(StringComparer.Ordinal);
        public string Provider => "Stripe";
        public GatewayCheckoutSession? Session { get; set; }
        public GatewayPaymentIntent? Intent { get; set; }
        public GatewayCheckoutSession? CreateSession { get; set; }
        public Exception? CreateException { get; set; }
        public void AddEvent(string signature, VerifiedPaymentWebhook webhook) => _events.Add(signature, webhook);
        public VerifiedPaymentWebhook VerifyWebhook(string rawBody, string signature) => _events[signature];
        public Task<GatewayCheckoutSession> CreateCheckoutSessionAsync(GatewayCheckoutRequest request, CancellationToken token) =>
            CreateException is not null ? Task.FromException<GatewayCheckoutSession>(CreateException) : Task.FromResult(CreateSession ?? Session!);
        public Task<GatewayCheckoutSession> GetCheckoutSessionAsync(string reference, CancellationToken token) => Task.FromResult(Session!);
        public Task<GatewayPaymentIntent> GetPaymentIntentAsync(string reference, CancellationToken token) => Task.FromResult(Intent!);
    }

    private sealed class Fixture
    {
        public required string UserId { get; init; }
        public required int OrderId { get; init; }
        public required int ProductId { get; init; }
        public Guid AttemptId { get; private set; }
        public required int CategoryId { get; init; }
        public GatewayCheckoutSession Session { get; private set; } = null!;
        public GatewayPaymentIntent Intent { get; private set; } = null!;

        public static async Task<Fixture> CreateAsync(bool withAttempt = true)
        {
            var token = Guid.NewGuid().ToString("N");
            var userId = "payment-lifecycle-" + token;
            await using var db = await NewDbAsync();
            db.Users.Add(new ApplicationUser { Id = userId, UserName = userId, NormalizedUserName = userId.ToUpperInvariant(),
                Email = userId + "@example.invalid", NormalizedEmail = (userId + "@example.invalid").ToUpperInvariant(),
                SecurityStamp = Guid.NewGuid().ToString("N"), ConcurrencyStamp = Guid.NewGuid().ToString("N") });
            var category = new Category { Name = "payment-lifecycle-category-" + token };
            var product = new Product { Name = "payment-lifecycle-product-" + token, Price = 100m, StockQuantity = 3, Category = category };
            var order = new Order { UserId = userId, OrderDate = DateTime.UtcNow, Status = OrderStatuses.PendingPayment,
                PaymentStatus = PaymentStatuses.Unpaid, CurrencyCode = "EGP", SubtotalAmount = 100m, TotalAmount = 100m,
                DiscountAmount = 0m, ShippingAmount = 0m, TaxAmount = 0m, InventoryReservationExpiresAt = DateTime.UtcNow.AddMinutes(30),
                CustomerNameSnapshot = "Synthetic", CustomerEmailSnapshot = userId + "@example.invalid" };
            order.OrderItems.Add(new OrderItem { Product = product, Quantity = 1, Unitprice = 100m, ProductNameSnapshot = product.Name });
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            var fixture = new Fixture { UserId = userId, OrderId = order.Id, ProductId = product.Id, CategoryId = product.CategoryId };
            if (withAttempt)
            {
                var attempt = (await new PaymentRepository(db, new PaymentGatewayOptions { SessionLifetimeMinutes = 31, ResolutionGraceMinutes = 5 })
                    .RegisterFullPaymentAttemptAsync(userId, order.Id, "Stripe", new string('F', 64), "FULL_ORDER_EGP_V1", DateTime.UtcNow, default)).Attempt;
                fixture.AttemptId = attempt.Id;
                var session = fixture.OpenSession();
                fixture.SetProviderState(session, fixture.IntentState("requires_payment_method"));
                await new PaymentRepository(db).PersistCheckoutSessionAsync(attempt.Id, session, DateTime.UtcNow, default);
            }
            return fixture;
        }

        public PaymentService Service(IPaymentGateway gateway) => new(PaymentRepositoryFromEnvironment(), gateway,
            new PaymentGatewayOptions { Enabled = true, SchemaReady = true,
                SuccessUrl = "http://localhost/success", CancelUrl = "http://localhost/cancel" });

        private IPaymentRepository PaymentRepositoryFromEnvironment() => new ScopedPaymentRepository();

        private sealed class ScopedPaymentRepository : IPaymentRepository
        {
            private readonly string _connection = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION")!;
            public Task<PaymentAttemptRegistration> RegisterFullPaymentAttemptAsync(string userId, int orderId, string provider, string keyHash, string requestFingerprint, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.RegisterFullPaymentAttemptAsync(userId, orderId, provider, keyHash, requestFingerprint, nowUtc, cancellationToken));
            public Task<PaymentAttemptRecord?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => Invoke(r => r.GetAttemptAsync(userId, orderId, attemptId, cancellationToken));
            public Task<PaymentAttemptRecord?> GetAttemptForReconciliationAsync(Guid attemptId, CancellationToken cancellationToken) => Invoke(r => r.GetAttemptForReconciliationAsync(attemptId, cancellationToken));
            public Task<PaymentAttemptRecord?> FindAttemptForWebhookAsync(Guid? attemptId, string? checkoutSessionReference, string? paymentIntentReference, CancellationToken cancellationToken) => Invoke(r => r.FindAttemptForWebhookAsync(attemptId, checkoutSessionReference, paymentIntentReference, cancellationToken));
            public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken) => Invoke(r => r.GetHistoryAsync(userId, orderId, cancellationToken));
            public Task<IReadOnlyList<Guid>> GetDueAttemptIdsAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken) => Invoke(r => r.GetDueAttemptIdsAsync(nowUtc, limit, cancellationToken));
            public Task PersistCheckoutSessionAsync(Guid attemptId, GatewayCheckoutSession session, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.PersistCheckoutSessionAsync(attemptId, session, nowUtc, cancellationToken));
            public Task MarkAttemptUnknownAsync(Guid attemptId, string safeFailureCategory, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.MarkAttemptUnknownAsync(attemptId, safeFailureCategory, nowUtc, cancellationToken));
            public Task ApplyVerifiedProviderStateAsync(Guid attemptId, GatewayCheckoutSession? session, GatewayPaymentIntent? paymentIntent, string? webhookProviderEventId, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.ApplyVerifiedProviderStateAsync(attemptId, session, paymentIntent, webhookProviderEventId, nowUtc, cancellationToken));
            public Task<PaymentWebhookRegistration> RegisterWebhookEventAsync(VerifiedPaymentWebhook webhook, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.RegisterWebhookEventAsync(webhook, nowUtc, cancellationToken));
            public Task MarkWebhookEventAsync(string provider, string providerEventId, string status, Guid? attemptId, string? safeDiagnosticCode, DateTime nowUtc, CancellationToken cancellationToken) => Invoke(r => r.MarkWebhookEventAsync(provider, providerEventId, status, attemptId, safeDiagnosticCode, nowUtc, cancellationToken));
            private async Task<T> Invoke<T>(Func<PaymentRepository, Task<T>> action) { await using var db = await NewDbAsync(); return await action(new PaymentRepository(db)); }
            private async Task Invoke(Func<PaymentRepository, Task> action) { await using var db = await NewDbAsync(); await action(new PaymentRepository(db)); }
        }

        public void SetProviderState(GatewayCheckoutSession session, GatewayPaymentIntent intent) { Session = session; Intent = intent; }
        public GatewayCheckoutSession OpenSession(string? pi = null) => new("Stripe", "cs_test_" + AttemptId.ToString("N"), pi ?? "pi_test_" + AttemptId.ToString("N"), null, AttemptId, 10000, "EGP", "open", "unpaid", null, 0, false, DateTime.UtcNow.AddMinutes(25), DateTime.UtcNow);
        public GatewayCheckoutSession ExpiredSession() => OpenSession() with { SessionStatus = "expired", PaymentStatus = "unpaid" };
        public GatewayPaymentIntent IntentState(string status, string? reference = null) => new("Stripe", reference ?? "pi_test_" + AttemptId.ToString("N"), AttemptId, 10000, status == "succeeded" ? 10000 : 0, "EGP", status, false, DateTime.UtcNow);
        public (GatewayCheckoutSession Session, GatewayPaymentIntent Intent) SuccessState()
        {
            var s = OpenSession() with { SessionStatus = "complete", PaymentStatus = "paid", PaymentIntentStatus = "succeeded" };
            return (s, IntentState("succeeded", s.PaymentIntentReference));
        }
        public VerifiedPaymentWebhook Event(string id, string type, bool isLive = false) => new("Stripe", id, type, "2026-09-30.endive", isLive, Session?.PaymentIntentReference ?? "pi_test_" + AttemptId.ToString("N"), "payment_intent", AttemptId);
        public async ValueTask DisposeAsync()
        {
            await using var db = await NewDbAsync();
            db.PaymentWebhookEvents.RemoveRange(db.PaymentWebhookEvents.Where(x => x.PaymentAttemptId == AttemptId));
            db.PaymentTransactions.RemoveRange(db.PaymentTransactions.Where(x => x.OrderId == OrderId));
            db.PaymentAttempts.RemoveRange(db.PaymentAttempts.Where(x => x.OrderId == OrderId));
            db.OrderItems.RemoveRange(db.OrderItems.Where(x => x.OrderId == OrderId));
            db.Orders.RemoveRange(db.Orders.Where(x => x.Id == OrderId));
            db.Products.RemoveRange(db.Products.Where(x => x.Id == ProductId));
            await db.SaveChangesAsync();
            db.Categories.RemoveRange(db.Categories.Where(x => x.Id == CategoryId));
            db.Users.RemoveRange(db.Users.Where(x => x.Id == UserId));
            await db.SaveChangesAsync();
        }
    }
}
