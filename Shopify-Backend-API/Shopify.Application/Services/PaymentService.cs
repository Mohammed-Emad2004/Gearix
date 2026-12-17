using System.Net;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public sealed class PaymentService(IPaymentRepository repository, IPaymentGateway gateway,
    PaymentGatewayOptions options, TimeProvider? timeProvider = null,
    PaymentLifecycleMetrics? metrics = null, IRefundWebhookHandler? refundWebhookHandler = null,
    MultiPaymentOptions? multiPaymentOptions = null) : IPaymentService
{
    private readonly TimeProvider _clock = timeProvider ?? TimeProvider.System;
    private readonly MultiPaymentOptions _multiPayment = multiPaymentOptions ?? new();

    public async Task<PaymentAttemptResponse> CreateFullPaymentAttemptAsync(string userId, int orderId,
        string idempotencyKey, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        if (string.IsNullOrWhiteSpace(userId) || orderId <= 0 || string.IsNullOrWhiteSpace(idempotencyKey) || idempotencyKey.Length > 128)
            throw new PaymentServiceException(HttpStatusCode.BadRequest, "A valid idempotency key and order are required.");
        var keyHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(userId + "\n" + orderId + "\n" + idempotencyKey.Trim())));
        const string fingerprint = "FULL_ORDER_EGP_V1";
        var now = _clock.GetUtcNow().UtcDateTime;
        var registration = await repository.RegisterFullPaymentAttemptAsync(userId, orderId, gateway.Provider,
            keyHash, fingerprint, now, cancellationToken);
        var attempt = registration.Attempt;

        if (PaymentStateMachine.Closed(attempt.Status) || attempt.Status == "NeedsReview")
            return ToResponse(attempt, null);
        if (attempt.CheckoutSessionReference is not null)
            return await ValidatedResponseAsync(attempt, cancellationToken);
        if (registration.Existing && attempt.CheckoutSessionReference is null)
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Payment outcome requires reconciliation before another provider request.");

        var expiresAt = DateTime.SpecifyKind(attempt.CreatedAtUtc, DateTimeKind.Utc).AddMinutes(options.SessionLifetimeMinutes);
        try
        {
            var session = await gateway.CreateCheckoutSessionAsync(new GatewayCheckoutRequest(
                attempt.Id, orderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.ProviderIdempotencyKey,
                RequireUrl(options.SuccessUrl), RequireUrl(options.CancelUrl), expiresAt), cancellationToken);
            await PersistValidatedAsync(attempt, session, cancellationToken);
            var saved = await repository.GetAttemptAsync(userId, orderId, attempt.Id, cancellationToken) ?? throw NotFound();
            return ValidatedResponse(saved, session);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, "ProviderTimeout", _clock.GetUtcNow().UtcDateTime, CancellationToken.None, attempt.Version);
            throw new PaymentServiceException(HttpStatusCode.GatewayTimeout, "Payment status is being verified. Check payment history before trying again.");
        }
        catch (PaymentGatewayException exception)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, exception.SafeCategory, _clock.GetUtcNow().UtcDateTime, CancellationToken.None, attempt.Version);
            throw new PaymentServiceException(HttpStatusCode.BadGateway, "Payment status is being verified. Check payment history before trying again.");
        }
    }

    public async Task<PaymentAttemptResponse> CreateInstallmentPaymentAttemptAsync(string userId, int orderId,
        Guid installmentId, string idempotencyKey, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        if (!_multiPayment.Enabled)
            throw new PaymentServiceException(HttpStatusCode.ServiceUnavailable, "Multi-Payment is not enabled.", "multi_payment_unavailable");
        if (string.IsNullOrWhiteSpace(userId) || orderId <= 0 || installmentId == Guid.Empty ||
            string.IsNullOrWhiteSpace(idempotencyKey) || idempotencyKey.Length > 128)
            throw new PaymentServiceException(HttpStatusCode.BadRequest, "A valid idempotency key and installment are required.");

        var planType = await repository.GetInstallmentPlanTypeAsync(userId, orderId, installmentId, cancellationToken);
        if (planType is null)
            throw new PaymentServiceException(HttpStatusCode.NotFound, "Installment was not found.");
        if (planType == PaymentPlanTypes.SplitTwoCard && !_multiPayment.SplitEnabled ||
            planType == PaymentPlanTypes.ScheduledSnpl && !_multiPayment.SnplEnabled)
            throw new PaymentServiceException(HttpStatusCode.ServiceUnavailable,
                "The selected payment-plan type is not enabled.", "payment_plan_unavailable");

        var keyHash = Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(
            userId + "\n" + orderId + "\n" + installmentId.ToString("D") + "\n" + idempotencyKey.Trim())));
        var fingerprint = "INSTALLMENT_EGP_V1:" + installmentId.ToString("N");
        var now = _clock.GetUtcNow().UtcDateTime;
        var registration = await repository.RegisterInstallmentPaymentAttemptAsync(userId, orderId, installmentId,
            gateway.Provider, keyHash, fingerprint, now, cancellationToken);
        var attempt = registration.Attempt;
        if (PaymentStateMachine.Closed(attempt.Status) || attempt.Status == "NeedsReview")
            return ToResponse(attempt, null);
        if (attempt.CheckoutSessionReference is not null)
            return await ValidatedResponseAsync(attempt, cancellationToken);
        if (registration.Existing)
            throw new PaymentServiceException(HttpStatusCode.Conflict,
                "Payment outcome requires reconciliation before another provider request.", "installment_payment_unknown");
        if (attempt.PaymentPlanId is not Guid planId || attempt.PaymentPlanInstallmentId != installmentId)
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Installment ownership could not be verified.");

        var expiresAt = DateTime.SpecifyKind(attempt.CreatedAtUtc, DateTimeKind.Utc).AddMinutes(options.SessionLifetimeMinutes);
        try
        {
            var session = await gateway.CreateCheckoutSessionAsync(new GatewayCheckoutRequest(
                attempt.Id, orderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.ProviderIdempotencyKey,
                RequireUrl(options.SuccessUrl), RequireUrl(options.CancelUrl), expiresAt, planId, installmentId), cancellationToken);
            await PersistValidatedAsync(attempt, session, cancellationToken);
            var saved = await repository.GetAttemptAsync(userId, orderId, attempt.Id, cancellationToken) ?? throw NotFound();
            return ValidatedResponse(saved, session);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, "ProviderTimeout", _clock.GetUtcNow().UtcDateTime,
                CancellationToken.None, attempt.Version);
            throw new PaymentServiceException(HttpStatusCode.GatewayTimeout,
                "Payment status is being verified. Check payment history before trying again.");
        }
        catch (PaymentGatewayException exception)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, exception.SafeCategory, _clock.GetUtcNow().UtcDateTime,
                CancellationToken.None, attempt.Version);
            throw new PaymentServiceException(HttpStatusCode.BadGateway,
                "Payment status is being verified. Check payment history before trying again.");
        }
    }

    public async Task<PaymentAttemptResponse?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        var attempt = await repository.GetAttemptAsync(userId, orderId, attemptId, cancellationToken);
        return attempt == null ? null : await ValidatedResponseAsync(attempt, cancellationToken, readOnly: true);
    }

    public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        return repository.GetHistoryAsync(userId, orderId, cancellationToken);
    }

    public async Task<PaymentAttemptResponse> ReconcileAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        var attempt = await repository.GetAttemptAsync(userId, orderId, attemptId, cancellationToken) ?? throw NotFound();
        await ReconcileRecordAsync(attempt, cancellationToken);
        var updated = await repository.GetAttemptAsync(userId, orderId, attemptId, cancellationToken) ?? throw NotFound();
        return await ValidatedResponseAsync(updated, cancellationToken);
    }

    public async Task ProcessWebhookAsync(string rawBody, string signature, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        VerifiedPaymentWebhook webhook;
        try { webhook = gateway.VerifyWebhook(rawBody, signature); }
        catch (PaymentWebhookVerificationException)
        { metrics?.WebhookRejected("InvalidSignature"); throw new PaymentServiceException(HttpStatusCode.BadRequest, "Webhook signature or event version is invalid."); }
        if (webhook.IsLiveMode) { metrics?.WebhookRejected("LiveMode"); throw new PaymentServiceException(HttpStatusCode.BadRequest, "Live-mode payment events are not accepted."); }
        if (webhook.Account is not null || !string.Equals(webhook.Provider, gateway.Provider, StringComparison.Ordinal))
        { metrics?.WebhookRejected("AccountOrProviderMismatch"); throw new PaymentServiceException(HttpStatusCode.BadRequest, "Webhook account or provider is not accepted."); }
        if (webhook.EventType is not ("checkout.session.completed" or "checkout.session.expired" or
            "payment_intent.succeeded" or "payment_intent.payment_failed" or "payment_intent.processing" or
            "refund.created" or "refund.updated" or "refund.failed"))
        {
            metrics?.WebhookUnsupported();
            return;
        }

        var registration = await repository.RegisterWebhookEventAsync(webhook, _clock.GetUtcNow().UtcDateTime, cancellationToken);
        if (registration.IsConflict)
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Webhook event reference conflicts with the persisted event.");
        if (registration.IsDuplicate) metrics?.WebhookDuplicate();
        else metrics?.WebhookAccepted();
        // A 2xx is returned only after durable inbox persistence. Financial work is performed by
        // PaymentWebhookRetryService, so request cancellation cannot turn memory-only work into an ack.
    }

    public async Task<string> ProcessWebhookEventAsync(WebhookEventClaim claim, CancellationToken cancellationToken)
    {
        var now = _clock.GetUtcNow().UtcDateTime;
        var inbox = repository as IPaymentWebhookInboxRepository ?? throw new InvalidOperationException("Webhook inbox repository is unavailable.");
        if (!await inbox.IsClaimCurrentAsync(claim, now, cancellationToken)) throw new PaymentWebhookLeaseLostException();

        if (claim.EventType is "refund.created" or "refund.updated" or "refund.failed")
        {
            if (claim.Provider != "Stripe" || string.IsNullOrWhiteSpace(claim.ProviderObjectReference) || refundWebhookHandler is null)
                throw new PaymentWebhookReviewException("RefundEventUncorrelated");
            await refundWebhookHandler.ProcessAsync(claim, cancellationToken);
            await inbox.CompleteClaimAsync(claim, PaymentWebhookStatuses.Processed, claim.PaymentAttemptId,
                null, _clock.GetUtcNow().UtcDateTime, null, cancellationToken);
            return await inbox.GetEventStatusAsync(claim.Id, cancellationToken) ??
                throw new PaymentWebhookLeaseLostException();
        }

        GatewayCheckoutSession? session = null;
        GatewayPaymentIntent? intent = null;
        PaymentAttemptRecord? attempt;
        VerifiedPaymentWebhook correlated;
        if (claim.EventType.StartsWith("checkout.session.", StringComparison.Ordinal))
        {
            if (string.IsNullOrWhiteSpace(claim.ProviderObjectReference)) throw new PaymentWebhookReviewException("MissingProviderReference");
            session = await ReadSessionAsync(claim.ProviderObjectReference, cancellationToken);
            if (session.SessionReference != claim.ProviderObjectReference || session.IsLiveMode || session.Mode != "payment")
                throw new PaymentWebhookReviewException("ProviderReferenceMismatch");
            // C4: preserved metadata must agree with the retrieved provider resource before
            // any local association is attempted. Conflicting identifiers are never guessed.
            ValidateMetadataAgainstResource(claim, session.PaymentAttemptId, session.OrderId, session.PaymentIntentReference);
            attempt = await repository.FindAttemptForWebhookAsync(session.PaymentAttemptId, session.SessionReference,
                session.PaymentIntentReference, cancellationToken);
            if (attempt is null || session.OrderId != attempt.OrderId || session.PaymentAttemptId != attempt.Id)
                throw new PaymentWebhookReviewException("CorrelationMismatch");
            ValidateMetadataAgainstAttempt(claim, attempt);
            // Identifiers are proven here; a financial conflict on a proven correlation moves
            // the attempt and order into review atomically instead of guessing ownership.
            if (session.CurrencyCode != attempt.CurrencyCode)
                await CorrelatedReviewAsync(attempt, "ProviderCurrencyMismatch", cancellationToken);
            if (session.AmountTotalMinor != attempt.AmountMinor)
                await CorrelatedReviewAsync(attempt, "ProviderAmountMismatch", cancellationToken);
            if (attempt.CheckoutSessionReference is null)
            {
                if (!await inbox.IsClaimCurrentAsync(claim, _clock.GetUtcNow().UtcDateTime, cancellationToken))
                    throw new PaymentWebhookLeaseLostException();
                await PersistValidatedAsync(attempt, session, cancellationToken);
                attempt = await repository.GetAttemptForReconciliationAsync(attempt.Id, cancellationToken)
                    ?? throw new PaymentWebhookRetryException("AttemptDisappeared");
            }
            if (session.PaymentIntentReference is { } pi) intent = await ReadIntentAsync(pi, cancellationToken);
            correlated = new(claim.Provider, claim.ProviderEventId, claim.EventType, "PersistedSignedEvent",
                false, claim.ProviderObjectReference, "checkout.session", attempt.Id, attempt.OrderId,
                IntentReference: session.PaymentIntentReference, Amount: session.AmountTotalMinor,
                Currency: session.CurrencyCode, ObjectStatus: session.SessionStatus, PaymentStatus: session.PaymentStatus,
                PaymentPlanId: session.PaymentPlanId, PaymentPlanInstallmentId: session.PaymentPlanInstallmentId);
        }
        else if (claim.EventType.StartsWith("payment_intent.", StringComparison.Ordinal))
        {
            if (string.IsNullOrWhiteSpace(claim.ProviderObjectReference)) throw new PaymentWebhookReviewException("MissingProviderReference");
            intent = await ReadIntentAsync(claim.ProviderObjectReference, cancellationToken);
            if (intent.PaymentIntentReference != claim.ProviderObjectReference || intent.IsLiveMode)
                throw new PaymentWebhookReviewException("ProviderReferenceMismatch");
            ValidateMetadataAgainstResource(claim, intent.PaymentAttemptId, intent.OrderId, intent.PaymentIntentReference);
            attempt = await repository.FindAttemptForWebhookAsync(intent.PaymentAttemptId, null,
                intent.PaymentIntentReference, cancellationToken);
            if (attempt is null || intent.PaymentAttemptId != attempt.Id || intent.OrderId != attempt.OrderId)
                throw new PaymentWebhookReviewException("CorrelationMismatch");
            ValidateMetadataAgainstAttempt(claim, attempt);
            if (intent.CurrencyCode != attempt.CurrencyCode)
                await CorrelatedReviewAsync(attempt, "ProviderCurrencyMismatch", cancellationToken);
            if (intent.AmountMinor != attempt.AmountMinor)
                await CorrelatedReviewAsync(attempt, "ProviderAmountMismatch", cancellationToken);
            session = attempt.CheckoutSessionReference is null
                ? await FindSessionAsync(intent.PaymentIntentReference, cancellationToken)
                : await ReadSessionAsync(attempt.CheckoutSessionReference, cancellationToken);
            if (session is null) throw new PaymentWebhookRetryException("AwaitingSessionReference");
            if (session.PaymentIntentReference != intent.PaymentIntentReference || session.PaymentAttemptId != attempt.Id || session.OrderId != attempt.OrderId)
                throw new PaymentWebhookReviewException("SessionIntentMismatch");
            if (attempt.CheckoutSessionReference is null)
            {
                if (!await inbox.IsClaimCurrentAsync(claim, _clock.GetUtcNow().UtcDateTime, cancellationToken))
                    throw new PaymentWebhookLeaseLostException();
                await PersistValidatedAsync(attempt, session, cancellationToken);
                attempt = await repository.GetAttemptForReconciliationAsync(attempt.Id, cancellationToken)
                    ?? throw new PaymentWebhookRetryException("AttemptDisappeared");
            }
            correlated = new(claim.Provider, claim.ProviderEventId, claim.EventType, "PersistedSignedEvent",
                false, claim.ProviderObjectReference, "payment_intent", attempt.Id, attempt.OrderId,
                IntentReference: intent.PaymentIntentReference, Amount: intent.AmountMinor, Currency: intent.CurrencyCode,
                ObjectStatus: intent.Status, Received: intent.AmountReceivedMinor,
                PaymentPlanId: intent.PaymentPlanId, PaymentPlanInstallmentId: intent.PaymentPlanInstallmentId);
        }
        else throw new PaymentWebhookReviewException("UnsupportedEventType");

        if (!await inbox.IsClaimCurrentAsync(claim, _clock.GetUtcNow().UtcDateTime, cancellationToken))
            throw new PaymentWebhookLeaseLostException();
        if (StripePaymentReferenceValidator.Event(attempt!, correlated))
        {
            await ReconcileRecordAsync(attempt!, cancellationToken, correlated, claim.RowVersion);
            return await inbox.GetEventStatusAsync(claim.Id, cancellationToken) ??
                throw new PaymentWebhookLeaseLostException();
        }
        // C1 out-of-order policy: a verified older event is acknowledged as stale when the
        // authoritative provider state confirms the already-settled successful payment and
        // every identifier, amount and currency matches. No financial transition happens.
        if (IsStaleAfterConfirmedSuccess(attempt!, correlated, session, intent))
        {
            await inbox.CompleteClaimAsync(claim, PaymentWebhookStatuses.Processed, attempt!.Id,
                "StaleProviderEvent", _clock.GetUtcNow().UtcDateTime, null, cancellationToken);
            return await inbox.GetEventStatusAsync(claim.Id, cancellationToken) ??
                throw new PaymentWebhookLeaseLostException();
        }
        // C3: identity is proven but the financial evidence conflicts. Keep the correlated
        // attempt and order in review state atomically and retain the event for manual review.
        if (StripePaymentReferenceValidator.Identity(attempt!, correlated))
            await CorrelatedReviewAsync(attempt!, correlated.ObjectStatus == "succeeded" &&
                correlated.Received is long received && received != attempt!.AmountMinor
                ? "ProviderAmountMismatch" : "ProviderStateMismatch", cancellationToken);
        throw new PaymentWebhookReviewException("ReferenceMismatch");
    }

    // Metadata is correlation evidence only. It is never used to find an attempt, and it is
    // rejected when it disagrees with the retrieved provider resource or the local attempt.
    // Guid.Empty is treated as absent: it is not a reachable attempt identifier.
    private static void ValidateMetadataAgainstResource(WebhookEventClaim claim, Guid? resourceAttemptId,
        int? resourceOrderId, string? resourceIntentReference)
    {
        if (claim.VerifiedPaymentAttemptId is Guid claimAttempt && claimAttempt != Guid.Empty &&
            resourceAttemptId is Guid resourceAttempt && claimAttempt != resourceAttempt)
            throw new PaymentWebhookReviewException("MetadataAttemptConflict");
        if (claim.VerifiedOrderId is int claimOrder && resourceOrderId is int resourceOrder && claimOrder != resourceOrder)
            throw new PaymentWebhookReviewException("MetadataOrderConflict");
        if (claim.VerifiedIntentReference is string claimIntent &&
            (resourceIntentReference is null || !string.Equals(claimIntent, resourceIntentReference, StringComparison.Ordinal)))
            throw new PaymentWebhookReviewException("MetadataReferenceConflict");
    }

    private static void ValidateMetadataAgainstAttempt(WebhookEventClaim claim, PaymentAttemptRecord attempt)
    {
        if (claim.VerifiedPaymentAttemptId is Guid claimAttempt && claimAttempt != Guid.Empty && claimAttempt != attempt.Id)
            throw new PaymentWebhookReviewException("MetadataAttemptConflict");
        if (claim.VerifiedOrderId is int claimOrder && claimOrder != attempt.OrderId)
            throw new PaymentWebhookReviewException("MetadataOrderConflict");
    }

    // Correlated review: ownership of the event is proven (resource identifiers, metadata and
    // the local attempt all agree), only the financial evidence conflicts. The attempt and its
    // order are moved into review state in one transaction; nothing settles and no inventory
    // is released. The exception carries the proven attempt so the worker can link the event.
    private async Task CorrelatedReviewAsync(PaymentAttemptRecord attempt, string category, CancellationToken cancellationToken)
    {
        await repository.MarkAttemptUnknownAsync(attempt.Id, "ReferenceMismatch",
            _clock.GetUtcNow().UtcDateTime, cancellationToken);
        throw new PaymentWebhookReviewException(category) { PaymentAttemptId = attempt.Id };
    }

    // An older event is stale only when the payment is already settled locally and the
    // retrieved provider state independently confirms that settlement. Anything less keeps
    // the event for review instead of acknowledging it.
    private static bool IsStaleAfterConfirmedSuccess(PaymentAttemptRecord attempt, VerifiedPaymentWebhook correlated,
        GatewayCheckoutSession? session, GatewayPaymentIntent? intent) =>
        attempt.Status == PaymentAttemptStatuses.Succeeded &&
        correlated.EventType is not ("payment_intent.succeeded" or "checkout.session.completed") &&
        StripePaymentReferenceValidator.Identity(attempt, correlated) &&
        ProviderConfirmsSuccess(attempt, session, intent);

    private static bool ProviderConfirmsSuccess(PaymentAttemptRecord attempt, GatewayCheckoutSession? session,
        GatewayPaymentIntent? intent) =>
        intent is not null && !intent.IsLiveMode &&
        intent.PaymentAttemptId == attempt.Id && intent.OrderId == attempt.OrderId &&
        intent.PaymentIntentReference == attempt.PaymentIntentReference &&
        intent.AmountMinor == attempt.AmountMinor && intent.CurrencyCode == attempt.CurrencyCode &&
        intent.Status == "succeeded" && intent.AmountReceivedMinor == attempt.AmountMinor &&
        session is not null && !session.IsLiveMode &&
        session.SessionReference == attempt.CheckoutSessionReference &&
        session.PaymentAttemptId == attempt.Id && session.OrderId == attempt.OrderId &&
        (session.PaymentIntentReference is null || session.PaymentIntentReference == intent.PaymentIntentReference) &&
        session.AmountTotalMinor == attempt.AmountMinor && session.CurrencyCode == attempt.CurrencyCode &&
        session.SessionStatus == "complete" && session.PaymentStatus == "paid";

    public async Task<int> ReconcilePendingAsync(CancellationToken cancellationToken)
    {
        if (!options.Enabled || !options.SchemaReady) return 0;
        var ids = await repository.GetDueAttemptIdsAsync(_clock.GetUtcNow().UtcDateTime, options.ReconciliationBatchSize, cancellationToken);
        var count = 0;
        foreach (var id in ids)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var attempt = await repository.GetAttemptForReconciliationAsync(id, cancellationToken);
            if (attempt is null) continue;
            try { await ReconcileRecordAsync(attempt, cancellationToken); count++; }
            catch (PaymentGatewayException exception)
            { await repository.MarkAttemptUnknownAsync(attempt.Id, exception.SafeCategory, _clock.GetUtcNow().UtcDateTime, CancellationToken.None, attempt.Version); }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
            catch (Exception)
            { await repository.MarkAttemptUnknownAsync(attempt.Id, "ReconciliationFailure", _clock.GetUtcNow().UtcDateTime, CancellationToken.None, attempt.Version); }
        }
        return count;
    }

    private async Task ReconcileRecordAsync(PaymentAttemptRecord attempt, CancellationToken cancellationToken,
        VerifiedPaymentWebhook? webhook = null, byte[]? expectedWebhookVersion = null)
    {
        if (attempt.CheckoutSessionReference is not null)
        {
            var session = await ReadSessionAsync(attempt.CheckoutSessionReference, cancellationToken);
            GatewayPaymentIntent? intent = null;
            if (StripePaymentReferenceValidator.Session(attempt, session) && session.PaymentIntentReference is string piRef)
                intent = await ReadIntentAsync(piRef, cancellationToken);
            await repository.ApplyVerifiedProviderStateAsync(attempt.Id,
                session with { ExpectedVersion = attempt.Version, Event = webhook }, intent, webhook?.ProviderEventId,
                _clock.GetUtcNow().UtcDateTime, cancellationToken, expectedWebhookVersion);
        }
        else
        {
            if (webhook is not null) throw new PaymentWebhookRetryException("AwaitingSessionReference");
            await repository.MarkAttemptUnknownAsync(attempt.Id, "AwaitingProviderReference", _clock.GetUtcNow().UtcDateTime, cancellationToken, attempt.Version);
        }
    }

    private async Task PersistValidatedAsync(PaymentAttemptRecord attempt, GatewayCheckoutSession session, CancellationToken token)
    {
        if (!await ValidAsync(attempt, session, token))
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, "ReferenceMismatch", _clock.GetUtcNow().UtcDateTime, token, attempt.Version);
            throw Conflict();
        }
        await repository.PersistCheckoutSessionAsync(attempt.Id, session with { ExpectedVersion = attempt.Version },
            _clock.GetUtcNow().UtcDateTime, token);
    }

    private async Task<bool> ValidAsync(PaymentAttemptRecord attempt, GatewayCheckoutSession session, CancellationToken token)
    {
        if (!StripePaymentReferenceValidator.Session(attempt, session)) return false;
        var intent = session.PaymentIntentReference is string pi
            ? await ReadIntentAsync(pi, token) : null;
        return StripePaymentReferenceValidator.Matches(attempt, session, intent);
    }

    private async Task<PaymentAttemptResponse> ValidatedResponseAsync(PaymentAttemptRecord attempt, CancellationToken token, bool readOnly = false)
    {
        if (attempt.CheckoutSessionReference is null || PaymentStateMachine.Closed(attempt.Status) || attempt.Status == "NeedsReview")
            return ToResponse(attempt, null);
        var session = await ReadSessionAsync(attempt.CheckoutSessionReference, token);
        if (!await ValidAsync(attempt, session, token))
        {
            if (!readOnly) await repository.MarkAttemptUnknownAsync(attempt.Id, "ReferenceMismatch", _clock.GetUtcNow().UtcDateTime, token, attempt.Version);
            throw Conflict();
        }
        var current = await repository.GetAttemptAsync(attempt.UserId, attempt.OrderId, attempt.Id, token) ?? throw NotFound();
        if (attempt.Version != null && !attempt.Version.SequenceEqual(current.Version ?? [])) throw Conflict();
        return ValidatedResponse(current, session);
    }

    private static PaymentAttemptResponse ValidatedResponse(PaymentAttemptRecord attempt, GatewayCheckoutSession session)
    {
        if (attempt.CheckoutSessionReference != session.SessionReference ||
            !StripePaymentReferenceValidator.Session(attempt, session)) throw Conflict();
        return ToResponse(attempt, attempt.Status == "RequiresCustomerAction" &&
            session is { SessionStatus: "open", PaymentStatus: "unpaid" } ? session.HostedUrl : null,
            session.ExpiresAtUtc);
    }

    private async Task<GatewayCheckoutSession> ReadSessionAsync(string reference, CancellationToken token)
    {
        var sw = Stopwatch.StartNew();
        try { var result = await gateway.GetCheckoutSessionAsync(reference, token); metrics?.ProviderFetch("success", sw.Elapsed.TotalMilliseconds); return result; }
        catch { metrics?.ProviderFetch("failure", sw.Elapsed.TotalMilliseconds); throw; }
    }

    private async Task<GatewayPaymentIntent> ReadIntentAsync(string reference, CancellationToken token)
    {
        var sw = Stopwatch.StartNew();
        try { var result = await gateway.GetPaymentIntentAsync(reference, token); metrics?.ProviderFetch("success", sw.Elapsed.TotalMilliseconds); return result; }
        catch { metrics?.ProviderFetch("failure", sw.Elapsed.TotalMilliseconds); throw; }
    }

    private async Task<GatewayCheckoutSession?> FindSessionAsync(string intentReference, CancellationToken token)
    {
        var sw = Stopwatch.StartNew();
        try { var result = await gateway.FindCheckoutSessionForPaymentIntentAsync(intentReference, token); metrics?.ProviderFetch("success", sw.Elapsed.TotalMilliseconds); return result; }
        catch { metrics?.ProviderFetch("failure", sw.Elapsed.TotalMilliseconds); throw; }
    }

    private static PaymentServiceException Conflict() =>
        new(HttpStatusCode.Conflict, "Provider evidence requires review.");

    private static PaymentAttemptResponse ToResponse(PaymentAttemptRecord attempt, string? url,
        DateTime? sessionExpiresAtUtc = null) => new(
        attempt.Id, attempt.OrderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.Status,
        url, sessionExpiresAtUtc, attempt.SafeFailureCategory, attempt.CheckoutSessionReference);

    private static string RequireUrl(string? value) => Uri.TryCreate(value, UriKind.Absolute, out var uri) &&
        (uri.Scheme == Uri.UriSchemeHttps || uri.IsLoopback && uri.Scheme == Uri.UriSchemeHttp)
        ? value! : throw new PaymentServiceException(HttpStatusCode.ServiceUnavailable, "Payment return URLs are not configured securely.");

    private static PaymentServiceException NotFound() => new(HttpStatusCode.NotFound, "Payment resource was not found.");

    private void EnsureAvailable()
    {
        if (!options.Enabled || !options.SchemaReady)
            throw new PaymentServiceException(HttpStatusCode.ServiceUnavailable, "Payments are currently unavailable.");
    }
}
