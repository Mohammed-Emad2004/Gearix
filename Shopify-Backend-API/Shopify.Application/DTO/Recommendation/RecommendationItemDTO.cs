using System.Collections.Generic;
using System.Text.Json.Serialization;

namespace Shopify.Application.DTO.Recommendation
{
    public class RecommendationItemDTO
    {
        [JsonRequired]
        public int ProductId { get; set; }
        [JsonRequired]
        public string Name { get; set; } = string.Empty;
        [JsonRequired]
        public decimal Price { get; set; }
        [JsonRequired]
        public int StockQuantity { get; set; }
        [JsonRequired]
        public double SimilarityScore { get; set; }
        [JsonRequired]
        public string Reason { get; set; } = string.Empty;
        public string? CompatibilityStatus { get; set; }
        public List<string>? Warnings { get; set; } = new();
        public Dictionary<string, object>? EvidenceFeatures { get; set; }
    }
}

