using System.Net;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Auth;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ExternalCredentialVerifierTests
{
    [Fact]
    public async Task RejectsUnsupportedProviderAndEmptyCredential()
    {
        var verifier = CreateVerifier(new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)));
        await Assert.ThrowsAsync<InvalidExternalCredentialException>(() =>
            verifier.VerifyAsync("unknown", "credential", CancellationToken.None));
        await Assert.ThrowsAsync<InvalidExternalCredentialException>(() =>
            verifier.VerifyAsync("google", " ", CancellationToken.None));
    }

    [Fact]
    public async Task RejectsMalformedGoogleIdToken()
    {
        var verifier = CreateVerifier(new StubHandler(_ => new HttpResponseMessage(HttpStatusCode.OK)));
        await Assert.ThrowsAsync<InvalidExternalCredentialException>(() =>
            verifier.VerifyAsync("google", "not-a-jwt", CancellationToken.None));
    }

    [Fact]
    public async Task VerifiesFacebookTokenAppAudienceAndSubjectAgainstGraphApi()
    {
        var validUntil = DateTimeOffset.UtcNow.AddHours(1).ToUnixTimeSeconds();
        var handler = new StubHandler(request => request.RequestUri!.AbsolutePath.EndsWith("debug_token")
            ? Json(HttpStatusCode.OK, JsonSerializer.Serialize(new { data = new { is_valid = true, app_id = "app-123", user_id = "fb-user-42", expires_at = validUntil } }))
            : Json(HttpStatusCode.OK, "{\"id\":\"fb-user-42\",\"name\":\"Ada Lovelace\",\"email\":\"ada@example.test\"}"));
        var identity = await CreateVerifier(handler).VerifyAsync("facebook", "provider-user-token", CancellationToken.None);
        Assert.Equal("Facebook", identity.Provider);
        Assert.Equal("fb-user-42", identity.ProviderUserId);
        Assert.Equal("ada@example.test", identity.Email);
        Assert.False(identity.EmailVerified);
        Assert.Equal("Ada", identity.FirstName);
        Assert.Equal("Lovelace", identity.LastName);
    }

    [Fact]
    public async Task RejectsFacebookTokenForDifferentAppOrExpiredToken()
    {
        var wrongApp = CreateVerifier(new StubHandler(_ => Json(HttpStatusCode.OK,
            "{\"data\":{\"is_valid\":true,\"app_id\":\"other-app\",\"user_id\":\"42\",\"expires_at\":0}}")));
        await Assert.ThrowsAsync<InvalidExternalCredentialException>(() =>
            wrongApp.VerifyAsync("facebook", "provider-token", CancellationToken.None));

        var expired = CreateVerifier(new StubHandler(_ => Json(HttpStatusCode.OK,
            "{\"data\":{\"is_valid\":true,\"app_id\":\"app-123\",\"user_id\":\"42\",\"expires_at\":1}}")));
        await Assert.ThrowsAsync<InvalidExternalCredentialException>(() =>
            expired.VerifyAsync("facebook", "provider-token", CancellationToken.None));
    }

    [Fact]
    public async Task MapsProviderHttpFailureToUnavailableWithoutLeakingResponse()
    {
        var verifier = CreateVerifier(new StubHandler(_ => Json(HttpStatusCode.ServiceUnavailable,
            "private-provider-response")));
        await Assert.ThrowsAsync<ExternalProviderConfigurationException>(() =>
            verifier.VerifyAsync("facebook", "provider-token", CancellationToken.None));
    }

    private static ExternalCredentialVerifier CreateVerifier(HttpMessageHandler handler)
    {
        var values = new Dictionary<string, string?>
        {
            ["Authentication:Google:ClientId"] = "google-client-id.apps.googleusercontent.com",
            ["Authentication:Facebook:AppId"] = "app-123",
            ["Authentication:Facebook:AppSecret"] = "test-only-app-secret",
            ["Authentication:Facebook:GraphApiVersion"] = "v24.0"
        };
        IConfiguration configuration = new ConfigurationBuilder().AddInMemoryCollection(values).Build();
        return new ExternalCredentialVerifier(configuration, new StubClientFactory(handler),
            NullLogger<ExternalCredentialVerifier>.Instance);
    }

    private static HttpResponseMessage Json(HttpStatusCode status, string body) => new(status)
    {
        Content = new StringContent(body, Encoding.UTF8, "application/json")
    };

    private sealed class StubClientFactory(HttpMessageHandler handler) : IHttpClientFactory
    {
        public HttpClient CreateClient(string name) => new(handler, disposeHandler: false)
        {
            BaseAddress = new Uri("https://graph.facebook.com")
        };
    }

    private sealed class StubHandler(Func<HttpRequestMessage, HttpResponseMessage> response)
        : HttpMessageHandler
    {
        protected override Task<HttpResponseMessage> SendAsync(
            HttpRequestMessage request, CancellationToken cancellationToken) =>
            Task.FromResult(response(request));
    }
}
