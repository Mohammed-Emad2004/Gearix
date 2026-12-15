namespace Shopify.Domain.Entities;

/// <summary>Exact conversion boundary for payment providers using minor units.</summary>
public static class Money
{
    public const long MaximumEgpPaymentMinorUnits = 99_999_999;

    public static long ToMinorUnits(decimal amount, int fractionDigits = 2)
    {
        if (amount < 0m) throw new ArgumentOutOfRangeException(nameof(amount));
        if (fractionDigits is < 0 or > 4) throw new ArgumentOutOfRangeException(nameof(fractionDigits));
        var factor = Pow10(fractionDigits);
        var scaled = checked(amount * factor);
        if (scaled != decimal.Truncate(scaled))
            throw new ArgumentException("Amount has more fractional digits than the currency supports.", nameof(amount));
        return checked((long)scaled);
    }

    public static decimal FromMinorUnits(long amount, int fractionDigits = 2)
    {
        if (amount < 0) throw new ArgumentOutOfRangeException(nameof(amount));
        if (fractionDigits is < 0 or > 4) throw new ArgumentOutOfRangeException(nameof(fractionDigits));
        return amount / Pow10(fractionDigits);
    }

    public static long ToPaymentMinorUnits(decimal amount, string currencyCode)
    {
        if (!string.Equals(currencyCode, "EGP", StringComparison.OrdinalIgnoreCase))
            throw new ArgumentException("Only EGP is currently supported for payment.", nameof(currencyCode));
        var minor = ToMinorUnits(amount);
        if (minor is <= 0 or > MaximumEgpPaymentMinorUnits)
            throw new ArgumentOutOfRangeException(nameof(amount), "Payment amount is outside the supported EGP range.");
        return minor;
    }

    private static decimal Pow10(int power)
    {
        var result = 1m;
        for (var index = 0; index < power; index++) result *= 10m;
        return result;
    }
}
