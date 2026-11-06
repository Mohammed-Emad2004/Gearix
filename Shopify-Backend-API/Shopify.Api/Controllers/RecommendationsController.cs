using System;
using System.Threading;
using System.Threading.Tasks;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Shopify.Application.DTO.Recommendation;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class RecommendationsController : ControllerBase
    {
        private readonly IRecommendationService _recommendationService;

        public RecommendationsController(IRecommendationService recommendationService)
        {
            _recommendationService = recommendationService;
        }

        /// <summary>
        /// Retrieve in-place Direct Replacement (Track A) recommendations with hard compatibility filtering.
        /// </summary>
        [HttpGet("replacements/{productId:int:min(1)}")]
        [ProducesResponseType(typeof(RecommendationResponseDTO), StatusCodes.Status200OK)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status404NotFound)]
        [ProducesResponseType(StatusCodes.Status400BadRequest)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status502BadGateway)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status503ServiceUnavailable)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status504GatewayTimeout)]
        public async Task<IActionResult> GetDirectReplacements(
            int productId,
            [FromQuery] int topK = 5,
            [FromQuery] bool excludeOutOfStock = false)
        {
            if (topK < 1 || topK > 50)
            {
                return BadRequest("topK must be between 1 and 50.");
            }

            return await RecommendationResultAsync(cancellationToken =>
                _recommendationService.GetDirectReplacementsAsync(
                    productId,
                    topK,
                    excludeOutOfStock,
                    cancellationToken));
        }

        /// <summary>
        /// Retrieve Purchase Alternative (Track B) recommendations for the same hardware role.
        /// </summary>
        [HttpGet("alternatives/{productId:int:min(1)}")]
        [ProducesResponseType(typeof(RecommendationResponseDTO), StatusCodes.Status200OK)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status404NotFound)]
        [ProducesResponseType(StatusCodes.Status400BadRequest)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status502BadGateway)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status503ServiceUnavailable)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status504GatewayTimeout)]
        public async Task<IActionResult> GetPurchaseAlternatives(
            int productId,
            [FromQuery] int topK = 5,
            [FromQuery] bool excludeOutOfStock = false)
        {
            if (topK < 1 || topK > 50)
            {
                return BadRequest("topK must be between 1 and 50.");
            }

            return await RecommendationResultAsync(cancellationToken =>
                _recommendationService.GetPurchaseAlternativesAsync(
                    productId,
                    topK,
                    excludeOutOfStock,
                    cancellationToken));
        }

        /// <summary>
        /// General recommendation endpoint supporting either direct_replacement or purchase_alternative track.
        /// </summary>
        [HttpPost("similar")]
        [ProducesResponseType(typeof(RecommendationResponseDTO), StatusCodes.Status200OK)]
        [ProducesResponseType(StatusCodes.Status400BadRequest)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status502BadGateway)]
        public async Task<IActionResult> GetSimilarRecommendations([FromBody] RecommendationRequestDTO request)
        {
            if (request.ProductId < 1)
            {
                return BadRequest("ProductId must be at least 1.");
            }

            if (request.TopK < 1 || request.TopK > 50)
            {
                return BadRequest("TopK must be between 1 and 50.");
            }

            return await RecommendationResultAsync(cancellationToken =>
                _recommendationService.GetRecommendationsAsync(
                    request.ProductId,
                    request.Track,
                    request.TopK,
                    request.ExcludeOutOfStock,
                    cancellationToken));
        }

        private async Task<IActionResult> RecommendationResultAsync(
            Func<CancellationToken, Task<RecommendationResponseDTO?>> getResult)
        {
            try
            {
                return Ok(await getResult(HttpContext.RequestAborted));
            }
            catch (RecommendationProductNotFoundException)
            {
                return Problem(
                    statusCode: StatusCodes.Status404NotFound,
                    title: "Product not found",
                    detail: "The requested product was not found in the recommendation catalog.");
            }
            catch (RecommendationServiceUnavailableException)
            {
                return Problem(
                    statusCode: StatusCodes.Status503ServiceUnavailable,
                    title: "Recommendation service unavailable",
                    detail: "Recommendations are temporarily unavailable. Please retry shortly.");
            }
            catch (RecommendationServiceTimeoutException)
            {
                return Problem(
                    statusCode: StatusCodes.Status504GatewayTimeout,
                    title: "Recommendation service timed out",
                    detail: "The recommendation service did not respond in time. Please retry.");
            }
            catch (RecommendationResponseException)
            {
                return Problem(
                    statusCode: StatusCodes.Status502BadGateway,
                    title: "Invalid recommendation engine response",
                    detail: "The recommendation service returned an invalid response.");
            }
            catch (RecommendationUpstreamException)
            {
                return Problem(
                    statusCode: StatusCodes.Status502BadGateway,
                    title: "Recommendation service error",
                    detail: "The recommendation service returned an unexpected response.");
            }
        }
    }
}

