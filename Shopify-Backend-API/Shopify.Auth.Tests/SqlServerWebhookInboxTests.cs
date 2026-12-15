using Microsoft.EntityFrameworkCore;
using Shopify.Application.Services;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class SqlServerWebhookInboxTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task ExpiredLeaseCanBeReclaimedAndStaleOwnerCannotFinalize()
    {
        var eventId = Guid.NewGuid();
        var providerEventId = SqlTestDatabase.RunPrefix + "lease-" + eventId.ToString("N");
        var now = SqlTestDatabase.Now;
        await using (var seed = await SqlTestDatabase.OpenAsync())
        {
            seed.PaymentWebhookEvents.Add(new PaymentWebhookEvent
            {
                Id = eventId, Provider = "Stripe", ProviderEventId = providerEventId,
                EventType = "checkout.session.expired", ProviderObjectReference = "cs_test_fixture",
                ReceivedAtUtc = now, ProcessingAttempts = 0, ProcessingStatus = PaymentWebhookStatuses.Received
            });
            await seed.SaveChangesAsync();
        }

        try
        {
            WebhookEventClaim? first;
            await using (var db = await SqlTestDatabase.OpenAsync())
                first = await new PaymentRepository(db).ClaimEventAsync(eventId, now, now.AddSeconds(90), default);
            Assert.NotNull(first);
            Assert.Equal(1, first!.ProcessingAttempts);

            async Task<WebhookEventClaim?> ReclaimAsync()
            {
                await using var db = await SqlTestDatabase.OpenAsync();
                return await new PaymentRepository(db).ClaimEventAsync(eventId, now.AddSeconds(91), now.AddSeconds(181), default);
            }
            var competing = await Task.WhenAll(Task.Run(ReclaimAsync), Task.Run(ReclaimAsync));
            var second = Assert.Single(competing, x => x is not null);
            Assert.Equal(2, second!.ProcessingAttempts);
            Assert.NotEqual(Convert.ToHexString(first.RowVersion), Convert.ToHexString(second.RowVersion));

            await using (var staleDb = await SqlTestDatabase.OpenAsync())
                await Assert.ThrowsAsync<PaymentWebhookLeaseLostException>(() => new PaymentRepository(staleDb)
                    .CompleteClaimAsync(first, PaymentWebhookStatuses.Processed, null, null,
                        now.AddSeconds(92), null, default));
            await using (var currentDb = await SqlTestDatabase.OpenAsync())
                await new PaymentRepository(currentDb).CompleteClaimAsync(second, PaymentWebhookStatuses.Processed,
                    null, null, now.AddSeconds(92), null, default);

            await using var verify = await SqlTestDatabase.OpenAsync();
            var stored = await verify.PaymentWebhookEvents.SingleAsync(x => x.Id == eventId);
            Assert.Equal(PaymentWebhookStatuses.Processed, stored.ProcessingStatus);
            Assert.Equal(2, stored.ProcessingAttempts);
            Assert.Null(stored.PaymentAttemptId);
        }
        finally
        {
            await using var cleanup = await SqlTestDatabase.OpenAsync();
            await cleanup.PaymentWebhookEvents.Where(x => x.Id == eventId && x.ProviderEventId == providerEventId).ExecuteDeleteAsync();
        }
    }
}
