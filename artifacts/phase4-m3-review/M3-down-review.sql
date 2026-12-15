BEGIN TRANSACTION;
IF EXISTS (SELECT 1 FROM dbo.PaymentRefundRequests) OR EXISTS (SELECT 1 FROM dbo.PaymentRefundTransitions) OR EXISTS (SELECT 1 FROM dbo.ExternalProviderRefunds) OR EXISTS (SELECT 1 FROM dbo.PaymentTransactions WHERE ProviderChargeReference IS NOT NULL) THROW 51002, 'Refund foundation contains financial evidence and cannot be rolled back.', 1;

DROP TABLE [ExternalProviderRefunds];

DROP TABLE [PaymentRefundTransitions];

DROP TABLE [PaymentRefundRequests];

ALTER TABLE [PaymentTransactions] DROP CONSTRAINT [AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode];

DROP INDEX [UX_PaymentTransactions_Provider_ChargeReference_Charge] ON [PaymentTransactions];

DECLARE @var0 sysname;
SELECT @var0 = [d].[name]
FROM [sys].[default_constraints] [d]
INNER JOIN [sys].[columns] [c] ON [d].[parent_column_id] = [c].[column_id] AND [d].[parent_object_id] = [c].[object_id]
WHERE ([d].[parent_object_id] = OBJECT_ID(N'[PaymentTransactions]') AND [c].[name] = N'ProviderChargeReference');
IF @var0 IS NOT NULL EXEC(N'ALTER TABLE [PaymentTransactions] DROP CONSTRAINT [' + @var0 + '];');
ALTER TABLE [PaymentTransactions] DROP COLUMN [ProviderChargeReference];

DELETE FROM [__EFMigrationsHistory]
WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3';

COMMIT;
GO

