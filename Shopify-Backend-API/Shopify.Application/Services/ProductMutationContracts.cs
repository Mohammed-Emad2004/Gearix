namespace Shopify.Application.DTO
{
    public enum StockMutationResult
    {
        Updated,
        ProductNotFound,
        InsufficientStock,
        QuantityOverflow,
        InvalidQuantity
    }

    public sealed record ProductCreateResult(int ProductId, int AvailableQuantity);

    public sealed class ProductHistoryConflictException : Exception
    {
        public ProductHistoryConflictException() : base("The product is referenced by order history.") { }
    }
}
