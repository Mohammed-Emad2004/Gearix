using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Shopify.Api.Auth;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class RefundAuthorizationTests
{
    [Theory]
    [InlineData("CatalogAdmin", false)]
    [InlineData("Admin", false)]
    [InlineData("FinancialAudit", false)]
    [InlineData("FinancialRefundAdmin", true)]
    public async Task OnlyDedicatedFinancialRoleSatisfiesRefundPolicy(string role, bool expected)
    {
        var database = new ServiceCollection();
        database.AddLogging();
        database.AddDbContext<AppDbContext>(options => options.UseInMemoryDatabase(Guid.NewGuid().ToString()));
        database.AddIdentityCore<ApplicationUser>().AddRoles<IdentityRole>().AddEntityFrameworkStores<AppDbContext>();
        await using var provider = database.BuildServiceProvider();
        var roles = provider.GetRequiredService<RoleManager<IdentityRole>>();
        var users = provider.GetRequiredService<UserManager<ApplicationUser>>();
        var user = new ApplicationUser { UserName = "refund-auth-test", Email = "refund-auth-test@example.invalid" };
        Assert.True((await users.CreateAsync(user)).Succeeded);
        Assert.True((await roles.CreateAsync(new IdentityRole(role))).Succeeded);
        Assert.True((await users.AddToRoleAsync(user, role)).Succeeded);

        var requirement = new FinancialRefundRequirement();
        var context = new AuthorizationHandlerContext([requirement],
            new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, user.Id)], "test")), null);
        await new FinancialRefundAuthorizationHandler(users).HandleAsync(context);

        Assert.Equal(expected, context.HasSucceeded);
    }

    [Fact]
    public async Task FinancialAuditCanReadRefundEvidenceButCannotSatisfyWritePolicy()
    {
        var services = new ServiceCollection();
        services.AddLogging();
        services.AddDbContext<AppDbContext>(options => options.UseInMemoryDatabase(Guid.NewGuid().ToString()));
        services.AddIdentityCore<ApplicationUser>().AddRoles<IdentityRole>().AddEntityFrameworkStores<AppDbContext>();
        await using var provider = services.BuildServiceProvider();
        var roles = provider.GetRequiredService<RoleManager<IdentityRole>>();
        var users = provider.GetRequiredService<UserManager<ApplicationUser>>();
        var user = new ApplicationUser { UserName = "refund-audit-test", Email = "refund-audit-test@example.invalid" };
        Assert.True((await users.CreateAsync(user)).Succeeded);
        Assert.True((await roles.CreateAsync(new IdentityRole("FinancialAudit"))).Succeeded);
        Assert.True((await users.AddToRoleAsync(user, "FinancialAudit")).Succeeded);
        var principal = new ClaimsPrincipal(new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, user.Id)], "test"));

        var read = new AuthorizationHandlerContext([new FinancialRefundReadRequirement()], principal, null);
        await new FinancialRefundReadAuthorizationHandler(users).HandleAsync(read);
        var write = new AuthorizationHandlerContext([new FinancialRefundRequirement()], principal, null);
        await new FinancialRefundAuthorizationHandler(users).HandleAsync(write);

        Assert.True(read.HasSucceeded);
        Assert.False(write.HasSucceeded);
    }
}
