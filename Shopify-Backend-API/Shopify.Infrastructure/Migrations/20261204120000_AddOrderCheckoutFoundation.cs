using Microsoft.EntityFrameworkCore.Migrations;
using Shopify.Infrastructure.Persistence;
using Microsoft.EntityFrameworkCore.Infrastructure;

#nullable disable

namespace Shopify.Infrastructure.Migrations;

[DbContext(typeof(AppDbContext))]
[Migration("20261204120000_AddOrderCheckoutFoundation")]
public sealed partial class AddOrderCheckoutFoundation : Migration
{
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [Orders] WHERE DATALENGTH([Status]) > 64) THROW 51001, 'Cannot bound Orders.Status to nvarchar(32): an existing value exceeds 32 characters.', 1;");

        migrationBuilder.DropForeignKey(
            name: "FK_OrderItems_Products_ProductId",
            table: "OrderItems");

        migrationBuilder.AddColumn<string>(name: "CurrencyCode", table: "Orders", type: "nvarchar(3)", maxLength: 3, nullable: true);
        migrationBuilder.AddColumn<decimal>(name: "SubtotalAmount", table: "Orders", type: "decimal(18,2)", nullable: true);
        migrationBuilder.AddColumn<decimal>(name: "DiscountAmount", table: "Orders", type: "decimal(18,2)", nullable: true);
        migrationBuilder.AddColumn<decimal>(name: "ShippingAmount", table: "Orders", type: "decimal(18,2)", nullable: true);
        migrationBuilder.AddColumn<decimal>(name: "TaxAmount", table: "Orders", type: "decimal(18,2)", nullable: true);
        migrationBuilder.AddColumn<string>(name: "PromotionCode", table: "Orders", type: "nvarchar(64)", maxLength: 64, nullable: true);
        migrationBuilder.AddColumn<string>(name: "PaymentStatus", table: "Orders", type: "nvarchar(32)", maxLength: 32, nullable: true);
        migrationBuilder.AlterColumn<string>(name: "Status", table: "Orders", type: "nvarchar(32)", maxLength: 32, nullable: false, oldClrType: typeof(string), oldType: "nvarchar(max)");
        migrationBuilder.AddColumn<DateTime>(name: "InventoryReservationExpiresAt", table: "Orders", type: "datetime2", nullable: true);
        migrationBuilder.AddColumn<string>(name: "CustomerNameSnapshot", table: "Orders", type: "nvarchar(160)", maxLength: 160, nullable: true);
        migrationBuilder.AddColumn<string>(name: "CustomerEmailSnapshot", table: "Orders", type: "nvarchar(256)", maxLength: 256, nullable: true);
        migrationBuilder.AddColumn<string>(name: "CustomerPhoneSnapshot", table: "Orders", type: "nvarchar(40)", maxLength: 40, nullable: true);
        migrationBuilder.AddColumn<string>(name: "ShippingStreetSnapshot", table: "Orders", type: "nvarchar(240)", maxLength: 240, nullable: true);
        migrationBuilder.AddColumn<string>(name: "ShippingBuildingSnapshot", table: "Orders", type: "nvarchar(120)", maxLength: 120, nullable: true);
        migrationBuilder.AddColumn<string>(name: "ShippingCitySnapshot", table: "Orders", type: "nvarchar(120)", maxLength: 120, nullable: true);
        migrationBuilder.AddColumn<string>(name: "ShippingGovernorateSnapshot", table: "Orders", type: "nvarchar(120)", maxLength: 120, nullable: true);
        migrationBuilder.AddColumn<string>(name: "IdempotencyKey", table: "Orders", type: "nvarchar(64)", maxLength: 64, nullable: true);
        migrationBuilder.AddColumn<string>(name: "RequestFingerprint", table: "Orders", type: "nvarchar(64)", maxLength: 64, nullable: true);
        migrationBuilder.AddColumn<byte[]>(name: "RowVersion", table: "Orders", type: "rowversion", rowVersion: true, nullable: false);
        migrationBuilder.AddColumn<string>(name: "ProductNameSnapshot", table: "OrderItems", type: "nvarchar(200)", maxLength: 200, nullable: true);

        migrationBuilder.CreateIndex(
            name: "IX_Orders_UserId_IdempotencyKey",
            table: "Orders",
            columns: new[] { "UserId", "IdempotencyKey" },
            unique: true,
            filter: "[IdempotencyKey] IS NOT NULL");
        migrationBuilder.CreateIndex(
            name: "IX_Orders_Status_PaymentStatus_InventoryReservationExpiresAt",
            table: "Orders",
            columns: new[] { "Status", "PaymentStatus", "InventoryReservationExpiresAt" });

        migrationBuilder.AddForeignKey(
            name: "FK_OrderItems_Products_ProductId",
            table: "OrderItems",
            column: "ProductId",
            principalTable: "Products",
            principalColumn: "Id",
            onDelete: ReferentialAction.NoAction);
    }

    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [Orders] WHERE [CurrencyCode] IS NOT NULL OR [SubtotalAmount] IS NOT NULL OR [DiscountAmount] IS NOT NULL OR [ShippingAmount] IS NOT NULL OR [TaxAmount] IS NOT NULL OR [PromotionCode] IS NOT NULL OR [PaymentStatus] IS NOT NULL OR [InventoryReservationExpiresAt] IS NOT NULL OR [CustomerNameSnapshot] IS NOT NULL OR [CustomerEmailSnapshot] IS NOT NULL OR [CustomerPhoneSnapshot] IS NOT NULL OR [ShippingStreetSnapshot] IS NOT NULL OR [ShippingBuildingSnapshot] IS NOT NULL OR [ShippingCitySnapshot] IS NOT NULL OR [ShippingGovernorateSnapshot] IS NOT NULL OR [IdempotencyKey] IS NOT NULL OR [RequestFingerprint] IS NOT NULL) OR EXISTS (SELECT 1 FROM [OrderItems] WHERE [ProductNameSnapshot] IS NOT NULL) THROW 51000, 'Cannot roll back checkout foundation while Phase 7.2 data exists; preserve checkout and order history.', 1;");
        migrationBuilder.DropForeignKey(name: "FK_OrderItems_Products_ProductId", table: "OrderItems");
        migrationBuilder.DropIndex(name: "IX_Orders_UserId_IdempotencyKey", table: "Orders");
        migrationBuilder.DropIndex(name: "IX_Orders_Status_PaymentStatus_InventoryReservationExpiresAt", table: "Orders");
        migrationBuilder.AlterColumn<string>(name: "Status", table: "Orders", type: "nvarchar(max)", nullable: false, oldClrType: typeof(string), oldType: "nvarchar(32)", oldMaxLength: 32);
        migrationBuilder.DropColumn(name: "CurrencyCode", table: "Orders");
        migrationBuilder.DropColumn(name: "SubtotalAmount", table: "Orders");
        migrationBuilder.DropColumn(name: "DiscountAmount", table: "Orders");
        migrationBuilder.DropColumn(name: "ShippingAmount", table: "Orders");
        migrationBuilder.DropColumn(name: "TaxAmount", table: "Orders");
        migrationBuilder.DropColumn(name: "PromotionCode", table: "Orders");
        migrationBuilder.DropColumn(name: "PaymentStatus", table: "Orders");
        migrationBuilder.DropColumn(name: "InventoryReservationExpiresAt", table: "Orders");
        migrationBuilder.DropColumn(name: "CustomerNameSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "CustomerEmailSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "CustomerPhoneSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "ShippingStreetSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "ShippingBuildingSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "ShippingCitySnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "ShippingGovernorateSnapshot", table: "Orders");
        migrationBuilder.DropColumn(name: "IdempotencyKey", table: "Orders");
        migrationBuilder.DropColumn(name: "RequestFingerprint", table: "Orders");
        migrationBuilder.DropColumn(name: "RowVersion", table: "Orders");
        migrationBuilder.DropColumn(name: "ProductNameSnapshot", table: "OrderItems");
        migrationBuilder.AddForeignKey(
            name: "FK_OrderItems_Products_ProductId",
            table: "OrderItems",
            column: "ProductId",
            principalTable: "Products",
            principalColumn: "Id",
            onDelete: ReferentialAction.Cascade);
    }
}
