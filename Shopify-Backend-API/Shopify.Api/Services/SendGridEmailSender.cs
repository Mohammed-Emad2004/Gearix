using System.Net.Http.Headers;
using System.Net.Http.Json;
using Shopify.Application.Services;

namespace Shopify.Api.Services;

public sealed class SendGridEmailSender(HttpClient client, PaymentNotificationOptions options) : IEmailSender
{
    private static readonly Uri SendEndpoint = new("https://api.sendgrid.com/v3/mail/send");

    public async Task<EmailSendResult> SendAsync(EmailMessage message, CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(options.SendGridApiKey) ||
            string.IsNullOrWhiteSpace(options.SendGridFromAddress) ||
            string.IsNullOrWhiteSpace(options.AllowedRecipientEmail) ||
            !string.Equals(message.RecipientEmail, options.AllowedRecipientEmail, StringComparison.OrdinalIgnoreCase))
            throw new EmailDeliveryDisabledException();

        using var request = new HttpRequestMessage(HttpMethod.Post, SendEndpoint);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", options.SendGridApiKey);
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
        request.Content = JsonContent.Create(new
        {
            personalizations = new[] { new { to = new[] { new { email = message.RecipientEmail } } } },
            from = new { email = options.SendGridFromAddress, name = options.SendGridFromName },
            subject = message.Subject,
            custom_args = new { gearix_notification_id = message.NotificationId.ToString("N") },
            content = new[]
            {
                new { type = "text/plain", value = message.TextBody },
                new { type = "text/html", value = message.HtmlBody }
            }
        });

        using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
        if (!response.IsSuccessStatusCode)
            throw new HttpRequestException($"Transactional email provider returned HTTP {(int)response.StatusCode}.");

        var providerMessageId = response.Headers.TryGetValues("X-Message-Id", out var values)
            ? values.FirstOrDefault()
            : null;
        return new EmailSendResult(providerMessageId);
    }
}
