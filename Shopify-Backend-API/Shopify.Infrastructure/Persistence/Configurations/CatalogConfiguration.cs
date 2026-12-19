using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Identity;

namespace Shopify.Infrastructure.Persistence.Configurations;

internal sealed class CartConfiguration : IEntityTypeConfiguration<Cart>
{
    public void Configure(EntityTypeBuilder<Cart> entity)
    {
        entity.HasOne<ApplicationUser>()
            .WithMany()
            .HasForeignKey(cart => cart.UserId)
            .OnDelete(DeleteBehavior.Restrict);
    }
}

internal sealed class ProductConfiguration : IEntityTypeConfiguration<Product>
{
    public void Configure(EntityTypeBuilder<Product> entity)
    {
        entity.Property(product => product.Price).HasPrecision(18, 2);
    }
}

internal sealed class OrderConfiguration : IEntityTypeConfiguration<Order>
{
    public void Configure(EntityTypeBuilder<Order> entity)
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

        entity.HasOne<ApplicationUser>()
            .WithMany()
            .HasForeignKey(order => order.UserId)
            .OnDelete(DeleteBehavior.Restrict);
        entity.HasIndex(order => order.UserId);
        entity.HasIndex(order => new { order.UserId, order.IdempotencyKey })
            .IsUnique()
            .HasFilter("[IdempotencyKey] IS NOT NULL");
        entity.HasIndex(order => new { order.Status, order.PaymentStatus, order.InventoryReservationExpiresAt });
        entity.ToTable(t => t.HasCheckConstraint(
            "CK_Orders_PaymentMode",
            "[PaymentMode] IS NULL OR [PaymentMode] IN ('Single','Split','Snpl')"));
        entity.HasOne<PaymentPlan>()
            .WithMany()
            .HasForeignKey(order => new { order.ActivePaymentPlanId, order.Id })
            .HasPrincipalKey(plan => new { plan.Id, plan.OrderId })
            .OnDelete(DeleteBehavior.NoAction);
    }
}

internal sealed class OrderItemConfiguration : IEntityTypeConfiguration<OrderItem>
{
    public void Configure(EntityTypeBuilder<OrderItem> entity)
    {
        entity.Property(item => item.Unitprice).HasPrecision(18, 2);
        entity.Property(item => item.ProductNameSnapshot).HasMaxLength(200);
        entity.HasOne(item => item.Product)
            .WithMany()
            .HasForeignKey(item => item.ProductId)
            .OnDelete(DeleteBehavior.Restrict);
    }
}
