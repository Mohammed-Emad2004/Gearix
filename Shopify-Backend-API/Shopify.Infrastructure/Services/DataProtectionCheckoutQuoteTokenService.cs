using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.DataProtection;
using Shopify.Application.Services;

namespace Shopify.Infrastructure.Services;

public sealed class DataProtectionCheckoutQuoteTokenService : ICheckoutQuoteTokenService
{
    private readonly IDataProtector _protector;

    public DataProtectionCheckoutQuoteTokenService(IDataProtectionProvider provider) =>
        _protector = provider.CreateProtector("Gearix.CheckoutQuote.v1");

    public string Protect(string userId, string requestFingerprint, string calculationFingerprint, DateTime expiresAtUtc)
    {
        var payload = JsonSerializer.Serialize(new QuotePayload(userId, requestFingerprint, calculationFingerprint, expiresAtUtc));
        return _protector.Protect(payload);
    }

    public bool TryUnprotect(string token, out string userId, out string requestFingerprint,
        out string calculationFingerprint, out DateTime expiresAtUtc)
    {
        userId = requestFingerprint = calculationFingerprint = string.Empty;
        expiresAtUtc = DateTime.MinValue;
        try
        {
            var payload = JsonSerializer.Deserialize<QuotePayload>(_protector.Unprotect(token));
            if (payload is null || string.IsNullOrWhiteSpace(payload.UserId) ||
                !IsSha256(payload.RequestFingerprint) || !IsSha256(payload.CalculationFingerprint))
                return false;
            userId = payload.UserId;
            requestFingerprint = payload.RequestFingerprint;
            calculationFingerprint = payload.CalculationFingerprint;
            expiresAtUtc = payload.ExpiresAtUtc;
            return true;
        }
        catch (Exception exception) when (exception is CryptographicException or JsonException or ArgumentException)
        {
            return false;
        }
    }

    private static bool IsSha256(string value)
    {
        try { return Convert.FromHexString(value).Length == 32; }
        catch (FormatException) { return false; }
    }

    private sealed record QuotePayload(string UserId, string RequestFingerprint, string CalculationFingerprint, DateTime ExpiresAtUtc);
}
