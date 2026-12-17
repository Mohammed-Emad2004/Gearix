using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Shopify.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class AddInstallmentReminderNotification : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropCheckConstraint(
                name: "CK_PaymentNotifications_Type",
                table: "PaymentNotifications");

            migrationBuilder.AddCheckConstraint(
                name: "CK_PaymentNotifications_Type",
                table: "PaymentNotifications",
                sql: "[NotificationType] IN ('SnplScheduleCreated','InstallmentReminder','InstallmentDue','InstallmentOverdue','InstallmentPaidReceipt','PlanCanceled','AdminResentNotification')");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("IF EXISTS (SELECT 1 FROM [dbo].[PaymentNotifications] WHERE [NotificationType] = 'InstallmentReminder') THROW 51000, 'Cannot remove InstallmentReminder while notification evidence exists.', 1;");
            migrationBuilder.DropCheckConstraint(
                name: "CK_PaymentNotifications_Type",
                table: "PaymentNotifications");

            migrationBuilder.AddCheckConstraint(
                name: "CK_PaymentNotifications_Type",
                table: "PaymentNotifications",
                sql: "[NotificationType] IN ('SnplScheduleCreated','InstallmentDue','InstallmentOverdue','InstallmentPaidReceipt','PlanCanceled','AdminResentNotification')");
        }
    }
}
