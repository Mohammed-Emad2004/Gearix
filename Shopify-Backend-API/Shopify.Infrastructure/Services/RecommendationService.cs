using System;
using System.Net;
using System.Net.Http;
using System.Net.Http.Json;
using System.Text.Json;
using System.Threading;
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
            // Python emits snake_case while the public ASP.NET response remains camelCase.
            PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
            PropertyNameCaseInsensitive = true
        };

        public RecommendationService(HttpClient httpClient, ILogger<RecommendationService> logger)
        {
            _httpClient = httpClient;
            _logger = logger;
        }

        public async Task<RecommendationResponseDTO?> GetRecommendationsAsync(
            int productId,
            string track,
            int topK = 5,
            bool excludeOutOfStock = false,
            CancellationToken cancellationToken = default)
        {
            var payload = new
            {
                product_id = productId,
                track,
                top_k = topK,
                exclude_out_of_stock = excludeOutOfStock
            };

            try
            {
                using var response = await _httpClient.PostAsJsonAsync(
                    "/recommendations/similar",
                    payload,
                    cancellationToken);

                if (!response.IsSuccessStatusCode)
                {
                    ThrowForUpstreamStatus(response.StatusCode, productId, track);
                }

                RecommendationResponseDTO? result;
                try
                {
                    result = await response.Content.ReadFromJsonAsync<RecommendationResponseDTO>(
                        _jsonOptions,
                        cancellationToken);
                    ValidateResponse(result, productId, track);
                }
                catch (JsonException exception)
                {
                    _logger.LogWarning(
                        exception,
                        "Python recommendation response violated its contract for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}.",
                        EndpointForTrack(track),
                        productId,
                        track,
                        response.StatusCode);
                    throw new RecommendationResponseException(
                        "The recommendation service returned an invalid response.",
                        exception);
                }

                _logger.LogInformation(
                    "Python recommendations succeeded for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}, result count {ResultCount}.",
                    EndpointForTrack(track),
                    productId,
                    track,
                    response.StatusCode,
                    result!.Recommendations.Count);
                return result;
            }
            catch (OperationCanceledException exception) when (!cancellationToken.IsCancellationRequested)
            {
                _logger.LogWarning(
                    exception,
                    "Python recommendation request timed out for endpoint {Endpoint}, product {ProductId}, track {Track}.",
                    EndpointForTrack(track),
                    productId,
                    track);
                throw new RecommendationServiceTimeoutException(exception);
            }
            catch (OperationCanceledException)
            {
                // Preserve caller cancellation; it is not an upstream service failure.
                throw;
            }
            catch (HttpRequestException exception)
            {
                _logger.LogWarning(
                    exception,
                    "Python recommendation service could not be reached for endpoint {Endpoint}, product {ProductId}, track {Track}.",
                    EndpointForTrack(track),
                    productId,
                    track);
                throw new RecommendationServiceUnavailableException(exception);
            }
            catch (RecommendationResponseException)
            {
                throw;
            }
            catch (RecommendationServiceUnavailableException)
            {
                throw;
            }
            catch (RecommendationServiceTimeoutException)
            {
                throw;
            }
            catch (RecommendationProductNotFoundException)
            {
                throw;
            }
            catch (RecommendationUpstreamException)
            {
                throw;
            }
            catch (Exception exception)
            {
                _logger.LogError(
                    exception,
                    "Unexpected Python recommendation failure for endpoint {Endpoint}, product {ProductId}, track {Track}.",
                    EndpointForTrack(track),
                    productId,
                    track);
                throw new RecommendationUpstreamException(exception);
            }
        }

        private void ThrowForUpstreamStatus(HttpStatusCode statusCode, int productId, string track)
        {
            if (statusCode == HttpStatusCode.NotFound)
            {
                _logger.LogInformation(
                    "Python recommendation source product was not found for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}.",
                    EndpointForTrack(track),
                    productId,
                    track,
                    statusCode);
                throw new RecommendationProductNotFoundException();
            }

            if (statusCode == HttpStatusCode.ServiceUnavailable)
            {
                _logger.LogWarning(
                    "Python recommendation service is unavailable for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}.",
                    EndpointForTrack(track),
                    productId,
                    track,
                    statusCode);
                throw new RecommendationServiceUnavailableException();
            }

            if (statusCode is HttpStatusCode.RequestTimeout or HttpStatusCode.GatewayTimeout)
            {
                _logger.LogWarning(
                    "Python recommendation service timed out for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}.",
                    EndpointForTrack(track),
                    productId,
                    track,
                    statusCode);
                throw new RecommendationServiceTimeoutException();
            }

            _logger.LogWarning(
                "Python recommendation service returned an unexpected status for endpoint {Endpoint}, product {ProductId}, track {Track}, HTTP {HttpStatusCode}.",
                EndpointForTrack(track),
                productId,
                track,
                statusCode);
            throw new RecommendationUpstreamException(statusCode);
        }

        private static string EndpointForTrack(string track) => track?.Trim().ToLowerInvariant() switch
        {
            "dr" or "direct_replacement" => "GET /api/Recommendations/replacements",
            "pa" or "purchase_alternative" => "GET /api/Recommendations/alternatives",
            _ => "POST /api/Recommendations/similar"
        };

        private static void ValidateResponse(RecommendationResponseDTO? result, int productId, string track)
        {
            if (result is null)
                throw new JsonException("The response must be an object, not null.");

            if (result.ProductId < 1 || result.ProductId != productId)
                throw new JsonException("product_id must match the requested product.");

            var expectedTrack = track?.Trim().ToLowerInvariant() switch
            {
                "dr" or "direct_replacement" => "direct_replacement",
                "pa" or "purchase_alternative" => "purchase_alternative",
                _ => null // Legacy modes may omit the track metadata.
            };
            if (expectedTrack is not null && result.Track != expectedTrack)
                throw new JsonException("track does not match the requested recommendation type.");

            if (result.Recommendations is null)
                throw new JsonException("recommendations must be an array.");

            for (var index = 0; index < result.Recommendations.Count; index++)
            {
                var item = result.Recommendations[index];
                if (item is null || item.ProductId < 1)
                    throw new JsonException($"recommendations[{index}].product_id must be a positive integer.");
                if (item.Name is null || item.Reason is null)
                    throw new JsonException($"recommendations[{index}] name and reason must not be null.");
                if (item.Price < 0 || item.StockQuantity < 0)
                    throw new JsonException($"recommendations[{index}] price and stock must be nonnegative.");
                if (!double.IsFinite(item.SimilarityScore) || item.SimilarityScore < 0 || item.SimilarityScore > 1)
                    throw new JsonException($"recommendations[{index}].similarity_score is invalid.");
            }
        }

        public Task<RecommendationResponseDTO?> GetDirectReplacementsAsync(
            int productId,
            int topK = 5,
            bool excludeOutOfStock = false,
            CancellationToken cancellationToken = default) =>
            GetRecommendationsAsync(productId, "direct_replacement", topK, excludeOutOfStock, cancellationToken);

        public Task<RecommendationResponseDTO?> GetPurchaseAlternativesAsync(
            int productId,
            int topK = 5,
            bool excludeOutOfStock = false,
            CancellationToken cancellationToken = default) =>
            GetRecommendationsAsync(productId, "purchase_alternative", topK, excludeOutOfStock, cancellationToken);
    }
}
