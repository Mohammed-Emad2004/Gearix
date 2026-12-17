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
    private const string EgyptianBankDirectoryMigration = "20261215224825_AddEgyptianBankDirectory";
    private const string MultiPaymentPlansMigration = "20261215234208_AddMultiPaymentPlans";
    private const string PaymentNotificationsMigration = "20261217130718_AddPaymentNotificationsOutbox";
    private const string InstallmentReminderMigration = "20261217150808_AddInstallmentReminderNotification";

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
        Assert.Equal(new[] { InitialMigration, CheckoutMigration, PaymentMigration, WebhookMetadataMigration, PaymentTimestampMigration, RefundFoundationMigration, EgyptianBankDirectoryMigration, MultiPaymentPlansMigration, PaymentNotificationsMigration, InstallmentReminderMigration }, appliedBefore);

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
        await VerifyEgyptianBankDirectorySchemaAsync(db);
        var directoryDown = migrator.GenerateScript(EgyptianBankDirectoryMigration, RefundFoundationMigration);
        Assert.Contains("THROW 51030", directoryDown);
        Assert.Contains("THROW 51031", directoryDown);
        Assert.True(directoryDown.IndexOf("THROW 51030", StringComparison.Ordinal) < directoryDown.IndexOf("DROP TABLE", StringComparison.Ordinal));
        await VerifyMultiPaymentPlansSchemaAsync(db);
        var plansDown = migrator.GenerateScript(MultiPaymentPlansMigration, EgyptianBankDirectoryMigration);
        Assert.Contains("THROW 51040", plansDown);
        Assert.Contains("THROW 51041", plansDown);
        Assert.True(plansDown.IndexOf("THROW 51040", StringComparison.Ordinal) < plansDown.IndexOf("DROP TABLE", StringComparison.Ordinal));
        Assert.DoesNotContain("DROP TABLE [EgyptianBank", plansDown);
        await VerifyPaymentNotificationsSchemaAsync(db);
        var notificationsDown = migrator.GenerateScript(PaymentNotificationsMigration, MultiPaymentPlansMigration);
        Assert.Contains("Cannot roll back M4c while payment notification history exists", notificationsDown);
        Assert.True(notificationsDown.IndexOf("THROW", StringComparison.Ordinal) <
                    notificationsDown.IndexOf("DROP TABLE", StringComparison.Ordinal));
        var reminderDown = migrator.GenerateScript(InstallmentReminderMigration, PaymentNotificationsMigration);
        Assert.Contains("Cannot remove InstallmentReminder while notification evidence exists", reminderDown);
        Assert.True(reminderDown.IndexOf("Cannot remove InstallmentReminder", StringComparison.Ordinal) <
                    reminderDown.IndexOf("DROP CONSTRAINT", StringComparison.Ordinal));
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

    private static async Task VerifyEgyptianBankDirectorySchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.tables WHERE schema_id=SCHEMA_ID('dbo') AND name IN ('EgyptianBankDirectory','EgyptianBankCardProducts')) AS DirectoryTables,
                (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.EgyptianBankDirectory') AND name='UX_EgyptianBankDirectory_BankCode' AND is_unique=1) AS BankCodeUnique,
                (SELECT COUNT(*) FROM sys.key_constraints WHERE name='AK_EgyptianBankCardProducts_Id_BankId') AS ProductAlternateKey,
                (SELECT COUNT(*) FROM sys.foreign_keys WHERE name='FK_EgyptianBankCardProducts_EgyptianBankDirectory_BankId') AS ProductBankForeignKey,
                (SELECT COUNT(*) FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID('dbo.EgyptianBankCardProducts') AND name IN ('CK_EgyptianBankCardProducts_CardType','CK_EgyptianBankCardProducts_CardNetwork','CK_EgyptianBankCardProducts_CurrencyCode','CK_EgyptianBankCardProducts_LimitValues','CK_EgyptianBankCardProducts_LimitsRequireSource','CK_EgyptianBankCardProducts_NonCreditHasNoCreditLimits')) AS ProductChecks,
                (SELECT COUNT(*) FROM dbo.EgyptianBankDirectory) AS SeededBanks,
                (SELECT COUNT(*) FROM dbo.EgyptianBankCardProducts) AS SeededProducts,
                (SELECT COUNT(*) FROM dbo.EgyptianBankCardProducts WHERE PublishedMinimumLimitMinor IS NOT NULL OR PublishedMaximumLimitMinor IS NOT NULL) AS PublishedLimits;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(2, reader.GetInt32(0));
        Assert.Equal(1, reader.GetInt32(1));
        Assert.Equal(1, reader.GetInt32(2));
        Assert.Equal(1, reader.GetInt32(3));
        Assert.Equal(6, reader.GetInt32(4));
        Assert.Equal(10, reader.GetInt32(5));
        Assert.Equal(10, reader.GetInt32(6));
        Assert.Equal(2, reader.GetInt32(7));
    }

    private static async Task VerifyMultiPaymentPlansSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.tables WHERE schema_id=SCHEMA_ID('dbo') AND name IN ('PaymentPlans','PaymentPlanInstallments')) AS PlanTables,
                (SELECT COUNT(*) FROM sys.columns WHERE (object_id=OBJECT_ID('dbo.Orders') AND name IN ('PaymentMode','ActivePaymentPlanId') OR object_id=OBJECT_ID('dbo.PaymentAttempts') AND name='PaymentPlanInstallmentId') AND is_nullable=1) AS NullableExtensions,
                (SELECT COUNT(*) FROM sys.key_constraints WHERE name IN ('AK_PaymentPlans_Id_OrderId','AK_PaymentPlanInstallments_Id_OrderId')) AS OwnershipKeys,
                (SELECT COUNT(*) FROM sys.foreign_keys WHERE name IN ('FK_Orders_PaymentPlans_ActivePaymentPlanId_Id','FK_PaymentPlans_Orders_OrderId','FK_PaymentPlanInstallments_PaymentPlans_PaymentPlanId_OrderId','FK_PaymentAttempts_PaymentPlanInstallments_PaymentPlanInstallmentId_OrderId','FK_PaymentPlanInstallments_EgyptianBankCardProducts_DeclaredBankProductId_DeclaredBankId') AND is_disabled=0 AND delete_referential_action=0) AS OwnershipForeignKeys,
                (SELECT COUNT(*) FROM sys.indexes WHERE name IN ('UX_PaymentAttempts_ActivePerInstallment','UX_PaymentPlans_OneActivePerOrder','UX_PaymentPlanInstallments_Split_DifferentBanks') AND is_unique=1 AND has_filter=1) AS FilteredUniqueIndexes,
                (SELECT COUNT(*) FROM sys.check_constraints WHERE name IN ('CK_Orders_PaymentMode','CK_PaymentPlans_PlanType','CK_PaymentPlans_Status','CK_PaymentPlans_TotalAmountMinor','CK_PaymentPlans_CurrencyCode','CK_PaymentPlans_InstallmentCount','CK_PaymentPlans_IntervalDays','CK_PaymentPlanInstallments_SequenceNumber','CK_PaymentPlanInstallments_Kind','CK_PaymentPlanInstallments_PlannedAmountMinor','CK_PaymentPlanInstallments_CurrencyCode','CK_PaymentPlanInstallments_Status','CK_PaymentPlanInstallments_SplitBankDeclaration') AND is_disabled=0) AS Checks,
                (SELECT COUNT(*) FROM dbo.Orders WHERE ActivePaymentPlanId IS NULL AND PaymentMode IS NULL) AS LegacyOrders;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(2, reader.GetInt32(0));
        Assert.Equal(3, reader.GetInt32(1));
        Assert.Equal(2, reader.GetInt32(2));
        Assert.Equal(5, reader.GetInt32(3));
        Assert.Equal(3, reader.GetInt32(4));
        Assert.Equal(13, reader.GetInt32(5));
        Assert.True(reader.GetInt32(6) > 0, "Legacy NULL payment-plan references must remain represented.");
    }

    private static async Task VerifyPaymentNotificationsSchemaAsync(AppDbContext db)
    {
        await using var command = db.Database.GetDbConnection().CreateCommand();
        command.CommandText = """
            SELECT
                (SELECT COUNT(*) FROM sys.tables WHERE schema_id=SCHEMA_ID('dbo') AND name='PaymentNotifications') AS NotificationTable,
                (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.PaymentNotifications') AND name='UX_PaymentNotifications_DeduplicationKey' AND is_unique=1) AS DeduplicationIndex,
                (SELECT COUNT(*) FROM sys.indexes WHERE object_id=OBJECT_ID('dbo.PaymentNotifications') AND name='IX_PaymentNotifications_Claim') AS ClaimIndex,
                (SELECT COUNT(*) FROM sys.foreign_keys WHERE name IN ('FK_PaymentNotifications_Orders_OrderId','FK_PaymentNotifications_PaymentPlans_PaymentPlanId_OrderId','FK_PaymentNotifications_PaymentPlanInstallments_InstallmentId','FK_PaymentNotifications_AspNetUsers_RequestedByUserId') AND is_disabled=0 AND delete_referential_action=0) AS ForeignKeys,
                (SELECT COUNT(*) FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID('dbo.PaymentNotifications') AND name IN ('CK_PaymentNotifications_AttemptCount','CK_PaymentNotifications_DeduplicationKey','CK_PaymentNotifications_RecipientEmail','CK_PaymentNotifications_Status','CK_PaymentNotifications_Type') AND is_disabled=0) AS Checks,
                (SELECT COUNT(*) FROM sys.check_constraints WHERE parent_object_id=OBJECT_ID('dbo.PaymentNotifications') AND name='CK_PaymentNotifications_Type' AND definition LIKE '%InstallmentReminder%') AS ReminderTypeAllowed,
                (SELECT COUNT(*) FROM dbo.PaymentNotifications WHERE Status NOT IN ('Pending','Processing','Sent','Failed','Canceled','DeadLetter')) AS InvalidStatuses;
            """;
        await using var reader = await command.ExecuteReaderAsync();
        Assert.True(await reader.ReadAsync());
        Assert.Equal(1, reader.GetInt32(0));
        Assert.Equal(1, reader.GetInt32(1));
        Assert.Equal(1, reader.GetInt32(2));
        Assert.Equal(4, reader.GetInt32(3));
        Assert.Equal(5, reader.GetInt32(4));
        Assert.Equal(1, reader.GetInt32(5));
        Assert.Equal(0, reader.GetInt32(6));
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
