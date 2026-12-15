using Microsoft.AspNetCore.Identity.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Infrastructure.Persistence
{
    public class AppDbContext: IdentityDbContext<ApplicationUser>
    {

        public AppDbContext(DbContextOptions<AppDbContext>options):base(options)
        {
         
            
        }
        public DbSet<Product> Products => Set<Product>();
        public DbSet<Category> Categories => Set<Category>();
        public DbSet<Cart> Carts => Set<Cart>();
        public DbSet<CartItem> CartItems => Set<CartItem>();
        public DbSet<Order> Orders => Set<Order>();
        public DbSet<OrderItem> OrderItems => Set<OrderItem>();
        public DbSet<PaymentAttempt> PaymentAttempts => Set<PaymentAttempt>();
        public DbSet<PaymentTransaction> PaymentTransactions => Set<PaymentTransaction>();
        public DbSet<PaymentWebhookEvent> PaymentWebhookEvents => Set<PaymentWebhookEvent>();
        public DbSet<PaymentRefundRequest> PaymentRefundRequests => Set<PaymentRefundRequest>();
        public DbSet<PaymentRefundTransition> PaymentRefundTransitions => Set<PaymentRefundTransition>();
        public DbSet<ExternalProviderRefund> ExternalProviderRefunds => Set<ExternalProviderRefund>();


        protected override void OnModelCreating(ModelBuilder builder)
        {
            base.OnModelCreating(builder);

            builder.Entity<Cart>()
                .HasOne<ApplicationUser>()
                .WithMany()
                .HasForeignKey(cart => cart.UserId)
                .OnDelete(DeleteBehavior.Restrict);

            builder.Entity<Order>()
                .HasOne<ApplicationUser>()
                .WithMany()
                .HasForeignKey(order => order.UserId)
                .OnDelete(DeleteBehavior.Restrict);

            builder.Entity<Order>(entity =>
            {
                entity.Property(order => order.TotalAmount).HasPrecision(18, 2);
                entity.Property(order => order.SubtotalAmount).HasPrecision(18, 2);
                entity.Property(order => order.DiscountAmount).HasPrecision(18, 2);
                entity.Property(order => order.ShippingAmount).HasPrecision(18, 2);
                entity.Property(order => order.TaxAmount).HasPrecision(18, 2);
                entity.Property(order => order.CurrencyCode).HasMaxLength(3);
                entity.Property(order => order.PromotionCode).HasMaxLength(64);
                entity.Property(order => order.PaymentStatus).HasMaxLength(32);
                entity.Property(order => order.Status).HasMaxLength(32);
                entity.Property(order => order.CustomerNameSnapshot).HasMaxLength(160);
                entity.Property(order => order.CustomerEmailSnapshot).HasMaxLength(256);
                entity.Property(order => order.CustomerPhoneSnapshot).HasMaxLength(40);
                entity.Property(order => order.ShippingStreetSnapshot).HasMaxLength(240);
                entity.Property(order => order.ShippingBuildingSnapshot).HasMaxLength(120);
                entity.Property(order => order.ShippingCitySnapshot).HasMaxLength(120);
                entity.Property(order => order.ShippingGovernorateSnapshot).HasMaxLength(120);
                entity.Property(order => order.IdempotencyKey).HasMaxLength(64);
                entity.Property(order => order.RequestFingerprint).HasMaxLength(64);
                entity.Property(order => order.RowVersion).IsRowVersion();
                entity.HasIndex(order => order.UserId);
                entity.HasIndex(order => new { order.UserId, order.IdempotencyKey })
                    .IsUnique().HasFilter("[IdempotencyKey] IS NOT NULL");
                entity.HasIndex(order => new { order.Status, order.PaymentStatus, order.InventoryReservationExpiresAt });
            });

            builder.Entity<OrderItem>(entity =>
            {
                entity.Property(item => item.Unitprice).HasPrecision(18, 2);
                entity.Property(item => item.ProductNameSnapshot).HasMaxLength(200);
                entity.HasOne(item => item.Product)
                    .WithMany()
                    .HasForeignKey(item => item.ProductId)
                    .OnDelete(DeleteBehavior.Restrict);
            });

            builder.Entity<Product>().Property(product => product.Price).HasPrecision(18, 2);

            builder.Entity<PaymentAttempt>(entity =>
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
                entity.ToTable(t =>
                {
                    t.HasCheckConstraint("CK_PaymentAttempts_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    t.HasCheckConstraint("CK_PaymentAttempts_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    t.HasCheckConstraint("CK_PaymentAttempts_Status", "[Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Failed','Canceled','Expired','Unknown','NeedsReview')");
                });
            });

            builder.Entity<PaymentTransaction>(entity =>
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
            });

            builder.Entity<PaymentRefundRequest>(entity =>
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
            });

            builder.Entity<PaymentRefundTransition>(entity =>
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
            });

            builder.Entity<ExternalProviderRefund>(entity =>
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
            });

            builder.Entity<PaymentWebhookEvent>(entity =>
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
            });
        }
    }
}
