using System.Net;
using System.Security.Cryptography;
using System.Text;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class StripeWebhookCompatibilityTests
{
    [Fact]
    public void ApiVersionsWithinTheSameReleaseFamilyAreCompatible()
    {
        Assert.True(StripePaymentGateway.IsCompatibleWebhookApiVersion("2026-11-18.endive"));
        Assert.True(StripePaymentGateway.IsCompatibleWebhookApiVersion("2026-09-30.endive"));
        Assert.True(StripePaymentGateway.IsCompatibleWebhookApiVersion(StripePaymentGateway.SdkApiVersion));
        Assert.False(StripePaymentGateway.IsCompatibleWebhookApiVersion("2026-09-30.basil"));
        Assert.False(StripePaymentGateway.IsCompatibleWebhookApiVersion("not-a-version"));
        Assert.False(StripePaymentGateway.IsCompatibleWebhookApiVersion(null));
    }

    [Fact]
    public void WebhookVerificationAcceptsSignedSameFamilyEventAndRejectsTampering()
    {
        const string signingSecret = "whsec_synthetic_test_only";
        var attemptId = Guid.NewGuid();
        var payload = """
            {"id":"evt_synthetic_1","object":"event","api_version":"2026-09-30.endive","created":1796428800,"data":{"object":{"id":"cs_test_synthetic","object":"checkout.session","metadata":{"gearix_payment_attempt_id":"__ATTEMPT_ID__"}}},"livemode":false,"pending_webhooks":1,"type":"checkout.session.completed"}
            """;
        payload = payload.Replace("__ATTEMPT_ID__", attemptId.ToString("D"), StringComparison.Ordinal);
        var gateway = new StripePaymentGateway(new StripeSecrets { SecretKey = "sk_test_synthetic_only", WebhookSecret = signingSecret },
            new PaymentGatewayOptions(), new TestHttpClientFactory());
        var signature = CreateSignature(payload, signingSecret);

        var verified = gateway.VerifyWebhook(payload, signature);
        Assert.Equal("evt_synthetic_1", verified.ProviderEventId);
        Assert.Equal("2026-09-30.endive", verified.ApiVersion);
        Assert.Equal(attemptId, verified.PaymentAttemptId);
        Assert.False(verified.IsLiveMode);

        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(payload + " ", signature));
        var unsupportedFamilyPayload = payload.Replace("2026-09-30.endive", "2026-09-30.basil", StringComparison.Ordinal);
        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(
            unsupportedFamilyPayload, CreateSignature(unsupportedFamilyPayload, signingSecret)));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData(" ")]
    [InlineData("whsec_")]
    [InlineData("sk_test_synthetic_only")]
    [InlineData("rk_test_synthetic_only")]
    [InlineData("sk_live_synthetic_only")]
    public void WebhookVerificationRejectsInvalidSigningSecretEvenForMatchingSignature(string? secret)
    {
        var payload = Payload();
        var gateway = Gateway(secret);
        var signature = CreateSignature(payload, secret ?? "");

        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(payload, signature));
    }

    [Fact]
    public void WebhookVerificationRejectsWrongSecretMissingSignatureAndExpiredTimestamp()
    {
        const string secret = "whsec_synthetic_test_only";
        var payload = Payload();
        var gateway = Gateway(secret);

        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(
            payload, CreateSignature(payload, "whsec_other_synthetic_secret")));
        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(payload, ""));
        Assert.Throws<PaymentWebhookVerificationException>(() => gateway.VerifyWebhook(
            payload, CreateSignature(payload, secret, DateTimeOffset.UtcNow.AddMinutes(-10).ToUnixTimeSeconds())));
    }

    private static StripePaymentGateway Gateway(string? secret) => new(
        new StripeSecrets { SecretKey = "sk_test_synthetic_only", WebhookSecret = secret },
        new PaymentGatewayOptions(), new TestHttpClientFactory());

    private static string Payload() =>
        """
        {"id":"evt_synthetic_signature","object":"event","api_version":"2026-11-18.endive","data":{"object":{"id":"cs_test_synthetic","object":"checkout.session"}},"livemode":false,"type":"checkout.session.completed"}
        """;

    private static string CreateSignature(string payload, string secret, long? timestampOverride = null)
    {
        var timestamp = timestampOverride ?? DateTimeOffset.UtcNow.ToUnixTimeSeconds();
        var signedPayload = Encoding.UTF8.GetBytes($"{timestamp}.{payload}");
        var key = Encoding.UTF8.GetBytes(secret);
        var digest = HMACSHA256.HashData(key, signedPayload);
        return $"t={timestamp},v1={Convert.ToHexStringLower(digest)}";
    }

    private sealed class TestHttpClientFactory : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(new TestHttpMessageHandler());
    }

    private sealed class TestHttpMessageHandler : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(new HttpResponseMessage(HttpStatusCode.NotFound));
    }
}
