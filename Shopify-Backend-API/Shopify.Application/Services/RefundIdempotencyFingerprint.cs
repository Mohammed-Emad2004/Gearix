using System.Security.Cryptography;
using System.Text;

namespace Shopify.Application.Services;

public static class RefundIdempotencyFingerprint
{
    public static string Hash(string canonicalValue) => Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(canonicalValue)));

    public static string Request(Guid originalTransactionId, int orderId, long amountMinor, string currency,
        string reasonCategory, string normalizedReason) => Hash(string.Join('\n', originalTransactionId.ToString("D"),
        orderId.ToString(System.Globalization.CultureInfo.InvariantCulture), amountMinor.ToString(System.Globalization.CultureInfo.InvariantCulture),
        currency, reasonCategory, normalizedReason));
}
