SET ANSI_NULLS ON;
SET ANSI_PADDING ON;
SET ANSI_WARNINGS ON;
SET ARITHABORT ON;
SET CONCAT_NULL_YIELDS_NULL ON;
SET QUOTED_IDENTIFIER ON;
SET NUMERIC_ROUNDABORT OFF;
SET XACT_ABORT ON;

IF DB_NAME() <> N'GearixCheckoutIntegrationTest'
    THROW 51020, 'Wrong database. STOP.', 1;
GO
BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    ALTER TABLE [PaymentTransactions] ADD [ProviderChargeReference] nvarchar(128) NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    ALTER TABLE [PaymentTransactions] ADD CONSTRAINT [AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode] UNIQUE ([Id], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE TABLE [ExternalProviderRefunds] (
        [Id] uniqueidentifier NOT NULL,
        [OriginalTransactionId] uniqueidentifier NOT NULL,
        [OrderId] int NOT NULL,
        [PaymentAttemptId] uniqueidentifier NOT NULL,
        [Provider] nvarchar(24) NOT NULL,
        [ProviderChargeReference] nvarchar(128) NOT NULL,
        [ProviderRefundReference] nvarchar(128) NOT NULL,
        [AmountMinor] bigint NOT NULL,
        [CurrencyCode] nvarchar(3) NOT NULL,
        [ProviderStatus] nvarchar(32) NOT NULL,
        [CountsAgainstCapacity] bit NOT NULL,
        [ReconciliationStatus] nvarchar(24) NOT NULL,
        [LinkedTransactionId] uniqueidentifier NULL,
        [DiscoveredAtUtc] datetime2 NOT NULL,
        [UpdatedAtUtc] datetime2 NOT NULL,
        [RowVersion] rowversion NOT NULL,
        CONSTRAINT [PK_ExternalProviderRefunds] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_ExternalProviderRefunds_AmountMinor] CHECK ([AmountMinor] > 0 AND [AmountMinor] <= 99999999),
        CONSTRAINT [CK_ExternalProviderRefunds_CurrencyCode] CHECK ([CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'),
        CONSTRAINT [CK_ExternalProviderRefunds_Provider] CHECK ([Provider] = 'Stripe'),
        CONSTRAINT [CK_ExternalProviderRefunds_ProviderReferences] CHECK ([ProviderChargeReference] LIKE 'ch[_]%' AND LEN([ProviderChargeReference]) > 3 AND [ProviderChargeReference] NOT LIKE '%[^A-Za-z0-9_]%' AND [ProviderRefundReference] LIKE 're[_]%' AND LEN([ProviderRefundReference]) > 3 AND [ProviderRefundReference] NOT LIKE '%[^A-Za-z0-9_]%' ),
        CONSTRAINT [CK_ExternalProviderRefunds_ProviderStatus] CHECK ([ProviderStatus] IN ('pending','requires_action','succeeded','failed','canceled','unknown')),
        CONSTRAINT [CK_ExternalProviderRefunds_ReconciliationStatus] CHECK ([ReconciliationStatus] IN ('NeedsReview','LedgerRecorded','LinkedToGearixRequest')),
        CONSTRAINT [CK_ExternalProviderRefunds_Linkage] CHECK (([ReconciliationStatus] <> 'LedgerRecorded' OR ([LinkedTransactionId] IS NOT NULL AND [CountsAgainstCapacity] = 0)) AND ([LinkedTransactionId] IS NULL OR ([ReconciliationStatus] = 'LedgerRecorded' AND [CountsAgainstCapacity] = 0)) AND ([ReconciliationStatus] <> 'LinkedToGearixRequest' OR ([LinkedTransactionId] IS NULL AND [CountsAgainstCapacity] = 0))),
        CONSTRAINT [FK_ExternalProviderRefunds_PaymentTransactions_LinkedTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] FOREIGN KEY ([LinkedTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) REFERENCES [PaymentTransactions] ([Id], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) ON DELETE NO ACTION,
        CONSTRAINT [FK_ExternalProviderRefunds_PaymentTransactions_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] FOREIGN KEY ([OriginalTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) REFERENCES [PaymentTransactions] ([Id], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE TABLE [PaymentRefundRequests] (
        [Id] uniqueidentifier NOT NULL,
        [OrderId] int NOT NULL,
        [PaymentAttemptId] uniqueidentifier NOT NULL,
        [OriginalTransactionId] uniqueidentifier NOT NULL,
        [Provider] nvarchar(24) NOT NULL,
        [AmountMinor] bigint NOT NULL,
        [CurrencyCode] nvarchar(3) NOT NULL,
        [Status] nvarchar(24) NOT NULL,
        [SafeDiagnosticCode] nvarchar(64) NULL,
        [RequestedByUserId] nvarchar(450) NOT NULL,
        [ApprovedByUserId] nvarchar(450) NULL,
        [ReasonCategory] nvarchar(64) NOT NULL,
        [ReasonDetail] nvarchar(500) NOT NULL,
        [ClientIdempotencyKeyHash] nvarchar(64) NOT NULL,
        [RequestFingerprint] nvarchar(64) NOT NULL,
        [ProviderIdempotencyKey] nvarchar(96) NOT NULL,
        [DispatchDeadlineUtc] datetime2 NOT NULL,
        [VerifiedPaymentIntentReference] nvarchar(128) NOT NULL,
        [VerifiedChargeReference] nvarchar(128) NOT NULL,
        [VerifiedCapturedAmountMinor] bigint NOT NULL,
        [ProviderRefundReference] nvarchar(128) NULL,
        [ResultTransactionId] uniqueidentifier NULL,
        [CreatedAtUtc] datetime2 NOT NULL,
        [UpdatedAtUtc] datetime2 NOT NULL,
        [LastCheckedAtUtc] datetime2 NULL,
        [NextCheckAtUtc] datetime2 NULL,
        [CheckAttempts] int NOT NULL,
        [ResolvedAtUtc] datetime2 NULL,
        [RowVersion] rowversion NOT NULL,
        CONSTRAINT [PK_PaymentRefundRequests] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_PaymentRefundRequests_AmountMinor] CHECK ([AmountMinor] > 0 AND [AmountMinor] <= 99999999),
        CONSTRAINT [CK_PaymentRefundRequests_CurrencyCode] CHECK ([CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'),
        CONSTRAINT [CK_PaymentRefundRequests_Provider] CHECK ([Provider] = 'Stripe'),
        CONSTRAINT [CK_PaymentRefundRequests_ProviderReferences] CHECK ([VerifiedPaymentIntentReference] LIKE 'pi[_]%' AND [VerifiedChargeReference] LIKE 'ch[_]%' AND ([ProviderRefundReference] IS NULL OR [ProviderRefundReference] LIKE 're[_]%')),
        CONSTRAINT [CK_PaymentRefundRequests_ReasonCategory] CHECK ([ReasonCategory] IN ('CustomerCancellation','DamagedOrDefective','WrongItemDelivered','FulfillmentShortage','OverchargeOrDuplicate','GoodwillAdjustment')),
        CONSTRAINT [CK_PaymentRefundRequests_ReasonDetail] CHECK (LEN(LTRIM(RTRIM([ReasonDetail]))) >= 10),
        CONSTRAINT [CK_PaymentRefundRequests_Status] CHECK ([Status] IN ('Reserved','Dispatching','Pending','Unknown','Succeeded','Failed','Canceled','NeedsReview')),
        CONSTRAINT [CK_PaymentRefundRequests_VerifiedAmount] CHECK ([VerifiedCapturedAmountMinor] > 0 AND [VerifiedCapturedAmountMinor] <= 99999999 AND [AmountMinor] <= [VerifiedCapturedAmountMinor]),
        CONSTRAINT [FK_PaymentRefundRequests_AspNetUsers_ApprovedByUserId] FOREIGN KEY ([ApprovedByUserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundRequests_AspNetUsers_RequestedByUserId] FOREIGN KEY ([RequestedByUserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundRequests_Orders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [Orders] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundRequests_PaymentAttempts_PaymentAttemptId_OrderId] FOREIGN KEY ([PaymentAttemptId], [OrderId]) REFERENCES [PaymentAttempts] ([Id], [OrderId]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundRequests_PaymentTransactions_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] FOREIGN KEY ([OriginalTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) REFERENCES [PaymentTransactions] ([Id], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundRequests_PaymentTransactions_ResultTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] FOREIGN KEY ([ResultTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) REFERENCES [PaymentTransactions] ([Id], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE TABLE [PaymentRefundTransitions] (
        [Id] uniqueidentifier NOT NULL,
        [RefundRequestId] uniqueidentifier NOT NULL,
        [SequenceNumber] int NOT NULL,
        [FromStatus] nvarchar(24) NULL,
        [ToStatus] nvarchar(24) NOT NULL,
        [ActorType] nvarchar(32) NOT NULL,
        [ActorUserId] nvarchar(450) NULL,
        [TriggerSource] nvarchar(32) NOT NULL,
        [SafeReasonCode] nvarchar(64) NOT NULL,
        [ReviewNote] nvarchar(500) NULL,
        [CorrelationId] nvarchar(128) NOT NULL,
        [ProviderRefundReference] nvarchar(128) NULL,
        [CreatedAtUtc] datetime2 NOT NULL,
        CONSTRAINT [PK_PaymentRefundTransitions] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_PaymentRefundTransitions_AspNetUsers_ActorUserId] FOREIGN KEY ([ActorUserId]) REFERENCES [AspNetUsers] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PaymentRefundTransitions_PaymentRefundRequests_RefundRequestId] FOREIGN KEY ([RefundRequestId]) REFERENCES [PaymentRefundRequests] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [UX_PaymentTransactions_Provider_ChargeReference_Charge] ON [PaymentTransactions] ([Provider], [ProviderChargeReference], [Type]) WHERE [ProviderChargeReference] IS NOT NULL AND [Type] = ''Charge''');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_ExternalProviderRefunds_LinkedTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] ON [ExternalProviderRefunds] ([LinkedTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_ExternalProviderRefunds_OriginalTransactionId_CountsAgainstCapacity] ON [ExternalProviderRefunds] ([OriginalTransactionId], [CountsAgainstCapacity]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_ExternalProviderRefunds_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] ON [ExternalProviderRefunds] ([OriginalTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE UNIQUE INDEX [IX_ExternalProviderRefunds_Provider_ProviderRefundReference] ON [ExternalProviderRefunds] ([Provider], [ProviderRefundReference]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_ApprovedByUserId] ON [PaymentRefundRequests] ([ApprovedByUserId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_OrderId] ON [PaymentRefundRequests] ([OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] ON [PaymentRefundRequests] ([OriginalTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_PaymentAttemptId_OrderId] ON [PaymentRefundRequests] ([PaymentAttemptId], [OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE UNIQUE INDEX [IX_PaymentRefundRequests_ProviderIdempotencyKey] ON [PaymentRefundRequests] ([ProviderIdempotencyKey]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_PaymentRefundRequests_ProviderRefundReference] ON [PaymentRefundRequests] ([ProviderRefundReference]) WHERE [ProviderRefundReference] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE UNIQUE INDEX [IX_PaymentRefundRequests_RequestedByUserId_ClientIdempotencyKeyHash] ON [PaymentRefundRequests] ([RequestedByUserId], [ClientIdempotencyKeyHash]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_PaymentRefundRequests_ResultTransactionId] ON [PaymentRefundRequests] ([ResultTransactionId]) WHERE [ResultTransactionId] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_ResultTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode] ON [PaymentRefundRequests] ([ResultTransactionId], [OrderId], [PaymentAttemptId], [Provider], [CurrencyCode]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundRequests_Status_NextCheckAtUtc] ON [PaymentRefundRequests] ([Status], [NextCheckAtUtc]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE INDEX [IX_PaymentRefundTransitions_ActorUserId] ON [PaymentRefundTransitions] ([ActorUserId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    CREATE UNIQUE INDEX [IX_PaymentRefundTransitions_RefundRequestId_SequenceNumber] ON [PaymentRefundTransitions] ([RefundRequestId], [SequenceNumber]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261215065536_AddRefundFoundationM3'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261215065536_AddRefundFoundationM3', N'9.0.0');
END;

COMMIT;
GO

