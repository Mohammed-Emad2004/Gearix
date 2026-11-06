using System.Net;
using System.Net.Http.Headers;
using System.Text.Json;
using Google.Apis.Auth;

namespace Shopify.Api.Auth;

public sealed class ExternalCredentialVerifier(
    IConfiguration configuration,
    IHttpClientFactory clients,
    ILogger<ExternalCredentialVerifier> logger) : IExternalCredentialVerifier
{
    public async Task<VerifiedExternalIdentity> VerifyAsync(
        string provider,
        string credential,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(credential) || credential.Length > 16_384)
            throw new InvalidExternalCredentialException();

        return provider.Trim().ToLowerInvariant() switch
        {
            "google" => await VerifyGoogleAsync(credential, cancellationToken),
            "facebook" => await VerifyFacebookAsync(credential, cancellationToken),
            _ => throw new InvalidExternalCredentialException()
        };
    }

    private async Task<VerifiedExternalIdentity> VerifyGoogleAsync(string idToken, CancellationToken cancellationToken)
    {
        var audience = configuration["Authentication:Google:ClientId"];
        if (string.IsNullOrWhiteSpace(audience)) throw new ExternalProviderConfigurationException();
        try
        {
            cancellationToken.ThrowIfCancellationRequested();
            var payload = await GoogleJsonWebSignature.ValidateAsync(
                idToken,
                new GoogleJsonWebSignature.ValidationSettings { Audience = [audience] })
                .WaitAsync(TimeSpan.FromSeconds(8), cancellationToken);
            if (string.IsNullOrWhiteSpace(payload.Subject) ||
                string.IsNullOrWhiteSpace(payload.Email) || !payload.EmailVerified)
                throw new InvalidExternalCredentialException();
            return new VerifiedExternalIdentity(
                "Google", payload.Subject, payload.Email, true,
                payload.GivenName ?? payload.Name, payload.FamilyName);
        }
        catch (InvalidExternalCredentialException) { throw; }
        catch (InvalidJwtException)
        {
            logger.LogInformation("Google credential validation rejected a token.");
            throw new InvalidExternalCredentialException();
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw;
        }
        catch (TaskCanceledException)
        {
            throw new ExternalProviderTimeoutException();
        }
        catch (TimeoutException)
        {
            throw new ExternalProviderTimeoutException();
        }
        catch (HttpRequestException exception)
        {
            logger.LogWarning(exception, "Google credential verification service could not be reached.");
            throw new ExternalProviderConfigurationException();
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            logger.LogError(exception, "Google credential verification failed unexpectedly.");
            throw new ExternalProviderConfigurationException();
        }
    }

    private async Task<VerifiedExternalIdentity> VerifyFacebookAsync(string token, CancellationToken cancellationToken)
    {
        var appId = configuration["Authentication:Facebook:AppId"];
        var appSecret = configuration["Authentication:Facebook:AppSecret"];
        var version = configuration["Authentication:Facebook:GraphApiVersion"];
        if (string.IsNullOrWhiteSpace(appId) || string.IsNullOrWhiteSpace(appSecret) ||
            string.IsNullOrWhiteSpace(version)) throw new ExternalProviderConfigurationException();

        try
        {
            var http = clients.CreateClient("FacebookGraph");
            var appToken = Uri.EscapeDataString($"{appId}|{appSecret}");
            var inputToken = Uri.EscapeDataString(token);
            using var debugResponse = await http.GetAsync(
                $"/{Uri.EscapeDataString(version)}/debug_token?input_token={inputToken}&access_token={appToken}",
                cancellationToken);
            if (debugResponse.StatusCode == HttpStatusCode.Unauthorized ||
                debugResponse.StatusCode == HttpStatusCode.BadRequest)
                throw new InvalidExternalCredentialException();
            if (!debugResponse.IsSuccessStatusCode) throw new ExternalProviderConfigurationException();
            await using var debugStream = await debugResponse.Content.ReadAsStreamAsync(cancellationToken);
            using var debugJson = await JsonDocument.ParseAsync(debugStream, cancellationToken: cancellationToken);
            var data = debugJson.RootElement.GetProperty("data");
            if (!data.GetProperty("is_valid").GetBoolean() ||
                data.GetProperty("app_id").GetString() != appId ||
                !data.TryGetProperty("user_id", out var userElement) ||
                string.IsNullOrWhiteSpace(userElement.GetString()))
                throw new InvalidExternalCredentialException();
            var verifiedId = userElement.GetString()!;
            if (data.TryGetProperty("expires_at", out var expiry) && expiry.TryGetInt64(out var unixExpiry) &&
                unixExpiry > 0 && DateTimeOffset.FromUnixTimeSeconds(unixExpiry) <= DateTimeOffset.UtcNow)
                throw new InvalidExternalCredentialException();

            using var meRequest = new HttpRequestMessage(HttpMethod.Get,
                $"/{Uri.EscapeDataString(version)}/me?fields=id,name,email");
            meRequest.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
            using var meResponse = await http.SendAsync(meRequest, cancellationToken);
            if (meResponse.StatusCode is HttpStatusCode.Unauthorized or HttpStatusCode.BadRequest)
                throw new InvalidExternalCredentialException();
            if (!meResponse.IsSuccessStatusCode) throw new ExternalProviderConfigurationException();
            await using var meStream = await meResponse.Content.ReadAsStreamAsync(cancellationToken);
            using var meJson = await JsonDocument.ParseAsync(meStream, cancellationToken: cancellationToken);
            var me = meJson.RootElement;
            var actualId = me.TryGetProperty("id", out var id) ? id.GetString() : null;
            if (!string.Equals(actualId, verifiedId, StringComparison.Ordinal))
                throw new InvalidExternalCredentialException();
            var name = me.TryGetProperty("name", out var nameElement) ? nameElement.GetString() : null;
            var parts = name?.Split(' ', 2, StringSplitOptions.RemoveEmptyEntries) ?? [];
            var email = me.TryGetProperty("email", out var emailElement) ? emailElement.GetString() : null;
            return new VerifiedExternalIdentity("Facebook", verifiedId, email, false,
                parts.ElementAtOrDefault(0), parts.ElementAtOrDefault(1));
        }
        catch (InvalidExternalCredentialException) { throw; }
        catch (ExternalProviderConfigurationException) { throw; }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
        catch (OperationCanceledException)
        {
            throw new ExternalProviderTimeoutException();
        }
        catch (Exception exception)
        {
            logger.LogWarning(exception, "Facebook credential verification failed.");
            throw new ExternalProviderConfigurationException();
        }
    }
}
