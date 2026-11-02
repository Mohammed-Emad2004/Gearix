using System.Threading.Tasks;
using Shopify.Application.DTO.Recommendation;

namespace Shopify.Application.Services
{
    public interface IRecommendationService
    {
        Task<RecommendationResponseDTO?> GetRecommendationsAsync(int productId, string track, int topK = 5, bool excludeOutOfStock = false);

        Task<RecommendationResponseDTO?> GetDirectReplacementsAsync(int productId, int topK = 5, bool excludeOutOfStock = false);

        Task<RecommendationResponseDTO?> GetPurchaseAlternativesAsync(int productId, int topK = 5, bool excludeOutOfStock = false);
    }
}

