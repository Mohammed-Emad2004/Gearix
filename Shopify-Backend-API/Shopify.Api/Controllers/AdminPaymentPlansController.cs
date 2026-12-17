using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using System.Security.Claims;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[ApiController]
[Route("api/admin")]
public sealed class AdminPaymentPlansController(IOrderCheckoutService checkout,
    IPaymentNotificationRepository notifications, MultiPaymentOptions multiPayment,
    PaymentNotificationOptions notificationOptions,
    ILogger<AdminPaymentPlansController> logger)
    : ControllerBase
{
    [HttpGet("payment-plans")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> Get([FromQuery] int limit = 50, CancellationToken cancellationToken = default)
    {
        if (!multiPayment.Enabled) return StatusCode(StatusCodes.Status503ServiceUnavailable,
            new { code = "multi_payment_unavailable" });
        return await ExecuteSafely(async () => Ok(await checkout.GetAdminPaymentPlansAsync(limit, cancellationToken)));
    }

    [HttpPost("orders/{orderId:int:min(1)}/payment-plan/cancel")]
    [Authorize(Policy = "FinancialRefund")]
    public async Task<IActionResult> Cancel(int orderId, [FromBody] CancelPaymentPlanRequest request,
        CancellationToken cancellationToken) =>
        !multiPayment.Enabled
            ? StatusCode(StatusCodes.Status503ServiceUnavailable, new { code = "multi_payment_unavailable" })
            : await ExecuteSafely(async () =>
        {
            var result = await checkout.CancelPaymentPlanAsync(orderId, request.Reason, DateTime.UtcNow, cancellationToken);
            return result is null ? NotFound() : Ok(result);
        });

    [HttpGet("payment-plans/{paymentPlanId:guid}/notifications")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> Notifications(Guid paymentPlanId, [FromQuery] int limit = 50,
        CancellationToken cancellationToken = default)
    {
        if (!NotificationsEnabled()) return StatusCode(StatusCodes.Status503ServiceUnavailable,
            new { code = "payment_notifications_unavailable" });
        if (limit is < 1 or > 100) return BadRequest(new { code = "notification_limit_invalid" });
        return await ExecuteSafely(async () => Ok(await notifications.GetForPlanAsync(paymentPlanId, limit, cancellationToken)));
    }

    [HttpPost("payment-notifications/{notificationId:guid}/resend")]
    [Authorize(Policy = "FinancialRefund")]
    public async Task<IActionResult> ResendNotification(Guid notificationId, CancellationToken cancellationToken)
    {
        if (!NotificationsEnabled()) return StatusCode(StatusCodes.Status503ServiceUnavailable,
            new { code = "payment_notifications_unavailable" });
        var actor = User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(actor)) return Unauthorized();
        return await ExecuteSafely(async () =>
            await notifications.EnqueueAdminResendAsync(notificationId, actor, DateTime.UtcNow, cancellationToken)
                ? Accepted(new { code = "payment_notification_queued" })
                : NotFound());
    }

    private bool NotificationsEnabled() => notificationOptions.Enabled && multiPayment.Enabled &&
        multiPayment.SnplEnabled && multiPayment.NotificationsEnabled;

    private async Task<IActionResult> ExecuteSafely(Func<Task<IActionResult>> action)
    {
        try { return await action(); }
        catch (OrderCheckoutException exception)
        {
            var result = Problem(statusCode: (int)exception.StatusCode, title: exception.Message);
            if (result.Value is ProblemDetails details) details.Extensions["code"] = exception.Code;
            return result;
        }
        catch (Exception exception) when (exception is not OperationCanceledException)
        {
            logger.LogError(exception, "Admin payment-plan operation failed; trace {TraceId}.", HttpContext.TraceIdentifier);
            return Problem(statusCode: StatusCodes.Status500InternalServerError,
                title: "Payment-plan operation could not be completed.");
        }
    }
}

public sealed record CancelPaymentPlanRequest(string Reason);
