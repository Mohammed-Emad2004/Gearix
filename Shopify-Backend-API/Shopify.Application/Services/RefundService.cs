using System.Net;
using System.Security.Cryptography;
using System.Text;
using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public sealed class RefundServiceException(HttpStatusCode statusCode, string code)
    : Exception("Refund request cannot be completed.")
{
    public HttpStatusCode StatusCode { get; } = statusCode;
    public string Code { get; } = code;
}

public sealed class RefundService(IRefundRepository repository, IRefundGateway gateway,
    RefundOptions options, StripeSecrets stripe, PaymentGatewayOptions payments, TimeProvider clock,
    PaymentLifecycleMetrics? metrics = null) : IRefundService
{
    public Task<AdminRefundOrdersPage> GetAdminOrdersAsync(AdminOrdersQuery query, CancellationToken cancellationToken) =>
        repository.GetAdminOrdersAsync(query, cancellationToken);

    public Task<AdminRefundOrdersPage> GetAdminOrdersAsync(int page, int pageSize, string? paymentStatus,
        string? refundStatus, CancellationToken cancellationToken) =>
        repository.GetAdminOrdersAsync(new AdminOrdersQuery(page, pageSize, paymentStatus, refundStatus), cancellationToken);

    public Task<IReadOnlyList<RefundChargeView>> GetRefundChargesAsync(int orderId, CancellationToken cancellationToken) =>
        repository.GetRefundChargesAsync(orderId, cancellationToken);

    public Task<IReadOnlyList<ExternalRefundView>> GetExternalRefundsAsync(int orderId, CancellationToken cancellationToken) =>
        repository.GetExternalRefundsAsync(orderId, cancellationToken);

    public async Task<RefundCapacityView> GetCapacityAsync(int orderId, Guid originalTransactionId, CancellationToken cancellationToken)
    {
        EnsureEnabled();
        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        var charge = await gateway.ResolveCapturedChargeAsync(originalTransactionId, cancellationToken);
        if (charge.OrderId != orderId) throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
        var refunds = await gateway.ListAsync(charge.ChargeReference, cancellationToken);
        var providerRefunded = await gateway.GetChargeAmountRefundedAsync(charge.ChargeReference, cancellationToken);
        var discovered = await repository.DiscoverExternalRefundsAsync(originalTransactionId, charge, refunds, providerRefunded, clock.GetUtcNow().UtcDateTime, cancellationToken);
        for (var i = 0; i < discovered; i++) metrics?.RefundExternalDiscovered();
        return await repository.GetCapacityAsync(orderId, originalTransactionId, cancellationToken);
    }

    public Task<RefundRequestView?> GetRequestAsync(Guid requestId, CancellationToken cancellationToken) =>
        repository.GetRequestAsync(requestId, cancellationToken);
    public Task<IReadOnlyList<RefundRequestDetail>> GetOrderRequestsAsync(int orderId, CancellationToken cancellationToken) =>
        repository.GetOrderRequestsAsync(orderId, cancellationToken);
    public Task<RefundRequestDetail?> GetRequestDetailAsync(int orderId, Guid requestId, CancellationToken cancellationToken) =>
        repository.GetRequestDetailAsync(orderId, requestId, cancellationToken);

    public async Task<RefundRequestView> RequestAsync(RefundCreateCommand command, string actorUserId, CancellationToken cancellationToken)
    {
        EnsureEnabled();
        if (command.AmountMinor is <= 0 or > 99_999_999 || command.IdempotencyKey.Length is < 8 or > 200 ||
            !RefundReasonValidator.TryNormalize(command.ReasonCategory, command.ReasonDetail, out var reason))
            throw new RefundServiceException(HttpStatusCode.BadRequest, "refund_request_invalid");

        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        var charge = await gateway.ResolveCapturedChargeAsync(command.OriginalTransactionId, cancellationToken);
        ValidateCharge(charge, command.OriginalTransactionId);
        if (charge.OrderId != command.OrderId)
            throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
        var refunds = await gateway.ListAsync(charge.ChargeReference, cancellationToken);
        var observedRefunded = await gateway.GetChargeAmountRefundedAsync(charge.ChargeReference, cancellationToken);
        ValidateProviderRefundList(refunds, charge);
        if (observedRefunded != charge.AmountRefundedMinor)
            throw new RefundServiceException(HttpStatusCode.Conflict, "provider_refund_evidence_changed");

        var normalizedCommand = command with { ReasonDetail = reason };
        var keyHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(command.OriginalTransactionId.ToString("D") + "\n" + actorUserId + "\n" + command.IdempotencyKey.Trim())));
        var fingerprint = RefundIdempotencyFingerprint.Request(command.OriginalTransactionId, charge.OrderId,
            command.AmountMinor, charge.CurrencyCode, command.ReasonCategory, reason);
        var result = await repository.ReserveAsync(normalizedCommand, actorUserId, keyHash, fingerprint, charge,
            refunds, observedRefunded, clock.GetUtcNow().UtcDateTime, options.DispatchWindowMinutes, cancellationToken);
        metrics?.RefundRequest(result.IdempotentReplay ? "idempotent_replay" : "reserved");
        return result.Request;
    }

    public async Task<RefundRequestView> ApproveAndDispatchAsync(Guid requestId, string actorUserId, CancellationToken cancellationToken)
    {
        EnsureEnabled();
        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        var current = await repository.GetRequestAsync(requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
        var chargeEvidence = await gateway.ResolveCapturedChargeAsync(current.OriginalTransactionId, cancellationToken);
        ValidateCharge(chargeEvidence, current.OriginalTransactionId);
        var providerRefunds = await gateway.ListAsync(chargeEvidence.ChargeReference, cancellationToken);
        var providerAmountRefunded = await gateway.GetChargeAmountRefundedAsync(chargeEvidence.ChargeReference, cancellationToken);
        var dispatch = await repository.ApproveAndMarkDispatchingAsync(requestId, actorUserId,
            clock.GetUtcNow().UtcDateTime, chargeEvidence, providerRefunds, providerAmountRefunded, cancellationToken);
        var request = dispatch.Request;
        var charge = await gateway.ResolveCapturedChargeAsync(request.OriginalTransactionId, cancellationToken);
        try
        {
            ValidateCharge(charge, request.OriginalTransactionId);
            // This is the only provider-creation call site; a committed reservation and distinct approver are required.
            var created = await gateway.CreateAsync(request, charge, dispatch.ProviderIdempotencyKey, cancellationToken);
            var verified = await gateway.GetAsync(created.RefundReference, cancellationToken);
            ValidateRefund(verified, request, charge);
            await repository.ApplyProviderStateAsync(request.Id, verified, clock.GetUtcNow().UtcDateTime,
                "ProviderCreateResponse", cancellationToken);
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
        catch (RefundServiceException)
        {
            await repository.MarkNeedsReviewAsync(request.Id, "ProviderEvidenceMismatch", clock.GetUtcNow().UtcDateTime,
                "ProviderCreateResponse", cancellationToken);
        }
        catch (InvalidOperationException)
        {
            await repository.MarkNeedsReviewAsync(request.Id, "ProviderEvidenceMismatch", clock.GetUtcNow().UtcDateTime,
                "ProviderCreateResponse", cancellationToken);
        }
        catch
        {
            // A transport failure is ambiguous. Keep the committed reservation and never blindly retry Create.
            await repository.RecordUnknownAsync(request.Id, "provider_outcome_unknown", clock.GetUtcNow().UtcDateTime, cancellationToken);
        }
        return await repository.GetRequestAsync(request.Id, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.Conflict, "refund_state_unavailable");
    }

    public async Task<RefundRequestView> ReconcileAsync(Guid requestId, CancellationToken cancellationToken)
    {
        EnsureEnabled();
        var request = await repository.GetRequestAsync(requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
        await gateway.VerifyConfiguredAccountAsync(cancellationToken);
        ProviderRefundEvidence? evidence = null;
        if (request.Status is RefundRequestStatuses.Dispatching or RefundRequestStatuses.Unknown or RefundRequestStatuses.Pending or RefundRequestStatuses.Reserved)
        {
            // Candidate resolution reloads immutable charge references; the worker and this endpoint never call CreateAsync.
            var charge = await gateway.ResolveCapturedChargeAsync(request.OriginalTransactionId, cancellationToken);
            if (request.ProviderRefundReference is not null)
                evidence = await gateway.GetAsync(request.ProviderRefundReference, cancellationToken);
            else if (request.Status is RefundRequestStatuses.Dispatching or RefundRequestStatuses.Unknown || request.Status == RefundRequestStatuses.Reserved)
            {
                var matches = (await gateway.ListAsync(charge.ChargeReference, cancellationToken))
                    .Where(x => x.RequestId == request.Id.ToString("D")).ToArray();
                if (matches.Length == 1) evidence = await gateway.GetAsync(matches[0].RefundReference, cancellationToken);
                else if (matches.Length > 1)
                    await repository.MarkNeedsReviewAsync(request.Id, "DuplicateProviderRefundEvidence", clock.GetUtcNow().UtcDateTime, "ProviderPoll", cancellationToken);
            }
        }
        if (evidence is not null)
            await repository.ApplyProviderStateAsync(request.Id, evidence, clock.GetUtcNow().UtcDateTime, "ProviderPoll", cancellationToken);
        else
            await repository.RecordProbeOutcomeAsync(request.Id, false, "provider_refund_not_found", clock.GetUtcNow().UtcDateTime,
                options, cancellationToken);
        return await repository.GetRequestAsync(requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
    }

    public async Task<RefundRequestView> ResolveReviewAsync(Guid requestId, string actorUserId, string action,
        string reviewNote, CancellationToken cancellationToken)
    {
        EnsureEnabled();
        var detail = await repository.GetRequestDetailAsync((await repository.GetRequestAsync(requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found")).OrderId, requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
        if (detail.Request.Status != RefundRequestStatuses.NeedsReview ||
            string.Equals(detail.RequestedByUserId, actorUserId, StringComparison.Ordinal))
            throw new RefundServiceException(HttpStatusCode.Conflict, "refund_review_requires_distinct_reviewer");
        if (reviewNote is null || reviewNote.Any(char.IsControl))
            throw new RefundServiceException(HttpStatusCode.BadRequest, "refund_review_note_invalid");
        var normalizedNote = string.Join(' ', reviewNote.Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries));
        if (normalizedNote.Length is < 10 or > 500)
            throw new RefundServiceException(HttpStatusCode.BadRequest, "refund_review_note_invalid");
        await gateway.VerifyConfiguredAccountAsync(cancellationToken);

        if (action == "VerifyProviderOutcome")
        {
            var charge = await gateway.ResolveCapturedChargeAsync(detail.Request.OriginalTransactionId, cancellationToken);
            ProviderRefundEvidence? evidence = null;
            if (detail.ProviderRefundReference is not null)
                evidence = await gateway.GetAsync(detail.ProviderRefundReference, cancellationToken);
            else
            {
                var matches = (await gateway.ListAsync(charge.ChargeReference, cancellationToken))
                    .Where(x => x.RequestId == requestId.ToString("D")).ToArray();
                if (matches.Length == 1) evidence = await gateway.GetAsync(matches[0].RefundReference, cancellationToken);
                if (matches.Length > 1) throw new RefundServiceException(HttpStatusCode.Conflict, "refund_provider_evidence_ambiguous");
            }
            if (evidence is null || evidence.Status is not ("succeeded" or "failed" or "canceled"))
                throw new RefundServiceException(HttpStatusCode.Conflict, "refund_provider_outcome_not_terminal");
            await repository.ApplyProviderStateAsync(requestId, evidence, clock.GetUtcNow().UtcDateTime,
                "ManualResolution", cancellationToken, "AdminUser", actorUserId, normalizedNote);
        }
        else if (action == "ConfirmExternalAbsence")
        {
            if (detail.ProviderRefundReference is not null ||
                clock.GetUtcNow().UtcDateTime < detail.Request.DispatchDeadlineUtc.AddMinutes(options.MinAbsenceCoolingMinutes - options.DispatchWindowMinutes))
                throw new RefundServiceException(HttpStatusCode.Conflict, "refund_absence_cooling_period_active");
            var charge = await gateway.ResolveCapturedChargeAsync(detail.Request.OriginalTransactionId, cancellationToken);
            var providerRefunds = await gateway.ListAsync(charge.ChargeReference, cancellationToken);
            var matching = providerRefunds.Any(x => x.RequestId == requestId.ToString("D"));
            var localSettled = await repository.GetSettledRefundTotalAsync(detail.Request.OriginalTransactionId, cancellationToken);
            var providerAmountRefunded = await gateway.GetChargeAmountRefundedAsync(charge.ChargeReference, cancellationToken);
            if (matching || providerAmountRefunded != localSettled)
                throw new RefundServiceException(HttpStatusCode.Conflict, "refund_external_absence_not_proven");
            await repository.ResolveAbsentAsync(requestId, actorUserId, normalizedNote, clock.GetUtcNow().UtcDateTime,
                options.MinAbsenceCoolingMinutes, cancellationToken);
        }
        else throw new RefundServiceException(HttpStatusCode.BadRequest, "refund_review_action_invalid");

        return await repository.GetRequestAsync(requestId, cancellationToken)
            ?? throw new RefundServiceException(HttpStatusCode.NotFound, "refund_resource_not_found");
    }

    private void EnsureEnabled()
    {
        if (!options.Enabled || !options.SchemaReady || !payments.Enabled || !payments.SchemaReady ||
            string.IsNullOrWhiteSpace(options.ExpectedAccountId) || stripe.SecretKey is null ||
            !(stripe.SecretKey.StartsWith("sk_test_", StringComparison.Ordinal) || stripe.SecretKey.StartsWith("rk_test_", StringComparison.Ordinal)))
            throw new RefundServiceException(HttpStatusCode.ServiceUnavailable, "refunds_unavailable");
    }

    private static void ValidateCharge(OriginalChargeEvidence charge, Guid transactionId)
    {
        if (charge.TransactionId != transactionId || !string.Equals(charge.Provider, "Stripe", StringComparison.Ordinal) ||
            !charge.ChargeReference.StartsWith("ch_", StringComparison.Ordinal) || !charge.PaymentIntentReference.StartsWith("pi_", StringComparison.Ordinal) ||
            charge.CapturedAmountMinor <= 0 || charge.CurrencyCode != "EGP" || charge.IsLiveMode || !charge.IsDirectAccount ||
            !charge.IsCaptured || charge.IsDisputed)
            throw new RefundServiceException(HttpStatusCode.Conflict, "original_charge_not_eligible");
    }

    private static void ValidateProviderRefundList(IReadOnlyList<ProviderRefundEvidence> refunds, OriginalChargeEvidence charge)
    {
        var ids = new HashSet<string>(StringComparer.Ordinal);
        foreach (var refund in refunds)
        {
            if (!ids.Add(refund.RefundReference) || refund.IsLiveMode || !refund.IsDirectAccount ||
                refund.ChargeReference != charge.ChargeReference || refund.PaymentIntentReference != charge.PaymentIntentReference ||
                refund.CurrencyCode != charge.CurrencyCode || refund.AmountMinor <= 0)
                throw new RefundServiceException(HttpStatusCode.Conflict, "provider_refund_evidence_conflict");
        }
    }

    private static void ValidateRefund(ProviderRefundEvidence refund, RefundRequestView request, OriginalChargeEvidence charge)
    {
        if (!refund.RefundReference.StartsWith("re_", StringComparison.Ordinal) || refund.ChargeReference != charge.ChargeReference ||
            refund.PaymentIntentReference != charge.PaymentIntentReference || refund.AmountMinor != request.AmountMinor ||
            refund.CurrencyCode != charge.CurrencyCode || refund.IsLiveMode || !refund.IsDirectAccount ||
            refund.RequestId is not null && refund.RequestId != request.Id.ToString("D"))
            throw new RefundServiceException(HttpStatusCode.Conflict, "provider_refund_reference_mismatch");
        if (refund.Status is not ("succeeded" or "pending" or "requires_action" or "failed" or "canceled"))
            throw new RefundServiceException(HttpStatusCode.Conflict, "provider_refund_status_unknown");
    }
}
