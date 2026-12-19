using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Http;
using System.Net.Http.Headers;
using System.Text.Json;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Stripe;

namespace Shopify.Infrastructure.Services;

/// <summary>Test-mode-only Stripe adapter. Provider reads and writes are always outside SQL transactions.</summary>
public sealed class StripeRefundGateway(AppDbContext db, StripeSecrets secrets, RefundOptions options,
    IHttpClientFactory clients) : IRefundGateway
{
    private readonly Lazy<StripeClient> _client = new(() => new(
        secrets.SecretKey ?? string.Empty,
        httpClient: new SystemNetHttpClient(clients.CreateClient("StripeRefundGateway"), maxNetworkRetries: 0)));

    public async Task VerifyConfiguredAccountAsync(CancellationToken cancellationToken)
    {
        EnsureTestMode();
        if (string.IsNullOrWhiteSpace(options.ExpectedAccountId)) throw new InvalidOperationException("Expected Stripe account is not configured.");
        using var client = clients.CreateClient("StripeRefundGateway");
        using var request = new HttpRequestMessage(HttpMethod.Get, "https://api.stripe.com/v1/account");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", secrets.SecretKey);
        using var response = await client.SendAsync(request, cancellationToken);
        response.EnsureSuccessStatusCode();
        await using var stream = await response.Content.ReadAsStreamAsync(cancellationToken);
        using var json = await JsonDocument.ParseAsync(stream, cancellationToken: cancellationToken);
        var root = json.RootElement;
        if (!root.TryGetProperty("id", out var id) ||
            id.ValueKind != JsonValueKind.String ||
            !string.Equals(
                id.GetString(),
                options.ExpectedAccountId,
                StringComparison.Ordinal))
        {
            throw new InvalidOperationException(
                "Stripe account identity validation failed.");
        }
    }

    public async Task<OriginalChargeEvidence> ResolveCapturedChargeAsync(Guid transactionId, CancellationToken cancellationToken)
    {
        EnsureTestMode();
        var tx = await db.PaymentTransactions.AsNoTracking().SingleOrDefaultAsync(x => x.Id == transactionId, cancellationToken)
            ?? throw new InvalidOperationException("Original charge was not found.");
        if (tx.Type != PaymentTransactionTypes.Charge || tx.Status != PaymentTransactionStatuses.Succeeded ||
            tx.Provider != "Stripe" || tx.AmountMinor <= 0 || tx.CurrencyCode != "EGP" ||
            !tx.ProviderTransactionReference.StartsWith("pi_", StringComparison.Ordinal))
            throw new InvalidOperationException("Original charge evidence is not eligible.");

        var intent = await new PaymentIntentService(_client.Value).GetAsync(tx.ProviderTransactionReference,
            new PaymentIntentGetOptions { Expand = ["latest_charge"] }, cancellationToken: cancellationToken);
        if (intent.Livemode || intent.AmountReceived != tx.AmountMinor || intent.Currency?.ToUpperInvariant() != tx.CurrencyCode ||
            !string.Equals(intent.Id, tx.ProviderTransactionReference, StringComparison.Ordinal) ||
            !string.Equals(intent.Metadata?.GetValueOrDefault("gearix_order_id"),
                tx.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture), StringComparison.Ordinal) ||
            !string.Equals(intent.Metadata?.GetValueOrDefault("gearix_payment_attempt_id"),
                tx.PaymentAttemptId.ToString("D"), StringComparison.Ordinal) ||
            intent.OnBehalfOfId is not null || intent.TransferData?.DestinationId is not null)
            throw new InvalidOperationException("Provider charge evidence does not match the local captured payment.");

        var chargeService = new ChargeService(_client.Value);
        var matches = new List<Charge>();
        await foreach (var candidate in chargeService.ListAutoPagingAsync(new ChargeListOptions
        { PaymentIntent = intent.Id, Limit = 100 }, cancellationToken: cancellationToken))
        {
            if (candidate.Captured && candidate.Paid && candidate.Status == "succeeded") matches.Add(candidate);
            if (matches.Count > 1) throw new InvalidOperationException("PaymentIntent has ambiguous captured charges.");
        }
        if (matches.Count != 1) throw new InvalidOperationException("PaymentIntent has no unique captured charge.");
        var charge = await chargeService.GetAsync(matches[0].Id, cancellationToken: cancellationToken);
        if (charge.Livemode || charge.PaymentIntentId != intent.Id || !charge.Captured || !charge.Paid ||
            charge.AmountCaptured != tx.AmountMinor || charge.Currency?.ToUpperInvariant() != tx.CurrencyCode || charge.Refunded && charge.AmountRefunded <= 0 ||
            charge.Disputed || charge.OnBehalfOfId is not null || charge.TransferData?.DestinationId is not null ||
            intent.LatestChargeId is not null && !string.Equals(intent.LatestChargeId, charge.Id, StringComparison.Ordinal) ||
            tx.ProviderChargeReference is not null && !string.Equals(tx.ProviderChargeReference, charge.Id, StringComparison.Ordinal) ||
            HasConflictingChargeMetadata(charge.Metadata, tx))
            throw new InvalidOperationException("Captured Charge identity or amount is inconsistent.");

        return new(tx.Id, tx.OrderId, tx.PaymentAttemptId, tx.Provider, intent.Id, charge.Id,
            charge.AmountCaptured, charge.AmountRefunded, charge.Currency!.ToUpperInvariant(), false,
            true, charge.Captured, charge.Disputed);
    }

    public async Task<IReadOnlyList<ProviderRefundEvidence>> ListAsync(string chargeReference, CancellationToken cancellationToken)
    {
        EnsureTestMode();
        var service = new Stripe.RefundService(_client.Value);
        var list = new List<ProviderRefundEvidence>();
        await foreach (var refund in service.ListAutoPagingAsync(new RefundListOptions { Charge = chargeReference, Limit = 100 }, cancellationToken: cancellationToken))
            list.Add(Map(refund));
        return list;
    }

    public async Task<ProviderRefundEvidence> GetAsync(string refundReference, CancellationToken cancellationToken)
    {
        EnsureTestMode();
        return Map(await new Stripe.RefundService(_client.Value).GetAsync(refundReference, cancellationToken: cancellationToken));
    }

    public async Task<long> GetChargeAmountRefundedAsync(string chargeReference, CancellationToken cancellationToken)
    {
        EnsureTestMode();
        return (await new ChargeService(_client.Value).GetAsync(chargeReference, cancellationToken: cancellationToken)).AmountRefunded;
    }

    public async Task<ProviderRefundEvidence> CreateAsync(RefundRequestView request, OriginalChargeEvidence charge,
        string providerIdempotencyKey, CancellationToken cancellationToken)
    {
        EnsureTestMode();
        if (string.IsNullOrWhiteSpace(options.ExpectedAccountId)) throw new InvalidOperationException("Stripe account identity is not configured.");
        var createOptions = new RefundCreateOptions
        {
            Charge = charge.ChargeReference,
            Amount = request.AmountMinor,
            Currency = charge.CurrencyCode.ToLowerInvariant(),
            Metadata = new Dictionary<string, string>
            {
                ["gearix_refund_request_id"] = request.Id.ToString("D"),
                ["gearix_order_id"] = charge.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture),
                ["gearix_payment_attempt_id"] = charge.PaymentAttemptId.ToString("D")
            },
            Reason = request.ReasonCategory == "OverchargeOrDuplicate" ? "duplicate" : "requested_by_customer"
        };
        var result = await new Stripe.RefundService(_client.Value).CreateAsync(createOptions,
            new RequestOptions { IdempotencyKey = providerIdempotencyKey }, cancellationToken);
        return Map(result);
    }

    private ProviderRefundEvidence Map(Stripe.Refund refund)
    {
        int? orderId = null;
        if (refund.Metadata?.TryGetValue("gearix_order_id", out var rawOrderId) == true)
        {
            orderId = int.TryParse(rawOrderId, System.Globalization.NumberStyles.None,
                System.Globalization.CultureInfo.InvariantCulture, out var parsedOrder) && parsedOrder > 0
                ? parsedOrder : -1;
        }
        Guid? attemptId = null;
        if (refund.Metadata?.TryGetValue("gearix_payment_attempt_id", out var rawAttemptId) == true)
        {
            attemptId = Guid.TryParse(rawAttemptId, out var parsedAttempt) && parsedAttempt != Guid.Empty
                ? parsedAttempt : Guid.Empty;
        }
        return new(
            refund.Id, refund.ChargeId ?? string.Empty, refund.PaymentIntentId ?? string.Empty,
            refund.Metadata?.GetValueOrDefault("gearix_refund_request_id"), refund.Amount,
            refund.Currency?.ToUpperInvariant() ?? string.Empty, refund.Status ?? string.Empty,
            secrets.SecretKey?.StartsWith("sk_test_", StringComparison.Ordinal) != true &&
            secrets.SecretKey?.StartsWith("rk_test_", StringComparison.Ordinal) != true,
            refund.Created.ToUniversalTime(), true, orderId, attemptId);
    }

    private static bool HasConflictingChargeMetadata(IDictionary<string, string>? metadata, PaymentTransaction tx)
    {
        if (metadata is null) return false;
        if (metadata.TryGetValue("gearix_order_id", out var orderRaw) &&
            !string.Equals(orderRaw, tx.OrderId.ToString(System.Globalization.CultureInfo.InvariantCulture), StringComparison.Ordinal))
            return true;
        if (metadata.TryGetValue("gearix_payment_attempt_id", out var attemptRaw) &&
            !string.Equals(attemptRaw, tx.PaymentAttemptId.ToString("D"), StringComparison.Ordinal))
            return true;
        return false;
    }

    private void EnsureTestMode()
    {
        if (secrets.SecretKey is null ||
            !(secrets.SecretKey.StartsWith("sk_test_", StringComparison.Ordinal) || secrets.SecretKey.StartsWith("rk_test_", StringComparison.Ordinal)))
            throw new InvalidOperationException("Refund provider is restricted to Stripe Test Mode.");
    }
}
