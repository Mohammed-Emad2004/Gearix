using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[ApiController]
[Route("api/orders/{orderId:int}")]
[Authorize]
public sealed class PaymentsController(IPaymentService payments, ILogger<PaymentsController> logger) : ControllerBase
{
    [HttpPost("installments/{installmentId:guid}/payment-attempts")]
    [RequestSizeLimit(4096)]
    public async Task<IActionResult> CreateInstallmentAttempt(int orderId, Guid installmentId,
        [FromHeader(Name = "Idempotency-Key")] string? key, CancellationToken cancellationToken) =>
        await ExecuteAsync(async () => Ok(await payments.CreateInstallmentPaymentAttemptAsync(
            UserId(), orderId, installmentId, key ?? string.Empty, cancellationToken)));

    [HttpPost("payment-attempts")]
    [RequestSizeLimit(4096)]
    public async Task<IActionResult> CreateAttempt(int orderId, CancellationToken cancellationToken)
    {
        var key = Request.Headers["Idempotency-Key"].ToString();
        return await ExecuteAsync(async () => Ok(await payments.CreateFullPaymentAttemptAsync(UserId(), orderId, key, cancellationToken)));
    }

    [HttpGet("payment-attempts/{attemptId:guid}")]
    public async Task<IActionResult> GetAttempt(int orderId, Guid attemptId, CancellationToken cancellationToken) =>
        await ExecuteAsync(async () =>
        {
            var result = await payments.GetAttemptAsync(UserId(), orderId, attemptId, cancellationToken);
            return result is null ? NotFound() : Ok(result);
        });

    [HttpGet("payments")]
    public async Task<IActionResult> GetHistory(int orderId, CancellationToken cancellationToken) =>
        await ExecuteAsync(async () =>
        {
            var result = await payments.GetHistoryAsync(UserId(), orderId, cancellationToken);
            return result is null ? NotFound() : Ok(result);
        });

    [HttpPost("payment-attempts/{attemptId:guid}/reconcile")]
    [RequestSizeLimit(1024)]
    [EnableRateLimiting("payment-reconcile")]
    public async Task<IActionResult> Reconcile(int orderId, Guid attemptId, CancellationToken cancellationToken) =>
        await ExecuteAsync(async () => Ok(await payments.ReconcileAsync(UserId(), orderId, attemptId, cancellationToken)));

    private string UserId() => User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.FindFirstValue("sub") ??
        throw new PaymentServiceException(System.Net.HttpStatusCode.Unauthorized, "Authentication is required.");

    private async Task<IActionResult> ExecuteAsync(Func<Task<IActionResult>> action)
    {
        try { return await action(); }
        catch (PaymentServiceException exception) { return ToProblem(exception); }
        catch (Exception)
        {
            logger.LogWarning("Payment request failed; correlation {TraceId}.", HttpContext.TraceIdentifier);
            return Problem(statusCode: 502, title: "Payment status could not be verified. Retry by checking payment history.");
        }
    }

    private ObjectResult ToProblem(PaymentServiceException exception)
    {
        var result = Problem(statusCode: (int)exception.StatusCode, title: exception.Message);
        if (result.Value is ProblemDetails details) details.Extensions["code"] = exception.Code;
        return result;
    }
}

[ApiController]
[Route("api/webhooks/stripe")]
[AllowAnonymous]
public sealed class StripeWebhookController(IPaymentService payments, PaymentLifecycleMetrics metrics,
    ILogger<StripeWebhookController> logger) : ControllerBase
{
    [HttpPost]
    [RequestSizeLimit(131072)]
    public async Task<IActionResult> Receive(CancellationToken cancellationToken)
    {
        if (!Request.Headers.TryGetValue("Stripe-Signature", out var signatures) ||
            Request.ContentLength is > 131072)
            return BadRequest();
        string body;
        try
        {
            using var buffer = new MemoryStream();
            var chunk = new byte[8192];
            while (true)
            {
                var read = await Request.Body.ReadAsync(chunk.AsMemory(), cancellationToken);
                if (read == 0) break;
                if (buffer.Length + read > 131072) return BadRequest();
                await buffer.WriteAsync(chunk.AsMemory(0, read), cancellationToken);
            }
            body = new UTF8Encoding(false, true).GetString(buffer.GetBuffer(), 0, checked((int)buffer.Length));
        }
        catch (DecoderFallbackException) { return BadRequest(); }
        try
        {
            await payments.ProcessWebhookAsync(body, signatures.ToString(), cancellationToken);
            return Ok();
        }
        catch (PaymentServiceException exception)
        {
            return Problem(statusCode: (int)exception.StatusCode, title: exception.Message);
        }
        catch (Exception)
        {
            metrics.WebhookPersistenceFailure();
            logger.LogWarning("Stripe webhook processing failed; correlation {TraceId}.", HttpContext.TraceIdentifier);
            return StatusCode(500);
        }
    }
}
