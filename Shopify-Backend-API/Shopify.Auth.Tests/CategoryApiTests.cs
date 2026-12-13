using System.Net;
using System.Net.Http.Json;
using System.Security.Claims;
using System.Text.Encodings.Web;
using System.Text.Json;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Infrastructure;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class CategoryApiTests
{
    [Fact]
    public async Task CategoryRoutesEnforceMembershipValidateInputAndProjectResponses()
    {
        var store = Guid.NewGuid().ToString();
        using var parent = new ApiSecurityTests.ApiFactory();
        using var factory = parent.WithWebHostBuilder(host => host.ConfigureTestServices(services =>
        {
            services.RemoveAll<IDbContextOptionsConfiguration<AppDbContext>>();
            services.AddDbContext<AppDbContext>(o => o.UseInMemoryDatabase(store));
            services.AddAuthentication(o => o.DefaultAuthenticateScheme = o.DefaultChallengeScheme = "fixture")
                .AddScheme<AuthenticationSchemeOptions, FixtureAuthentication>("fixture", null);
        }));
        using var client = factory.CreateClient();
        const string path = "/api/categories";
        var valid = new { name = "  Test  ", description = "Description" };
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync(path)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync(path, valid)).StatusCode);
        using var scope = factory.Services.CreateScope();
        var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
        var roles = scope.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();
        var user = new ApplicationUser { UserName = "fixture" };
        Assert.True((await users.CreateAsync(user)).Succeeded);
        client.DefaultRequestHeaders.Add("Fixture-Id", user.Id);
        Assert.Equal(HttpStatusCode.Forbidden, (await client.GetAsync(path)).StatusCode);
        Assert.Equal(HttpStatusCode.Forbidden, (await client.PostAsJsonAsync(path, valid)).StatusCode);
        Assert.True((await roles.CreateAsync(new IdentityRole("Admin"))).Succeeded);
        Assert.True((await users.AddToRoleAsync(user, "Admin")).Succeeded);
        foreach (var invalid in new[] { new { name = " ", description = "" },
            new { name = new string('a', 101), description = "" },
            new { name = "ok", description = new string('a', 2001) } })
            Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync(path, invalid)).StatusCode);
        var created = await client.PostAsJsonAsync(path, valid);
        Assert.Equal(HttpStatusCode.Created, created.StatusCode);
        var dto = await created.Content.ReadFromJsonAsync<JsonElement>();
        Assert.Equal("Test", dto.GetProperty("name").GetString());
        Assert.Equal("Description", dto.GetProperty("description").GetString());
        Assert.Equal(3, dto.EnumerateObject().Count());
        Assert.True(dto.GetProperty("id").GetInt32() > 0);
        var detail = await client.GetFromJsonAsync<JsonElement>(created.Headers.Location);
        Assert.Equal(dto.ToString(), detail.ToString());
        var list = await client.GetFromJsonAsync<JsonElement[]>(path);
        Assert.Equal(dto.ToString(), Assert.Single(list!).ToString());
        Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync(path + "/2147483647")).StatusCode);
    }

    private sealed class FixtureAuthentication(IOptionsMonitor<AuthenticationSchemeOptions> options,
        ILoggerFactory logger, UrlEncoder encoder) : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
    {
        protected override Task<AuthenticateResult> HandleAuthenticateAsync()
        {
            if (!Request.Headers.TryGetValue("Fixture-Id", out var id))
                return Task.FromResult(AuthenticateResult.NoResult());
            var identity = new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, id.ToString())], Scheme.Name);
            return Task.FromResult(AuthenticateResult.Success(new AuthenticationTicket(new ClaimsPrincipal(identity), Scheme.Name)));
        }
    }
}
