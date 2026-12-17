using System.Net;
using System.Text;
using System.Text.Json;
using Shopify.Application.Services;

namespace Shopify.Api.Services;

public sealed class PaymentNotificationWorker(IServiceScopeFactory scopeFactory, IEmailSender sender,
    PaymentNotificationOptions options, TimeProvider clock, ILogger<PaymentNotificationWorker> logger)
    : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Enabled) return;
        using var timer = new PeriodicTimer(TimeSpan.FromSeconds(options.PollIntervalSeconds));
        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await ProcessBatchAsync(stoppingToken);
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
            catch (Exception exception)
            {
                logger.LogError("Payment notification batch failed safely. FailureType={FailureType}.",
                    exception.GetType().Name);
            }

            try
            {
                if (!await timer.WaitForNextTickAsync(stoppingToken)) break;
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
            {
                break;
            }
        }
    }

    private async Task ProcessBatchAsync(CancellationToken cancellationToken)
    {
        await using var scope = scopeFactory.CreateAsyncScope();
        var repository = scope.ServiceProvider.GetRequiredService<IPaymentNotificationRepository>();
        var now = clock.GetUtcNow().UtcDateTime;
        await repository.EnqueueDueAndOverdueAsync(now, options.BatchSize, cancellationToken);
        var claims = await repository.ClaimDueAsync(now, now.AddSeconds(options.LeaseSeconds),
            options.BatchSize, cancellationToken,
            string.Equals(options.EmailProvider, "SendGrid", StringComparison.OrdinalIgnoreCase)
                ? options.AllowedRecipientEmail : null);

        foreach (var claim in claims)
        {
            cancellationToken.ThrowIfCancellationRequested();
            try
            {
                var content = await repository.GetContentAsync(claim.Id, cancellationToken);
                if (content is null)
                {
                    await repository.MarkCanceledAsync(claim, clock.GetUtcNow().UtcDateTime,
                        "notification_no_longer_applicable", cancellationToken);
                    continue;
                }
                var message = PaymentNotificationEmailComposer.Compose(claim, content, options.ClientBaseUrl);
                var result = await sender.SendAsync(message, cancellationToken);
                var updated = await repository.MarkSentAsync(claim, clock.GetUtcNow().UtcDateTime,
                    result.ProviderMessageId, cancellationToken);
                if (!updated)
                    logger.LogWarning("Notification completion was fenced after its lease changed. NotificationId={NotificationId}.", claim.Id);
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
            {
                throw;
            }
            catch (Exception exception)
            {
                var code = exception is EmailDeliveryDisabledException
                    ? "email_delivery_not_configured"
                    : exception is InvalidOperationException
                        ? "notification_content_invalid"
                        : "email_delivery_failed";
                await repository.MarkFailedAsync(claim, clock.GetUtcNow().UtcDateTime,
                    code, options.MaximumAttempts, cancellationToken);
                logger.LogWarning("Payment notification delivery failed safely. NotificationId={NotificationId} Code={Code}.",
                    claim.Id, code);
            }
        }
    }
}

public sealed class EmailDeliveryDisabledException : Exception { }

public sealed class DisabledEmailSender : IEmailSender
{
    public Task<EmailSendResult> SendAsync(EmailMessage message, CancellationToken cancellationToken) =>
        throw new EmailDeliveryDisabledException();
}

