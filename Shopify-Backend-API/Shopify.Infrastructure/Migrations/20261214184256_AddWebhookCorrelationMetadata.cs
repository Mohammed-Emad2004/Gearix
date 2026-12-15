using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddWebhookCorrelationMetadata : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "VerifiedIntentReference",
                table: "PaymentWebhookEvents",
                type: "nvarchar(128)",
                maxLength: 128,
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "VerifiedOrderId",
                table: "PaymentWebhookEvents",
                type: "int",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "VerifiedPaymentAttemptId",
                table: "PaymentWebhookEvents",
                type: "uniqueidentifier",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "VerifiedIntentReference",
                table: "PaymentWebhookEvents");

            migrationBuilder.DropColumn(
                name: "VerifiedOrderId",
                table: "PaymentWebhookEvents");

            migrationBuilder.DropColumn(
                name: "VerifiedPaymentAttemptId",
                table: "PaymentWebhookEvents");
        }
    }
}
