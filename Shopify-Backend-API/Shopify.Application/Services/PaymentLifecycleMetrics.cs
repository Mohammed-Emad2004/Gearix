using System.Diagnostics.Metrics;

namespace Shopify.Application.Services;

/// <summary>Low-cardinality, secret-free metrics for payment lifecycle operations.</summary>
public sealed class PaymentLifecycleMetrics : IDisposable
{
    private readonly Meter _meter = new("Gearix.Payments", "1.0.0");
    private readonly Counter<long> _webhooks;
    private readonly Counter<long> _workerEvents;
    private readonly Counter<long> _cycles;
    private readonly Histogram<double> _duration;
    private readonly Histogram<double> _retryDelay;
    private readonly Counter<long> _expiredLeases;
    private readonly Counter<long> _refundRequests;
    private readonly Counter<long> _refundOutcomes;
    private readonly Counter<long> _refundExternal;
    private readonly Counter<long> _refundProbes;
    private readonly Histogram<double> _refundProbeDuration;
    private readonly Histogram<double> _refundRetryDelay;
    private long _refundNeedsReview, _refundUnknownAgeSeconds;
    private long _received, _retry, _processing, _needsReview, _oldestPendingSeconds, _oldestRetrySeconds, _maximumPendingSeconds;

    public PaymentLifecycleMetrics()
    {
        _webhooks = _meter.CreateCounter<long>("gearix.webhooks.events");
        _workerEvents = _meter.CreateCounter<long>("gearix.webhooks.worker.events");
        _cycles = _meter.CreateCounter<long>("gearix.payments.cycles");
        _duration = _meter.CreateHistogram<double>("gearix.payments.duration", "ms");
        _retryDelay = _meter.CreateHistogram<double>("gearix.webhooks.retry_delay", "s");
        _expiredLeases = _meter.CreateCounter<long>("gearix.webhooks.expired_leases");
        _refundRequests = _meter.CreateCounter<long>("gearix.refunds.requests");
        _refundOutcomes = _meter.CreateCounter<long>("gearix.refunds.outcomes");
        _refundExternal = _meter.CreateCounter<long>("gearix.refunds.external_discovered");
        _refundProbes = _meter.CreateCounter<long>("gearix.refunds.probes");
        _refundProbeDuration = _meter.CreateHistogram<double>("gearix.refunds.provider_retrieval.duration", "ms");
        _refundRetryDelay = _meter.CreateHistogram<double>("gearix.refunds.retry_delay", "s");
        _meter.CreateObservableGauge("gearix.refunds.backlog.needs_review", () => Interlocked.Read(ref _refundNeedsReview), "requests");
        _meter.CreateObservableGauge("gearix.refunds.backlog.unknown_age_seconds", () => Interlocked.Read(ref _refundUnknownAgeSeconds), "s");
        _meter.CreateObservableGauge("gearix.webhooks.queue.received", () => Interlocked.Read(ref _received));
        _meter.CreateObservableGauge("gearix.webhooks.queue.retry", () => Interlocked.Read(ref _retry));
        _meter.CreateObservableGauge("gearix.webhooks.queue.processing", () => Interlocked.Read(ref _processing));
        _meter.CreateObservableGauge("gearix.webhooks.queue.needs_review", () => Interlocked.Read(ref _needsReview));
        _meter.CreateObservableGauge("gearix.webhooks.queue.oldest_pending_seconds", () => Interlocked.Read(ref _oldestPendingSeconds), "s");
        _meter.CreateObservableGauge("gearix.webhooks.queue.oldest_retry_seconds", () => Interlocked.Read(ref _oldestRetrySeconds), "s");
        _meter.CreateObservableGauge("gearix.webhooks.queue.maximum_pending_seconds", () => Interlocked.Read(ref _maximumPendingSeconds), "s");
    }

    public void WebhookAccepted() => _webhooks.Add(1, new KeyValuePair<string, object?>("result", "accepted"));
    public void WebhookDuplicate() => _webhooks.Add(1, new KeyValuePair<string, object?>("result", "duplicate"));
    public void WebhookRejected(string category) => _webhooks.Add(1, new KeyValuePair<string, object?>("result", "rejected"), new KeyValuePair<string, object?>("category", category));
    public void WebhookUnsupported() => _webhooks.Add(1, new KeyValuePair<string, object?>("result", "unsupported"));
    public void WebhookPersistenceFailure() => _webhooks.Add(1, new KeyValuePair<string, object?>("result", "persistence_failure"));
    public void WorkerResult(string result, double elapsedMs) { _workerEvents.Add(1, new KeyValuePair<string, object?>("result", result)); _duration.Record(elapsedMs, new KeyValuePair<string, object?>("operation", "webhook")); }
    public void RetryDelay(double seconds) => _retryDelay.Record(seconds);
    public void ExpiredLeases(long count) { if (count > 0) _expiredLeases.Add(count); }
    public void ProviderFetch(string result, double elapsedMs) { _cycles.Add(1, new KeyValuePair<string, object?>("operation", "provider_fetch"), new KeyValuePair<string, object?>("result", result)); _duration.Record(elapsedMs, new KeyValuePair<string, object?>("operation", "provider_fetch")); }
    public void Cycle(string operation, string result, double elapsedMs) { _cycles.Add(1, new KeyValuePair<string, object?>("operation", operation), new KeyValuePair<string, object?>("result", result)); _duration.Record(elapsedMs, new KeyValuePair<string, object?>("operation", operation)); }
    public void QueueSnapshot(long received, long retry, long processing, long needsReview,
        long oldestPendingSeconds, long oldestRetrySeconds, long maximumPendingSeconds)
    {
        Interlocked.Exchange(ref _received, received); Interlocked.Exchange(ref _retry, retry);
        Interlocked.Exchange(ref _processing, processing); Interlocked.Exchange(ref _needsReview, needsReview);
        Interlocked.Exchange(ref _oldestPendingSeconds, oldestPendingSeconds);
        Interlocked.Exchange(ref _oldestRetrySeconds, oldestRetrySeconds);
        Interlocked.Exchange(ref _maximumPendingSeconds, maximumPendingSeconds);
    }

    public void RefundRequest(string result) => _refundRequests.Add(1, new KeyValuePair<string, object?>("result", result));
    public void RefundOutcome(string status) => _refundOutcomes.Add(1, new KeyValuePair<string, object?>("result", status));
    public void RefundExternalDiscovered() => _refundExternal.Add(1);
    public void RefundProbe(string result, double elapsedMs)
    {
        _refundProbes.Add(1, new KeyValuePair<string, object?>("result", result));
        _refundProbeDuration.Record(elapsedMs, new KeyValuePair<string, object?>("operation", "refund_provider_read"));
    }
    public void RefundRetryDelay(double seconds) => _refundRetryDelay.Record(seconds);
    public void RefundBacklog(long needsReview, long oldestUnknownAgeSeconds)
    {
        Interlocked.Exchange(ref _refundNeedsReview, needsReview);
        Interlocked.Exchange(ref _refundUnknownAgeSeconds, oldestUnknownAgeSeconds);
    }

    public void Dispose() => _meter.Dispose();
}
