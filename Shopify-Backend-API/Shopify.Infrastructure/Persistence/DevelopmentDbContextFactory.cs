using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Design;
using Microsoft.EntityFrameworkCore.Diagnostics;

namespace Shopify.Infrastructure.Persistence;

// EF discovery, model checks and SQL generation must not start the API or its
// workers, require local secrets, or connect to any database. Applying migrations
// is handled separately by scripts/windows/init-database.ps1 after identity checks.
public sealed class DevelopmentDbContextFactory : IDesignTimeDbContextFactory<AppDbContext>
{
    public AppDbContext CreateDbContext(string[] args) => new(
        new DbContextOptionsBuilder<AppDbContext>()
            .UseSqlServer("Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True")
            .AddInterceptors(new OfflineMigrationConnectionInterceptor())
            .Options);
}

internal sealed class OfflineMigrationConnectionInterceptor : DbConnectionInterceptor
{
    public override InterceptionResult ConnectionOpening(System.Data.Common.DbConnection connection,
        ConnectionEventData eventData, InterceptionResult result) => throw OfflineOnly();

    public override ValueTask<InterceptionResult> ConnectionOpeningAsync(System.Data.Common.DbConnection connection,
        ConnectionEventData eventData, InterceptionResult result, CancellationToken cancellationToken = default) =>
        throw OfflineOnly();

    private static InvalidOperationException OfflineOnly() => new(
        "EF tooling is offline only. Use scripts/windows/init-database.ps1 to apply migrations to the verified isolated local database.");
}
