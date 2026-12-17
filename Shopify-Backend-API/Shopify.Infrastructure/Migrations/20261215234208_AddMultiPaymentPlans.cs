using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddMultiPaymentPlans : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "PaymentPlans",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    UserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: false),
                    PlanType = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    TotalAmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nchar(3)", nullable: false),
                    InstallmentCount = table.Column<int>(type: "int", nullable: false),
                    IntervalDays = table.Column<int>(type: "int", nullable: true),
                    CancellationReason = table.Column<string>(type: "nvarchar(256)", maxLength: 256, nullable: true),
                    ExpiresAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UpdatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    CompletedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    CanceledAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentPlans", x => x.Id);
                });

            migrationBuilder.CreateTable(
                name: "PaymentPlanInstallments",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    PaymentPlanId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    SequenceNumber = table.Column<int>(type: "int", nullable: false),
                    Kind = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    PlannedAmountMinor = table.Column<long>(type: "bigint", nullable: false),
                    CurrencyCode = table.Column<string>(type: "nchar(3)", nullable: false),
                    DueAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    GraceEndsAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    SettledTransactionId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    DeclaredBankId = table.Column<int>(type: "int", nullable: true),
                    DeclaredBankProductId = table.Column<int>(type: "int", nullable: true),
                    LastFailureCode = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: true),
                    PaidAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    CanceledAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    UpdatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentPlanInstallments", x => x.Id);
                });

            migrationBuilder.AddColumn<Guid>(
                name: "PaymentPlanInstallmentId",
                table: "PaymentAttempts",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "ActivePaymentPlanId",
                table: "Orders",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "PaymentMode",
                table: "Orders",
                type: "nvarchar(24)",
                maxLength: 24,
                nullable: true);

            migrationBuilder.AddUniqueConstraint("AK_PaymentPlans_Id_OrderId", "PaymentPlans", new[] { "Id", "OrderId" });
            migrationBuilder.AddUniqueConstraint("AK_PaymentPlanInstallments_Id_OrderId", "PaymentPlanInstallments", new[] { "Id", "OrderId" });

            migrationBuilder.AddForeignKey(name: "FK_PaymentPlans_Orders_OrderId", table: "PaymentPlans", column: "OrderId", principalTable: "Orders", principalColumn: "Id", onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentPlans_AspNetUsers_UserId", table: "PaymentPlans", column: "UserId", principalTable: "AspNetUsers", principalColumn: "Id", onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentPlanInstallments_PaymentPlans_PaymentPlanId_OrderId", table: "PaymentPlanInstallments", columns: new[] { "PaymentPlanId", "OrderId" }, principalTable: "PaymentPlans", principalColumns: new[] { "Id", "OrderId" }, onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentPlanInstallments_PaymentTransactions_SettledTransactionId", table: "PaymentPlanInstallments", column: "SettledTransactionId", principalTable: "PaymentTransactions", principalColumn: "Id", onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentPlanInstallments_EgyptianBankDirectory_DeclaredBankId", table: "PaymentPlanInstallments", column: "DeclaredBankId", principalTable: "EgyptianBankDirectory", principalColumn: "Id", onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentPlanInstallments_EgyptianBankCardProducts_DeclaredBankProductId_DeclaredBankId", table: "PaymentPlanInstallments", columns: new[] { "DeclaredBankProductId", "DeclaredBankId" }, principalTable: "EgyptianBankCardProducts", principalColumns: new[] { "Id", "BankId" }, onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_Orders_PaymentPlans_ActivePaymentPlanId_Id", table: "Orders", columns: new[] { "ActivePaymentPlanId", "Id" }, principalTable: "PaymentPlans", principalColumns: new[] { "Id", "OrderId" }, onDelete: ReferentialAction.NoAction);
            migrationBuilder.AddForeignKey(name: "FK_PaymentAttempts_PaymentPlanInstallments_PaymentPlanInstallmentId_OrderId", table: "PaymentAttempts", columns: new[] { "PaymentPlanInstallmentId", "OrderId" }, principalTable: "PaymentPlanInstallments", principalColumns: new[] { "Id", "OrderId" }, onDelete: ReferentialAction.NoAction);

            migrationBuilder.AddCheckConstraint("CK_Orders_PaymentMode", "Orders", "[PaymentMode] IS NULL OR [PaymentMode] IN ('Single','Split','Snpl')");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_PlanType", "PaymentPlans", "[PlanType] IN ('SplitTwoCard','ScheduledSnpl')");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_Status", "PaymentPlans", "[Status] IN ('Active','Completed','Defaulted','Canceled','NeedsReview')");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_TotalAmountMinor", "PaymentPlans", "[TotalAmountMinor] > 0 AND [TotalAmountMinor] <= 99999999");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_CurrencyCode", "PaymentPlans", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_InstallmentCount", "PaymentPlans", "[InstallmentCount] BETWEEN 2 AND 4 AND ([PlanType] <> 'SplitTwoCard' OR [InstallmentCount] = 2)");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlans_IntervalDays", "PaymentPlans", "[IntervalDays] IS NULL OR [IntervalDays] BETWEEN 1 AND 14");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_SequenceNumber", "PaymentPlanInstallments", "[SequenceNumber] >= 1");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_Kind", "PaymentPlanInstallments", "[Kind] IN ('SplitLeg','DownPayment','ScheduledInstallment')");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_PlannedAmountMinor", "PaymentPlanInstallments", "[PlannedAmountMinor] > 0 AND [PlannedAmountMinor] <= 99999999");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_CurrencyCode", "PaymentPlanInstallments", "[CurrencyCode] COLLATE Latin1_General_100_BIN2 = N'EGP'");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_Status", "PaymentPlanInstallments", "[Status] IN ('Unpaid','Paid','Canceled','NeedsReview')");
            migrationBuilder.AddCheckConstraint("CK_PaymentPlanInstallments_SplitBankDeclaration", "PaymentPlanInstallments", "[Kind] <> 'SplitLeg' OR ([DeclaredBankId] IS NOT NULL AND [DeclaredBankProductId] IS NOT NULL)");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentAttempts_PaymentPlanInstallmentId_OrderId",
                table: "PaymentAttempts",
                columns: new[] { "PaymentPlanInstallmentId", "OrderId" });

            migrationBuilder.CreateIndex(
                name: "UX_PaymentAttempts_ActivePerInstallment",
                table: "PaymentAttempts",
                column: "PaymentPlanInstallmentId",
                unique: true,
                filter: "[PaymentPlanInstallmentId] IS NOT NULL AND [Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Unknown','NeedsReview')");

            migrationBuilder.CreateIndex(
                name: "IX_Orders_ActivePaymentPlanId_Id",
                table: "Orders",
                columns: new[] { "ActivePaymentPlanId", "Id" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentPlanInstallments_DeclaredBankId",
                table: "PaymentPlanInstallments",
                column: "DeclaredBankId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentPlanInstallments_DeclaredBankProductId_DeclaredBankId",
                table: "PaymentPlanInstallments",
                columns: new[] { "DeclaredBankProductId", "DeclaredBankId" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentPlanInstallments_PaymentPlanId_OrderId",
                table: "PaymentPlanInstallments",
                columns: new[] { "PaymentPlanId", "OrderId" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentPlanInstallments_Status_DueAtUtc",
                table: "PaymentPlanInstallments",
                columns: new[] { "Status", "DueAtUtc" });

            migrationBuilder.CreateIndex(
                name: "UX_PaymentPlanInstallments_Plan_Seq",
                table: "PaymentPlanInstallments",
                columns: new[] { "PaymentPlanId", "SequenceNumber" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "UX_PaymentPlanInstallments_SettledTx",
                table: "PaymentPlanInstallments",
                column: "SettledTransactionId",
                unique: true,
                filter: "[SettledTransactionId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "UX_PaymentPlanInstallments_Split_DifferentBanks",
                table: "PaymentPlanInstallments",
                columns: new[] { "PaymentPlanId", "DeclaredBankId" },
                unique: true,
                filter: "[Kind] = 'SplitLeg' AND [DeclaredBankId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentPlans_UserId",
                table: "PaymentPlans",
                column: "UserId");

            migrationBuilder.CreateIndex(
                name: "UX_PaymentPlans_OneActivePerOrder",
                table: "PaymentPlans",
                column: "OrderId",
                unique: true,
                filter: "[Status] IN ('Active','NeedsReview')");

        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [dbo].[PaymentPlanInstallments]) THROW 51040, 'M4b rollback prohibited: payment-plan installment records must be preserved.', 1; IF EXISTS (SELECT 1 FROM [dbo].[PaymentPlans]) THROW 51041, 'M4b rollback prohibited: payment-plan records must be preserved.', 1;");

            migrationBuilder.DropForeignKey(
                name: "FK_Orders_PaymentPlans_ActivePaymentPlanId_Id",
                table: "Orders");

            migrationBuilder.DropForeignKey(
                name: "FK_PaymentAttempts_PaymentPlanInstallments_PaymentPlanInstallmentId_OrderId",
                table: "PaymentAttempts");

            migrationBuilder.DropTable(
                name: "PaymentPlanInstallments");

            migrationBuilder.DropTable(
                name: "PaymentPlans");

            migrationBuilder.DropIndex(
                name: "IX_PaymentAttempts_PaymentPlanInstallmentId_OrderId",
                table: "PaymentAttempts");

            migrationBuilder.DropIndex(
                name: "UX_PaymentAttempts_ActivePerInstallment",
                table: "PaymentAttempts");

            migrationBuilder.DropIndex(
                name: "IX_Orders_ActivePaymentPlanId_Id",
                table: "Orders");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Orders_PaymentMode",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "PaymentPlanInstallmentId",
                table: "PaymentAttempts");

            migrationBuilder.DropColumn(
                name: "ActivePaymentPlanId",
                table: "Orders");

            migrationBuilder.DropColumn(
                name: "PaymentMode",
                table: "Orders");
        }
    }
}
