using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.TestHost;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Shopify.Api.Controllers;
using Shopify.Application.DTO.Recommendation;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;
using Xunit;

namespace Shopify.Recommendation.Tests;

public class RecommendationMappingTests
{
    [Theory]
    [InlineData("direct_replacement")]
    [InlineData("purchase_alternative")]
    public async Task Python_response_preserves_all_fields_through_http_service(string track)
    {
        var raw = LoadFixture(track);
        var expected = JsonNode.Parse(raw)!.AsObject();
        using var handler = new PythonHandler(raw);
        using var client = PythonClient(handler);
        var service = new RecommendationService(client, NullLogger<RecommendationService>.Instance);

        var result = await service.GetRecommendationsAsync(expected["product_id"]!.GetValue<int>(), track);

        Assert.NotNull(result);
        Assert.Equal(expected["product_id"]!.GetValue<int>(), result.ProductId);
        Assert.Equal(track, result.Track);
        var items = expected["recommendations"]!.AsArray();
        Assert.NotEmpty(items);
        Assert.Equal(items.Count, result.Recommendations.Count);
        for (var i = 0; i < items.Count; i++)
        {
            var item = items[i]!;
            var actual = result.Recommendations[i];
            Assert.True(actual.ProductId > 0);
            Assert.Equal(item["product_id"]!.GetValue<int>(), actual.ProductId);
            Assert.Equal(item["name"]!.GetValue<string>(), actual.Name);
            Assert.Equal(item["price"]!.GetValue<decimal>(), actual.Price);
            Assert.Equal(item["stock_quantity"]!.GetValue<int>(), actual.StockQuantity);
            Assert.Equal(item["similarity_score"]!.GetValue<double>(), actual.SimilarityScore);
            Assert.Equal(item["reason"]!.GetValue<string>(), actual.Reason);
            Assert.Equal(item["compatibility_status"]!.GetValue<string>(), actual.CompatibilityStatus);
            Assert.Equal(item["warnings"]!.AsArray().Select(warning => warning!.GetValue<string>()), actual.Warnings);
            Assert.True(JsonNode.DeepEquals(item["evidence_features"], JsonSerializer.SerializeToNode(actual.EvidenceFeatures)));
        }
    }

    [Theory]
    [InlineData("direct_replacement", "replacements")]
    [InlineData("purchase_alternative", "alternatives")]
    public async Task Public_get_endpoints_keep_camel_case_and_send_original_python_request_contract(string track, string route)
    {
        var expected = Fixture(track);
        var productId = expected["product_id"]!.GetValue<int>();
        await using var host = await ApiHost.StartAsync(expected.ToJsonString());

        using var response = await host.Client.GetAsync($"/api/Recommendations/{route}/{productId}?topK=2&excludeOutOfStock=true");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var actual = JsonNode.Parse(await response.Content.ReadAsStringAsync())!.AsObject();
        AssertPublicResponse(expected, actual);
        Assert.Equal(HttpMethod.Post, host.Handler.Method);
        Assert.Equal("/recommendations/similar", host.Handler.Path);
        var sent = JsonNode.Parse(host.Handler.RequestBody!)!.AsObject();
        Assert.Equal(4, sent.Count);
        Assert.Equal(productId, sent["product_id"]!.GetValue<int>());
        Assert.Equal(track, sent["track"]!.GetValue<string>());
        Assert.Equal(2, sent["top_k"]!.GetValue<int>());
        Assert.True(sent["exclude_out_of_stock"]!.GetValue<bool>());
    }

    [Theory]
    [InlineData("direct_replacement", "DR")]
    [InlineData("purchase_alternative", " PA ")]
    public async Task Public_post_accepts_existing_track_aliases_and_preserves_canonical_python_track(string track, string requestTrack)
    {
        var expected = Fixture(track);
        await using var host = await ApiHost.StartAsync(expected.ToJsonString());

        using var response = await host.Client.PostAsJsonAsync("/api/Recommendations/similar", new
        {
            productId = expected["product_id"]!.GetValue<int>(),
            track = requestTrack,
            topK = 5,
            excludeOutOfStock = false
        });

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        AssertPublicResponse(expected, JsonNode.Parse(await response.Content.ReadAsStringAsync())!.AsObject());
        Assert.Equal(requestTrack, JsonNode.Parse(host.Handler.RequestBody!)!["track"]!.GetValue<string>());
    }

