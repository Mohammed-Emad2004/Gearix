using System;
using System.Net;

namespace Shopify.Application.Services
{
    public sealed class RecommendationServiceUnavailableException : Exception
    {
        public RecommendationServiceUnavailableException(Exception? innerException = null)
            : base("The recommendation service is unavailable.", innerException)
        {
        }
    }

    public sealed class RecommendationServiceTimeoutException : Exception
    {
        public RecommendationServiceTimeoutException(Exception? innerException = null)
            : base("The recommendation service timed out.", innerException)
        {
        }
    }

    public sealed class RecommendationProductNotFoundException : Exception
    {
        public RecommendationProductNotFoundException()
            : base("The recommendation source product was not found.")
        {
        }
    }

    public sealed class RecommendationUpstreamException : Exception
    {
        public RecommendationUpstreamException(HttpStatusCode statusCode)
            : base($"The recommendation service returned HTTP {(int)statusCode}.")
        {
            StatusCode = statusCode;
        }

        public RecommendationUpstreamException(Exception innerException)
            : base("The recommendation service returned an unexpected response.", innerException)
        {
        }

        public HttpStatusCode? StatusCode { get; }
    }
}
