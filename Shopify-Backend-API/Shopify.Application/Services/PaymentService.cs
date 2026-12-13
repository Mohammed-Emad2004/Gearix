using System.Net;
using System.Security.Cryptography;
using System.Text;
using Shopify.Domain.Entities;

namespace Shopify.Application.Services;

public sealed class PaymentService(IPaymentRepository repository, IPaymentGateway gateway,
    PaymentGatewayOptions options, TimeProvider? timeProvider = null) : IPaymentService
{
    private readonly TimeProvider _clock = timeProvider ?? TimeProvider.System;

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

        if (attempt.CheckoutSessionReference is not null)
        {
            var session = await gateway.GetCheckoutSessionAsync(attempt.CheckoutSessionReference, cancellationToken);
            var current = await repository.GetAttemptAsync(userId, orderId, attempt.Id, cancellationToken);
            return current is null ? throw NotFound() : ToResponse(current, session.HostedUrl);
        }
        if (attempt.Status is PaymentAttemptStatuses.Succeeded or PaymentAttemptStatuses.Failed or PaymentAttemptStatuses.Canceled or PaymentAttemptStatuses.Expired)
            return ToResponse(attempt, null);
        if (registration.Existing && now - attempt.CreatedAtUtc > TimeSpan.FromHours(23))
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Payment outcome requires reconciliation before another provider request.");

        var expiresAt = DateTime.SpecifyKind(attempt.CreatedAtUtc, DateTimeKind.Utc).AddMinutes(options.SessionLifetimeMinutes);
        try
        {
            var session = await gateway.CreateCheckoutSessionAsync(new GatewayCheckoutRequest(
                attempt.Id, orderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.ProviderIdempotencyKey,
                RequireUrl(options.SuccessUrl), RequireUrl(options.CancelUrl), expiresAt), cancellationToken);
            ValidateSession(attempt, session);
            await repository.PersistCheckoutSessionAsync(attempt.Id, session, _clock.GetUtcNow().UtcDateTime, cancellationToken);
            return ToResponse(attempt with { Status = NormalizeSessionStatus(session), CheckoutSessionReference = session.SessionReference,
                PaymentIntentReference = session.PaymentIntentReference }, session.HostedUrl);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, "ProviderTimeout", _clock.GetUtcNow().UtcDateTime, CancellationToken.None);
            throw new PaymentServiceException(HttpStatusCode.GatewayTimeout, "Payment status is being verified. Check payment history before trying again.");
        }
        catch (PaymentGatewayException exception)
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, exception.SafeCategory, _clock.GetUtcNow().UtcDateTime, CancellationToken.None);
            throw new PaymentServiceException(HttpStatusCode.BadGateway, "Payment status is being verified. Check payment history before trying again.");
        }
    }

    public async Task<PaymentAttemptResponse?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        var attempt = await repository.GetAttemptAsync(userId, orderId, attemptId, cancellationToken);
        if (attempt?.CheckoutSessionReference is null) return attempt is null ? null : ToResponse(attempt, null);
        var session = await gateway.GetCheckoutSessionAsync(attempt.CheckoutSessionReference, cancellationToken);
        ValidateSession(attempt, session);
        return ToResponse(attempt, session.HostedUrl);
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
        var url = updated.CheckoutSessionReference is null ? null :
            (await gateway.GetCheckoutSessionAsync(updated.CheckoutSessionReference, cancellationToken)).HostedUrl;
        return ToResponse(updated, url);
    }

    public async Task ProcessWebhookAsync(string rawBody, string signature, CancellationToken cancellationToken)
    {
        EnsureAvailable();
        VerifiedPaymentWebhook webhook;
        try { webhook = gateway.VerifyWebhook(rawBody, signature); }
        catch (PaymentWebhookVerificationException)
        { throw new PaymentServiceException(HttpStatusCode.BadRequest, "Webhook signature or event version is invalid."); }
        if (webhook.IsLiveMode) throw new PaymentServiceException(HttpStatusCode.BadRequest, "Live-mode payment events are not accepted.");
        if (webhook.EventType is not ("checkout.session.completed" or "checkout.session.expired" or
            "payment_intent.succeeded" or "payment_intent.payment_failed" or "payment_intent.processing"))
            return;

        var registration = await repository.RegisterWebhookEventAsync(webhook, _clock.GetUtcNow().UtcDateTime, cancellationToken);
        if (registration.AlreadyProcessed) return;
        try
        {
            var attempt = await repository.FindAttemptForWebhookAsync(webhook.PaymentAttemptId,
                webhook.ObjectType == "checkout.session" ? webhook.ProviderObjectReference : null,
                webhook.ObjectType == "payment_intent" ? webhook.ProviderObjectReference : null, cancellationToken);
            if (attempt is null)
            {
                await repository.MarkWebhookEventAsync(webhook.Provider, webhook.ProviderEventId,
                    PaymentWebhookStatuses.NeedsReview, null, "AttemptNotFound", _clock.GetUtcNow().UtcDateTime, cancellationToken);
                return;
            }
            await ReconcileRecordAsync(attempt, cancellationToken, webhook.ProviderEventId);
        }
        catch
        {
            await repository.MarkWebhookEventAsync(webhook.Provider, webhook.ProviderEventId,
                PaymentWebhookStatuses.Retry, null, "ProcessingFailed", _clock.GetUtcNow().UtcDateTime, CancellationToken.None);
            throw;
        }
    }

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
            { await repository.MarkAttemptUnknownAsync(attempt.Id, exception.SafeCategory, _clock.GetUtcNow().UtcDateTime, CancellationToken.None); }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested) { throw; }
            catch (Exception)
            { await repository.MarkAttemptUnknownAsync(attempt.Id, "ReconciliationFailure", _clock.GetUtcNow().UtcDateTime, CancellationToken.None); }
        }
        return count;
    }

    private async Task ReconcileRecordAsync(PaymentAttemptRecord attempt, CancellationToken cancellationToken, string? webhookProviderEventId = null)
    {
        if (attempt.CheckoutSessionReference is null && _clock.GetUtcNow().UtcDateTime - attempt.CreatedAtUtc <= TimeSpan.FromHours(23))
        {
            var recovered = await gateway.CreateCheckoutSessionAsync(new GatewayCheckoutRequest(
                attempt.Id, attempt.OrderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.ProviderIdempotencyKey,
                RequireUrl(options.SuccessUrl), RequireUrl(options.CancelUrl), DateTime.SpecifyKind(attempt.CreatedAtUtc, DateTimeKind.Utc).AddMinutes(options.SessionLifetimeMinutes)), cancellationToken);
            ValidateSession(attempt, recovered);
            await repository.PersistCheckoutSessionAsync(attempt.Id, recovered, _clock.GetUtcNow().UtcDateTime, cancellationToken);
            attempt = attempt with { CheckoutSessionReference = recovered.SessionReference, PaymentIntentReference = recovered.PaymentIntentReference };
        }
        if (attempt.CheckoutSessionReference is not null)
        {
            var session = await gateway.GetCheckoutSessionAsync(attempt.CheckoutSessionReference, cancellationToken);
            GatewayPaymentIntent? intent = null;
            var piRef = session.PaymentIntentReference ?? attempt.PaymentIntentReference;
            if (piRef is not null) intent = await gateway.GetPaymentIntentAsync(piRef, cancellationToken);
            ValidateSession(attempt, session);
            await repository.ApplyVerifiedProviderStateAsync(attempt.Id, session, intent, webhookProviderEventId,
                _clock.GetUtcNow().UtcDateTime, cancellationToken);
        }
        else
        {
            await repository.MarkAttemptUnknownAsync(attempt.Id, "AwaitingProviderReference", _clock.GetUtcNow().UtcDateTime, cancellationToken);
            if (webhookProviderEventId is not null)
                await repository.MarkWebhookEventAsync(attempt.Provider, webhookProviderEventId,
                    PaymentWebhookStatuses.Retry, attempt.Id, "AwaitingProviderReference", _clock.GetUtcNow().UtcDateTime, cancellationToken);
        }
    }

    private static void ValidateSession(PaymentAttemptRecord attempt, GatewayCheckoutSession session)
    {
        if (session.IsLiveMode || session.Provider != attempt.Provider || session.PaymentAttemptId != attempt.Id ||
            session.AmountTotalMinor != attempt.AmountMinor || !string.Equals(session.CurrencyCode, attempt.CurrencyCode, StringComparison.OrdinalIgnoreCase))
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Provider payment details do not match the authorized order amount.");
        if (session.HostedUrl is not null && (!Uri.TryCreate(session.HostedUrl, UriKind.Absolute, out var hostedUri) ||
            hostedUri.Scheme != Uri.UriSchemeHttps || !string.Equals(hostedUri.Host, "checkout.stripe.com", StringComparison.OrdinalIgnoreCase)))
            throw new PaymentServiceException(HttpStatusCode.Conflict, "Provider returned an invalid hosted checkout URL.");
    }

    private static string NormalizeSessionStatus(GatewayCheckoutSession session) =>
        session.PaymentStatus == "paid" ? PaymentAttemptStatuses.Processing : session.SessionStatus switch
        {
            "expired" => PaymentAttemptStatuses.Expired,
            "complete" => PaymentAttemptStatuses.Processing,
            _ => PaymentAttemptStatuses.RequiresCustomerAction
        };

    private static PaymentAttemptResponse ToResponse(PaymentAttemptRecord attempt, string? url) => new(
        attempt.Id, attempt.OrderId, attempt.AmountMinor, attempt.CurrencyCode, attempt.Status,
        url, attempt.NextReconciliationAtUtc, attempt.SafeFailureCategory, attempt.CheckoutSessionReference);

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