    [Theory]
    [InlineData("product_id", false)]
    [InlineData("recommendations", false)]
    [InlineData("product_id", true)]
    [InlineData("name", true)]
    [InlineData("price", true)]
    [InlineData("stock_quantity", true)]
    [InlineData("similarity_score", true)]
    [InlineData("reason", true)]
    public async Task Missing_required_fields_return_clear_502_instead_of_default_values(string field, bool itemField)
    {
        var body = Fixture("direct_replacement");
        var productId = body["product_id"]!.GetValue<int>();
        var target = itemField ? body["recommendations"]![0]!.AsObject() : body;
        Assert.True(target.Remove(field));
        await using var host = await ApiHost.StartAsync(body.ToJsonString());

        using var response = await host.Client.GetAsync($"/api/Recommendations/replacements/{productId}");

        await AssertInvalidResponse(response, field);
    }

    [Theory]
    [InlineData("outer-id-null", "product_id")]
    [InlineData("outer-id-zero", "product_id")]
    [InlineData("outer-id-mismatch", "product_id")]
    [InlineData("item-id-null", "product_id")]
    [InlineData("item-id-zero", "product_id")]
    [InlineData("item-id-negative", "product_id")]
    [InlineData("null-item", "recommendations")]
    [InlineData("null-recommendations", "recommendations")]
    [InlineData("null-name", "name")]
    [InlineData("null-reason", "reason")]
    [InlineData("null-stock", "stock_quantity")]
    [InlineData("negative-stock", "stock_quantity")]
    [InlineData("fractional-stock", "stock_quantity")]
    [InlineData("overflow-id", "product_id")]
    [InlineData("null-score", "similarity_score")]
    [InlineData("negative-score", "similarity_score")]
    [InlineData("large-score", "similarity_score")]
    [InlineData("missing-track", "track")]
    [InlineData("null-track", "track")]
    [InlineData("wrong-track", "track")]
    public async Task Invalid_upstream_values_return_502(string mutation, string field)
    {
        var body = Fixture("direct_replacement");
        var productId = body["product_id"]!.GetValue<int>();
        var item = body["recommendations"]![0]!.AsObject();
        switch (mutation)
        {
            case "outer-id-null": body["product_id"] = null; break;
            case "outer-id-zero": body["product_id"] = 0; break;
            case "outer-id-mismatch": body["product_id"] = productId + 1; break;
            case "item-id-null": item["product_id"] = null; break;
            case "item-id-zero": item["product_id"] = 0; break;
            case "item-id-negative": item["product_id"] = -1; break;
            case "null-item": body["recommendations"]![0] = null; break;
            case "null-recommendations": body["recommendations"] = null; break;
            case "null-name": item["name"] = null; break;
            case "null-reason": item["reason"] = null; break;
            case "null-stock": item["stock_quantity"] = null; break;
            case "negative-stock": item["stock_quantity"] = -1; break;
            case "fractional-stock": item["stock_quantity"] = 1.5; break;
            case "overflow-id": item["product_id"] = 2147483648L; break;
            case "null-score": item["similarity_score"] = null; break;
            case "negative-score": item["similarity_score"] = -0.1; break;
            case "large-score": item["similarity_score"] = 1.1; break;
            case "missing-track": body.Remove("track"); break;
            case "null-track": body["track"] = null; break;
            case "wrong-track": body["track"] = "purchase_alternative"; break;
            default: throw new ArgumentException(mutation);
        }
        await using var host = await ApiHost.StartAsync(body.ToJsonString());

        using var response = await host.Client.GetAsync($"/api/Recommendations/replacements/{productId}");

        await AssertInvalidResponse(response, field);
    }

