using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddSecurePaymentFoundation : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "PaymentAttempts",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    UserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: false),
                    Provider = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    AmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nvarchar(3)", maxLength: 3, nullable: false),
                    Status = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    ClientIdempotencyKeyHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    RequestFingerprint = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ProviderIdempotencyKey = table.Column<string>(type: "nvarchar(96)", maxLength: 96, nullable: false),
                    ProviderCheckoutSessionReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    ProviderPaymentIntentReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UpdatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    LastReconciliationAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    NextReconciliationAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    ReconciliationAttempts = table.Column<int>(type: "int", nullable: false),
                    SafeFailureCategory = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: true),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentAttempts", x => x.Id);
                    table.UniqueConstraint("AK_PaymentAttempts_Id_OrderId", x => new { x.Id, x.OrderId });
                    table.CheckConstraint("CK_PaymentAttempts_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    table.CheckConstraint("CK_PaymentAttempts_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    table.CheckConstraint("CK_PaymentAttempts_Status", "[Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Failed','Canceled','Expired','Unknown','NeedsReview')");
                    table.ForeignKey(
                        name: "FK_PaymentAttempts_AspNetUsers_UserId",
                        column: x => x.UserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentAttempts_Orders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "Orders",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "PaymentTransactions",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    PaymentAttemptId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Provider = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    ProviderTransactionReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    Type = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    Status = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    AmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nvarchar(3)", maxLength: 3, nullable: false),
                    ProviderTransactionAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    VerifiedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    RelatedTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentTransactions", x => x.Id);
                    table.CheckConstraint("CK_PaymentTransactions_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    table.CheckConstraint("CK_PaymentTransactions_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    table.CheckConstraint("CK_PaymentTransactions_Status", "[Status] IN ('Succeeded','Failed')");
                    table.CheckConstraint("CK_PaymentTransactions_Type", "[Type] IN ('Charge','Refund')");
                    table.ForeignKey(
                        name: "FK_PaymentTransactions_Orders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "Orders",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentTransactions_PaymentAttempts_PaymentAttemptId_OrderId",
                        columns: x => new { x.PaymentAttemptId, x.OrderId },
                        principalTable: "PaymentAttempts",
                        principalColumns: new[] { "Id", "OrderId" },
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentTransactions_PaymentTransactions_RelatedTransactionId",
                        column: x => x.RelatedTransactionId,
                        principalTable: "PaymentTransactions",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "PaymentWebhookEvents",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Provider = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    ProviderEventId = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    EventType = table.Column<string>(type: "nvarchar(96)", maxLength: 96, nullable: false),
                    ProviderObjectReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    PaymentAttemptId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    ReceivedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    ProcessedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    NextAttemptAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    ProcessingAttempts = table.Column<int>(type: "int", nullable: false),
                    ProcessingStatus = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    SafeDiagnosticCode = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: true),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentWebhookEvents", x => x.Id);
                    table.CheckConstraint("CK_PaymentWebhookEvents_ProcessingStatus", "[ProcessingStatus] IN ('Received','Processing','Processed','Retry','NeedsReview')");
                    table.ForeignKey(
                        name: "FK_PaymentWebhookEvents_PaymentAttempts_PaymentAttemptId",
                        column: x => x.PaymentAttemptId,
                        principalTable: "PaymentAttempts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_OrderId_ClientIdempotencyKeyHash",
                table: "PaymentAttempts",
                columns: new[] { "OrderId", "ClientIdempotencyKeyHash" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_ProviderCheckoutSessionReference",
                table: "PaymentAttempts",
                column: "ProviderCheckoutSessionReference",
                unique: true,
                filter: "[ProviderCheckoutSessionReference] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_ProviderIdempotencyKey",
                table: "PaymentAttempts",
                column: "ProviderIdempotencyKey",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_ProviderPaymentIntentReference",
                table: "PaymentAttempts",
                column: "ProviderPaymentIntentReference",
                unique: true,
                filter: "[ProviderPaymentIntentReference] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_Status_NextReconciliationAtUtc",
                table: "PaymentAttempts",
                columns: new[] { "Status", "NextReconciliationAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_UserId",
                table: "PaymentAttempts",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentTransactions_OrderId_VerifiedAtUtc",
                table: "PaymentTransactions",
                columns: new[] { "OrderId", "VerifiedAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentTransactions_PaymentAttemptId_OrderId",
                table: "PaymentTransactions",
                columns: new[] { "PaymentAttemptId", "OrderId" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentTransactions_Provider_ProviderTransactionReference",
                table: "PaymentTransactions",
                columns: new[] { "Provider", "ProviderTransactionReference" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentTransactions_RelatedTransactionId",
                table: "PaymentTransactions",
                column: "RelatedTransactionId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentWebhookEvents_PaymentAttemptId",
                table: "PaymentWebhookEvents",
                column: "PaymentAttemptId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentWebhookEvents_ProcessingStatus_NextAttemptAtUtc",
                table: "PaymentWebhookEvents",
                columns: new[] { "ProcessingStatus", "NextAttemptAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentWebhookEvents_Provider_ProviderEventId",
                table: "PaymentWebhookEvents",
                columns: new[] { "Provider", "ProviderEventId" },
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [PaymentTransactions]) OR EXISTS (SELECT 1 FROM [PaymentWebhookEvents]) OR EXISTS (SELECT 1 FROM [PaymentAttempts]) THROW 51001, 'Cannot roll back secure payment foundation while payment attempts, verified transactions, or webhook records exist.', 1;");

            migrationBuilder.DropTable(
                name: "PaymentTransactions");

            migrationBuilder.DropTable(
                name: "PaymentWebhookEvents");

            migrationBuilder.DropTable(
                name: "PaymentAttempts");
        }
    }
}
