namespace Shopify.Application.Services;

public static class PaymentWebhookRetryPolicy
{
    public const int MaximumClaims = 8;
    public const int InitialDelaySeconds = 30;
    public const int MaximumDelaySeconds = 1800;

    public static DateTime? NextAttemptUtc(DateTime nowUtc, int failedClaimCount, int jitterSeconds)
    {
        if (failedClaimCount < 1) throw new ArgumentOutOfRangeException(nameof(failedClaimCount));
        if (jitterSeconds < 0) throw new ArgumentOutOfRangeException(nameof(jitterSeconds));
        if (failedClaimCount >= MaximumClaims) return null;
        var exponent = Math.Min(failedClaimCount - 1, 6);
        var basis = Math.Min(MaximumDelaySeconds, InitialDelaySeconds * (1 << exponent));
        var maxJitter = Math.Max(1, basis / 5);
        if (jitterSeconds >= maxJitter) throw new ArgumentOutOfRangeException(nameof(jitterSeconds));
        return nowUtc.AddSeconds(Math.Min(MaximumDelaySeconds, basis + jitterSeconds));
    }
}
