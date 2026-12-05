using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.EntityFrameworkCore.Migrations;
using Microsoft.EntityFrameworkCore.Migrations.Operations;
using Microsoft.EntityFrameworkCore.Metadata;
using Shopify.Infrastructure.Persistence;
using Xunit;
using Xunit.Abstractions;

namespace Shopify.Auth.Tests;

public sealed class CheckoutModelSnapshotTests(ITestOutputHelper output)
{
    [Fact]
    public void CurrentModelMatchesLastMigrationSnapshot()
    {
        const string testConnection = "Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True";
        var options = new DbContextOptionsBuilder<AppDbContext>().UseSqlServer(testConnection).Options;
        using var db = new AppDbContext(options);
        var services = ((IInfrastructure<IServiceProvider>)db).Instance;
        var migrations = (IMigrationsAssembly)services.GetService(typeof(IMigrationsAssembly))!;
        var differ = (IMigrationsModelDiffer)services.GetService(typeof(IMigrationsModelDiffer))!;
        var initializer = (IModelRuntimeInitializer)services.GetService(typeof(IModelRuntimeInitializer))!;
        var snapshotModel = initializer.Initialize(migrations.ModelSnapshot!.Model, designTime: true, validationLogger: null);
        var snapshot = snapshotModel.GetRelationalModel();
        var current = ((IDesignTimeModel)services.GetService(typeof(IDesignTimeModel))!).Model.GetRelationalModel();
        var differences = differ.GetDifferences(snapshot, current);

        foreach (var difference in differences)
            output.WriteLine(Describe(difference));

        Assert.Empty(differences);
    }

    private static string Describe(MigrationOperation operation) => operation switch
    {
        AlterColumnOperation column => $"AlterColumn: {column.Table}.{column.Name} {column.OldColumn.ClrType.Name}/{column.OldColumn.ColumnType}/nullable={column.OldColumn.IsNullable}/precision={column.OldColumn.Precision}/scale={column.OldColumn.Scale} -> {column.ClrType.Name}/{column.ColumnType}/nullable={column.IsNullable}/precision={column.Precision}/scale={column.Scale}",
        ColumnOperation column => $"{operation.GetType().Name}: {column.Table}.{column.Name} {column.ColumnType}",
        CreateIndexOperation index => $"CreateIndex: {index.Table}.{index.Name} ({string.Join(',', index.Columns)})",
        DropIndexOperation index => $"DropIndex: {index.Table}.{index.Name}",
        AddForeignKeyOperation foreignKey => $"AddForeignKey: {foreignKey.Name} delete={foreignKey.OnDelete}",
        DropForeignKeyOperation foreignKey => $"DropForeignKey: {foreignKey.Name}",
        _ => operation.GetType().Name
    };
}
