using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public class CheckoutReturnHistoryTests
{
    [Fact]
    public async Task OwnerHistoryRequiresProcessedSuccessForTheSameProviderObject()
    {
        await using var db = new AppDbContext(new DbContextOptionsBuilder<AppDbContext>()
            .UseInMemoryDatabase(Guid.NewGuid().ToString()).Options);
        var order = new Order { UserId = "buyer", CurrencyCode = "EGP", TotalAmount = 19 };
        var attempt = new PaymentAttempt { Order = order, UserId = "buyer", Provider = "Stripe",
            ProviderCheckoutSessionReference = "cs_test_example" };
        db.PaymentTransactions.Add(new PaymentTransaction { Order = order, PaymentAttempt = attempt,
            Provider = "Stripe", ProviderTransactionReference = "pi_example", AmountMinor = 1900, CurrencyCode = "EGP" });
        await db.SaveChangesAsync();
        var repo = new PaymentRepository(db);
        Assert.Null(await repo.GetHistoryAsync("another", order.Id, default));
        async Task<bool> Verified() => Assert.Single((await repo.GetHistoryAsync("buyer", order.Id, default))!.Transactions).SuccessWebhookProcessed;
        Assert.False(await Verified());
        var ev = new PaymentWebhookEvent { PaymentAttemptId = attempt.Id, Provider = "Stripe", ProviderEventId = "evt_example",
            EventType = "payment_intent.succeeded", ProviderObjectReference = "pi_other", ProcessingStatus = PaymentWebhookStatuses.Processed };
        db.PaymentWebhookEvents.Add(ev);
        await db.SaveChangesAsync();
        Assert.False(await Verified());
        ev.ProviderObjectReference = "pi_example";
        await db.SaveChangesAsync();
        Assert.True(await Verified());
        Assert.True((await repo.RegisterWebhookEventAsync(new("Stripe",ev.ProviderEventId,ev.EventType,"",false,"pi_example","payment_intent",attempt.Id),DateTime.UtcNow,default)).AlreadyProcessed);
        Assert.Equal(1, await db.PaymentWebhookEvents.CountAsync());
        Assert.Equal(1, await db.PaymentTransactions.CountAsync());
    }
}
