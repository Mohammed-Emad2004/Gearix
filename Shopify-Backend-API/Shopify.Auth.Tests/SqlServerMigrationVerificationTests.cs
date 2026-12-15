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
    private const string WebhookMetadataMigration = "20261214184256_AddWebhookCorrelationMetadata";
    private const string PaymentTimestampMigration = "20261214213414_AddPaymentTimestampEvidence";
    private const string RefundFoundationMigration = "20261215065536_AddRefundFoundationM3";

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RecordedMigrationsHaveExpectedSchemaAndRollbackGuards()
    {
        var connectionString = Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION");
        Assert.False(string.IsNullOrWhiteSpace(connectionString));

        var builder = new SqlConnectionStringBuilder(SqlTestDatabase.ValidateConnection(connectionString));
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
        Assert.Equal(new[] { InitialMigration, CheckoutMigration, PaymentMigration, WebhookMetadataMigration, PaymentTimestampMigration, RefundFoundationMigration }, appliedBefore);

        var migrator = db.GetService<IMigrator>();
        await AssertActualDatabaseAsync(db);

        // Existing data is never used as a write fixture, and no rollback is executed.
        // Inspect the actual generated Down SQL before destructive statements instead.
        await VerifyCheckoutSchemaAsync(db);
        var paymentDown = migrator.GenerateScript(PaymentMigration, CheckoutMigration);
        Assert.Contains("THROW 51001", paymentDown);
        Assert.True(paymentDown.IndexOf("THROW 51001", StringComparison.Ordinal) <
                    paymentDown.IndexOf("DROP TABLE", StringComparison.Ordinal));
        var checkoutDown = migrator.GenerateScript(CheckoutMigration, InitialMigration);
        Assert.Contains("THROW 51000", checkoutDown);
        Assert.True(checkoutDown.IndexOf("THROW 51000", StringComparison.Ordinal) <
                    checkoutDown.IndexOf("DROP COLUMN", StringComparison.Ordinal));
        // The webhook correlation metadata migration only adds nullable evidence columns.
        // Its rollback never drops a table or an established payment column.
        var metadataDown = migrator.GenerateScript(WebhookMetadataMigration, PaymentMigration);
        Assert.Contains("DROP COLUMN", metadataDown);
        Assert.DoesNotContain("DROP TABLE", metadataDown);
        await VerifyWebhookMetadataSchemaAsync(db);
        await VerifyPaymentTimestampSchemaAsync(db);
        var timestampDown = migrator.GenerateScript(PaymentTimestampMigration, WebhookMetadataMigration);
        Assert.Contains("DROP COLUMN", timestampDown);
        Assert.DoesNotContain("DROP TABLE", timestampDown);
        await VerifyRefundFoundationSchemaAsync(db);
        var refundDown = migrator.GenerateScript(RefundFoundationMigration, PaymentTimestampMigration);
        Assert.Contains("THROW 51002", refundDown);
        Assert.Contains("ProviderChargeReference IS NOT NULL", refundDown);
        Assert.True(refundDown.IndexOf("THROW 51002", StringComparison.Ordinal) < refundDown.IndexOf("DROP TABLE", StringComparison.Ordinal));
    }

    // Correlation metadata is preserved evidence, not a relationship: the three columns
    // must exist and must not be bound to the database by any foreign key.
    private static async Task VerifyWebhookMetadataSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PaymentWebhookEvents') AND name IN
                    ('VerifiedPaymentAttemptId','VerifiedOrderId','VerifiedIntentReference')) AS MetadataColumns,
                (SELECT COUNT(*) FROM sys.foreign_key_columns WHERE parent_object_id=OBJECT_ID('dbo.PaymentWebhookEvents')
                    AND parent_column_id IN (SELECT column_id FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PaymentWebhookEvents')
                        AND name IN ('VerifiedPaymentAttemptId','VerifiedOrderId','VerifiedIntentReference'))) AS MetadataForeignKeys;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(3, reader.GetInt32(0));
        Assert.Equal(0, reader.GetInt32(1));
    }

    private static async Task VerifyPaymentTimestampSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT COUNT(*)
            FROM sys.columns c
            JOIN sys.types t ON t.user_type_id = c.user_type_id
            WHERE c.object_id = OBJECT_ID('dbo.PaymentTransactions')
              AND c.name IN ('ProviderCreatedAtUtc', 'ProviderCollectedAtUtc')
              AND t.name = 'datetime2' AND c.is_nullable = 1;
            """;
        Assert.Equal(2, Convert.ToInt32(await command.ExecuteScalarAsync()));
    }

    private static async Task VerifyRefundFoundationSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.tables WHERE schema_id=SCHEMA_ID('dbo') AND name IN ('PaymentRefundRequests','PaymentRefundTransitions','ExternalProviderRefunds')) AS RefundTables,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PaymentTransactions') AND name='ProviderChargeReference' AND is_nullable=1) AS ChargeReference,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PaymentRefundRequests') AND name='DispatchDeadlineUtc' AND is_nullable=0) AS DispatchDeadline,
                (SELECT COUNT(*) FROM sys.columns WHERE object_id=OBJECT_ID('dbo.PaymentRefundTransitions') AND name='ReviewNote' AND is_nullable=1) AS ReviewNote,
                (SELECT COUNT(*) FROM sys.key_constraints WHERE name='AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode') AS StableIdentityKey,
                (SELECT COUNT(*) FROM sys.foreign_keys WHERE name='FK_PaymentRefundRequests_PaymentTransactions_ResultTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode') AS ResultCompositeForeignKey,
                (SELECT COUNT(*) FROM sys.foreign_keys WHERE name='FK_ExternalProviderRefunds_PaymentTransactions_LinkedTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode') AS LinkedCompositeForeignKey,
                (SELECT COUNT(*) FROM sys.check_constraints WHERE name IN ('CK_ExternalProviderRefunds_ProviderReferences','CK_ExternalProviderRefunds_ProviderStatus','CK_ExternalProviderRefunds_ReconciliationStatus','CK_ExternalProviderRefunds_Linkage')) AS ExternalRefundChecks;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(3, reader.GetInt32(0));
        Assert.Equal(1, reader.GetInt32(1));
        Assert.Equal(1, reader.GetInt32(2));
        Assert.Equal(1, reader.GetInt32(3));
        Assert.Equal(1, reader.GetInt32(4));
        Assert.Equal(1, reader.GetInt32(5));
        Assert.Equal(1, reader.GetInt32(6));
        Assert.Equal(4, reader.GetInt32(7));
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
