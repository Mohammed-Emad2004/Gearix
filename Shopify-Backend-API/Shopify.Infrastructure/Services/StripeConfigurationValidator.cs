using Shopify.Application.Services;

namespace Shopify.Infrastructure.Services;

public static class StripeConfigurationValidator
{
    public static bool IsValid(StripeSecrets secrets, string? webhookApiVersion,
        bool webhookSecretRotationConfirmed, bool restrictedKeyPermissionsConfirmed = false) =>
        IsTestApiKey(secrets.SecretKey, restrictedKeyPermissionsConfirmed) &&
        IsWebhookSigningSecret(secrets.WebhookSecret) && webhookSecretRotationConfirmed &&
        StripePaymentGateway.IsCompatibleWebhookApiVersion(webhookApiVersion);

    // A prefix cannot establish restricted-key permissions. Before setting
    // Stripe:RestrictedKeyPermissionsConfirmed, the operator must verify Checkout
    // Sessions read/write and PaymentIntents read in Stripe. Account identity and
    // Dashboard endpoint verification remain separate Sandbox preflight gates.
    public static bool IsTestApiKey(string? value, bool restrictedKeyPermissionsConfirmed = false) =>
        HasCredentialPrefix(value, "sk_test_") ||
        restrictedKeyPermissionsConfirmed && HasCredentialPrefix(value, "rk_test_");

    public static bool IsWebhookSigningSecret(string? value) => HasCredentialPrefix(value, "whsec_");

    private static bool HasCredentialPrefix(string? value, string prefix) =>
        value is not null && value.StartsWith(prefix, StringComparison.Ordinal) &&
        value.Length > prefix.Length && !value.Any(char.IsWhiteSpace);
}
