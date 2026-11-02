using System;
using System.Net.Http;
using System.Net.Http.Json;
using System.Text.Json;
using System.Threading.Tasks;
using Microsoft.Extensions.Logging;
using Shopify.Application.DTO.Recommendation;
using Shopify.Application.Services;

namespace Shopify.Infrastructure.Services
{
    public class RecommendationService : IRecommendationService
    {
        private readonly HttpClient _httpClient;
        private readonly ILogger<RecommendationService> _logger;
        private static readonly JsonSerializerOptions _jsonOptions = new()
        {
            // Python's Pydantic models emit snake_case. Keep this policy local so
            // the public ASP.NET response continues to use camelCase.
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
            PropertyNameCaseInsensitive = true
        };

        public RecommendationService(HttpClient httpClient, ILogger<RecommendationService> logger)
        {
            _httpClient = httpClient;
            _logger = logger;
        }

        public async Task<RecommendationResponseDTO?> GetRecommendationsAsync(int productId, string track, int topK = 5, bool excludeOutOfStock = false)
        {
            try
            {
                var payload = new
                {
                    product_id = productId,
                    track = track,
                    top_k = topK,
                    exclude_out_of_stock = excludeOutOfStock
                };

                using var response = await _httpClient.PostAsJsonAsync("/recommendations/similar", payload);

                if (!response.IsSuccessStatusCode)
                {
                    var errorContent = await response.Content.ReadAsStringAsync();
                    _logger.LogWarning("Recommendation engine returned {StatusCode}: {ErrorContent}", response.StatusCode, errorContent);
                    return new RecommendationResponseDTO
                    {
                        ProductId = productId,
                        Track = track
                    };
                }

                var result = await response.Content.ReadFromJsonAsync<RecommendationResponseDTO>(_jsonOptions);
                ValidateResponse(result, productId, track);
                return result;
            }
            catch (JsonException ex)
            {
                _logger.LogError(ex, "Recommendation engine returned an invalid response for product {ProductId}.", productId);
                throw new RecommendationResponseException(
                    $"Invalid recommendation engine response: {ex.Message}", ex);
            }
            catch (HttpRequestException ex)
            {
                _logger.LogWarning(ex, "Recommendation engine is unreachable. Serving empty recommendation list.");
                return new RecommendationResponseDTO
                {
                    ProductId = productId,
                    Track = track
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Unexpected error retrieving recommendations for product {ProductId}.", productId);
                return new RecommendationResponseDTO
                {
                    ProductId = productId,
                    Track = track
                };
            }
        }

        private static void ValidateResponse(RecommendationResponseDTO? result, int productId, string track)
        {
            if (result is null)
                throw new JsonException("The response must be an object, not null.");

            if (result.ProductId < 1 || result.ProductId != productId)
                throw new JsonException($"product_id must equal the requested product ID {productId}.");

            var expectedTrack = track?.Trim().ToLowerInvariant() switch
            {
                "dr" or "direct_replacement" => "direct_replacement",
                "pa" or "purchase_alternative" => "purchase_alternative",
                _ => null // Python's legacy mode intentionally omits track and compatibility metadata.
            };
            if (expectedTrack is not null && result.Track != expectedTrack)
                throw new JsonException($"track must be '{expectedTrack}' for this request.");

            if (result.Recommendations is null)
                throw new JsonException("recommendations must be an array, not null.");

            for (var index = 0; index < result.Recommendations.Count; index++)
            {
                var item = result.Recommendations[index];
                var path = $"recommendations[{index}]";
                if (item is null || item.ProductId < 1)
                    throw new JsonException($"{path}.product_id must be a positive integer.");
                if (item.Name is null || item.Reason is null)
                    throw new JsonException($"{path}.name and reason must not be null.");
                if (item.Price < 0 || item.StockQuantity < 0)
                    throw new JsonException($"{path}.price and stock_quantity must be nonnegative.");
                if (!double.IsFinite(item.SimilarityScore) || item.SimilarityScore < 0 || item.SimilarityScore > 1)
                    throw new JsonException($"{path}.similarity_score must be a finite number in [0, 1].");
            }
        }

        public Task<RecommendationResponseDTO?> GetDirectReplacementsAsync(int productId, int topK = 5, bool excludeOutOfStock = false)
        {
            return GetRecommendationsAsync(productId, "direct_replacement", topK, excludeOutOfStock);
        }

        public Task<RecommendationResponseDTO?> GetPurchaseAlternativesAsync(int productId, int topK = 5, bool excludeOutOfStock = false)
        {
            return GetRecommendationsAsync(productId, "purchase_alternative", topK, excludeOutOfStock);
        }
    }
}

