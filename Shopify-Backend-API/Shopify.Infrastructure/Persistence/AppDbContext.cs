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
                entity.HasOne<PaymentTransaction>().WithMany().HasForeignKey(x => x.RelatedTransactionId).OnDelete(DeleteBehavior.Restrict);
                entity.ToTable(t =>
                {
                    t.HasCheckConstraint("CK_PaymentTransactions_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    t.HasCheckConstraint("CK_PaymentTransactions_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    t.HasCheckConstraint("CK_PaymentTransactions_Type", "[Type] IN ('Charge','Refund')");
                    t.HasCheckConstraint("CK_PaymentTransactions_Status", "[Status] IN ('Succeeded','Failed')");
                });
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
