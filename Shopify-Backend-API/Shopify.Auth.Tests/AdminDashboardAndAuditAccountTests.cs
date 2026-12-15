using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.FileProviders;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Auth;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class AdminDashboardAndAuditAccountTests
{
    [Fact]
    public void GeneratedAuditPasswordMeetsStrongComplexityAndLength()
    {
        var password = AdminAuditAccountProvisioner.GenerateStrongPassword();
        Assert.True(password.Length >= 24);
        Assert.Contains(password, char.IsUpper);
        Assert.Contains(password, char.IsLower);
        Assert.Contains(password, char.IsDigit);
        Assert.Contains(password, c => !char.IsLetterOrDigit(c));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ProvisioningRejectsNonDevelopmentAndWrongDatabaseName()
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        using var provider = BuildIdentityProvider();
        var userManager = provider.GetRequiredService<UserManager<ApplicationUser>>();
        var roleManager = provider.GetRequiredService<RoleManager<IdentityRole>>();

        await Assert.ThrowsAsync<InvalidOperationException>(() => AdminAuditAccountProvisioner.ProvisionAsync(
            db, userManager, roleManager,
            new StubHostEnvironment(Environments.Production),
            NullLogger.Instance));

        await Assert.ThrowsAsync<InvalidOperationException>(() => AdminAuditAccountProvisioner.ProvisionAsync(
            db, userManager, roleManager,
            new StubHostEnvironment(Environments.Development),
            NullLogger.Instance,
            expectedDatabase: "SomeOtherDatabase"));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ProvisioningIsIdempotentOnGearixCheckoutIntegrationTestAndWritesSafeAuditRecord()
    {
        var tempLog = Path.Combine(Path.GetTempPath(), $"gearix-prov-{Guid.NewGuid():N}.jsonl");
        try
        {
            using var provider = BuildSqlServerServiceProvider();
            using var scope1 = provider.CreateScope();
            var db1 = scope1.ServiceProvider.GetRequiredService<AppDbContext>();
            var um1 = scope1.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var rm1 = scope1.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();

            var first = await AdminAuditAccountProvisioner.ProvisionAsync(
                db1, um1, rm1,
                new StubHostEnvironment(Environments.Development),
                NullLogger.Instance,
                auditRecordPath: tempLog);

            Assert.Equal(SqlTestDatabase.Name, first.DatabaseName);
            Assert.Equal(AdminAuditAccountProvisioner.AuditEmail, first.Email);
            Assert.Equal(["FinancialAudit"], first.Roles);

            using var scope2 = provider.CreateScope();
            var db2 = scope2.ServiceProvider.GetRequiredService<AppDbContext>();
            var um2 = scope2.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var rm2 = scope2.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();

            var second = await AdminAuditAccountProvisioner.ProvisionAsync(
                db2, um2, rm2,
                new StubHostEnvironment(Environments.Development),
                NullLogger.Instance,
                auditRecordPath: tempLog);

            Assert.False(second.UserCreated);
            Assert.Null(second.GeneratedPassword);
            Assert.Equal(first.UserId, second.UserId);
            Assert.Equal(["FinancialAudit"], second.Roles);

            var auditLines = await File.ReadAllLinesAsync(tempLog);
            Assert.Equal(2, auditLines.Length);
            if (first.GeneratedPassword is not null)
                Assert.DoesNotContain(first.GeneratedPassword, string.Join("\n", auditLines), StringComparison.Ordinal);
        }
        finally
        {
            if (File.Exists(tempLog)) File.Delete(tempLog);
        }
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task AdminDashboardRepositoryReadsOverviewOrderDetailPermissionsAndAuditWithoutSideEffects()
    {
        await using var fixture = await DashboardSeedFixture.CreateAsync();
        await using var db = await SqlTestDatabase.OpenAsync();
        var refundRepo = new RefundRepository(db);
        var dashRepo = new AdminDashboardRepository(db, refundRepo);

        var overview = await dashRepo.GetOverviewAsync(refundsEnabled: false, SqlTestDatabase.Now, CancellationToken.None);
        Assert.False(overview.RefundsEnabled);
        Assert.Equal(1, overview.TotalOrders);
        Assert.Equal(1, overview.PaidOrders);
        Assert.True(overview.ExternalRefundsRequiringReview >= 1);

        var detail = await dashRepo.GetOrderDetailAsync(fixture.OrderId, refundsEnabled: false, canWrite: false, CancellationToken.None);
        Assert.NotNull(detail);
        Assert.Equal(fixture.OrderId, detail!.OrderId);
        Assert.False(detail.RefundsEnabled);
        Assert.False(detail.CanWrite);
        Assert.Equal("refunds_disabled", detail.CapacityUnavailableReason);
        Assert.Single(detail.Attempts);
        Assert.Single(detail.Transactions);
        Assert.Single(detail.ExternalRefunds);
        Assert.Equal("NeedsReview", detail.ExternalRefunds[0].ReconciliationStatus);
        var cap = Assert.Single(detail.ChargeCapacities);
        Assert.False(cap.CanRefund);
        Assert.Equal(15000, cap.AvailableRefundMinor);

        var permissions = await dashRepo.GetPermissionsAsync(fixture.AuditUserId, refundsEnabled: false, CancellationToken.None);
        Assert.True(permissions.IsReadOnlyView);
        Assert.False(permissions.RefundsEnabled);
        Assert.Equal(fixture.AuditUserId, permissions.CurrentActor.UserId);
        Assert.True(permissions.RoleMatrix.Count >= 4);
        Assert.True(permissions.EndpointPolicies.Count >= 10);

        var audit = await dashRepo.GetAuditEventsAsync(1, 25, CancellationToken.None);
        Assert.True(audit.TotalCount >= 1);
        Assert.Contains(audit.Items, x => x.OrderId == fixture.OrderId && x.EventKind == "ExternalRefundDiscovery");
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task EndToEndJwtAuthorizationSeparatesCustomerGenericAdminAndFinancialAudit()
    {
        var cs = SqlTestDatabase.ValidateConnection(Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION"));
        await using var seed = await DashboardSeedFixture.CreateWithUsersAndOrdersAsync();
        await using var factory = new ApiSecurityTests.ApiFactory(cs);
        using var anonClient = factory.CreateClient();

        // 1. Anonymous rejected with 401
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonClient.GetAsync("/api/Auth/Me")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonClient.GetAsync("/api/admin/dashboard/overview")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonClient.GetAsync("/api/admin/permissions")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await anonClient.GetAsync("/api/admin/audit")).StatusCode);

        // 2. Ordinary customer: Me has canAccessAdminDashboard=false; admin routes return 403; cross-user order returns 404
        using var customerClient = factory.CreateClient();
        var custToken = await LoginAsync(customerClient, seed.CustomerEmail, seed.Password);
        customerClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", custToken);
        var custMe = await customerClient.GetFromJsonAsync<JsonElement>("/api/Auth/Me");
        Assert.False(custMe.GetProperty("canAccessAdminDashboard").GetBoolean());
        Assert.False(custMe.GetProperty("canWriteRefunds").GetBoolean());
        Assert.Equal(HttpStatusCode.Forbidden, (await customerClient.GetAsync("/api/admin/dashboard/overview")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await customerClient.GetAsync("/api/admin/orders")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await customerClient.GetAsync($"/api/admin/orders/{seed.OrderId}")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await customerClient.GetAsync("/api/admin/permissions")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await customerClient.GetAsync($"/api/orders/{seed.OrderId}")).StatusCode);

        // 3. Generic Admin (CatalogAdmin only): NOT granted financial access (403)
        using var genericAdminClient = factory.CreateClient();
        var adminToken = await LoginAsync(genericAdminClient, seed.GenericAdminEmail, seed.Password);
        genericAdminClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", adminToken);
        var adminMe = await genericAdminClient.GetFromJsonAsync<JsonElement>("/api/Auth/Me");
        Assert.True(adminMe.GetProperty("canManageCatalog").GetBoolean());
        Assert.False(adminMe.GetProperty("canAccessAdminDashboard").GetBoolean());
        Assert.Equal(HttpStatusCode.Forbidden, (await genericAdminClient.GetAsync("/api/admin/dashboard/overview")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await genericAdminClient.GetAsync("/api/admin/orders")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await genericAdminClient.GetAsync("/api/admin/permissions")).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await genericAdminClient.GetAsync("/api/admin/audit")).StatusCode);

        // 4. FinancialAudit: read allowed (200), ALL financial writes forbidden (403)
        using var auditClient = factory.CreateClient();
        var auditToken = await LoginAsync(auditClient, seed.AuditEmail, seed.Password);
        auditClient.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", auditToken);
        var auditMe = await auditClient.GetFromJsonAsync<JsonElement>("/api/Auth/Me");
        Assert.True(auditMe.GetProperty("canAccessAdminDashboard").GetBoolean());
        Assert.False(auditMe.GetProperty("canWriteRefunds").GetBoolean());

        var ovResp = await auditClient.GetAsync("/api/admin/dashboard/overview");
        Assert.Equal(HttpStatusCode.OK, ovResp.StatusCode);
        var ovJson = await ovResp.Content.ReadFromJsonAsync<JsonElement>();
        Assert.False(ovJson.GetProperty("refundsEnabled").GetBoolean());

        var ordersResp = await auditClient.GetAsync($"/api/admin/orders?orderId={seed.OrderId}&paymentStatus=Paid&paymentProvider=Stripe");
        Assert.Equal(HttpStatusCode.OK, ordersResp.StatusCode);
        var ordersJson = await ordersResp.Content.ReadFromJsonAsync<JsonElement>();
        Assert.False(ordersJson.GetProperty("canWrite").GetBoolean());
        Assert.Equal(1, ordersJson.GetProperty("totalCount").GetInt32());

        var detailResp = await auditClient.GetAsync($"/api/admin/orders/{seed.OrderId}");
        Assert.Equal(HttpStatusCode.OK, detailResp.StatusCode);
        var detailJson = await detailResp.Content.ReadFromJsonAsync<JsonElement>();
        Assert.False(detailJson.GetProperty("canWrite").GetBoolean());
        Assert.False(detailJson.GetProperty("refundsEnabled").GetBoolean());

        Assert.Equal(HttpStatusCode.OK, (await auditClient.GetAsync($"/api/admin/orders/{seed.OrderId}/refunds")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await auditClient.GetAsync($"/api/admin/orders/{seed.OrderId}/external-refunds")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await auditClient.GetAsync("/api/admin/permissions")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await auditClient.GetAsync("/api/admin/audit")).StatusCode);

        // Write operations MUST return 403 Forbidden for FinancialAudit
        using var createReq = new HttpRequestMessage(HttpMethod.Post, $"/api/admin/orders/{seed.OrderId}/refunds")
        {
            Content = JsonContent.Create(new
            {
                originalTransactionId = seed.ChargeId,
                amountMinor = 1000,
                reasonCategory = "CustomerCancellation",
                reasonDetail = "Unauthorized audit write attempt"
            })
        };
        createReq.Headers.Add("Idempotency-Key", "audit-write-test-123456");
        Assert.Equal(HttpStatusCode.Forbidden, (await auditClient.SendAsync(createReq)).StatusCode);

        var randomReqId = Guid.NewGuid();
        Assert.Equal(HttpStatusCode.Forbidden, (await auditClient.PostAsJsonAsync($"/api/admin/orders/{seed.OrderId}/refunds/{randomReqId}/approve-and-dispatch", new { })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await auditClient.PostAsJsonAsync($"/api/admin/orders/{seed.OrderId}/refunds/{randomReqId}/reconcile", new { })).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await auditClient.PostAsJsonAsync($"/api/admin/orders/{seed.OrderId}/refunds/{randomReqId}/resolve-review", new { action = "VerifyProviderOutcome", reviewNote = "Blocked audit write" })).StatusCode);
    }

    private static async Task<string> LoginAsync(HttpClient client, string email, string password)
    {
        var resp = await client.PostAsJsonAsync("/api/Auth/Login", new { email, password });
        resp.EnsureSuccessStatusCode();
        var body = await resp.Content.ReadFromJsonAsync<JsonElement>();
        return body.GetProperty("token").GetString()!;
    }

    private static ServiceProvider BuildIdentityProvider()
    {
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddDbContext<AppDbContext>(o => o.UseSqlServer(SqlTestDatabase.ValidateConnection(
            Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION"))));
        services.AddIdentity<ApplicationUser, IdentityRole>().AddEntityFrameworkStores<AppDbContext>();
        return services.BuildServiceProvider();
    }

    private static ServiceProvider BuildSqlServerServiceProvider() => BuildIdentityProvider();

    private sealed class StubHostEnvironment(string envName) : IHostEnvironment
    {
        public string EnvironmentName { get; set; } = envName;
        public string ApplicationName { get; set; } = "Shopify.Api.Tests";
        public string ContentRootPath { get; set; } = AppContext.BaseDirectory;
        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
    }

    private sealed class DashboardSeedFixture : IAsyncDisposable
    {
        public string Token { get; } = Guid.NewGuid().ToString("N");
        public string Password => $"Gx!Test#{Token[..12]}aZ9";
        public string AuditUserId => SqlTestDatabase.RunPrefix + "dash-u-" + Token;
        public string OwnerUserId => SqlTestDatabase.RunPrefix + "dash-own-" + Token;
        public string CustomerEmail => $"{SqlTestDatabase.RunPrefix}cust-{Token}@example.test";
        public string GenericAdminEmail => $"{SqlTestDatabase.RunPrefix}gadmin-{Token}@example.test";
        public string AuditEmail => $"{SqlTestDatabase.RunPrefix}faudit-{Token}@example.test";
        public int OrderId { get; private set; }
        public Guid ChargeId { get; private set; }
        private readonly List<string> _createdUserIds = [];

        public static async Task<DashboardSeedFixture> CreateAsync()
        {
            var f = new DashboardSeedFixture();
            await using var db = await SqlTestDatabase.OpenAsync();
            db.Users.Add(new ApplicationUser
            {
                Id = f.AuditUserId,
                UserName = f.AuditUserId,
                NormalizedUserName = f.AuditUserId.ToUpperInvariant(),
                Email = f.AuditEmail,
                NormalizedEmail = f.AuditEmail.ToUpperInvariant(),
                FirstName = "Audit",
                LastName = "User"
            });
            f._createdUserIds.Add(f.AuditUserId);
            await db.SaveChangesAsync();
            await f.SeedOrderAsync(db, f.AuditUserId);
            return f;
        }

        public static async Task<DashboardSeedFixture> CreateWithUsersAndOrdersAsync()
        {
            var f = new DashboardSeedFixture();
            using var sp = BuildSqlServerServiceProvider();
            using var scope = sp.CreateScope();
            var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
            var um = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
            var rm = scope.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();

            foreach (var role in new[] { "Admin", "FinancialAudit" })
                if (!await rm.RoleExistsAsync(role))
                    await rm.CreateAsync(new IdentityRole(role));

            async Task<ApplicationUser> CreateUser(string email, string? role)
            {
                var u = new ApplicationUser
                {
                    UserName = email,
                    Email = email,
                    EmailConfirmed = true,
                    FirstName = "Test",
                    LastName = role ?? "Customer"
                };
                var res = await um.CreateAsync(u, f.Password);
                Assert.True(res.Succeeded, string.Join(";", res.Errors.Select(e => e.Description)));
                f._createdUserIds.Add(u.Id);
                if (role is not null) Assert.True((await um.AddToRoleAsync(u, role)).Succeeded);
                return u;
            }

            await CreateUser(f.CustomerEmail, null);
            await CreateUser(f.GenericAdminEmail, "Admin");
            var owner = await CreateUser(f.AuditEmail, "FinancialAudit");
            await f.SeedOrderAsync(db, owner.Id);
            return f;
        }

        private async Task SeedOrderAsync(AppDbContext db, string userId)
        {
            var order = new Order
            {
                UserId = userId,
                OrderDate = SqlTestDatabase.Now,
                Status = OrderStatuses.Confirmed,
                PaymentStatus = PaymentStatuses.Paid,
                CurrencyCode = "EGP",
                TotalAmount = 200m,
                CustomerNameSnapshot = "Audit Test Customer",
                CustomerEmailSnapshot = userId
            };
            db.Orders.Add(order);
            await db.SaveChangesAsync();
            OrderId = order.Id;

            var attemptId = Guid.NewGuid();
            ChargeId = Guid.NewGuid();
            db.PaymentAttempts.Add(new PaymentAttempt
            {
                Id = attemptId,
                OrderId = OrderId,
                UserId = userId,
                Provider = "Stripe",
                AmountMinor = 20000,
                CurrencyCode = "EGP",
                Status = PaymentAttemptStatuses.Succeeded,
                ClientIdempotencyKeyHash = "att-" + Token,
                RequestFingerprint = "FULL_ORDER_EGP_V1",
                ProviderIdempotencyKey = "pi-k-" + Token,
                ProviderPaymentIntentReference = "pi_" + Token,
                CreatedAtUtc = SqlTestDatabase.Now,
                UpdatedAtUtc = SqlTestDatabase.Now
            });
            db.PaymentTransactions.Add(new PaymentTransaction
            {
                Id = ChargeId,
                OrderId = OrderId,
                PaymentAttemptId = attemptId,
                Provider = "Stripe",
                ProviderTransactionReference = "pi_" + Token,
                ProviderChargeReference = "ch_" + Token,
                Type = PaymentTransactionTypes.Charge,
                Status = PaymentTransactionStatuses.Succeeded,
                AmountMinor = 20000,
                CurrencyCode = "EGP",
                ProviderTransactionAtUtc = SqlTestDatabase.Now,
                VerifiedAtUtc = SqlTestDatabase.Now
            });
            db.ExternalProviderRefunds.Add(new ExternalProviderRefund
            {
                Id = Guid.NewGuid(),
                OriginalTransactionId = ChargeId,
                OrderId = OrderId,
                PaymentAttemptId = attemptId,
                Provider = "Stripe",
                ProviderChargeReference = "ch_" + Token,
                ProviderRefundReference = "re_ext_" + Token,
                AmountMinor = 5000,
                CurrencyCode = "EGP",
                ProviderStatus = "succeeded",
                CountsAgainstCapacity = true,
                ReconciliationStatus = "NeedsReview",
                DiscoveredAtUtc = SqlTestDatabase.Now,
                UpdatedAtUtc = SqlTestDatabase.Now
            });
            await db.SaveChangesAsync();
        }

        public async ValueTask DisposeAsync()
        {
            await using var db = await SqlTestDatabase.OpenAsync();
            if (OrderId > 0)
            {
                await db.ExternalProviderRefunds.Where(x => x.OrderId == OrderId).ExecuteDeleteAsync();
                await db.PaymentTransactions.Where(x => x.OrderId == OrderId).ExecuteDeleteAsync();
                await db.PaymentAttempts.IgnoreQueryFilters().Where(x => x.OrderId == OrderId).ExecuteDeleteAsync();
                await db.Orders.IgnoreQueryFilters().Where(x => x.Id == OrderId).ExecuteDeleteAsync();
            }
            if (_createdUserIds.Count > 0)
            {
                await db.UserRoles.Where(ur => _createdUserIds.Contains(ur.UserId)).ExecuteDeleteAsync();
                await db.Users.Where(u => _createdUserIds.Contains(u.Id)).ExecuteDeleteAsync();
            }
        }
    }
}
