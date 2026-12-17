namespace Shopify.Application.Services;

public sealed class PaymentNotificationOptions
{
    public bool Enabled { get; set; }
    public string? ClientBaseUrl { get; set; }
    public string? PreviewDirectory { get; set; }
    public string? AllowedRecipientEmail { get; set; }
    public string? EmailProvider { get; set; }
    public string? SendGridApiKey { get; set; }
    public string? SendGridFromAddress { get; set; }
    public string? SendGridFromName { get; set; }
    public int PollIntervalSeconds { get; set; } = 30;
    public int BatchSize { get; set; } = 25;
    public int LeaseSeconds { get; set; } = 120;
    public int MaximumAttempts { get; set; } = 6;
}

public sealed record EmailMessage(Guid NotificationId, string RecipientEmail, string Subject,
    string HtmlBody, string TextBody);

public sealed record EmailSendResult(string? ProviderMessageId);

public interface IEmailSender
{
    Task<EmailSendResult> SendAsync(EmailMessage message, CancellationToken cancellationToken);
}

public sealed record PaymentNotificationDispatch(Guid Id, Guid PaymentPlanId, int OrderId,
    Guid? InstallmentId, string RecipientEmail, string NotificationType, int AttemptCount,
    byte[] RowVersion);

public sealed record PaymentNotificationContent(int OrderId, string PlanType, long PlanTotalMinor,
    string CurrencyCode, IReadOnlyList<PaymentNotificationInstallmentContent> Installments);

public sealed record PaymentNotificationInstallmentContent(int SequenceNumber, string Kind,
    long AmountMinor, string CurrencyCode, DateTime DueAtUtc, string Status);

public sealed record AdminPaymentNotificationView(Guid Id, int OrderId, Guid PaymentPlanId,
    Guid? InstallmentId, string NotificationType, string Status, int AttemptCount,
    DateTime ScheduledForUtc, DateTime CreatedAtUtc, DateTime? SentAtUtc,
    string? SafeErrorCode, string? ProviderMessageId, string RecipientEmailMasked);

public interface IPaymentNotificationRepository
{
    Task<int> EnqueueDueAndOverdueAsync(DateTime nowUtc, int limit, CancellationToken cancellationToken);
    Task<IReadOnlyList<PaymentNotificationDispatch>> ClaimDueAsync(DateTime nowUtc, DateTime leaseUntilUtc,
        int batchSize, CancellationToken cancellationToken, string? recipientFilter = null);
    Task<PaymentNotificationContent?> GetContentAsync(Guid notificationId, CancellationToken cancellationToken);
    Task<bool> MarkCanceledAsync(PaymentNotificationDispatch claim, DateTime nowUtc,
        string safeReasonCode, CancellationToken cancellationToken);
    Task<bool> MarkSentAsync(PaymentNotificationDispatch claim, DateTime nowUtc, string? providerMessageId,
        CancellationToken cancellationToken);
    Task<bool> MarkFailedAsync(PaymentNotificationDispatch claim, DateTime nowUtc, string safeErrorCode,
        int maximumAttempts, CancellationToken cancellationToken);
    Task<IReadOnlyList<AdminPaymentNotificationView>> GetForPlanAsync(Guid paymentPlanId, int limit,
        CancellationToken cancellationToken);
    Task<bool> EnqueueAdminResendAsync(Guid notificationId, string actorUserId, DateTime nowUtc,
        CancellationToken cancellationToken);
}

public static class PaymentNotificationRetryPolicy
{
    public static DateTime GetNextAttemptUtc(DateTime nowUtc, int attemptCount) =>
        nowUtc.AddMinutes(Math.Min(360, Math.Pow(2, Math.Clamp(attemptCount - 1, 0, 9))));

    public static bool IsDeadLetter(int attemptCount, int maximumAttempts) => attemptCount >= maximumAttempts;
}
