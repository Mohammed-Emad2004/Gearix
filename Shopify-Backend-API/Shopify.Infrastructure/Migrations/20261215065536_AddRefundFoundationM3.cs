using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddRefundFoundationM3 : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "ProviderChargeReference",
                table: "PaymentTransactions",
                type: "nvarchar(128)",
                maxLength: 128,
                nullable: true);

            migrationBuilder.AddUniqueConstraint(
                name: "AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "PaymentTransactions",
                columns: new[] { "Id", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" });

            migrationBuilder.CreateTable(
                name: "ExternalProviderRefunds",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OriginalTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    PaymentAttemptId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Provider = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    ProviderChargeReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    ProviderRefundReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    AmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nvarchar(3)", maxLength: 3, nullable: false),
                    ProviderStatus = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    CountsAgainstCapacity = table.Column<bool>(type: "bit", nullable: false),
                    ReconciliationStatus = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    LinkedTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    DiscoveredAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UpdatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ExternalProviderRefunds", x => x.Id);
                    table.CheckConstraint("CK_ExternalProviderRefunds_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    table.CheckConstraint("CK_ExternalProviderRefunds_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    table.CheckConstraint("CK_ExternalProviderRefunds_Provider", "[Provider] = 'Stripe'");
                    table.CheckConstraint("CK_ExternalProviderRefunds_ProviderReferences", "[ProviderChargeReference] LIKE 'ch[_]%' AND LEN([ProviderChargeReference]) > 3 AND [ProviderChargeReference] NOT LIKE '%[^A-Za-z0-9_]%' AND [ProviderRefundReference] LIKE 're[_]%' AND LEN([ProviderRefundReference]) > 3 AND [ProviderRefundReference] NOT LIKE '%[^A-Za-z0-9_]%' ");
                    table.CheckConstraint("CK_ExternalProviderRefunds_ProviderStatus", "[ProviderStatus] IN ('pending','requires_action','succeeded','failed','canceled','unknown')");
                    table.CheckConstraint("CK_ExternalProviderRefunds_ReconciliationStatus", "[ReconciliationStatus] IN ('NeedsReview','LedgerRecorded','LinkedToGearixRequest')");
                    table.CheckConstraint("CK_ExternalProviderRefunds_Linkage", "([ReconciliationStatus] <> 'LedgerRecorded' OR ([LinkedTransactionId] IS NOT NULL AND [CountsAgainstCapacity] = 0)) AND ([LinkedTransactionId] IS NULL OR ([ReconciliationStatus] = 'LedgerRecorded' AND [CountsAgainstCapacity] = 0)) AND ([ReconciliationStatus] <> 'LinkedToGearixRequest' OR ([LinkedTransactionId] IS NULL AND [CountsAgainstCapacity] = 0))");
                    table.ForeignKey(
                        name: "FK_ExternalProviderRefunds_PaymentTransactions_LinkedTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                        columns: x => new { x.LinkedTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode },
                        principalTable: "PaymentTransactions",
                        principalColumns: new[] { "Id", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" },
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ExternalProviderRefunds_PaymentTransactions_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                        columns: x => new { x.OriginalTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode },
                        principalTable: "PaymentTransactions",
                        principalColumns: new[] { "Id", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" },
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "PaymentRefundRequests",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    PaymentAttemptId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OriginalTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Provider = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    AmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nvarchar(3)", maxLength: 3, nullable: false),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    SafeDiagnosticCode = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: true),
                    RequestedByUserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: false),
                    ApprovedByUserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: true),
                    ReasonCategory = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ReasonDetail = table.Column<string>(type: "nvarchar(500)", maxLength: 500, nullable: false),
                    ClientIdempotencyKeyHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    RequestFingerprint = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ProviderIdempotencyKey = table.Column<string>(type: "nvarchar(96)", maxLength: 96, nullable: false),
                    DispatchDeadlineUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    VerifiedPaymentIntentReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    VerifiedChargeReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    VerifiedCapturedAmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    ProviderRefundReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    ResultTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UpdatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    LastCheckedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    NextCheckAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    CheckAttempts = table.Column<int>(type: "int", nullable: false),
                    ResolvedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentRefundRequests", x => x.Id);
                    table.CheckConstraint("CK_PaymentRefundRequests_AmountMinor", "[AmountMinor] > 0 AND [AmountMinor] <= 99999999");
                    table.CheckConstraint("CK_PaymentRefundRequests_CurrencyCode", "[CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%'");
                    table.CheckConstraint("CK_PaymentRefundRequests_Provider", "[Provider] = 'Stripe'");
                    table.CheckConstraint("CK_PaymentRefundRequests_ProviderReferences", "[VerifiedPaymentIntentReference] LIKE 'pi[_]%' AND [VerifiedChargeReference] LIKE 'ch[_]%' AND ([ProviderRefundReference] IS NULL OR [ProviderRefundReference] LIKE 're[_]%')");
                    table.CheckConstraint("CK_PaymentRefundRequests_ReasonCategory", "[ReasonCategory] IN ('CustomerCancellation','DamagedOrDefective','WrongItemDelivered','FulfillmentShortage','OverchargeOrDuplicate','GoodwillAdjustment')");
                    table.CheckConstraint("CK_PaymentRefundRequests_ReasonDetail", "LEN(LTRIM(RTRIM([ReasonDetail]))) >= 10");
                    table.CheckConstraint("CK_PaymentRefundRequests_Status", "[Status] IN ('Reserved','Dispatching','Pending','Unknown','Succeeded','Failed','Canceled','NeedsReview')");
                    table.CheckConstraint("CK_PaymentRefundRequests_VerifiedAmount", "[VerifiedCapturedAmountMinor] > 0 AND [VerifiedCapturedAmountMinor] <= 99999999 AND [AmountMinor] <= [VerifiedCapturedAmountMinor]");
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_AspNetUsers_ApprovedByUserId",
                        column: x => x.ApprovedByUserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_AspNetUsers_RequestedByUserId",
                        column: x => x.RequestedByUserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_Orders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "Orders",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_PaymentAttempts_PaymentAttemptId_OrderId",
                        columns: x => new { x.PaymentAttemptId, x.OrderId },
                        principalTable: "PaymentAttempts",
                        principalColumns: new[] { "Id", "OrderId" },
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_PaymentTransactions_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                        columns: x => new { x.OriginalTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode },
                        principalTable: "PaymentTransactions",
                        principalColumns: new[] { "Id", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" },
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundRequests_PaymentTransactions_ResultTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                        columns: x => new { x.ResultTransactionId, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode },
                        principalTable: "PaymentTransactions",
                        principalColumns: new[] { "Id", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" },
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "PaymentRefundTransitions",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    RefundRequestId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    SequenceNumber = table.Column<int>(type: "int", nullable: false),
                    FromStatus = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: true),
                    ToStatus = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    ActorType = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    ActorUserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: true),
                    TriggerSource = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    SafeReasonCode = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ReviewNote = table.Column<string>(type: "nvarchar(500)", maxLength: 500, nullable: true),
                    CorrelationId = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    ProviderRefundReference = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentRefundTransitions", x => x.Id);
                    table.ForeignKey(
                        name: "FK_PaymentRefundTransitions_AspNetUsers_ActorUserId",
                        column: x => x.ActorUserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_PaymentRefundTransitions_PaymentRefundRequests_RefundRequestId",
                        column: x => x.RefundRequestId,
                        principalTable: "PaymentRefundRequests",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "UX_PaymentTransactions_Provider_ChargeReference_Charge",
                table: "PaymentTransactions",
                columns: new[] { "Provider", "ProviderChargeReference", "Type" },
                unique: true,
                filter: "[ProviderChargeReference] IS NOT NULL AND [Type] = 'Charge'");

            migrationBuilder.CreateIndex(
                name: "IX_ExternalProviderRefunds_LinkedTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "ExternalProviderRefunds",
                columns: new[] { "LinkedTransactionId", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" });

            migrationBuilder.CreateIndex(
                name: "IX_ExternalProviderRefunds_OriginalTransactionId_CountsAgainstCapacity",
                table: "ExternalProviderRefunds",
                columns: new[] { "OriginalTransactionId", "CountsAgainstCapacity" });

            migrationBuilder.CreateIndex(
                name: "IX_ExternalProviderRefunds_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "ExternalProviderRefunds",
                columns: new[] { "OriginalTransactionId", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" });

            migrationBuilder.CreateIndex(
                name: "IX_ExternalProviderRefunds_Provider_ProviderRefundReference",
                table: "ExternalProviderRefunds",
                columns: new[] { "Provider", "ProviderRefundReference" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_ApprovedByUserId",
                table: "PaymentRefundRequests",
                column: "ApprovedByUserId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_OrderId",
                table: "PaymentRefundRequests",
                column: "OrderId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_OriginalTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "PaymentRefundRequests",
                columns: new[] { "OriginalTransactionId", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_PaymentAttemptId_OrderId",
                table: "PaymentRefundRequests",
                columns: new[] { "PaymentAttemptId", "OrderId" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_ProviderIdempotencyKey",
                table: "PaymentRefundRequests",
                column: "ProviderIdempotencyKey",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_ProviderRefundReference",
                table: "PaymentRefundRequests",
                column: "ProviderRefundReference",
                unique: true,
                filter: "[ProviderRefundReference] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_RequestedByUserId_ClientIdempotencyKeyHash",
                table: "PaymentRefundRequests",
                columns: new[] { "RequestedByUserId", "ClientIdempotencyKeyHash" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_ResultTransactionId",
                table: "PaymentRefundRequests",
                column: "ResultTransactionId",
                unique: true,
                filter: "[ResultTransactionId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_ResultTransactionId_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "PaymentRefundRequests",
                columns: new[] { "ResultTransactionId", "OrderId", "PaymentAttemptId", "Provider", "CurrencyCode" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundRequests_Status_NextCheckAtUtc",
                table: "PaymentRefundRequests",
                columns: new[] { "Status", "NextCheckAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundTransitions_ActorUserId",
                table: "PaymentRefundTransitions",
                column: "ActorUserId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentRefundTransitions_RefundRequestId_SequenceNumber",
                table: "PaymentRefundTransitions",
                columns: new[] { "RefundRequestId", "SequenceNumber" },
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM dbo.PaymentRefundRequests) OR EXISTS (SELECT 1 FROM dbo.PaymentRefundTransitions) OR EXISTS (SELECT 1 FROM dbo.ExternalProviderRefunds) OR EXISTS (SELECT 1 FROM dbo.PaymentTransactions WHERE ProviderChargeReference IS NOT NULL) THROW 51002, 'Refund foundation contains financial evidence and cannot be rolled back.', 1;");
            migrationBuilder.DropTable(
                name: "ExternalProviderRefunds");

            migrationBuilder.DropTable(
                name: "PaymentRefundTransitions");

            migrationBuilder.DropTable(
                name: "PaymentRefundRequests");

            migrationBuilder.DropUniqueConstraint(
                name: "AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode",
                table: "PaymentTransactions");

            migrationBuilder.DropIndex(
                name: "UX_PaymentTransactions_Provider_ChargeReference_Charge",
                table: "PaymentTransactions");

            migrationBuilder.DropColumn(
                name: "ProviderChargeReference",
                table: "PaymentTransactions");
        }
    }
}
