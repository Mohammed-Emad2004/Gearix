using System;

namespace Shopify.Application.Services
{
    /// <summary>A successful upstream HTTP response violated the recommendation contract.</summary>
    public sealed class RecommendationResponseException : Exception
    {
        public RecommendationResponseException(string message, Exception innerException)
            : base(message, innerException)
        {
        }
    }
}
