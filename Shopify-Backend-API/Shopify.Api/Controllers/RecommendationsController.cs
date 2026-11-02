using System;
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
        [ProducesResponseType(StatusCodes.Status400BadRequest)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status502BadGateway)]
        public async Task<IActionResult> GetDirectReplacements(
            int productId,
            [FromQuery] int topK = 5,
            [FromQuery] bool excludeOutOfStock = false)
        {
            if (topK < 1 || topK > 50)
            {
                return BadRequest("topK must be between 1 and 50.");
            }

            return await RecommendationResultAsync(() =>
                _recommendationService.GetDirectReplacementsAsync(productId, topK, excludeOutOfStock));
        }

        /// <summary>
        /// Retrieve Purchase Alternative (Track B) recommendations for the same hardware role.
        /// </summary>
        [HttpGet("alternatives/{productId:int:min(1)}")]
        [ProducesResponseType(typeof(RecommendationResponseDTO), StatusCodes.Status200OK)]
        [ProducesResponseType(StatusCodes.Status400BadRequest)]
        [ProducesResponseType(typeof(ProblemDetails), StatusCodes.Status502BadGateway)]
        public async Task<IActionResult> GetPurchaseAlternatives(
            int productId,
            [FromQuery] int topK = 5,
            [FromQuery] bool excludeOutOfStock = false)
        {
            if (topK < 1 || topK > 50)
            {
                return BadRequest("topK must be between 1 and 50.");
            }

            return await RecommendationResultAsync(() =>
                _recommendationService.GetPurchaseAlternativesAsync(productId, topK, excludeOutOfStock));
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

            return await RecommendationResultAsync(() => _recommendationService.GetRecommendationsAsync(
                request.ProductId,
                request.Track,
                request.TopK,
                request.ExcludeOutOfStock
            ));
        }

        private async Task<IActionResult> RecommendationResultAsync(Func<Task<RecommendationResponseDTO?>> getResult)
        {
            try
            {
                return Ok(await getResult());
            }
            catch (RecommendationResponseException ex)
            {
                return Problem(
                    statusCode: StatusCodes.Status502BadGateway,
                    title: "Invalid recommendation engine response",
                    detail: ex.Message);
            }
        }
    }
}