    [Theory]
    [InlineData("null")]
    [InlineData("{broken-json")]
    public async Task Null_or_malformed_python_json_is_not_reported_as_success(string body)
    {
        await using var host = await ApiHost.StartAsync(body);

        using var response = await host.Client.GetAsync("/api/Recommendations/replacements/43");

        await AssertInvalidResponse(response);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Optional_metadata_can_be_omitted_or_explicitly_null_without_fabricated_values(bool explicitNull)
    {
        var body = Fixture("purchase_alternative");
        var item = body["recommendations"]![0]!.AsObject();
        foreach (var key in new[] { "compatibility_status", "warnings", "evidence_features" })
        {
            if (explicitNull) item[key] = null;
            else item.Remove(key);
        }
        using var handler = new PythonHandler(body.ToJsonString());
        using var client = PythonClient(handler);
        var service = new RecommendationService(client, NullLogger<RecommendationService>.Instance);

        var result = await service.GetPurchaseAlternativesAsync(body["product_id"]!.GetValue<int>());

        Assert.NotNull(result);
        Assert.Null(result.Recommendations[0].CompatibilityStatus);
        Assert.Null(result.Recommendations[0].EvidenceFeatures);
        if (explicitNull) Assert.Null(result.Recommendations[0].Warnings);
        else Assert.Empty(result.Recommendations[0].Warnings!);
    }

    [Fact]
    public async Task Explicit_numeric_zeros_are_preserved_when_valid()
    {
        var body = Fixture("purchase_alternative");
        var item = body["recommendations"]![0]!.AsObject();
        item["stock_quantity"] = 0;
        item["similarity_score"] = 0;
        item["price"] = 0;
        using var handler = new PythonHandler(body.ToJsonString());
        using var client = PythonClient(handler);
        var service = new RecommendationService(client, NullLogger<RecommendationService>.Instance);

        var result = await service.GetPurchaseAlternativesAsync(body["product_id"]!.GetValue<int>());

        Assert.NotNull(result);
        Assert.Equal(0, result.Recommendations[0].StockQuantity);
        Assert.Equal(0, result.Recommendations[0].SimilarityScore);
        Assert.Equal(0m, result.Recommendations[0].Price);
        Assert.True(result.Recommendations[0].ProductId > 0);
    }

    [Fact]
    public async Task Empty_recommendation_list_is_valid_with_real_outer_id()
    {
        var body = Fixture("direct_replacement");
        body["recommendations"] = new JsonArray();
        await using var host = await ApiHost.StartAsync(body.ToJsonString());

        using var response = await host.Client.GetAsync($"/api/Recommendations/replacements/{body["product_id"]}");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var actual = JsonNode.Parse(await response.Content.ReadAsStringAsync())!;
        Assert.Equal(body["product_id"]!.GetValue<int>(), actual["productId"]!.GetValue<int>());
        Assert.Empty(actual["recommendations"]!.AsArray());
    }

    [Fact]
    public async Task Existing_non_success_fallback_keeps_requested_id_and_track()
    {
        using var handler = new PythonHandler("unavailable", HttpStatusCode.ServiceUnavailable);
        using var client = PythonClient(handler);
        var service = new RecommendationService(client, NullLogger<RecommendationService>.Instance);

        await Assert.ThrowsAsync<RecommendationServiceUnavailableException>(
            () => service.GetDirectReplacementsAsync(43));
    }

    [Theory]
    [InlineData(HttpStatusCode.ServiceUnavailable, HttpStatusCode.ServiceUnavailable)]
    [InlineData(HttpStatusCode.GatewayTimeout, HttpStatusCode.GatewayTimeout)]
    [InlineData(HttpStatusCode.InternalServerError, HttpStatusCode.BadGateway)]
    [InlineData(HttpStatusCode.TooManyRequests, HttpStatusCode.BadGateway)]
    [InlineData(HttpStatusCode.NotFound, HttpStatusCode.NotFound)]
    public async Task Upstream_http_failures_map_to_structured_public_errors(
        HttpStatusCode pythonStatus,
        HttpStatusCode publicStatus)
    {
        await using var host = await ApiHost.StartAsync((_, _) => Task.FromResult(
            new HttpResponseMessage(pythonStatus)
            {
                Content = new StringContent("private.invalid internal secret")
            }));

        using var response = await host.Client.GetAsync("/api/Recommendations/replacements/43");
        var body = await response.Content.ReadAsStringAsync();

        Assert.Equal(publicStatus, response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
        Assert.DoesNotContain("private.invalid", body);
        Assert.DoesNotContain("internal secret", body);
    }

    [Theory]
    [InlineData("replacements")]
    [InlineData("alternatives")]
    public async Task Disconnected_dependency_returns_503_for_each_track(string route)
    {
        await using var host = await ApiHost.StartAsync((_, _) =>
            throw new HttpRequestException("Connection refused"));
        using var response = await host.Client.GetAsync($"/api/Recommendations/{route}/43");
        Assert.Equal(HttpStatusCode.ServiceUnavailable, response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
    }

    [Fact]
    public async Task Python_timeout_returns_504_problem_details()
    {
        await using var host = await ApiHost.StartAsync(
            async (_, cancellationToken) =>
            {
                await Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken);
                return new HttpResponseMessage(HttpStatusCode.OK);
            },
            TimeSpan.FromMilliseconds(80));

        using var response = await host.Client.GetAsync("/api/Recommendations/alternatives/43");
        var problem = JsonNode.Parse(await response.Content.ReadAsStringAsync())!;

        Assert.Equal(HttpStatusCode.GatewayTimeout, response.StatusCode);
        Assert.Equal(504, problem["status"]!.GetValue<int>());
        Assert.Equal("Recommendation service timed out", problem["title"]!.GetValue<string>());
    }

    [Fact]
    public async Task Caller_cancellation_is_propagated_and_not_reported_as_timeout()
    {
        using var handler = new PythonHandler(async (_, cancellationToken) =>
        {
            await Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken);
            return new HttpResponseMessage(HttpStatusCode.OK);
        });
        using var client = PythonClient(handler);
        var service = new RecommendationService(client, NullLogger<RecommendationService>.Instance);
        using var cancellation = new CancellationTokenSource(TimeSpan.FromMilliseconds(50));

        await Assert.ThrowsAnyAsync<OperationCanceledException>(
            () => service.GetPurchaseAlternativesAsync(43, cancellationToken: cancellation.Token));
        Assert.True(handler.CancellationObserved);
    }

    [Fact]
    public async Task Replacement_success_is_independent_of_alternative_failure()
    {
        var fixture = Fixture("direct_replacement");
        var pythonHandler = new PythonHandler(async (request, cancellationToken) =>
        {
            var body = JsonNode.Parse(await request.Content!.ReadAsStringAsync(cancellationToken))!;
            if (body["track"]!.GetValue<string>() == "direct_replacement")
            {
                return new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new StringContent(fixture.ToJsonString(), Encoding.UTF8, "application/json")
                };
            }

            return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable)
            {
                Content = new StringContent("Python unavailable")
            };
        });
        await using var host = await ApiHost.StartAsync(pythonHandler);
        var productId = fixture["product_id"]!.GetValue<int>();

