using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class StripeConfigurationValidationTests
{
    [Theory]
    [InlineData("sk_live_synthetic")]
    [InlineData("rk_live_synthetic")]
    public void U6_TestBoundary_RejectsLiveApiKeys(string key) =>
        Assert.False(StripeConfigurationValidator.IsValid(
            new StripeSecrets { SecretKey = key, WebhookSecret = "whsec_synthetic" },
            StripePaymentGateway.SdkApiVersion, true, restrictedKeyPermissionsConfirmed: true));

    [Theory]
    [InlineData("sk_test_synthetic", false, true)]
    [InlineData("sk_test_synthetic", true, true)]
    [InlineData("rk_test_synthetic", false, false)]
    [InlineData("rk_test_synthetic", true, true)]
    [InlineData("sk_live_synthetic", true, false)]
    [InlineData("rk_live_synthetic", true, false)]
    [InlineData("pk_test_synthetic", true, false)]
    [InlineData("whsec_synthetic", true, false)]
    [InlineData(null, true, false)]
    [InlineData("", true, false)]
    [InlineData(" ", true, false)]
    [InlineData("sk_test_", true, false)]
    [InlineData("rk_test_", true, false)]
    [InlineData(" sk_test_synthetic", true, false)]
    [InlineData("sk_test_synthetic\n", true, false)]
    [InlineData("SK_TEST_synthetic", true, false)]
    public void OnlyTestApiKeysWithConfirmedRestrictedPermissionsAreAccepted(
        string? key, bool permissionsConfirmed, bool expected) =>
        Assert.Equal(expected, StripeConfigurationValidator.IsValid(
            new StripeSecrets { SecretKey = key, WebhookSecret = "whsec_synthetic" },
            StripePaymentGateway.SdkApiVersion, true, permissionsConfirmed));

    [Theory]
    [InlineData("whsec_synthetic", true)]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData(" ", false)]
    [InlineData("whsec_", false)]
    [InlineData("sk_test_synthetic", false)]
    [InlineData("rk_test_synthetic", false)]
    [InlineData("sk_live_synthetic", false)]
    [InlineData("rk_live_synthetic", false)]
    [InlineData("synthetic", false)]
    [InlineData("WHSEC_synthetic", false)]
    [InlineData(" whsec_synthetic", false)]
    [InlineData("whsec_synthetic\n", false)]
    public void WebhookSecretRequiresItsOwnPrefix(string? secret, bool expected) =>
        Assert.Equal(expected, StripeConfigurationValidator.IsValid(
            new StripeSecrets { SecretKey = "sk_test_synthetic", WebhookSecret = secret },
            StripePaymentGateway.SdkApiVersion, true));

    [Fact]
    public void WebhookSecretRotationMustBeExplicitlyConfirmed() =>
        Assert.False(StripeConfigurationValidator.IsValid(
            new StripeSecrets { SecretKey = "sk_test_synthetic", WebhookSecret = "whsec_synthetic" },
            StripePaymentGateway.SdkApiVersion, false));

    [Theory]
    [InlineData("2026-11-18.endive", true)]
    [InlineData("2026-09-30.endive", true)]
    [InlineData("2026-09-30.basil", false)]
    [InlineData("2020-08-27", false)]
    [InlineData("not-a-version", false)]
    [InlineData(null, false)]
    [InlineData("", false)]
    [InlineData(" ", false)]
    public void WebhookVersionUsesSdkReleaseFamilyCompatibility(string? version, bool expected) =>
        Assert.Equal(expected, StripeConfigurationValidator.IsValid(
            new StripeSecrets { SecretKey = "sk_test_synthetic", WebhookSecret = "whsec_synthetic" },
            version, true));
}
