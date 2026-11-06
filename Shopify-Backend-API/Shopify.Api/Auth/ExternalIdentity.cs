namespace Shopify.Api.Auth;

public sealed record VerifiedExternalIdentity(
    string Provider,
    string ProviderUserId,
    string? Email,
    bool EmailVerified,
    string? FirstName,
    string? LastName);

public interface IExternalCredentialVerifier
{
    Task<VerifiedExternalIdentity> VerifyAsync(string provider, string credential, CancellationToken cancellationToken);
}

public sealed class InvalidExternalCredentialException : Exception { }
public sealed class ExternalProviderConfigurationException : Exception { }
public sealed class ExternalProviderTimeoutException : Exception { }
