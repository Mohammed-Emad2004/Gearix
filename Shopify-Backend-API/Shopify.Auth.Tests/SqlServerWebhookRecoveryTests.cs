using System.Collections.Concurrent;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Services;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerWebhookRecoveryTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task WorkerRestartRecoversAnEventAfterTheFirstWorkerStopsDuringProcessing()
    {
        var id = Guid.NewGuid();
        var providerEventId = SqlTestDatabase.RunPrefix + "restart-" + id.ToString("N");
        var clock = new MutableClock(SqlTestDatabase.Now);
        var observer = new WorkerObserver();
        var firstService = new ScriptedPaymentService(observer, async (claim, token, call) =>
        {
            if (call == 1)
            {
                await Task.Delay(Timeout.InfiniteTimeSpan, token);
            }

            await CompleteAsync(claim, clock.GetUtcNow().UtcDateTime, token);
            return PaymentWebhookStatuses.Processed;
        });
        var secondService = new ScriptedPaymentService(observer, async (claim, token, _) =>
        {
            await CompleteAsync(claim, clock.GetUtcNow().UtcDateTime, token);
            return PaymentWebhookStatuses.Processed;
        });

        long transactionCountBefore = -1;
        try
        {
            await SeedAsync(id, providerEventId, clock.GetUtcNow().UtcDateTime);
            transactionCountBefore = await TransactionCountAsync();
            var options = WorkerOptions();
            await using (var provider = CreateProvider(clock, options, firstService))
            {
                var first = CreateWorker(provider, options, clock);
                try
                {
                    await first.StartAsync(default);
                    var firstClaim = await observer.WaitForCallAsync(1);
                    Assert.Equal(1, firstClaim.ProcessingAttempts);
                    await AssertStatusAsync(id, PaymentWebhookStatuses.Processing, 1);
                }
                finally
                {
                    await StopWorkerAsync(first);
                    first.Dispose();
                }
            }
            await AssertStatusAsync(id, PaymentWebhookStatuses.Processing, 1);

            clock.Advance(TimeSpan.FromSeconds(37)); // Request timeout floor is 36 seconds for the test options.
            var expired = await ReadEventAsync(id);
            Assert.NotNull(expired?.NextAttemptAtUtc);
            Assert.True(expired!.NextAttemptAtUtc <= clock.GetUtcNow().UtcDateTime);

            await using (var provider = CreateProvider(clock, options, secondService))
            {
                var second = CreateWorker(provider, options, clock);
                try
                {
                    await second.StartAsync(default);
                    var recovered = await observer.WaitForCallAsync(2);
                    Assert.Equal(id, recovered.Id);
                    Assert.Equal(2, recovered.ProcessingAttempts);
                    await WaitForStatusAsync(id, PaymentWebhookStatuses.Processed, 2);
                    await using var verifyOwned = await SqlTestDatabase.OpenAsync();
                    Assert.Equal(1, await verifyOwned.PaymentWebhookEvents.CountAsync(x => x.ProviderEventId == providerEventId));
                }
                finally
                {
                    await StopWorkerAsync(second);
                    second.Dispose();
                }
            }
        }
        finally
        {
            await DeleteOwnedEventAsync(id, providerEventId);
        }

        await using var verify = await SqlTestDatabase.OpenAsync();
        Assert.Equal(0, await verify.PaymentWebhookEvents.CountAsync(x => x.Id == id));
        Assert.Equal(2, observer.CallCount);
        Assert.Equal(2, observer.CallsFor(id));
        Assert.Equal(transactionCountBefore, await verify.PaymentTransactions.LongCountAsync());
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task WorkerContinuesAfterTransientFailureThenRecoversRetryWithoutReprocessingSuccess()
    {
        var failedId = Guid.NewGuid();
        var passedId = Guid.NewGuid();
        var failedProviderId = SqlTestDatabase.RunPrefix + "retry-fail-" + failedId.ToString("N");
        var passedProviderId = SqlTestDatabase.RunPrefix + "retry-pass-" + passedId.ToString("N");
        var clock = new MutableClock(SqlTestDatabase.Now);
        var failedOnce = 0;
        var observer = new WorkerObserver();
        var recovered = NewSignal<bool>();
        var passed = NewSignal<bool>();
        var service = new ScriptedPaymentService(observer, async (claim, token, _) =>
        {
            if (claim.Id == failedId && Interlocked.Increment(ref failedOnce) == 1)
                throw new PaymentGatewayException("TemporaryProviderFailure");
            await CompleteAsync(claim, clock.GetUtcNow().UtcDateTime, token);
            if (claim.Id == failedId) recovered.TrySetResult(true);
            if (claim.Id == passedId) passed.TrySetResult(true);
            return PaymentWebhookStatuses.Processed;
        });
        try
        {
            await SeedAsync(failedId, failedProviderId, clock.GetUtcNow().UtcDateTime);
            await SeedAsync(passedId, passedProviderId, clock.GetUtcNow().UtcDateTime);
            var options = WorkerOptions(batchSize: 2);
            await using var provider = CreateProvider(clock, options, service);
            var worker = CreateWorker(provider, options, clock);
            try
            {
                await worker.StartAsync(default);
                await Task.WhenAll(WaitSignalAsync(passed), WaitForStatusAsync(failedId, PaymentWebhookStatuses.Retry, 1));

                var retryDue = await ReadEventAsync(failedId);
                Assert.NotNull(retryDue);
                Assert.NotNull(retryDue!.NextAttemptAtUtc);
                Assert.True(retryDue.NextAttemptAtUtc >= clock.GetUtcNow().UtcDateTime.AddSeconds(30));
                Assert.Equal(1, retryDue.ProcessingAttempts);

                clock.Advance(TimeSpan.FromMinutes(31));
                var recoveredClaim = await observer.WaitForCallAsync(3);
                Assert.Equal(failedId, recoveredClaim.Id);
                Assert.Equal(2, recoveredClaim.ProcessingAttempts);
                await WaitSignalAsync(recovered);
                await WaitForStatusAsync(failedId, PaymentWebhookStatuses.Processed, 2);
                await AssertStatusAsync(passedId, PaymentWebhookStatuses.Processed, 1);
            }
            finally
            {
                await StopWorkerAsync(worker);
                worker.Dispose();
            }
        }
        finally
        {
            await DeleteOwnedEventAsync(failedId, failedProviderId);
            await DeleteOwnedEventAsync(passedId, passedProviderId);
        }

        Assert.Equal(3, observer.CallCount);
        Assert.Equal(2, observer.CallsFor(failedId));
        Assert.Equal(1, observer.CallsFor(passedId));
        await using var verifyCleanup = await SqlTestDatabase.OpenAsync();
        Assert.Equal(0, await verifyCleanup.PaymentWebhookEvents.CountAsync(x => x.Id == failedId || x.Id == passedId));
    }

    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task SimultaneousWorkersCannotClaimTheSameDueEvent()
    {
        var id = Guid.NewGuid();
        var providerEventId = SqlTestDatabase.RunPrefix + "parallel-" + id.ToString("N");
        var now = SqlTestDatabase.Now;
        try
        {
            await SeedAsync(id, providerEventId, now);
            using var gate = new Barrier(2);
            async Task<WebhookEventClaim?> ClaimAsync()
            {
                await using var db = await SqlTestDatabase.OpenAsync();
                var repo = new PaymentRepository(db);
                gate.SignalAndWait(TimeSpan.FromSeconds(5));
                return await repo.ClaimEventAsync(id, now, now.AddSeconds(90), default);
            }

            var claims = await Task.WhenAll(Task.Run(ClaimAsync), Task.Run(ClaimAsync));
            Assert.Single(claims, claim => claim is not null);
            var claim = Assert.IsType<WebhookEventClaim>(claims.Single(x => x is not null));
            Assert.Equal(1, claim.ProcessingAttempts);
            await AssertStatusAsync(id, PaymentWebhookStatuses.Processing, 1);
        }
        finally
        {
            await DeleteOwnedEventAsync(id, providerEventId);
        }
    }

    private static ServiceProvider CreateProvider(TimeProvider clock, PaymentGatewayOptions options,
        ScriptedPaymentService paymentService)
    {
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddSingleton(clock);
        services.AddSingleton(options);
        services.AddSingleton(new PaymentLifecycleMetrics());
        services.AddSingleton(paymentService);
        services.AddScoped(_ => SqlTestDatabase.CreateContext());
        services.AddScoped<PaymentRepository>();
        services.AddScoped<IPaymentWebhookInboxRepository>(sp => sp.GetRequiredService<PaymentRepository>());
        services.AddScoped<IPaymentService>(sp => sp.GetRequiredService<ScriptedPaymentService>());
        return services.BuildServiceProvider(validateScopes: true);
    }

    private static PaymentWebhookRetryService CreateWorker(IServiceProvider provider,
        PaymentGatewayOptions options, TimeProvider clock) => new(provider.GetRequiredService<IServiceScopeFactory>(),
        options, provider.GetRequiredService<PaymentLifecycleMetrics>(), clock,
        NullLogger<PaymentWebhookRetryService>.Instance);

    private static async Task StopWorkerAsync(PaymentWebhookRetryService worker)
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(5));
        await worker.StopAsync(timeout.Token);
    }

    private static PaymentGatewayOptions WorkerOptions(int batchSize = 5) => new()
    {
        Enabled = true,
        SchemaReady = true,
        RequestTimeoutSeconds = 3,
        WebhookPollIntervalSeconds = 1,
        WebhookBatchSize = batchSize,
        WebhookLeaseSeconds = 30
    };

    private static async Task SeedAsync(Guid id, string providerEventId, DateTime now)
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        db.PaymentWebhookEvents.Add(new PaymentWebhookEvent
        {
            Id = id,
            Provider = "Stripe",
            ProviderEventId = providerEventId,
            EventType = "checkout.session.expired",
            ProviderObjectReference = "cs_test_fixture",
            ReceivedAtUtc = now,
            ProcessingAttempts = 0,
            ProcessingStatus = PaymentWebhookStatuses.Received
        });
        await db.SaveChangesAsync();
    }

    private static async Task CompleteAsync(WebhookEventClaim claim, DateTime now, CancellationToken token)
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        await new PaymentRepository(db).CompleteClaimAsync(claim, PaymentWebhookStatuses.Processed,
            null, null, now, null, token);
    }

    private static async Task<PaymentWebhookEvent?> ReadEventAsync(Guid id)
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        return await db.PaymentWebhookEvents.AsNoTracking().SingleOrDefaultAsync(x => x.Id == id);
    }

    private static async Task<long> TransactionCountAsync()
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        return await db.PaymentTransactions.LongCountAsync();
    }

    private static async Task AssertStatusAsync(Guid id, string status, int attempts)
    {
        var row = await ReadEventAsync(id);
        Assert.NotNull(row);
        Assert.Equal(status, row!.ProcessingStatus);
        Assert.Equal(attempts, row.ProcessingAttempts);
    }

    private static async Task WaitForStatusAsync(Guid id, string status, int attempts)
    {
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(10));
        while (!timeout.IsCancellationRequested)
        {
            var row = await ReadEventAsync(id);
            if (row?.ProcessingStatus == status && row.ProcessingAttempts == attempts) return;
            await Task.Delay(TimeSpan.FromMilliseconds(25), timeout.Token);
        }
        throw new TimeoutException($"Webhook event did not reach {status} with {attempts} claims.");
    }

    private static async Task DeleteOwnedEventAsync(Guid id, string providerEventId)
    {
        await using var db = await SqlTestDatabase.OpenAsync();
        await db.PaymentWebhookEvents.Where(x => x.Id == id && x.ProviderEventId == providerEventId).ExecuteDeleteAsync();
    }

    private static Task<T> WaitSignalAsync<T>(TaskCompletionSource<T> signal) => signal.Task.WaitAsync(TimeSpan.FromSeconds(10));
    private static TaskCompletionSource<T> NewSignal<T>() => new(TaskCreationOptions.RunContinuationsAsynchronously);

    private sealed class WorkerObserver
    {
        private int _callCount;
        private readonly ConcurrentDictionary<Guid, int> _eventCalls = new();
        private readonly ConcurrentDictionary<int, TaskCompletionSource<WebhookEventClaim>> _signals = new();
        public int CallCount => Volatile.Read(ref _callCount);
        public int CallsFor(Guid id) => _eventCalls.TryGetValue(id, out var count) ? count : 0;

        public int Record(WebhookEventClaim claim)
        {
            var call = Interlocked.Increment(ref _callCount);
            var eventCall = _eventCalls.AddOrUpdate(claim.Id, 1, (_, count) => count + 1);
            _signals.GetOrAdd(call, _ => NewSignal<WebhookEventClaim>()).TrySetResult(claim);
            return eventCall;
        }

        public Task<WebhookEventClaim> WaitForCallAsync(int call) =>
            _signals.GetOrAdd(call, _ => NewSignal<WebhookEventClaim>()).Task.WaitAsync(TimeSpan.FromSeconds(10));
    }

    private sealed class MutableClock(DateTime now) : TimeProvider
    {
        private long _ticks = now.Ticks;
        public override DateTimeOffset GetUtcNow() => new(new DateTime(Interlocked.Read(ref _ticks), DateTimeKind.Utc));
        public void Advance(TimeSpan duration) => Interlocked.Add(ref _ticks, duration.Ticks);
    }

    private sealed class ScriptedPaymentService(WorkerObserver observer,
        Func<WebhookEventClaim, CancellationToken, int, Task<string>> process) : IPaymentService
    {
        public Task<PaymentAttemptResponse> CreateFullPaymentAttemptAsync(string userId, int orderId, string idempotencyKey, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentAttemptResponse?> GetAttemptAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentHistoryResponse?> GetHistoryAsync(string userId, int orderId, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<PaymentAttemptResponse> ReconcileAsync(string userId, int orderId, Guid attemptId, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task ProcessWebhookAsync(string rawBody, string signature, CancellationToken cancellationToken) => throw new NotSupportedException();
        public Task<int> ReconcilePendingAsync(CancellationToken cancellationToken) => throw new NotSupportedException();

        public Task<string> ProcessWebhookEventAsync(WebhookEventClaim claim, CancellationToken cancellationToken)
        {
            var eventCall = observer.Record(claim);
            return process(claim, cancellationToken, eventCall);
        }
    }
}
