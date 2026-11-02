using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace Shopify.Application.DTO.Recommendation
{
    public class RecommendationResponseDTO
    {
        [JsonRequired]
        public int ProductId { get; set; }
        public string? Track { get; set; } = string.Empty;
        [JsonRequired]
        public List<RecommendationItemDTO> Recommendations { get; set; } = new();
    }
}

