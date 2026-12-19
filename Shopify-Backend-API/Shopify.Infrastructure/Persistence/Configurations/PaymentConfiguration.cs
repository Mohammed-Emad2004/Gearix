using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;

namespace Shopify.Infrastructure.Persistence.Configurations;

internal sealed class PaymentAttemptConfiguration : IEntityTypeConfiguration<PaymentAttempt>
{
    public void Configure(EntityTypeBuilder<PaymentAttempt> entity)
    {
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Provider).HasMaxLength(24).IsRequired();
        entity.Property(x => x.UserId).HasMaxLength(450).IsRequired();
        entity.Property(x => x.CurrencyCode).HasMaxLength(3).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(32).IsRequired();
        entity.Property(x => x.ClientIdempotencyKeyHash).HasMaxLength(64).IsRequired();
        entity.Property(x => x.RequestFingerprint).HasMaxLength(64).IsRequired();
        entity.Property(x => x.ProviderIdempotencyKey).HasMaxLength(96).IsRequired();
        entity.Property(x => x.ProviderCheckoutSessionReference).HasMaxLength(128);
        entity.Property(x => x.ProviderPaymentIntentReference).HasMaxLength(128);
        entity.Property(x => x.SafeFailureCategory).HasMaxLength(64);
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasOne(x => x.Order).WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
        entity.HasAlternateKey(x => new { x.Id, x.OrderId });
        entity.HasIndex(x => new { x.OrderId, x.ClientIdempotencyKeyHash }).IsUnique();
        entity.HasIndex(x => x.ProviderIdempotencyKey).IsUnique();
        entity.HasIndex(x => x.ProviderCheckoutSessionReference).IsUnique().HasFilter("[ProviderCheckoutSessionReference] IS NOT NULL");
        entity.HasIndex(x => x.ProviderPaymentIntentReference).IsUnique().HasFilter("[ProviderPaymentIntentReference] IS NOT NULL");
        entity.HasIndex(x => new { x.Status, x.NextReconciliationAtUtc });
        entity.HasIndex(x => x.PaymentPlanInstallmentId)
            .HasFilter("[PaymentPlanInstallmentId] IS NOT NULL AND [Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Unknown','NeedsReview')")
            .IsUnique().HasDatabaseName("UX_PaymentAttempts_ActivePerInstallment");
        entity.HasOne<PaymentPlanInstallment>().WithMany()
            .HasForeignKey(x => new { x.PaymentPlanInstallmentId, x.OrderId })
            .HasPrincipalKey(x => new { x.Id, x.OrderId }).OnDelete(DeleteBehavior.NoAction);
        entity.ToTable(t =>
        {
            t.HasCheckConstraint("CK_PaymentAttempts_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
            t.HasCheckConstraint("CK_PaymentAttempts_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
            t.HasCheckConstraint("CK_PaymentAttempts_Status", "[Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Failed','Canceled','Expired','Unknown','NeedsReview')");
        });
    }
}

internal sealed class PaymentPlanConfiguration : IEntityTypeConfiguration<PaymentPlan>
{
    public void Configure(EntityTypeBuilder<PaymentPlan> entity)
    {
        entity.ToTable("PaymentPlans", table =>
        {
            table.HasCheckConstraint("CK_PaymentPlans_PlanType", "[PlanType] IN ('SplitTwoCard','ScheduledSnpl')");
            table.HasCheckConstraint("CK_PaymentPlans_Status", "[Status] IN ('Active','Completed','Defaulted','Canceled','NeedsReview')");
            table.HasCheckConstraint("CK_PaymentPlans_TotalAmountMinor", "[TotalAmountMinor] > 0 AND [TotalAmountMinor] <= 99999999");
            table.HasCheckConstraint("CK_PaymentPlans_CurrencyCode", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
            table.HasCheckConstraint("CK_PaymentPlans_InstallmentCount", "[InstallmentCount] BETWEEN 2 AND 4 AND ([PlanType] <> 'SplitTwoCard' OR [InstallmentCount] = 2)");
            table.HasCheckConstraint("CK_PaymentPlans_IntervalDays", "[IntervalDays] IS NULL OR [IntervalDays] BETWEEN 1 AND 14");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.UserId).HasMaxLength(450).IsRequired();
        entity.Property(x => x.PlanType).HasMaxLength(24).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(24).IsRequired();
        entity.Property(x => x.CurrencyCode).HasColumnType("nchar(3)").IsRequired();
        entity.Property(x => x.CancellationReason).HasMaxLength(256);
        entity.Property(x => x.ExpiresAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CreatedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.UpdatedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CompletedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CanceledAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasAlternateKey(x => new { x.Id, x.OrderId }).HasName("AK_PaymentPlans_Id_OrderId");
        entity.HasOne<Order>().WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.NoAction);
        entity.HasIndex(x => x.OrderId)
            .HasFilter("[Status] IN ('Active','NeedsReview')").IsUnique()
            .HasDatabaseName("UX_PaymentPlans_OneActivePerOrder");
    }
}

internal sealed class PaymentPlanInstallmentConfiguration : IEntityTypeConfiguration<PaymentPlanInstallment>
{
    public void Configure(EntityTypeBuilder<PaymentPlanInstallment> entity)
    {
        entity.ToTable("PaymentPlanInstallments", table =>
        {
            table.HasCheckConstraint("CK_PaymentPlanInstallments_SequenceNumber", "[SequenceNumber] >= 1");
            table.HasCheckConstraint("CK_PaymentPlanInstallments_Kind", "[Kind] IN ('SplitLeg','DownPayment','ScheduledInstallment')");
            table.HasCheckConstraint("CK_PaymentPlanInstallments_PlannedAmountMinor", "[PlannedAmountMinor] > 0 AND [PlannedAmountMinor] <= 99999999");
            table.HasCheckConstraint("CK_PaymentPlanInstallments_CurrencyCode", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
            table.HasCheckConstraint("CK_PaymentPlanInstallments_Status", "[Status] IN ('Unpaid','Paid','Canceled','NeedsReview')");
            table.HasCheckConstraint("CK_PaymentPlanInstallments_SplitBankDeclaration", "[Kind] <> 'SplitLeg' OR ([DeclaredBankId] IS NOT NULL AND [DeclaredBankProductId] IS NOT NULL)");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Kind).HasMaxLength(24).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(24).IsRequired();
        entity.Property(x => x.CurrencyCode).HasColumnType("nchar(3)").IsRequired();
        entity.Property(x => x.LastFailureCode).HasMaxLength(64);
        entity.Property(x => x.DueAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.GraceEndsAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.PaidAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CanceledAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CreatedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.UpdatedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasAlternateKey(x => new { x.Id, x.OrderId }).HasName("AK_PaymentPlanInstallments_Id_OrderId");
        entity.HasOne<PaymentPlan>().WithMany(x => x.Installments)
            .HasForeignKey(x => new { x.PaymentPlanId, x.OrderId })
            .HasPrincipalKey(x => new { x.Id, x.OrderId }).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<PaymentTransaction>().WithMany()
            .HasForeignKey(x => x.SettledTransactionId).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<EgyptianBankDirectoryEntry>().WithMany()
            .HasForeignKey(x => x.DeclaredBankId).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<EgyptianBankCardProduct>().WithMany()
            .HasForeignKey(x => new { x.DeclaredBankProductId, x.DeclaredBankId })
            .HasPrincipalKey(x => new { x.Id, x.BankId }).OnDelete(DeleteBehavior.NoAction);
        entity.HasIndex(x => new { x.PaymentPlanId, x.SequenceNumber }).IsUnique()
            .HasDatabaseName("UX_PaymentPlanInstallments_Plan_Seq");
        entity.HasIndex(x => x.SettledTransactionId).IsUnique()
            .HasFilter("[SettledTransactionId] IS NOT NULL").HasDatabaseName("UX_PaymentPlanInstallments_SettledTx");
        entity.HasIndex(x => new { x.Status, x.DueAtUtc }).HasDatabaseName("IX_PaymentPlanInstallments_Status_DueAtUtc");
        entity.HasIndex(x => new { x.PaymentPlanId, x.DeclaredBankId })
            .HasFilter("[Kind] = 'SplitLeg' AND [DeclaredBankId] IS NOT NULL").IsUnique()
            .HasDatabaseName("UX_PaymentPlanInstallments_Split_DifferentBanks");
    }
}

internal sealed class PaymentNotificationConfiguration : IEntityTypeConfiguration<PaymentNotification>
{
    public void Configure(EntityTypeBuilder<PaymentNotification> entity)
    {
        entity.ToTable("PaymentNotifications", table =>
        {
            table.HasCheckConstraint("CK_PaymentNotifications_Type",
                "[NotificationType] IN ('SnplScheduleCreated','InstallmentReminder','InstallmentDue','InstallmentOverdue','InstallmentPaidReceipt','PlanCanceled','AdminResentNotification')");
            table.HasCheckConstraint("CK_PaymentNotifications_Status",
                "[Status] IN ('Pending','Processing','Sent','Failed','Canceled','DeadLetter')");
            table.HasCheckConstraint("CK_PaymentNotifications_AttemptCount", "[AttemptCount] >= 0");
            table.HasCheckConstraint("CK_PaymentNotifications_RecipientEmail", "LEN(LTRIM(RTRIM([RecipientEmail]))) > 0");
            table.HasCheckConstraint("CK_PaymentNotifications_DeduplicationKey", "LEN(LTRIM(RTRIM([DeduplicationKey]))) > 0");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.RecipientEmail).HasMaxLength(256).IsRequired();
        entity.Property(x => x.NotificationType).HasMaxLength(40).IsRequired();
        entity.Property(x => x.DeduplicationKey).HasMaxLength(128).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(24).IsRequired();
        entity.Property(x => x.ProviderMessageId).HasMaxLength(128);
        entity.Property(x => x.SafeErrorCode).HasMaxLength(64);
        entity.Property(x => x.RequestedByUserId).HasMaxLength(450);
        entity.Property(x => x.ScheduledForUtc).HasColumnType("datetime2");
        entity.Property(x => x.NextAttemptAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.LeasedUntilUtc).HasColumnType("datetime2");
        entity.Property(x => x.SentAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.CreatedAtUtc).HasColumnType("datetime2");
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasOne<Order>().WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<PaymentPlan>().WithMany().HasForeignKey(x => new { x.PaymentPlanId, x.OrderId })
            .HasPrincipalKey(x => new { x.Id, x.OrderId }).OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<PaymentPlanInstallment>().WithMany().HasForeignKey(x => x.InstallmentId)
            .OnDelete(DeleteBehavior.NoAction);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.RequestedByUserId)
            .OnDelete(DeleteBehavior.NoAction);
        entity.HasIndex(x => x.DeduplicationKey).IsUnique()
            .HasDatabaseName("UX_PaymentNotifications_DeduplicationKey");
        entity.HasIndex(x => new { x.Status, x.ScheduledForUtc, x.NextAttemptAtUtc, x.LeasedUntilUtc })
            .HasDatabaseName("IX_PaymentNotifications_Claim");
        entity.HasIndex(x => new { x.PaymentPlanId, x.CreatedAtUtc })
            .HasDatabaseName("IX_PaymentNotifications_Plan_Created");
    }
}

internal sealed class PaymentTransactionConfiguration : IEntityTypeConfiguration<PaymentTransaction>
{
    public void Configure(EntityTypeBuilder<PaymentTransaction> entity)
    {
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Provider).HasMaxLength(24).IsRequired();
        entity.Property(x => x.ProviderTransactionReference).HasMaxLength(128).IsRequired();
        entity.Property(x => x.Type).HasMaxLength(16).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(16).IsRequired();
        entity.Property(x => x.CurrencyCode).HasMaxLength(3).IsRequired();
        entity.HasOne(x => x.Order).WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne(x => x.PaymentAttempt).WithMany(x => x.Transactions)
            .HasForeignKey(x => new { x.PaymentAttemptId, x.OrderId })
            .HasPrincipalKey(x => new { x.Id, x.OrderId }).OnDelete(DeleteBehavior.Restrict);
        entity.HasIndex(x => new { x.Provider, x.ProviderTransactionReference }).IsUnique();
        entity.HasIndex(x => new { x.OrderId, x.VerifiedAtUtc });
        entity.HasAlternateKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .HasName("AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode");
        entity.Property(x => x.ProviderChargeReference).HasMaxLength(128);
        entity.HasIndex(x => new { x.Provider, x.ProviderChargeReference, x.Type })
            .IsUnique().HasFilter("[ProviderChargeReference] IS NOT NULL AND [Type] = 'Charge'")
            .HasDatabaseName("UX_PaymentTransactions_Provider_ChargeReference_Charge");
        entity.HasOne<PaymentTransaction>().WithMany().HasForeignKey(x => x.RelatedTransactionId).OnDelete(DeleteBehavior.Restrict);
        entity.ToTable(t =>
        {
            t.HasCheckConstraint("CK_PaymentTransactions_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
            t.HasCheckConstraint("CK_PaymentTransactions_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
            t.HasCheckConstraint("CK_PaymentTransactions_Type", "[Type] IN ('Charge','Refund')");
            t.HasCheckConstraint("CK_PaymentTransactions_Status", "[Status] IN ('Succeeded','Failed')");
        });
    }
}

internal sealed class PaymentWebhookEventConfiguration : IEntityTypeConfiguration<PaymentWebhookEvent>
{
    public void Configure(EntityTypeBuilder<PaymentWebhookEvent> entity)
    {
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Provider).HasMaxLength(24).IsRequired();
        entity.Property(x => x.ProviderEventId).HasMaxLength(128).IsRequired();
        entity.Property(x => x.EventType).HasMaxLength(96).IsRequired();
        entity.Property(x => x.ProviderObjectReference).HasMaxLength(128);
        entity.Property(x => x.VerifiedIntentReference).HasMaxLength(128);
        entity.Property(x => x.ProcessingStatus).HasMaxLength(24).IsRequired();
        entity.Property(x => x.SafeDiagnosticCode).HasMaxLength(64);
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasOne(x => x.PaymentAttempt).WithMany().HasForeignKey(x => x.PaymentAttemptId).OnDelete(DeleteBehavior.Restrict);
        entity.HasIndex(x => new { x.Provider, x.ProviderEventId }).IsUnique();
        entity.HasIndex(x => new { x.ProcessingStatus, x.NextAttemptAtUtc });
        entity.ToTable(t => t.HasCheckConstraint("CK_PaymentWebhookEvents_ProcessingStatus", "[ProcessingStatus] IN ('Received','Processing','Processed','Retry','NeedsReview')"));
    }
}