        using var replacement = await host.Client.GetAsync($"/api/Recommendations/replacements/{productId}");
        using var alternative = await host.Client.GetAsync($"/api/Recommendations/alternatives/{productId}");

        Assert.Equal(HttpStatusCode.OK, replacement.StatusCode);
        Assert.Equal(HttpStatusCode.ServiceUnavailable, alternative.StatusCode);
    }

    [Fact]
    public async Task Invalid_product_route_and_top_k_keep_existing_validation()
    {
        await using var host = await ApiHost.StartAsync(LoadFixture("direct_replacement"));

        using var invalidId = await host.Client.GetAsync("/api/Recommendations/replacements/0");
        using var invalidTopK = await host.Client.GetAsync("/api/Recommendations/replacements/43?topK=51");

        Assert.Equal(HttpStatusCode.NotFound, invalidId.StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, invalidTopK.StatusCode);
        Assert.Null(host.Handler.Method);
    }

    private static string LoadFixture(string track) => File.ReadAllText(Path.Combine(
        AppContext.BaseDirectory, "Fixtures", track == "direct_replacement"
            ? "python-direct-replacement.json" : "python-purchase-alternative.json"));

    private static JsonObject Fixture(string track) => JsonNode.Parse(LoadFixture(track))!.AsObject();

    private static HttpClient PythonClient(PythonHandler handler, TimeSpan? timeout = null) => new(handler, disposeHandler: false)
    {
        BaseAddress = new Uri("http://python-test"),
        Timeout = timeout ?? TimeSpan.FromSeconds(5)
    };

    private static async Task AssertInvalidResponse(HttpResponseMessage response, string? field = null)
    {
        Assert.Equal(HttpStatusCode.BadGateway, response.StatusCode);
        var problem = JsonNode.Parse(await response.Content.ReadAsStringAsync())!;
        Assert.Equal(502, problem["status"]!.GetValue<int>());
        Assert.Equal("Invalid recommendation engine response", problem["title"]!.GetValue<string>());
        Assert.Equal("The recommendation service returned an invalid response.", problem["detail"]!.GetValue<string>());
        if (field is not null) Assert.DoesNotContain(field, problem["detail"]!.GetValue<string>());
    }

    private static void AssertPublicResponse(JsonObject expected, JsonObject actual)
    {
        Assert.Equal(expected["product_id"]!.GetValue<int>(), actual["productId"]!.GetValue<int>());
        Assert.False(actual.ContainsKey("product_id"));
        Assert.Equal(expected["track"]!.GetValue<string>(), actual["track"]!.GetValue<string>());
        var items = actual["recommendations"]!.AsArray();
        Assert.Equal(expected["recommendations"]!.AsArray().Count, items.Count);
        var fieldNames = new Dictionary<string, string>
        {
            ["product_id"] = "productId", ["name"] = "name", ["price"] = "price",
            ["stock_quantity"] = "stockQuantity", ["similarity_score"] = "similarityScore",
            ["reason"] = "reason", ["compatibility_status"] = "compatibilityStatus",
            ["warnings"] = "warnings", ["evidence_features"] = "evidenceFeatures"
        };
        for (var i = 0; i < items.Count; i++)
        {
            foreach (var (pythonName, publicName) in fieldNames)
                Assert.True(JsonNode.DeepEquals(expected["recommendations"]![i]![pythonName], items[i]![publicName]), publicName);
            Assert.False(items[i]!.AsObject().ContainsKey("product_id"));
        }
    }

    private sealed class PythonHandler : HttpMessageHandler
    {
        private readonly Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> _respond;

        public PythonHandler(string json, HttpStatusCode status = HttpStatusCode.OK)
            : this((_, _) => Task.FromResult(new HttpResponseMessage(status)
            {
                Content = new StringContent(json, Encoding.UTF8, "application/json")
            }))
        {
        }

        public PythonHandler(Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> respond)
        {
            _respond = respond;
        }

        public HttpMethod? Method { get; private set; }
        public string? Path { get; private set; }
        public string? RequestBody { get; private set; }
        public bool CancellationObserved { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            Method = request.Method;
            Path = request.RequestUri!.AbsolutePath;
            RequestBody = await request.Content!.ReadAsStringAsync(cancellationToken);
            using var registration = cancellationToken.Register(() => CancellationObserved = true);
            return await _respond(request, cancellationToken);
        }
    }

    private sealed class ApiHost(WebApplication app, HttpClient pythonClient, PythonHandler handler) : IAsyncDisposable
    {
        public HttpClient Client { get; } = app.GetTestClient();
        public PythonHandler Handler { get; } = handler;

        public static async Task<ApiHost> StartAsync(string pythonJson)
        {
            var handler = new PythonHandler(pythonJson);
            return await StartAsync(handler);
        }

        public static Task<ApiHost> StartAsync(
            Func<HttpRequestMessage, CancellationToken, Task<HttpResponseMessage>> responder,
            TimeSpan? timeout = null) => StartAsync(new PythonHandler(responder), timeout);

        public static async Task<ApiHost> StartAsync(PythonHandler handler, TimeSpan? timeout = null)
        {
            var pythonClient = PythonClient(handler, timeout);
            var builder = WebApplication.CreateBuilder();
            builder.WebHost.UseTestServer();
            builder.Services.AddControllers().AddApplicationPart(typeof(RecommendationsController).Assembly);
            builder.Services.AddSingleton<IRecommendationService>(new RecommendationService(
                pythonClient, NullLogger<RecommendationService>.Instance));
            var app = builder.Build();
            app.MapControllers();
            await app.StartAsync();
            return new ApiHost(app, pythonClient, handler);
        }

        public async ValueTask DisposeAsync()
        {
            Client.Dispose();
            await app.DisposeAsync();
            pythonClient.Dispose();
            Handler.Dispose();
        }
    }
}
