using Shopify.Application.Services;
using Shopify.Api.Services;
using Microsoft.Extensions.FileProviders;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentNotificationTests
{
    [Fact]
    public void RetryBackoffIsExponentialAndBounded()
    {
        var now = new DateTime(2026, 12, 17, 12, 0, 0, DateTimeKind.Utc);
        Assert.Equal(now.AddMinutes(1), PaymentNotificationRetryPolicy.GetNextAttemptUtc(now, 1));
        Assert.Equal(now.AddMinutes(2), PaymentNotificationRetryPolicy.GetNextAttemptUtc(now, 2));
        Assert.Equal(now.AddMinutes(4), PaymentNotificationRetryPolicy.GetNextAttemptUtc(now, 3));
        Assert.Equal(now.AddHours(6), PaymentNotificationRetryPolicy.GetNextAttemptUtc(now, 20));
        Assert.False(PaymentNotificationRetryPolicy.IsDeadLetter(5, 6));
        Assert.True(PaymentNotificationRetryPolicy.IsDeadLetter(6, 6));
    }

    [Theory]
    [InlineData("SnplScheduleCreated")]
    [InlineData("InstallmentReminder")]
    [InlineData("InstallmentDue")]
    [InlineData("InstallmentOverdue")]
    [InlineData("InstallmentPaidReceipt")]
    [InlineData("PlanCanceled")]
    [InlineData("AdminResentNotification")]
    public void EmailContentUsesAuthenticatedOrderDeepLinkAndBilingualCopy(string notificationType)
    {
        var dispatch = new PaymentNotificationDispatch(Guid.NewGuid(), Guid.NewGuid(), 82,
            null, "customer@example.test", notificationType, 1, []);
        var content = new PaymentNotificationContent(82, "ScheduledSnpl", 135_000, "EGP",
            [new(1, "DownPayment", 50_000, "EGP", DateTime.UnixEpoch, "Paid")]);

        var message = PaymentNotificationEmailComposer.Compose(dispatch, content, "https://shop.example.test");

        Assert.Contains("/#/orders/82", message.TextBody);
        Assert.Contains("https://shop.example.test/#/orders/82", message.TextBody);
        Assert.Contains("جيركس", message.HtmlBody);
        Assert.Contains("500.00", message.HtmlBody);
    }

    [Fact]
    public void EmailContentRejectsMissingOrUnsafeClientOrigin()
    {
        var dispatch = new PaymentNotificationDispatch(Guid.NewGuid(), Guid.NewGuid(), 82,
            null, "customer@example.test", "SnplScheduleCreated", 1, []);
        var content = new PaymentNotificationContent(82, "ScheduledSnpl", 135_000, "EGP", []);

        Assert.Throws<InvalidOperationException>(() =>
            PaymentNotificationEmailComposer.Compose(dispatch, content, null));
        Assert.Throws<InvalidOperationException>(() =>
            PaymentNotificationEmailComposer.Compose(dispatch, content, "https://user:pass@example.test"));
    }

    [Fact]
    public async Task DevelopmentSenderWritesLocalPreviewIdempotentlyAndRefusesNonDevelopment()
    {
        var root = Path.Combine(Path.GetTempPath(), $"gearix-email-preview-{Guid.NewGuid():N}");
        var environment = new TestEnvironment { EnvironmentName = "Development", ContentRootPath = root };
        var options = new PaymentNotificationOptions();
        var sender = new DevelopmentFileEmailSender(environment, options);
        var id = Guid.NewGuid();
        var message = new EmailMessage(id, "customer@example.invalid", "Test notice", "<p>notice</p>", "notice");
        try
        {
            var first = await sender.SendAsync(message, default);
            var second = await sender.SendAsync(message, default);
            Assert.Equal(first.ProviderMessageId, second.ProviderMessageId);
            var file = Path.Combine(root, ".artifacts", "emails", $"{id:N}.eml");
            Assert.True(File.Exists(file));
            Assert.Contains("customer@example.invalid", await File.ReadAllTextAsync(file));
            environment.EnvironmentName = "Production";
            await Assert.ThrowsAsync<EmailDeliveryDisabledException>(() => sender.SendAsync(message, default));
        }
        finally
        {
            if (Directory.Exists(root)) Directory.Delete(root, recursive: true);
        }
    }

    [Fact]
    public async Task SendGridSenderUsesOnlyConfiguredRecipientAndReturnsProviderMessageId()
    {
        var options = new PaymentNotificationOptions
        {
            SendGridApiKey = "test-key",
            SendGridFromAddress = "gearix@example.test",
            AllowedRecipientEmail = "qa@example.test"
        };
        var handler = new RecordingHandler((request, _) =>
        {
            Assert.Equal("Bearer", request.Headers.Authorization?.Scheme);
            Assert.Equal("test-key", request.Headers.Authorization?.Parameter);
            var body = request.Content!.ReadAsStringAsync().GetAwaiter().GetResult();
            Assert.Contains("text/plain", body);
            Assert.Contains("text/html", body);
            Assert.Contains("qa@example.test", body);
            var response = new HttpResponseMessage(System.Net.HttpStatusCode.Accepted);
            response.Headers.Add("X-Message-Id", "sg-message-123");
            return Task.FromResult(response);
        });
        var sender = new SendGridEmailSender(new HttpClient(handler), options);
        var message = new EmailMessage(Guid.NewGuid(), "qa@example.test", "subject", "<p>hello</p>", "hello");

        var result = await sender.SendAsync(message, default);
        Assert.Equal("sg-message-123", result.ProviderMessageId);
        Assert.Equal(1, handler.RequestCount);
        await Assert.ThrowsAsync<EmailDeliveryDisabledException>(() => sender.SendAsync(
            message with { RecipientEmail = "historical@example.test" }, default));
        Assert.Equal(1, handler.RequestCount);
    }

    [Fact]
    public async Task SendGridSenderDoesNotExposeProviderErrorBody()
    {
        var options = new PaymentNotificationOptions
        {
            SendGridApiKey = "test-key",
            SendGridFromAddress = "gearix@example.test",
            AllowedRecipientEmail = "qa@example.test"
        };
        var handler = new RecordingHandler((_, _) => Task.FromResult(new HttpResponseMessage(
            System.Net.HttpStatusCode.TooManyRequests) { Content = new StringContent("sensitive-provider-detail") }));
        var sender = new SendGridEmailSender(new HttpClient(handler), options);
        var exception = await Assert.ThrowsAsync<HttpRequestException>(() => sender.SendAsync(
            new EmailMessage(Guid.NewGuid(), "qa@example.test", "subject", "<p>hello</p>", "hello"), default));
        Assert.DoesNotContain("sensitive-provider-detail", exception.Message);
    }

    private sealed class RecordingHandler(Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> response)
        : HttpMessageHandler
    {
        public int RequestCount { get; private set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            RequestCount++;
            return response(request, cancellationToken);
        }
    }

    private sealed class TestEnvironment : Microsoft.Extensions.Hosting.IHostEnvironment
    {
        public string EnvironmentName { get; set; } = "Development";
        public string ApplicationName { get; set; } = "Shopify.Auth.Tests";
        public string ContentRootPath { get; set; } = string.Empty;
        public IFileProvider ContentRootFileProvider { get; set; } = new NullFileProvider();
    }
}
