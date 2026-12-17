namespace Shopify.Domain.Entities;

public sealed class PaymentNotification
{
    public Guid Id { get; set; }
    public int OrderId { get; set; }
    public Guid PaymentPlanId { get; set; }
    public Guid? InstallmentId { get; set; }
    public string RecipientEmail { get; set; } = string.Empty;
    public string NotificationType { get; set; } = PaymentNotificationTypes.SnplScheduleCreated;
    public string DeduplicationKey { get; set; } = string.Empty;
    public DateTime ScheduledForUtc { get; set; }
    public string Status { get; set; } = PaymentNotificationStatuses.Pending;
    public int AttemptCount { get; set; }
    public DateTime? NextAttemptAtUtc { get; set; }
    public DateTime? LeasedUntilUtc { get; set; }
    public DateTime? SentAtUtc { get; set; }
    public string? ProviderMessageId { get; set; }
    public string? SafeErrorCode { get; set; }
    public string? RequestedByUserId { get; set; }
    public DateTime CreatedAtUtc { get; set; }
    public byte[] RowVersion { get; set; } = Array.Empty<byte>();
}

public static class PaymentNotificationTypes
{
    public const string SnplScheduleCreated = "SnplScheduleCreated";
    public const string InstallmentReminder = "InstallmentReminder";
    public const string InstallmentDue = "InstallmentDue";
    public const string InstallmentOverdue = "InstallmentOverdue";
    public const string InstallmentPaidReceipt = "InstallmentPaidReceipt";
    public const string PlanCanceled = "PlanCanceled";
    public const string AdminResentNotification = "AdminResentNotification";
}

public static class PaymentNotificationStatuses
{
    public const string Pending = "Pending";
    public const string Processing = "Processing";
    public const string Sent = "Sent";
    public const string Failed = "Failed";
    public const string Canceled = "Canceled";
    public const string DeadLetter = "DeadLetter";
}
