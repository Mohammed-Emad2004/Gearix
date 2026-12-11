using Microsoft.EntityFrameworkCore;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class DevelopmentDbContextFactoryTests
{
    [Fact]
    public void ToolingUsesSqlServerModelAndIsolatedDatabaseWithoutOpeningConnection()
    {
        using var db = new DevelopmentDbContextFactory().CreateDbContext([]);
        Assert.Equal("Microsoft.EntityFrameworkCore.SqlServer", db.Database.ProviderName);
        Assert.Equal("GearixCheckoutIntegrationTest", db.Database.GetDbConnection().Database);
        Assert.NotNull(db.Model.FindEntityType("Shopify.Domain.Entities.PaymentAttempt"));
    }

    [Fact]
    public void ToolingCannotOpenAnyDatabaseConnection()
    {
        using var db = new DevelopmentDbContextFactory().CreateDbContext([]);
        var error = Assert.Throws<InvalidOperationException>(() => db.Database.OpenConnection());
        Assert.Contains("offline only", error.Message);
    }

    [Fact]
    public async Task ToolingCannotOpenAnyDatabaseConnectionAsynchronously()
    {
        await using var db = new DevelopmentDbContextFactory().CreateDbContext([]);
        var error = await Assert.ThrowsAsync<InvalidOperationException>(() => db.Database.OpenConnectionAsync());
        Assert.Contains("offline only", error.Message);
    }
}
