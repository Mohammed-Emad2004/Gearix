using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

// Every write fixture owns a unique identity namespace for this test process.
// Order filters also constrain background-style expiration scans to these fixtures.
internal static class SqlTestDatabase
{
    public const string Name = "GearixCheckoutIntegrationTest";
    public static readonly string RunPrefix = "gearix-it-" + Guid.NewGuid().ToString("N") + "-";

    internal static string ValidateConnection(string? raw)
    {
        var cs = new SqlConnectionStringBuilder(raw);
        Assert.Equal(Name, cs.InitialCatalog);
        Assert.True(cs.IntegratedSecurity && cs.Encrypt && cs.TrustServerCertificate);
        Assert.True(string.IsNullOrEmpty(cs.AttachDBFilename) && !cs.UserInstance);
        Assert.True(string.IsNullOrEmpty(cs.UserID) && string.IsNullOrEmpty(cs.Password));
        Assert.True(string.IsNullOrEmpty(cs.FailoverPartner));
        var server = cs.DataSource.Split('\\', ',')[0];
        Assert.Contains(server.ToLowerInvariant(), new[]
        {
            ".", "(local)", "localhost", "127.0.0.1", Environment.MachineName.ToLowerInvariant()
        });
        return cs.ConnectionString;
    }

    public static AppDbContext CreateContext() => new OwnedOrdersContext(
        new DbContextOptionsBuilder<AppDbContext>().UseSqlServer(ValidateConnection(
            Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION"))).Options);

    public static async Task<AppDbContext> OpenAsync()
    {
        var db = CreateContext();
        try
        {
            await db.Database.OpenConnectionAsync();
            await using var command = db.Database.GetDbConnection().CreateCommand();
            command.CommandText = "SELECT DB_NAME();";
            Assert.Equal(Name, (string?)await command.ExecuteScalarAsync());
            Assert.Contains("20261204222301_AddSecurePaymentFoundation", await db.Database.GetAppliedMigrationsAsync());
            return db;
        }
        catch { await db.DisposeAsync(); throw; }
    }

    private sealed class OwnedOrdersContext(DbContextOptions<AppDbContext> options) : AppDbContext(options)
    {
        private string OwnerPrefix => RunPrefix;
        protected override void OnModelCreating(ModelBuilder modelBuilder)
        {
            base.OnModelCreating(modelBuilder);
            modelBuilder.Entity<Order>().HasQueryFilter(order => order.UserId.StartsWith(OwnerPrefix));
        }
    }
}

public sealed class SqlTestDatabaseSafetyTests
{
    [Theory]
    [InlineData("Server=.;Database=Shopify;Integrated Security=True;Encrypt=True;TrustServerCertificate=True")]
    [InlineData("Server=remote.example;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True")]
    [InlineData("Server=.;Database=GearixCheckoutIntegrationTest;User ID=sa;Password=example;Encrypt=True;TrustServerCertificate=True")]
    [InlineData("Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=False;TrustServerCertificate=True")]
    public void RejectsUnsafeConnectionsBeforeOpening(string connection) =>
        Assert.ThrowsAny<Exception>(() => SqlTestDatabase.ValidateConnection(connection));
}
