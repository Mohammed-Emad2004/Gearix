namespace Shopify.Domain.Entities;

/// <summary>Exact conversion boundary for payment providers using minor units.</summary>
public static class Money
{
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

    private static decimal Pow10(int power)
    {
        var result = 1m;
        for (var index = 0; index < power; index++) result *= 10m;
        return result;
    }
}
