namespace Shopify.Application.Services;

/// <summary>Pure, per-captured-charge refund capacity calculation. Does not enable live refund execution.</summary>
public static class ChargeRefundCapacityCalculator
{
    public static ChargeRefundCapacity Calculate(ChargeRefundSnapshot snapshot)
    {
        ArgumentNullException.ThrowIfNull(snapshot);
        if (snapshot.CapturedAmountMinor is <= 0 or > 99_999_999 || !IsSupportedCurrency(snapshot.CurrencyCode))
            throw new RefundCapacityException("charge_evidence_invalid");

        long succeeded = 0, pending = 0, unknown = 0, external = 0;
        var seen = new HashSet<string>(StringComparer.Ordinal);
        try
        {
            foreach (var item in snapshot.Refunds)
            {
                if (item.AmountMinor is <= 0 or > 99_999_999 || !string.Equals(item.CurrencyCode, snapshot.CurrencyCode, StringComparison.Ordinal))
                    throw new RefundCapacityException("refund_evidence_mismatch");
                if (string.IsNullOrWhiteSpace(item.ProviderRefundReference))
                    throw new RefundCapacityException("refund_reference_missing");
                if (!seen.Add(item.ProviderRefundReference))
                    return Review(succeeded, pending, unknown, external, snapshot.CapturedAmountMinor, "duplicate_provider_refund");

                switch (item.Bucket)
                {
                    case RefundCapacityBucket.Succeeded: succeeded = checked(succeeded + item.AmountMinor); break;
                    case RefundCapacityBucket.Pending: pending = checked(pending + item.AmountMinor); break;
                    case RefundCapacityBucket.Unknown: unknown = checked(unknown + item.AmountMinor); break;
                    case RefundCapacityBucket.External: external = checked(external + item.AmountMinor); break;
                    default: throw new RefundCapacityException("refund_bucket_invalid");
                }
            }

            var available = checked(snapshot.CapturedAmountMinor - succeeded - pending - unknown - external);
            return new(snapshot.CapturedAmountMinor, succeeded, pending, unknown, external, available,
                available < 0, available > 0, available < 0 ? "negative_refund_capacity" : null);
        }
        catch (OverflowException)
        {
            throw new RefundCapacityException("refund_capacity_overflow");
        }
    }

    private static ChargeRefundCapacity Review(long succeeded, long pending, long unknown, long external, long captured, string code) =>
        new(captured, succeeded, pending, unknown, external, 0, true, false, code);

    private static bool IsSupportedCurrency(string currency) => currency == "EGP";
}
