using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

[CollectionDefinition("Gearix SQL Server integration", DisableParallelization = true)]
public sealed class GearixSqlServerIntegrationCollection { }

public sealed class SqlServerFactAttribute : FactAttribute
{
    public SqlServerFactAttribute()
    {
        if (string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION")))
            Skip = "Set GEARIX_CHECKOUT_TEST_CONNECTION to run the isolated SQL Server suite.";
    }
}

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerMigrationVerificationTests
{
    private const string TestDatabaseName = "GearixCheckoutIntegrationTest";
    private const string InitialMigration = "20261015140239_InitialCreate";
    private const string CheckoutMigration = "20261204120000_AddOrderCheckoutFoundation";
    private const string PaymentMigration = "20261204222301_AddSecurePaymentFoundation";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task MigrationsPreserveLegacyDataAndDownGuardProtectsCheckoutData()
    {
        var connectionString = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION");
        Assert.False(string.IsNullOrWhiteSpace(connectionString));

        var builder = new SqlConnectionStringBuilder(connectionString);
        Assert.Equal(TestDatabaseName, builder.InitialCatalog);
        Assert.True(builder.IntegratedSecurity, "Integration tests require Windows Authentication.");
        Assert.True(builder.Encrypt, "SQL encryption must remain enabled.");
        Assert.True(builder.TrustServerCertificate, "TrustServerCertificate is permitted only for the owner-approved local test instance.");

        var options = new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlServer(builder.ConnectionString)
            .Options;

        await using var db = new AppDbContext(options);
        await db.Database.OpenConnectionAsync();
        await AssertActualDatabaseAsync(db);

        var appliedBefore = (await db.Database.GetAppliedMigrationsAsync()).ToArray();
        Assert.Contains(InitialMigration, appliedBefore);
        Assert.Equal(new[] { InitialMigration, CheckoutMigration, PaymentMigration }, appliedBefore);

        var migrator = db.GetService<IMigrator>();
        await AssertActualDatabaseAsync(db);

        var legacy = await db.Orders.AsNoTracking().Include(order => order.OrderItems)
            .SingleAsync(order => order.UserId == "gearix-legacy-phase72-user" && order.Status == "LegacyOrder");
        Assert.Equal("LegacyOrder", legacy.Status);
        Assert.Equal(123.45m, legacy.TotalAmount);
        Assert.Null(legacy.CurrencyCode);
        Assert.Null(legacy.PaymentStatus);
        Assert.Null(legacy.IdempotencyKey);
        Assert.Equal("gearix-legacy-phase72-user", legacy.UserId);
        Assert.Equal(123.45m, Assert.Single(legacy.OrderItems).Unitprice);
        Assert.Null(Assert.Single(legacy.OrderItems).ProductNameSnapshot);

        await VerifyCheckoutSchemaAsync(db);
        var attempt = new Shopify.Domain.Entities.PaymentAttempt
        {
            Id = Guid.NewGuid(), OrderId = legacy.Id, UserId = legacy.UserId, Provider = "Stripe",
            AmountMinor = 1, CurrencyCode = "EGP", Status = Shopify.Domain.Entities.PaymentAttemptStatuses.Created,
            ClientIdempotencyKeyHash = Convert.ToHexString(Guid.NewGuid().ToByteArray()),
            RequestFingerprint = Convert.ToHexString(Guid.NewGuid().ToByteArray()),
            ProviderIdempotencyKey = "rollback-guard-" + Guid.NewGuid().ToString("N"),
            CreatedAtUtc = DateTime.UtcNow, UpdatedAtUtc = DateTime.UtcNow
        };
        db.PaymentAttempts.Add(attempt);
        await db.SaveChangesAsync();
        try
        {
            var paymentRollback = await Record.ExceptionAsync(() => migrator.MigrateAsync(CheckoutMigration));
            Assert.IsType<SqlException>(paymentRollback);
            Assert.Equal(51001, ((SqlException)paymentRollback!).Number);
            Assert.Equal(new[] { InitialMigration, CheckoutMigration, PaymentMigration },
                (await db.Database.GetAppliedMigrationsAsync()).ToArray());
        }
        finally
        {
            db.PaymentAttempts.Remove(attempt);
            await db.SaveChangesAsync();
        }
    }

    private static async Task AssertActualDatabaseAsync(AppDbContext db)
    {
        var connection = db.Database.GetDbConnection();
        var builder = new SqlConnectionStringBuilder(connection.ConnectionString);
        Assert.Equal(TestDatabaseName, builder.InitialCatalog);
        Assert.False(string.Equals("Shopify", builder.InitialCatalog, StringComparison.OrdinalIgnoreCase));

        await using var command = connection.CreateCommand();
        command.CommandText = "SELECT DB_NAME();";
        Assert.Equal(TestDatabaseName, (string?)await command.ExecuteScalarAsync());
    }

    private static async Task VerifyCheckoutSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.Orders') AND name IN
                    ('CurrencyCode','SubtotalAmount','DiscountAmount','ShippingAmount','TaxAmount','PromotionCode','PaymentStatus','InventoryReservationExpiresAt','CustomerNameSnapshot','CustomerEmailSnapshot','CustomerPhoneSnapshot','ShippingStreetSnapshot','ShippingBuildingSnapshot','ShippingCitySnapshot','ShippingGovernorateSnapshot','IdempotencyKey','RequestFingerprint')) AS AddedOrderColumns,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.OrderItems') AND name='ProductNameSnapshot') AS AddedItemColumns,
                (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Orders') AND name='IX_Orders_UserId_IdempotencyKey' AND is_unique=1 AND filter_definition='([IdempotencyKey] IS NOT NULL)') AS IdempotencyIndex,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.Orders') AND name='RowVersion' AND system_type_id=189 AND is_nullable=0) AS RowVersionColumn,
                (SELECT CAST(delete_referential_action AS int) FROM sys.foreign_keys WHERE name='FK_OrderItems_Products_ProductId') AS ProductDeleteAction,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.Orders') AND name='Status' AND max_length=64 AND is_nullable=0) AS BoundedStatusColumn,
                (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.Orders') AND name='IX_Orders_Status_PaymentStatus_InventoryReservationExpiresAt') AS StatusIndex;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(17, reader.GetInt32(0));
        Assert.Equal(1, reader.GetInt32(1));
        Assert.Equal(1, reader.GetInt32(2));
        Assert.Equal(1, reader.GetInt32(3));
        Assert.Equal(0, reader.GetInt32(4)); // NO_ACTION
        Assert.Equal(1, reader.GetInt32(5)); // nvarchar(32), not null
        Assert.Equal(1, reader.GetInt32(6));
    }
}
