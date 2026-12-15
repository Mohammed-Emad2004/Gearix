namespace Shopify.Application.Services;

public static class RefundReasonValidator
{
    private static readonly HashSet<string> Categories = new(StringComparer.Ordinal)
    {
        "CustomerCancellation", "DamagedOrDefective", "WrongItemDelivered", "FulfillmentShortage",
        "OverchargeOrDuplicate", "GoodwillAdjustment"
    };

    public static bool TryNormalize(string? category, string? detail, out string normalized)
    {
        normalized = string.Empty;
        if (category is null || !Categories.Contains(category) || detail is null || detail.Any(char.IsControl)) return false;
        normalized = string.Join(' ', detail.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
        return normalized.Length is >= 10 and <= 500;
    }
}

public sealed class RefundOptions
{
    public bool Enabled { get; set; }
    public bool SchemaReady { get; set; }
    public int DispatchWindowMinutes { get; set; } = 15;
    public int MinAbsenceCoolingMinutes { get; set; } = 30;
    public int MaxAutoProbeAttempts { get; set; } = 12;
    public int MaxUnknownDurationMinutes { get; set; } = 30;
    public int MaxPendingHours { get; set; } = 72;
    public int ExternalDiscoveryIntervalMinutes { get; set; } = 15;
    public int ExternalDiscoveryBatchSize { get; set; } = 5;
    public string? ExpectedAccountId { get; set; }
    // OD-03 has no numeric threshold supplied; safest owner-approved default is dual control for all dispatches.
    public bool RequireDistinctApproverForEveryRefund { get; set; } = true;
}
