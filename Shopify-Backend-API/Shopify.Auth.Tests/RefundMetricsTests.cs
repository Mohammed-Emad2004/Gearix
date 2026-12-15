using System.Diagnostics.Metrics;
using Shopify.Application.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[CollectionDefinition("Refund metric observation", DisableParallelization = true)]
public sealed class RefundMetricObservationCollection { }

[Collection("Refund metric observation")]
public sealed class RefundMetricsTests
{
    [Fact]
    public void RefundMetricsExposeOnlyBoundedCategoriesAndDurableBacklogValues()
    {
        using var listener = new MeterListener();
        var recorded = new List<(string Name, string? Tag)>();
        listener.InstrumentPublished = (instrument, meterListener) =>
        {
            if (instrument.Meter.Name == "Gearix.Payments") meterListener.EnableMeasurementEvents(instrument);
        };
        listener.SetMeasurementEventCallback<long>((instrument, value, tags, state) =>
        {
            var result = tags.ToArray().FirstOrDefault(x => x.Key is "result" or "status").Value?.ToString();
            recorded.Add((instrument.Name, result));
        });
        listener.SetMeasurementEventCallback<double>((instrument, value, tags, state) => { });
        listener.Start();
        using var metrics = new PaymentLifecycleMetrics();
        metrics.RefundRequest("reserved");
        metrics.RefundOutcome("pending");
        metrics.RefundExternalDiscovered();
        metrics.RefundProbe("verified", 12);
        metrics.RefundBacklog(2, 300);
        listener.RecordObservableInstruments();

        Assert.Contains(recorded, x => x.Name == "gearix.refunds.requests" && x.Tag == "reserved");
        Assert.Contains(recorded, x => x.Name == "gearix.refunds.outcomes" && x.Tag == "pending");
        Assert.Contains(recorded, x => x.Name == "gearix.refunds.external_discovered");
        Assert.Contains(recorded, x => x.Name == "gearix.refunds.backlog.needs_review");
        Assert.DoesNotContain(recorded, x => x.Tag?.Contains("order", StringComparison.OrdinalIgnoreCase) == true ||
                                                  x.Tag?.Contains("secret", StringComparison.OrdinalIgnoreCase) == true);
    }
}
