using Shopify.Application.Services;

namespace Shopify.Api.Services;

public sealed class RefundWebhookHandler(IRefundRepository repository, IGatewayRefundReader gateway, TimeProvider clock,
    PaymentLifecycleMetrics? metrics = null) : IRefundWebhookHandler
{
    public async Task ProcessAsync(WebhookEventClaim claim, CancellationToken cancellationToken)
    {
        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        var refund = await gateway.GetAsync(claim.ProviderObjectReference!, cancellationToken);
        if (refund.IsLiveMode || !refund.IsDirectAccount ||
            string.IsNullOrWhiteSpace(refund.RefundReference) ||
            !refund.RefundReference.StartsWith("re_", StringComparison.Ordinal) ||
            !string.Equals(refund.RefundReference, claim.ProviderObjectReference, StringComparison.Ordinal))
        {
            throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
        }

        var requestId = await repository.FindRequestIdAsync(refund.RefundReference, refund.RequestId, cancellationToken);
        if (requestId is not null)
        {
            try
            {
                await repository.ApplyProviderStateAsync(requestId.Value, refund, clock.GetUtcNow().UtcDateTime,
                    "WebhookEvent", cancellationToken);
                return;
            }
            catch (InvalidOperationException)
            {
                await repository.MarkNeedsReviewAsync(requestId.Value, "RefundEvidenceMismatch",
                    clock.GetUtcNow().UtcDateTime, "WebhookEvent", cancellationToken);
                throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
            }
        }

        var chargeMatch = await repository.FindCapturedChargeForRefundAsync(refund.PaymentIntentReference,
            refund.ChargeReference, cancellationToken);
        if (!string.IsNullOrWhiteSpace(refund.RequestId))
        {
            if (chargeMatch.OriginalTransactionId is Guid linkedChargeId)
            {
                await repository.LatchOrderRequiresReviewAsync(linkedChargeId, "RefundCorrelationMismatch",
                    clock.GetUtcNow().UtcDateTime, cancellationToken);
                throw new PaymentWebhookReviewException("RefundCorrelationMismatch");
            }
            throw new PaymentWebhookReviewException("RefundEvidenceUncorrelated");
        }

        if (chargeMatch.Outcome == "NotFound")
            throw new PaymentWebhookReviewException("RefundEvidenceUncorrelated");
        if (chargeMatch.Outcome == "Ambiguous")
            throw new PaymentWebhookReviewException("RefundCorrelationAmbiguous");
        if (chargeMatch.Outcome == "Conflict" || chargeMatch.OriginalTransactionId is not Guid originalTransactionId)
        {
            if (chargeMatch.OriginalTransactionId is Guid conflictId)
                await repository.LatchOrderRequiresReviewAsync(conflictId, "RefundEvidenceMismatch",
                    clock.GetUtcNow().UtcDateTime, cancellationToken);
            throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
        }

        var nowUtc = clock.GetUtcNow().UtcDateTime;
        try
        {
            var charge = await gateway.ResolveCapturedChargeAsync(originalTransactionId, cancellationToken);
            if (!IsConsistentExternalRefund(refund, charge))
            {
                await repository.LatchOrderRequiresReviewAsync(originalTransactionId, "RefundEvidenceMismatch", nowUtc, cancellationToken);
                throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
            }

            var listed = await gateway.ListAsync(charge.ChargeReference, cancellationToken);
            var listedMatch = listed.FirstOrDefault(x => string.Equals(x.RefundReference, refund.RefundReference, StringComparison.Ordinal));
            if (listedMatch is not null && !RefundsAgree(refund, listedMatch))
            {
                await repository.LatchOrderRequiresReviewAsync(originalTransactionId, "RefundEvidenceMismatch", nowUtc, cancellationToken);
                throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
            }

            var providerAmountRefunded = await gateway.GetChargeAmountRefundedAsync(charge.ChargeReference, cancellationToken);
            var evidenceToDiscover = listedMatch is null ? listed.Append(refund).ToArray() : listed;
            var discovered = await repository.DiscoverExternalRefundsAsync(originalTransactionId, charge,
                evidenceToDiscover, providerAmountRefunded, nowUtc, cancellationToken);
            for (var i = 0; i < discovered; i++) metrics?.RefundExternalDiscovered();
        }
        catch (PaymentWebhookReviewException) { throw; }
        catch (InvalidOperationException)
        {
            await repository.LatchOrderRequiresReviewAsync(originalTransactionId, "RefundEvidenceMismatch", nowUtc, cancellationToken);
            throw new PaymentWebhookReviewException("RefundEvidenceMismatch");
        }
    }

    private static bool IsConsistentExternalRefund(ProviderRefundEvidence refund, OriginalChargeEvidence charge) =>
        !refund.IsLiveMode && refund.IsDirectAccount && !charge.IsLiveMode && charge.IsDirectAccount &&
        charge.IsCaptured && !charge.IsDisputed &&
        refund.AmountMinor > 0 && refund.AmountMinor <= charge.CapturedAmountMinor &&
        string.Equals(refund.ChargeReference, charge.ChargeReference, StringComparison.Ordinal) &&
        string.Equals(refund.PaymentIntentReference, charge.PaymentIntentReference, StringComparison.Ordinal) &&
        string.Equals(refund.CurrencyCode, charge.CurrencyCode, StringComparison.Ordinal) &&
        (refund.OrderId is null || refund.OrderId == charge.OrderId) &&
        (refund.PaymentAttemptId is null || refund.PaymentAttemptId == charge.PaymentAttemptId);

    private static bool RefundsAgree(ProviderRefundEvidence left, ProviderRefundEvidence right) =>
        string.Equals(left.RefundReference, right.RefundReference, StringComparison.Ordinal) &&
        string.Equals(left.ChargeReference, right.ChargeReference, StringComparison.Ordinal) &&
        string.Equals(left.PaymentIntentReference, right.PaymentIntentReference, StringComparison.Ordinal) &&
        left.AmountMinor == right.AmountMinor &&
        string.Equals(left.CurrencyCode, right.CurrencyCode, StringComparison.Ordinal) &&
        string.Equals(left.Status, right.Status, StringComparison.Ordinal);
}