public sealed class DevelopmentFileEmailSender(IHostEnvironment environment,
    PaymentNotificationOptions options) : IEmailSender
{
    public async Task<EmailSendResult> SendAsync(EmailMessage message, CancellationToken cancellationToken)
    {
        if (!environment.IsDevelopment())
            throw new EmailDeliveryDisabledException();
        var root = string.IsNullOrWhiteSpace(options.PreviewDirectory)
            ? Path.Combine(environment.ContentRootPath, ".artifacts", "emails")
            : Path.GetFullPath(options.PreviewDirectory);
        Directory.CreateDirectory(root);
        var destination = Path.Combine(root, $"{message.NotificationId:N}.eml");
        var safeRecipient = message.RecipientEmail.Replace('\r', ' ').Replace('\n', ' ');
        var body = new StringBuilder()
            .Append("To: ").AppendLine(safeRecipient)
            .Append("Subject: ").AppendLine(message.Subject.Replace('\r', ' ').Replace('\n', ' '))
            .AppendLine("MIME-Version: 1.0")
            .AppendLine("Content-Type: multipart/alternative; boundary=gearix")
            .AppendLine()
            .AppendLine("--gearix")
            .AppendLine("Content-Type: text/plain; charset=utf-8")
            .AppendLine()
            .AppendLine(message.TextBody)
            .AppendLine("--gearix")
            .AppendLine("Content-Type: text/html; charset=utf-8")
            .AppendLine()
            .AppendLine(message.HtmlBody)
            .AppendLine("--gearix--")
            .ToString();

        var temporary = Path.Combine(root, $".{message.NotificationId:N}.{Guid.NewGuid():N}.tmp");
        await File.WriteAllTextAsync(temporary, body, new UTF8Encoding(false), cancellationToken);
        try
        {
            File.Move(temporary, destination, overwrite: false);
        }
        catch (IOException) when (File.Exists(destination))
        {
            File.Delete(temporary);
        }
        finally
        {
            if (File.Exists(temporary)) File.Delete(temporary);
        }
        return new EmailSendResult($"development-file:{message.NotificationId:N}");
    }
}

internal static class PaymentNotificationEmailComposer
{
    public static EmailMessage Compose(PaymentNotificationDispatch notification,
        PaymentNotificationContent content, string? clientBaseUrl)
    {
        if (!Uri.TryCreate(clientBaseUrl, UriKind.Absolute, out var baseUri) ||
            !string.IsNullOrEmpty(baseUri.UserInfo) || baseUri.Scheme is not ("http" or "https"))
            throw new InvalidOperationException("A safe customer web origin is required for payment notifications.");
        var url = $"{baseUri.GetLeftPart(UriPartial.Authority).TrimEnd('/')}/#/orders/{content.OrderId}";
        var rows = content.Installments.Select(item =>
            $"#{item.SequenceNumber} {item.Kind}: {FormatMoney(item.AmountMinor)} {WebUtility.HtmlEncode(item.CurrencyCode)} — {WebUtility.HtmlEncode(item.DueAtUtc.ToString("yyyy-MM-dd 'UTC'"))} ({WebUtility.HtmlEncode(item.Status)})").ToArray();
        var typeText = notification.NotificationType switch
        {
            "SnplScheduleCreated" => "Your installment schedule is ready / جدول الأقساط جاهز",
            "InstallmentReminder" => "An installment is coming due / اقترب موعد القسط",
            "InstallmentDue" => "An installment is due / حان موعد قسط",
            "InstallmentOverdue" => "An installment is overdue / يوجد قسط متأخر",
            "InstallmentPaidReceipt" => "Installment payment recorded / تم تسجيل سداد القسط",
            "PlanCanceled" => "Payment plan canceled / تم إلغاء خطة السداد",
            "AdminResentNotification" => "Payment plan update / تحديث خطة السداد",
            _ => throw new InvalidOperationException("Unsupported notification type.")
        };
        var safeRows = string.Join("<li>", rows.Select(x => $"{x}</li>"));
        var html = $"<html><body><h1>{WebUtility.HtmlEncode(typeText)}</h1><p>Order {content.OrderId}. Total {FormatMoney(content.PlanTotalMinor)} {WebUtility.HtmlEncode(content.CurrencyCode)}.</p><ul>{safeRows}</ul><p><a href=\"{WebUtility.HtmlEncode(url)}\">Open your Gearix order / افتح طلبك في جيركس</a></p></body></html>";
        var text = $"{typeText}\nOrder {content.OrderId}\nTotal {FormatMoney(content.PlanTotalMinor)} {content.CurrencyCode}\n{string.Join(Environment.NewLine, rows.Select(WebUtility.HtmlDecode))}\n{url}";
        return new EmailMessage(notification.Id, notification.RecipientEmail, typeText, html, text);
    }

    private static string FormatMoney(long minor) => (minor / 100m).ToString("0.00", System.Globalization.CultureInfo.InvariantCulture);
}
