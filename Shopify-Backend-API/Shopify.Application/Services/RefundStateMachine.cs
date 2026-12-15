namespace Shopify.Application.Services;

public static class RefundStateMachine
{
    private static readonly IReadOnlyDictionary<string, HashSet<string>> Allowed = new Dictionary<string, HashSet<string>>(StringComparer.Ordinal)
    {
        ["Reserved"] = ["Dispatching", "NeedsReview"],
        ["Dispatching"] = ["Pending", "Unknown", "Succeeded", "Failed", "Canceled", "NeedsReview"],
        ["Pending"] = ["Succeeded", "Failed", "Canceled", "NeedsReview"],
        // Failed/Canceled are reachable only through repository methods that verify definitive provider evidence.
        ["Unknown"] = ["Pending", "Succeeded", "Failed", "Canceled", "NeedsReview"],
        ["NeedsReview"] = ["Succeeded", "Failed", "Canceled"]
    };

    public static bool CanTransition(string from, string to) => Allowed.TryGetValue(from, out var targets) && targets.Contains(to);

    public static void EnsureTransition(string from, string to)
    {
        if (!CanTransition(from, to)) throw new InvalidOperationException("Refund state transition is not permitted.");
    }
}
