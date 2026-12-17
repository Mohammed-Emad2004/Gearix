using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[Route("api/orders")]
[ApiController]
[Authorize]
[RequestSizeLimit(32 * 1024)]
public sealed class OrdersController(IOrderCheckoutService checkout, ILogger<OrdersController> logger) : ControllerBase
{
    [HttpPost("snpl-preview")]
    public async Task<IActionResult> SnplPreview([FromBody] SnplPreviewRequest request, CancellationToken cancellationToken) =>
        await ExecuteSafely(async () => Ok(await checkout.PreviewSnplAsync(GetUserId(), request, cancellationToken)));

    [HttpPost("quote")]
    [ProducesResponseType<CheckoutQuoteResponse>(StatusCodes.Status200OK)]
    public async Task<IActionResult> Quote([FromBody] OrderCheckoutRequest request, CancellationToken cancellationToken)
    {
        return await ExecuteSafely(async () =>
            Ok(await checkout.CreateQuoteAsync(GetUserId(), request, cancellationToken)));
    }

    [HttpPost]
    [ProducesResponseType<OrderSummaryResponse>(StatusCodes.Status201Created)]
    public async Task<IActionResult> Create(
        [FromHeader(Name = "Idempotency-Key")] string? idempotencyKey,
        [FromBody] CreateOrderRequest request,
        CancellationToken cancellationToken)
    {
        return await ExecuteSafely(async () =>
        {
            var order = await checkout.CreateOrderAsync(GetUserId(), idempotencyKey ?? string.Empty, request, cancellationToken);
            return CreatedAtAction(nameof(GetById), new { orderId = order.OrderId }, order);
        });
    }

    [HttpGet]
    [ProducesResponseType<PagedOrdersResponse>(StatusCodes.Status200OK)]
    public async Task<IActionResult> GetMine([FromQuery] int page = 1, [FromQuery] int pageSize = 20,
        CancellationToken cancellationToken = default)
    {
        return await ExecuteSafely(async () =>
            Ok(await checkout.GetOrdersAsync(GetUserId(), page, pageSize, cancellationToken)));
    }

    [HttpGet("{orderId:int:min(1)}", Name = nameof(GetById))]
    [ProducesResponseType<OrderSummaryResponse>(StatusCodes.Status200OK)]
    public async Task<IActionResult> GetById(int orderId, CancellationToken cancellationToken)
    {
        return await ExecuteSafely(async () =>
        {
            var order = await checkout.GetOrderAsync(GetUserId(), orderId, cancellationToken);
            return order is null ? NotFound() : Ok(order);
        });
    }

    [HttpGet("{orderId:int:min(1)}/payment-plan")]
    public async Task<IActionResult> GetPaymentPlan(int orderId, CancellationToken cancellationToken) =>
        await ExecuteSafely(async () =>
        {
            var result = await checkout.GetPaymentPlanAsync(GetUserId(), orderId, cancellationToken);
            return result is null ? NotFound() : Ok(result);
        });

    [HttpPost("{orderId:int:min(1)}/cancel")]
    [ProducesResponseType<OrderSummaryResponse>(StatusCodes.Status200OK)]
    public async Task<IActionResult> Cancel(int orderId, CancellationToken cancellationToken)
    {
        return await ExecuteSafely(async () =>
            Ok(await checkout.CancelOrderAsync(GetUserId(), orderId, cancellationToken)));
    }

    private async Task<IActionResult> ExecuteSafely(Func<Task<IActionResult>> action)
    {
        try
        {
            return await action();
        }
        catch (OrderCheckoutException exception) when (exception.StatusCode == HttpStatusCode.NotFound)
        {
            return NotFound();
        }
        catch (OrderCheckoutException exception)
        {
            var result = Problem(statusCode: (int)exception.StatusCode, title: exception.Message);
            if (result.Value is ProblemDetails details) details.Extensions["code"] = exception.Code;
            return result;
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            logger.LogError(exception, "Order checkout request failed.");
            return Problem(statusCode: StatusCodes.Status500InternalServerError,
                title: "An unexpected order error occurred.");
        }
    }

    private string GetUserId() =>
        User.FindFirstValue(ClaimTypes.NameIdentifier)
        ?? throw new OrderCheckoutException(HttpStatusCode.Unauthorized, "The authenticated user identifier is missing.");
}
