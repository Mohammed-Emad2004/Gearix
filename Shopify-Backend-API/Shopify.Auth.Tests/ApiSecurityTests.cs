using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Shopify.Api;
using Shopify.Api.Services;
using Xunit;

namespace Shopify.Auth.Tests;

// These HTTP tests never open SQL or run background financial workers.
public sealed class ApiSecurityTests
{
    [Fact]
    public async Task ProtectedRoutesRejectAnonymousRequestsAndUnsignedWebhookIsRejected()
    {
        await using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/orders")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/orders/1/payment-attempts", new { })).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.GetAsync("/api/admin/orders/1/refund-capacity?originalTransactionId=10000000-0000-0000-0000-000000000001")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await client.PostAsJsonAsync("/api/admin/orders/1/refunds", new { })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await client.PostAsJsonAsync("/api/webhooks/stripe", new { })).StatusCode);
    }

    [Fact]
    public async Task InvalidCredentialsAreValidatedAndRepeatedAuthenticationIsRateLimited()
    {
        await using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        for (var i = 0; i < 10; i++)
            Assert.Equal(HttpStatusCode.BadRequest,
                (await client.PostAsJsonAsync("/api/Auth/Login", new { email = "invalid" })).StatusCode);
        Assert.Equal(HttpStatusCode.TooManyRequests,
            (await client.PostAsJsonAsync("/api/Auth/Login", new { email = "invalid" })).StatusCode);
    }

    [Fact]
    public async Task CorsPreflightAllowsOnlyConfiguredOrigin()
    {
        await using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        foreach (var (origin, allowed) in new[] { ("http://localhost:5300", true), ("https://untrusted.invalid", false) })
        {
            using var request = new HttpRequestMessage(HttpMethod.Options, "/api/orders");
            request.Headers.Add("Origin", origin);
            request.Headers.Add("Access-Control-Request-Method", "POST");
            using var response = await client.SendAsync(request);
            Assert.Equal(allowed, response.Headers.Contains("Access-Control-Allow-Origin"));
        }
    }

    internal sealed class ApiFactory(string? connection = null) : WebApplicationFactory<Program>
    {
        protected override void ConfigureWebHost(IWebHostBuilder builder)
        {
            builder.UseEnvironment("Development");
            builder.UseSetting("Jwt:SecretKey", "ephemeral-test-key-never-used-by-a-running-server-1234");
            builder.UseSetting("Jwt:Issuer", "gearix-http-tests");
            builder.UseSetting("Jwt:Audience", "gearix-http-client");
            builder.UseSetting("Payments:Enabled", "false");
            if (connection is not null)
            {
                builder.UseSetting("ConnectionStrings:CS", connection);
                builder.UseSetting("Payments:SchemaReady", "true");
            }
            builder.UseSetting("Cors:AllowedOrigins:0", "http://localhost:5300");
            builder.ConfigureTestServices(services =>
            {
                foreach (var service in services.Where(s => s.ServiceType == typeof(IHostedService) &&
                    (s.ImplementationType == typeof(OrderReservationExpirationService) ||
                     s.ImplementationType == typeof(PaymentReconciliationService) ||
                     s.ImplementationType == typeof(PaymentWebhookRetryService))).ToArray())
                    services.Remove(service);
            });
        }
    }
}
