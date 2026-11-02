namespace Shopify.Application.DTO.Recommendation
{
    public class RecommendationRequestDTO
    {
        public int ProductId { get; set; }
        public string Track { get; set; } = "purchase_alternative";
        public int TopK { get; set; } = 5;
        public bool ExcludeOutOfStock { get; set; } = false;
    }
}

