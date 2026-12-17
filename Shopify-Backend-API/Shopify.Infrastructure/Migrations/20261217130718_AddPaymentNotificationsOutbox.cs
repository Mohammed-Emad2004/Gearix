using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddPaymentNotificationsOutbox : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "PaymentNotifications",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<int>(type: "int", nullable: false),
                    PaymentPlanId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    InstallmentId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    RecipientEmail = table.Column<string>(type: "nvarchar(256)", maxLength: 256, nullable: false),
                    NotificationType = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: false),
                    DeduplicationKey = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: false),
                    ScheduledForUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    Status = table.Column<string>(type: "nvarchar(24)", maxLength: 24, nullable: false),
                    AttemptCount = table.Column<int>(type: "int", nullable: false),
                    NextAttemptAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    LeasedUntilUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    SentAtUtc = table.Column<DateTime>(type: "datetime2", nullable: true),
                    ProviderMessageId = table.Column<string>(type: "nvarchar(128)", maxLength: 128, nullable: true),
                    SafeErrorCode = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: true),
                    RequestedByUserId = table.Column<string>(type: "nvarchar(450)", maxLength: 450, nullable: true),
                    CreatedAtUtc = table.Column<DateTime>(type: "datetime2", nullable: false),
                    RowVersion = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PaymentNotifications", x => x.Id);
                    table.CheckConstraint("CK_PaymentNotifications_AttemptCount", "[AttemptCount] >= 0");
                    table.CheckConstraint("CK_PaymentNotifications_DeduplicationKey", "LEN(LTRIM(RTRIM([DeduplicationKey]))) > 0");
                    table.CheckConstraint("CK_PaymentNotifications_RecipientEmail", "LEN(LTRIM(RTRIM([RecipientEmail]))) > 0");
                    table.CheckConstraint("CK_PaymentNotifications_Status", "[Status] IN ('Pending','Processing','Sent','Failed','Canceled','DeadLetter')");
                    table.CheckConstraint("CK_PaymentNotifications_Type", "[NotificationType] IN ('SnplScheduleCreated','InstallmentDue','InstallmentOverdue','InstallmentPaidReceipt','PlanCanceled','AdminResentNotification')");
                    table.ForeignKey(
                        name: "FK_PaymentNotifications_AspNetUsers_RequestedByUserId",
                        column: x => x.RequestedByUserId,
                        principalTable: "AspNetUsers",
                        principalColumn: "Id");
                    table.ForeignKey(
                        name: "FK_PaymentNotifications_Orders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "Orders",
                        principalColumn: "Id");
                    table.ForeignKey(
                        name: "FK_PaymentNotifications_PaymentPlanInstallments_InstallmentId",
                        column: x => x.InstallmentId,
                        principalTable: "PaymentPlanInstallments",
                        principalColumn: "Id");
                    table.ForeignKey(
                        name: "FK_PaymentNotifications_PaymentPlans_PaymentPlanId_OrderId",
                        columns: x => new { x.PaymentPlanId, x.OrderId },
                        principalTable: "PaymentPlans",
                        principalColumns: new[] { "Id", "OrderId" });
                });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_Claim",
                table: "PaymentNotifications",
                columns: new[] { "Status", "ScheduledForUtc", "NextAttemptAtUtc", "LeasedUntilUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_InstallmentId",
                table: "PaymentNotifications",
                column: "InstallmentId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_OrderId",
                table: "PaymentNotifications",
                column: "OrderId");

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_PaymentPlanId_OrderId",
                table: "PaymentNotifications",
                columns: new[] { "PaymentPlanId", "OrderId" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_Plan_Created",
                table: "PaymentNotifications",
                columns: new[] { "PaymentPlanId", "CreatedAtUtc" });

            migrationBuilder.CreateIndex(
                name: "IX_PaymentNotifications_RequestedByUserId",
                table: "PaymentNotifications",
                column: "RequestedByUserId");

            migrationBuilder.CreateIndex(
                name: "UX_PaymentNotifications_DeduplicationKey",
                table: "PaymentNotifications",
                column: "DeduplicationKey",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [dbo].[PaymentNotifications]) THROW 51000, 'Cannot roll back M4c while payment notification history exists.', 1;");
            migrationBuilder.DropTable(
                name: "PaymentNotifications");
        }
    }
}
