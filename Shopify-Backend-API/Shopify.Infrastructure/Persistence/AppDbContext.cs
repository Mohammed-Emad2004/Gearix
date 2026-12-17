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
        public DbSet<EgyptianBankDirectoryEntry> EgyptianBankDirectory => Set<EgyptianBankDirectoryEntry>();
        public DbSet<EgyptianBankCardProduct> EgyptianBankCardProducts => Set<EgyptianBankCardProduct>();
        public DbSet<PaymentPlan> PaymentPlans => Set<PaymentPlan>();
        public DbSet<PaymentPlanInstallment> PaymentPlanInstallments => Set<PaymentPlanInstallment>();
        public DbSet<PaymentNotification> PaymentNotifications => Set<PaymentNotification>();


        protected override void OnModelCreating(ModelBuilder builder)
        {
            base.OnModelCreating(builder);

            var referenceVerifiedAt = new DateTime(2026, 12, 16, 0, 0, 0, DateTimeKind.Utc);
            builder.Entity<EgyptianBankDirectoryEntry>(entity =>
            {
                entity.ToTable("EgyptianBankDirectory");
                entity.HasKey(x => x.Id);
                entity.Property(x => x.BankCode).HasMaxLength(16).IsRequired();
                entity.Property(x => x.BankNameArabic).HasMaxLength(120).IsRequired();
                entity.Property(x => x.BankNameEnglish).HasMaxLength(120).IsRequired();
                entity.Property(x => x.OfficialWebsiteUrl).HasMaxLength(300).IsRequired();
                entity.Property(x => x.LastVerifiedAtUtc).HasColumnType("datetime2");
                entity.HasIndex(x => x.BankCode).IsUnique().HasDatabaseName("UX_EgyptianBankDirectory_BankCode");
                entity.HasMany(x => x.CardProducts).WithOne(x => x.Bank).HasForeignKey(x => x.BankId)
                    .OnDelete(DeleteBehavior.Restrict);
                entity.HasData(
                    new EgyptianBankDirectoryEntry { Id = 1, BankCode = "NBE", BankNameArabic = "البنك الأهلي المصري", BankNameEnglish = "National Bank of Egypt", OfficialWebsiteUrl = "https://www.nbe.com.eg/", IsActive = true, DisplayOrder = 10, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 2, BankCode = "BM", BankNameArabic = "بنك مصر", BankNameEnglish = "Banque Misr", OfficialWebsiteUrl = "https://www.banquemisr.com/", IsActive = true, DisplayOrder = 20, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 3, BankCode = "CIB", BankNameArabic = "البنك التجاري الدولي - مصر", BankNameEnglish = "Commercial International Bank (CIB)", OfficialWebsiteUrl = "https://www.cibeg.com/", IsActive = true, DisplayOrder = 30, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 4, BankCode = "QNB", BankNameArabic = "بنك قطر الوطني الأهلي - مصر", BankNameEnglish = "QNB Egypt (formerly QNB ALAHLI)", OfficialWebsiteUrl = "https://www.qnb.com.eg/", IsActive = true, DisplayOrder = 40, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 5, BankCode = "BDC", BankNameArabic = "بنك القاهرة", BankNameEnglish = "Banque du Caire", OfficialWebsiteUrl = "https://www.bdc.com.eg/", IsActive = true, DisplayOrder = 50, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 6, BankCode = "ALEX", BankNameArabic = "بنك الإسكندرية", BankNameEnglish = "ALEXBANK", OfficialWebsiteUrl = "https://www.alexbank.com/", IsActive = true, DisplayOrder = 60, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 7, BankCode = "AAIB", BankNameArabic = "البنك العربي الأفريقي الدولي", BankNameEnglish = "Arab African International Bank", OfficialWebsiteUrl = "https://aaib.com/", IsActive = true, DisplayOrder = 70, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 8, BankCode = "HSBC", BankNameArabic = "إتش إس بي سي مصر", BankNameEnglish = "HSBC Bank Egypt", OfficialWebsiteUrl = "https://www.hsbc.com.eg/", IsActive = true, DisplayOrder = 80, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 9, BankCode = "ADIB", BankNameArabic = "مصرف أبوظبي الإسلامي - مصر", BankNameEnglish = "Abu Dhabi Islamic Bank - Egypt", OfficialWebsiteUrl = "https://adib.eg/", IsActive = true, DisplayOrder = 90, LastVerifiedAtUtc = referenceVerifiedAt },
                    new EgyptianBankDirectoryEntry { Id = 10, BankCode = "FAB", BankNameArabic = "بنك أبوظبي الأول مصر", BankNameEnglish = "First Abu Dhabi Bank Misr (FABMISR)", OfficialWebsiteUrl = "https://www.fabmisr.com.eg/", IsActive = true, DisplayOrder = 100, LastVerifiedAtUtc = referenceVerifiedAt });
            });

            builder.Entity<EgyptianBankCardProduct>(entity =>
            {
                entity.ToTable("EgyptianBankCardProducts", table =>
                {
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_CardType", "[CardType] COLLATE Latin1_General_100_BIN2 IN (N'Credit',N'Debit',N'Prepaid')");
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_CardNetwork", "[CardNetwork] COLLATE Latin1_General_100_BIN2 IN (N'Visa',N'Mastercard',N'Meeza')");
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_CurrencyCode", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_LimitValues", "([PublishedMinimumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] >= 0) AND ([PublishedMaximumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] >= 0) AND ([PublishedMinimumLimitMinor] IS NULL OR [PublishedMaximumLimitMinor] IS NULL OR [PublishedMinimumLimitMinor] <= [PublishedMaximumLimitMinor])");
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_LimitsRequireSource", "(([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL) OR ([SourceUrl] IS NOT NULL AND LEN(LTRIM(RTRIM([SourceUrl]))) > 0 AND [LastVerifiedAtUtc] IS NOT NULL))");
                    table.HasCheckConstraint("CK_EgyptianBankCardProducts_NonCreditHasNoCreditLimits", "([CardType] NOT IN (N'Debit',N'Prepaid') OR ([PublishedMinimumLimitMinor] IS NULL AND [PublishedMaximumLimitMinor] IS NULL))");
                });
                entity.HasKey(x => x.Id);
                entity.Property(x => x.CardProductNameEn).HasMaxLength(120).IsRequired();
                entity.Property(x => x.CardProductNameAr).HasMaxLength(120).IsRequired();
                entity.Property(x => x.CardType).HasMaxLength(24).IsRequired();
                entity.Property(x => x.CardNetwork).HasMaxLength(24).IsRequired();
                entity.Property(x => x.CurrencyCode).HasColumnType("nchar(3)").IsRequired();
                entity.Property(x => x.LimitNotes).HasMaxLength(300);
                entity.Property(x => x.SourceUrl).HasMaxLength(400);
                entity.Property(x => x.LastVerifiedAtUtc).HasColumnType("datetime2");
                entity.HasAlternateKey(x => new { x.Id, x.BankId }).HasName("AK_EgyptianBankCardProducts_Id_BankId");
                entity.HasIndex(x => new { x.BankId, x.CardType, x.CardProductNameEn, x.CardNetwork }).IsUnique()
                    .HasDatabaseName("UX_EgyptianBankCardProducts_Bank_Type_Name_Network");
                entity.HasOne(x => x.Bank).WithMany(x => x.CardProducts).HasForeignKey(x => x.BankId)
                    .OnDelete(DeleteBehavior.Restrict);
                entity.HasData(
                    new EgyptianBankCardProduct { Id = 1, BankId = 1, CardProductNameEn = "Visa Classic Credit Card", CardProductNameAr = "بطاقة فيزا الكلاسيكية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.nbe.com.eg/AssetsManager/15465a4f-afc3-4867-b021-1925a52631f8.pdf", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 2, BankId = 2, CardProductNameEn = "Classic Visa Credit Card", CardProductNameAr = "بطاقة فيزا الكلاسيكية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://banquemisr.com/en/Home/Pages/Banque-Misr-Visa-cards?sc_lang=en", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 3, BankId = 3, CardProductNameEn = "CIB SHARE Visa Credit Card", CardProductNameAr = "بطاقة CIB SHARE فيزا الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.cibeg.com/en/personal/cards/credit/cib-share", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 4, BankId = 4, CardProductNameEn = "Visa Signature Credit Card", CardProductNameAr = "بطاقة فيزا Signature الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://www.qnb.com.eg/sites/qnb/qnbegypt/page/en/ensignaturecreditcard.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 5, BankId = 5, CardProductNameEn = "Mastercard Titanium Credit Card", CardProductNameAr = "بطاقة ماستركارد تيتانيوم الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", PublishedMinimumLimitMinor = 1_000_000, PublishedMaximumLimitMinor = 4_999_900, CurrencyCode = "EGP", LimitNotes = "Official published credit-line range: EGP 10,000–49,999; not the customer's available credit.", SourceUrl = "https://www.bdc.com.eg/bdcwebsite/ar/personal/cards/credit-cards.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 6, BankId = 6, CardProductNameEn = "World Mastercard Credit Card", CardProductNameAr = "بطاقة وورلد ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", PublishedMinimumLimitMinor = 25_000_000, PublishedMaximumLimitMinor = 300_000_000, CurrencyCode = "EGP", LimitNotes = "Official published credit-line range: EGP 250,000–3,000,000; not the customer's available credit.", SourceUrl = "https://www.alexbank.com/en/retail/cards/world-credit-card.html", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 7, BankId = 7, CardProductNameEn = "Visa Gold Credit Card", CardProductNameAr = "بطاقة فيزا الذهبية الائتمانية", CardType = "Credit", CardNetwork = "Visa", CurrencyCode = "EGP", SourceUrl = "https://aaib.com/cards/credit-card/visa-gold", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 8, BankId = 8, CardProductNameEn = "Premier Mastercard Credit Card", CardProductNameAr = "بطاقة HSBC Premier ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://www.hsbc.com.eg/credit-cards/products/", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 9, BankId = 9, CardProductNameEn = "Classic Cash Back Card", CardProductNameAr = "بطاقة الكاش باك الكلاسيكية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://adib.eg/personal-banking/adib-cards", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true },
                    new EgyptianBankCardProduct { Id = 10, BankId = 10, CardProductNameEn = "World Elite Mastercard Credit Card", CardProductNameAr = "بطاقة وورلد إيليت ماستركارد الائتمانية", CardType = "Credit", CardNetwork = "Mastercard", CurrencyCode = "EGP", SourceUrl = "https://www.fabmisr.com.eg/en/personal-banking/credit-cards", LastVerifiedAtUtc = referenceVerifiedAt, IsActive = true });
            });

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
                entity.Property(order => order.Id).UseIdentityColumn();
                entity.Property(order => order.TotalAmount).HasPrecision(18, 2);
                entity.Property(order => order.SubtotalAmount).HasPrecision(18, 2);
                entity.Property(order => order.DiscountAmount).HasPrecision(18, 2);
                entity.Property(order => order.ShippingAmount).HasPrecision(18, 2);
                entity.Property(order => order.TaxAmount).HasPrecision(18, 2);
                entity.Property(order => order.CurrencyCode).HasMaxLength(3);
                entity.Property(order => order.PromotionCode).HasMaxLength(64);
                entity.Property(order => order.PaymentStatus).HasMaxLength(32);
                entity.Property(order => order.PaymentMode).HasMaxLength(24);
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
                entity.ToTable(t => t.HasCheckConstraint("CK_Orders_PaymentMode", "[PaymentMode] IS NULL OR [PaymentMode] IN ('Single','Split','Snpl')"));
                entity.HasOne<PaymentPlan>().WithMany()
                    .HasForeignKey(order => new { order.ActivePaymentPlanId, order.Id })
                    .HasPrincipalKey(plan => new { plan.Id, plan.OrderId })
                    .OnDelete(DeleteBehavior.NoAction);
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
            });

            builder.Entity<PaymentPlan>(entity =>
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
            });

            builder.Entity<PaymentPlanInstallment>(entity =>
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
            });

            builder.Entity<PaymentNotification>(entity =>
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
