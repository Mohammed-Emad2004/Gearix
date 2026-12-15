using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Shopify.Domain.Entities;
using Xunit;

namespace Shopify.Auth.Tests;

[Collection("Gearix SQL Server integration")]
public sealed class SqlServerApiWorkflowTests
{
    [SqlServerFact]
    [Trait("Category", "SqlServerIntegration")]
    public async Task RegistrationLoginCatalogCheckoutOwnershipAndCancellationWorkThroughHttp()
    {
        // SQL identity is checked before starting the API. Factory removes only
        // reservation/reconciliation workers so preexisting financial rows stay untouched.
        await using var db = await SqlTestDatabase.OpenAsync();
        var connection = SqlTestDatabase.ValidateConnection(Environment.GetEnvironmentVariable("GEARIX_CHECKOUT_TEST_CONNECTION"));
        await using var factory = new ApiSecurityTests.ApiFactory(connection);
        using var client = factory.CreateClient();
        var token = Guid.NewGuid().ToString("N");
        var emails = new[] { $"gearix.http.{token}@gmail.com", $"gearix.other.{token}@gmail.com" };
        var category = new Category { Name = "http-fixture-" + token };
        var product = new Product { Name = "http-fixture-product-" + token, Price = 100m, StockQuantity = 2, Category = category };
        db.Products.Add(product);
        await db.SaveChangesAsync();
        try
        {
            async Task<string> RegisterAndLogin(string email)
            {
                using var registered = await client.PostAsJsonAsync("/api/Auth/Register", new
                {
                    firstName = "Synthetic", lastName = "HTTP Test", email,
                    password = "Synthetic-Test-Password123!", confirmPassword = "Synthetic-Test-Password123!",
                    phoneNumber = "01012345678"
                });
                Assert.Equal(HttpStatusCode.Created, registered.StatusCode);
                using var loggedIn = await client.PostAsJsonAsync("/api/Auth/Login", new { email, password = "Synthetic-Test-Password123!" });
                Assert.Equal(HttpStatusCode.OK, loggedIn.StatusCode);
                return (await loggedIn.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("token").GetString()!;
            }
            var owner = await RegisterAndLogin(emails[0]);
            var other = await RegisterAndLogin(emails[1]);
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner);
            Assert.Equal(HttpStatusCode.OK, (await client.GetAsync($"/api/Product/{product.Id}")).StatusCode);
            Assert.Equal(HttpStatusCode.Forbidden, (await client.PostAsJsonAsync("/api/Product", new { })).StatusCode);
            var request = new Dictionary<string, object>
            {
                ["items"] = new[] { new { productId = product.Id, quantity = 1 } },
                ["shippingOptionId"] = "standard", ["customerName"] = "Synthetic Test",
                ["customerEmail"] = emails[0], ["customerPhone"] = "01012345678",
                ["shippingStreet"] = "Synthetic Street", ["shippingCity"] = "Cairo", ["shippingGovernorate"] = "Cairo"
            };
            using var quoteResponse = await client.PostAsJsonAsync("/api/orders/quote", request);
            Assert.Equal(HttpStatusCode.OK, quoteResponse.StatusCode);
            var quote = await quoteResponse.Content.ReadFromJsonAsync<JsonElement>();
            Assert.Equal(100m, quote.GetProperty("total").GetDecimal());
            request["quoteToken"] = quote.GetProperty("quoteToken").GetString()!;
            client.DefaultRequestHeaders.Add("Idempotency-Key", "http-" + token);
            using var created = await client.PostAsJsonAsync("/api/orders", request);
            Assert.Equal(HttpStatusCode.Created, created.StatusCode);
            var orderId = (await created.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("orderId").GetInt32();
            using var duplicate = await client.PostAsJsonAsync("/api/orders", request);
            Assert.Equal(HttpStatusCode.Created, duplicate.StatusCode);
            Assert.Equal(orderId, (await duplicate.Content.ReadFromJsonAsync<JsonElement>()).GetProperty("orderId").GetInt32());
            Assert.Equal(1, await db.Products.Where(x => x.Id == product.Id).Select(x => x.StockQuantity).SingleAsync());
            Assert.Equal(HttpStatusCode.ServiceUnavailable,
                (await client.PostAsJsonAsync($"/api/orders/{orderId}/payment-attempts", new { })).StatusCode);
            // Separate in-process reader retains authentication and SQL ownership checks.
            // Only the provider is a development fake. The original disabled-payment assertion above still applies.
            await using var historyHost = factory.WithWebHostBuilder(web => web.ConfigureTestServices(services =>
                services.AddScoped<IPaymentService>(sp => new PaymentService(
                    sp.GetRequiredService<IPaymentRepository>(), new MockPaymentGateway(),
                    new PaymentGatewayOptions { Enabled = true, SchemaReady = true }))));
            using var reader = historyHost.CreateClient();
            var path = $"/api/orders/{orderId}/payments";
            Assert.Equal(HttpStatusCode.Unauthorized, (await reader.GetAsync(path)).StatusCode);
            reader.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", other);
            Assert.Equal(HttpStatusCode.NotFound, (await reader.GetAsync(path)).StatusCode);
            reader.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner);
            var history = await reader.GetFromJsonAsync<JsonElement>(path);
            Assert.Equal(orderId, history.GetProperty("orderId").GetInt32());
            Assert.Equal(10000, history.GetProperty("remainingMinor").GetInt64());
            var settlement = history.GetProperty("settlement");
            Assert.Equal("Unpaid", settlement.GetProperty("settlementStatus").GetString());
            Assert.True(settlement.GetProperty("canInitiatePayment").GetBoolean());
            Assert.False(settlement.GetProperty("canFulfill").GetBoolean());
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", other);
            Assert.Equal(HttpStatusCode.NotFound, (await client.GetAsync($"/api/orders/{orderId}")).StatusCode);
            Assert.Equal(HttpStatusCode.NotFound, (await client.PostAsJsonAsync($"/api/orders/{orderId}/cancel", new { })).StatusCode);
            client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", owner);
            Assert.Equal(HttpStatusCode.OK, (await client.PostAsJsonAsync($"/api/orders/{orderId}/cancel", new { })).StatusCode);
            Assert.Equal(HttpStatusCode.OK, (await client.PostAsJsonAsync($"/api/orders/{orderId}/cancel", new { })).StatusCode);
            Assert.Equal(2, await db.Products.Where(x => x.Id == product.Id).Select(x => x.StockQuantity).SingleAsync());
        }
        finally
        {
            var users = await db.Users.Where(x => emails.Contains(x.Email!)).Select(x => x.Id).ToListAsync();
            var orders = await db.Orders.IgnoreQueryFilters().Where(x => users.Contains(x.UserId)).Select(x => x.Id).ToListAsync();
            db.OrderItems.RemoveRange(db.OrderItems.Where(x => orders.Contains(x.OrderId)));
            db.Orders.RemoveRange(db.Orders.IgnoreQueryFilters().Where(x => orders.Contains(x.Id)));
            await db.SaveChangesAsync();
            db.Products.Remove(product);
            await db.SaveChangesAsync();
            db.Categories.Remove(category);
            db.Users.RemoveRange(db.Users.Where(x => users.Contains(x.Id)));
            await db.SaveChangesAsync();
        }
    }
}
