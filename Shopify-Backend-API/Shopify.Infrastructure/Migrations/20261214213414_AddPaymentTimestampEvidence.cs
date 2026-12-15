using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddPaymentTimestampEvidence : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTime>(
                name: "ProviderCollectedAtUtc",
                table: "PaymentTransactions",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "ProviderCreatedAtUtc",
                table: "PaymentTransactions",
                type: "datetime2",
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "ProviderCollectedAtUtc",
                table: "PaymentTransactions");

            migrationBuilder.DropColumn(
                name: "ProviderCreatedAtUtc",
                table: "PaymentTransactions");
        }
    }
}
