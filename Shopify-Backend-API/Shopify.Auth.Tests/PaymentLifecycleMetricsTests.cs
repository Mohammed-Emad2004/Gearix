using System.Diagnostics.Metrics;
using System.Net;
using System.Reflection;
using System.Text;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Logging;
using Shopify.Api.Controllers;
using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class PaymentLifecycleMetricsTests
{
    [Fact]
    public void MetricsAreObservableAndUseOnlyBoundedLabels()
    {
        using var metrics = new PaymentLifecycleMetrics();
        using var listener = new MeterListener();
        var measurements = new List<(string Name, object? Value, Dictionary<string, string?> Tags)>();

        listener.InstrumentPublished = (instrument, current) =>
        {
            if (instrument.Meter.Name == "Gearix.Payments") current.EnableMeasurementEvents(instrument);
        };
        listener.SetMeasurementEventCallback<long>((instrument, value, tags, _) =>
            measurements.Add((instrument.Name, value, CopyTags(tags))));
        listener.SetMeasurementEventCallback<double>((instrument, value, tags, _) =>
            measurements.Add((instrument.Name, value, CopyTags(tags))));
        listener.Start();

        metrics.WebhookAccepted();
        metrics.WebhookDuplicate();
        metrics.WebhookRejected("InvalidSignature");
        metrics.WebhookUnsupported();
        metrics.WebhookPersistenceFailure();
        metrics.WorkerResult("retry", 12.5);
        metrics.RetryDelay(30);
        metrics.ExpiredLeases(2);
        metrics.ProviderFetch("timeout", 45);
        metrics.Cycle("payment_reconciliation", "completed", 50);
        metrics.QueueSnapshot(2, 3, 4, 1, 60, 90, 120);
        listener.RecordObservableInstruments();

        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.events" && x.Tags.GetValueOrDefault("result") == "accepted");
        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.worker.events" && x.Tags.GetValueOrDefault("result") == "retry");
        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.expired_leases");
        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.queue.received" && Equals(x.Value, 2L));
        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.queue.retry" && Equals(x.Value, 3L));
        Assert.Contains(measurements, x => x.Name == "gearix.webhooks.queue.needs_review" && Equals(x.Value, 1L));
        Assert.All(measurements.SelectMany(x => x.Tags.Keys), key =>
            Assert.Contains(key, new[] { "result", "category", "operation" }));
        Assert.DoesNotContain(measurements.SelectMany(x => x.Tags.Values), value =>
            value is not null && (value.Contains("order", StringComparison.OrdinalIgnoreCase) ||
                                  value.Contains("attempt", StringComparison.OrdinalIgnoreCase) ||
                                  value.Contains("event", StringComparison.OrdinalIgnoreCase)));
    }

    [Fact]
    public async Task WebhookFailureLogDoesNotExposeBodySignatureOrExceptionMessage()
    {
        const string rawBody = "synthetic-private-webhook-body";
        const string signature = "synthetic-private-signature";
        const string exceptionText = "synthetic-private-provider-detail";
        var proxy = DispatchProxy.Create<IPaymentService, ThrowingPaymentServiceProxy>();
        ((ThrowingPaymentServiceProxy)(object)proxy).FailureMessage = exceptionText;
        var provider = new CapturingLoggerProvider();
        using var loggerFactory = LoggerFactory.Create(builder => builder.AddProvider(provider));
        using var metrics = new PaymentLifecycleMetrics();
        var controller = new StripeWebhookController(proxy, metrics,
            loggerFactory.CreateLogger<StripeWebhookController>())
        {
            ControllerContext = new ControllerContext { HttpContext = new DefaultHttpContext() }
        };
        controller.Request.Body = new MemoryStream(Encoding.UTF8.GetBytes(rawBody));
        controller.Request.ContentLength = Encoding.UTF8.GetByteCount(rawBody);
        controller.Request.Headers["Stripe-Signature"] = signature;
        controller.HttpContext.TraceIdentifier = "safe-trace-id";

        var result = await controller.Receive(CancellationToken.None);

        Assert.IsType<StatusCodeResult>(result);
        Assert.Equal((int)HttpStatusCode.InternalServerError, ((StatusCodeResult)result).StatusCode);
        var logged = string.Join("\n", provider.Messages);
        Assert.Contains("safe-trace-id", logged);
        Assert.DoesNotContain(rawBody, logged, StringComparison.Ordinal);
        Assert.DoesNotContain(signature, logged, StringComparison.Ordinal);
        Assert.DoesNotContain(exceptionText, logged, StringComparison.Ordinal);
    }

    private static Dictionary<string, string?> CopyTags(ReadOnlySpan<KeyValuePair<string, object?>> tags)
    {
        var copy = new Dictionary<string, string?>(StringComparer.Ordinal);
        foreach (var tag in tags) copy[tag.Key] = tag.Value?.ToString();
        return copy;
    }

    public class ThrowingPaymentServiceProxy : DispatchProxy
    {
        public string FailureMessage { get; set; } = "synthetic failure";

        protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        {
            if (targetMethod?.Name == nameof(IPaymentService.ProcessWebhookAsync))
                return Task.FromException(new InvalidOperationException(FailureMessage));
            throw new NotSupportedException("Only webhook ingestion is used by this test.");
        }
    }

    private sealed class CapturingLoggerProvider : ILoggerProvider
    {
        public List<string> Messages { get; } = [];
        public ILogger CreateLogger(string categoryName) => new CapturingLogger(Messages);
        public void Dispose() { }

        private sealed class CapturingLogger(List<string> messages) : ILogger
        {
            public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
            public bool IsEnabled(LogLevel logLevel) => true;
            public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception,
                Func<TState, Exception?, string> formatter) => messages.Add(formatter(state, exception));
        }
    }
}
