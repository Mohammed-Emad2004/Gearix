using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;

namespace Shopify.Infrastructure.Persistence.Configurations;

internal sealed class PaymentRefundRequestConfiguration : IEntityTypeConfiguration<PaymentRefundRequest>
{
    public void Configure(EntityTypeBuilder<PaymentRefundRequest> entity)
    {
        entity.ToTable("PaymentRefundRequests", t =>
        {
            t.HasCheckConstraint("CK_PaymentRefundRequests_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
            t.HasCheckConstraint("CK_PaymentRefundRequests_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
            t.HasCheckConstraint("CK_PaymentRefundRequests_Provider", "[Provider] = 'Stripe'");
            t.HasCheckConstraint("CK_PaymentRefundRequests_ReasonCategory", "[ReasonCategory] IN ('CustomerCancellation','DamagedOrDefective','WrongItemDelivered','FulfillmentShortage','OverchargeOrDuplicate','GoodwillAdjustment')");
            t.HasCheckConstraint("CK_PaymentRefundRequests_Status", "[Status] IN ('Reserved','Dispatching','Pending','Unknown','Succeeded','Failed','Canceled','NeedsReview')");
            t.HasCheckConstraint("CK_PaymentRefundRequests_ReasonDetail", "LEN(LTRIM(RTRIM([ReasonDetail]))) >= 10");
            t.HasCheckConstraint("CK_PaymentRefundRequests_VerifiedAmount", "[VerifiedCapturedAmountMinor] > 0 AND [VerifiedCapturedAmountMinor] <= 99999999 AND [AmountMinor] <= [VerifiedCapturedAmountMinor]");
            t.HasCheckConstraint("CK_PaymentRefundRequests_ProviderReferences", "[VerifiedPaymentIntentReference] LIKE 'pi[_]%' AND [VerifiedChargeReference] LIKE 'ch[_]%' AND ([ProviderRefundReference] IS NULL OR [ProviderRefundReference] LIKE 're[_]%')");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Provider).HasMaxLength(24).IsRequired();
        entity.Property(x => x.CurrencyCode).HasMaxLength(3).IsRequired();
        entity.Property(x => x.Status).HasMaxLength(24).IsRequired();
        entity.Property(x => x.SafeDiagnosticCode).HasMaxLength(64);
        entity.Property(x => x.RequestedByUserId).HasMaxLength(450).IsRequired();
        entity.Property(x => x.ApprovedByUserId).HasMaxLength(450);
        entity.Property(x => x.ReasonCategory).HasMaxLength(64).IsRequired();
        entity.Property(x => x.ReasonDetail).HasMaxLength(500).IsRequired();
        entity.Property(x => x.ClientIdempotencyKeyHash).HasMaxLength(64).IsRequired();
        entity.Property(x => x.RequestFingerprint).HasMaxLength(64).IsRequired();
        entity.Property(x => x.ProviderIdempotencyKey).HasMaxLength(96).IsRequired();
        entity.Property(x => x.VerifiedPaymentIntentReference).HasMaxLength(128).IsRequired();
        entity.Property(x => x.VerifiedChargeReference).HasMaxLength(128).IsRequired();
        entity.Property(x => x.ProviderRefundReference).HasMaxLength(128);
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasIndex(x => new { x.RequestedByUserId, x.ClientIdempotencyKeyHash }).IsUnique();
        entity.HasIndex(x => x.ProviderIdempotencyKey).IsUnique();
        entity.HasIndex(x => x.ProviderRefundReference).IsUnique().HasFilter("[ProviderRefundReference] IS NOT NULL");
        entity.HasIndex(x => x.ResultTransactionId).IsUnique().HasFilter("[ResultTransactionId] IS NOT NULL");
        entity.HasIndex(x => new { x.Status, x.NextCheckAtUtc });
        entity.HasOne<Order>().WithMany().HasForeignKey(x => x.OrderId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<PaymentAttempt>().WithMany().HasForeignKey(x => new { x.PaymentAttemptId, x.OrderId })
            .HasPrincipalKey(x => new { x.Id, x.OrderId }).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<PaymentTransaction>().WithMany().HasForeignKey(x => new { x.OriginalTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .HasPrincipalKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode }).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.RequestedByUserId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.ApprovedByUserId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<PaymentTransaction>().WithMany()
            .HasForeignKey(x => new { x.ResultTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .HasPrincipalKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class PaymentRefundTransitionConfiguration : IEntityTypeConfiguration<PaymentRefundTransition>
{
    public void Configure(EntityTypeBuilder<PaymentRefundTransition> entity)
    {
        entity.ToTable("PaymentRefundTransitions");
        entity.HasKey(x => x.Id);
        entity.Property(x => x.FromStatus).HasMaxLength(24);
        entity.Property(x => x.ToStatus).HasMaxLength(24).IsRequired();
        entity.Property(x => x.ActorType).HasMaxLength(32).IsRequired();
        entity.Property(x => x.ActorUserId).HasMaxLength(450);
        entity.Property(x => x.TriggerSource).HasMaxLength(32).IsRequired();
        entity.Property(x => x.SafeReasonCode).HasMaxLength(64).IsRequired();
        entity.Property(x => x.ReviewNote).HasMaxLength(500);
        entity.Property(x => x.CorrelationId).HasMaxLength(128).IsRequired();
        entity.Property(x => x.ProviderRefundReference).HasMaxLength(128);
        entity.HasIndex(x => new { x.RefundRequestId, x.SequenceNumber }).IsUnique();
        entity.HasOne<PaymentRefundRequest>().WithMany().HasForeignKey(x => x.RefundRequestId).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<ApplicationUser>().WithMany().HasForeignKey(x => x.ActorUserId).OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class ExternalProviderRefundConfiguration : IEntityTypeConfiguration<ExternalProviderRefund>
{
    public void Configure(EntityTypeBuilder<ExternalProviderRefund> entity)
    {
        entity.ToTable("ExternalProviderRefunds", t =>
        {
            t.HasCheckConstraint("CK_ExternalProviderRefunds_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_Provider", "[Provider] = 'Stripe'");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_ProviderReferences", "[ProviderChargeReference] LIKE 'ch[_]%' AND LEN([ProviderChargeReference]) > 3 AND [ProviderChargeReference] NOT LIKE '%[^A-Za-z0-9_]%' AND [ProviderRefundReference] LIKE 're[_]%' AND LEN([ProviderRefundReference]) > 3 AND [ProviderRefundReference] NOT LIKE '%[^A-Za-z0-9_]%' ");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_ProviderStatus", "[ProviderStatus] IN ('pending','requires_action','succeeded','failed','canceled','unknown')");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_ReconciliationStatus", "[ReconciliationStatus] IN ('NeedsReview','LedgerRecorded','LinkedToGearixRequest')");
            t.HasCheckConstraint("CK_ExternalProviderRefunds_Linkage", "([ReconciliationStatus] <> 'LedgerRecorded' OR ([LinkedTransactionId] IS NOT NULL AND [CountsAgainstCapacity] = 0)) AND ([LinkedTransactionId] IS NULL OR ([ReconciliationStatus] = 'LedgerRecorded' AND [CountsAgainstCapacity] = 0)) AND ([ReconciliationStatus] <> 'LinkedToGearixRequest' OR ([LinkedTransactionId] IS NULL AND [CountsAgainstCapacity] = 0))");
        });
        entity.HasKey(x => x.Id);
        entity.Property(x => x.Provider).HasMaxLength(24).IsRequired();
        entity.Property(x => x.ProviderChargeReference).HasMaxLength(128).IsRequired();
        entity.Property(x => x.ProviderRefundReference).HasMaxLength(128).IsRequired();
        entity.Property(x => x.CurrencyCode).HasMaxLength(3).IsRequired();
        entity.Property(x => x.ProviderStatus).HasMaxLength(32).IsRequired();
        entity.Property(x => x.ReconciliationStatus).HasMaxLength(24).IsRequired();
        entity.Property(x => x.RowVersion).IsRowVersion();
        entity.HasIndex(x => new { x.Provider, x.ProviderRefundReference }).IsUnique();
        entity.HasIndex(x => new { x.OriginalTransactionId, x.CountsAgainstCapacity });
        entity.HasOne<PaymentTransaction>().WithMany().HasForeignKey(x => new { x.OriginalTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .HasPrincipalKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode }).OnDelete(DeleteBehavior.Restrict);
        entity.HasOne<PaymentTransaction>().WithMany()
            .HasForeignKey(x => new { x.LinkedTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .HasPrincipalKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })
            .OnDelete(DeleteBehavior.Restrict);
    }
}
