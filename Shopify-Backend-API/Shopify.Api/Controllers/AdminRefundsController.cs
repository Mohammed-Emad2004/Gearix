using System.Net;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[ApiController]
[Authorize]
[Route("api/admin/orders/{orderId:int:min(1)}/refunds")]
public sealed class AdminRefundsController(IRefundService refunds, IAuthorizationService authorization) : ControllerBase
{
    public sealed record CreateRefundBody(Guid OriginalTransactionId, long AmountMinor, string ReasonCategory, string ReasonDetail);
    public sealed record ResolveRefundBody(string Action, string ReviewNote);

    [HttpGet("/api/admin/orders")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> AdminOrders([FromQuery] int page = 1, [FromQuery] int pageSize = 25,
        [FromQuery] string? paymentStatus = null, [FromQuery] string? refundStatus = null,
        [FromQuery] int? orderId = null, [FromQuery] string? customer = null,
        [FromQuery] DateTime? dateFrom = null, [FromQuery] DateTime? dateTo = null,
        [FromQuery] string? fulfillmentStatus = null, [FromQuery] string? paymentProvider = null,
        CancellationToken ct = default)
    {
        if (page < 1 || pageSize is < 1 or > 100) return BadRequest(new { code = "orders_paging_invalid" });
        if (orderId is <= 0) return BadRequest(new { code = "orders_filter_invalid" });
        if (paymentStatus is not (null or "All" or "Unpaid" or "PartiallyPaid" or "Paid" or "PartiallyRefunded" or "Refunded" or "RequiresReview"))
            return BadRequest(new { code = "payment_status_filter_invalid" });
        if (refundStatus is not (null or "All" or "Reserved" or "Dispatching" or "Pending" or "Unknown" or "Succeeded" or "Failed" or "Canceled" or "NeedsReview"))
            return BadRequest(new { code = "refund_status_filter_invalid" });
        if (fulfillmentStatus is not (null or "All" or "PendingPayment" or "Confirmed" or "Processing" or "Shipped" or "Delivered" or "Cancelled" or "Expired"))
            return BadRequest(new { code = "fulfillment_status_filter_invalid" });
        if (paymentProvider is not (null or "All" or "Stripe" or "Mock"))
            return BadRequest(new { code = "payment_provider_filter_invalid" });
        var result = await refunds.GetAdminOrdersAsync(
            new AdminOrdersQuery(page, pageSize, paymentStatus, refundStatus, orderId, customer,
                dateFrom?.ToUniversalTime(), dateTo?.ToUniversalTime(), fulfillmentStatus, paymentProvider),
            ct);
        var canWrite = (await authorization.AuthorizeAsync(User, policyName: "FinancialRefund")).Succeeded;
        return Ok(result with { CanWrite = canWrite });
    }

    [HttpGet("/api/admin/orders/{orderId:int:min(1)}/refund-charges")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> Charges(int orderId, CancellationToken ct)
    {
        try { return Ok(await refunds.GetRefundChargesAsync(orderId, ct)); }
        catch (KeyNotFoundException) { return NotFound(); }
    }

    [HttpGet("/api/admin/orders/{orderId:int:min(1)}/external-refunds")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> ExternalRefunds(int orderId, CancellationToken ct)
    {
        try { return Ok(await refunds.GetExternalRefundsAsync(orderId, ct)); }
        catch (KeyNotFoundException) { return NotFound(); }
    }

    [HttpGet("/api/admin/orders/{orderId:int:min(1)}/refund-capacity")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> Capacity(int orderId, [FromQuery] Guid originalTransactionId, CancellationToken ct)
    {
        try
        {
            return Ok(await refunds.GetCapacityAsync(orderId, originalTransactionId, ct));
        }
        catch (KeyNotFoundException) { return NotFound(); }
        catch (RefundServiceException ex) { return Problem(statusCode: (int)ex.StatusCode, title: ex.Code, extensions: new Dictionary<string, object?> { ["code"] = ex.Code }); }
        catch (InvalidOperationException) { return Conflict(new { code = "refund_evidence_conflict" }); }
    }

    [HttpPost]
    [Authorize(Policy = "FinancialRefund")]
    public async Task<IActionResult> Create(int orderId, [FromBody] CreateRefundBody body, CancellationToken ct)
    {
        var key = Request.Headers["Idempotency-Key"].ToString();
        if (string.IsNullOrWhiteSpace(key)) return BadRequest(new { code = "refund_idempotency_key_required" });
        var actor = User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(actor)) return Unauthorized();
        try
        {
            var result = await refunds.RequestAsync(new(orderId, body.OriginalTransactionId, body.AmountMinor,
                body.ReasonCategory, body.ReasonDetail, key), actor, ct);
            return Accepted(result);
        }
        catch (RefundServiceException ex) { return Problem(statusCode: (int)ex.StatusCode, title: ex.Code, extensions: new Dictionary<string, object?> { ["code"] = ex.Code }); }
        catch (KeyNotFoundException) { return NotFound(); }
        catch (InvalidOperationException) { return Conflict(new { code = "refund_request_conflict" }); }
    }

    [HttpPost("{refundRequestId:guid}/approve-and-dispatch")]
    [Authorize(Policy = "FinancialRefund")]
    public async Task<IActionResult> ApproveAndDispatch(int orderId, Guid refundRequestId, CancellationToken ct)
    {
        var actor = User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(actor)) return Unauthorized();
        var detail = await refunds.GetRequestDetailAsync(orderId, refundRequestId, ct);
        if (detail is null) return NotFound();
        try
        {
            var result = await refunds.ApproveAndDispatchAsync(refundRequestId, actor, ct);
            return result.Status == "Succeeded" ? Ok(result) : Accepted(result);
        }
        catch (RefundServiceException ex) { return Problem(statusCode: (int)ex.StatusCode, title: ex.Code, extensions: new Dictionary<string, object?> { ["code"] = ex.Code }); }
        catch (InvalidOperationException) { return Conflict(new { code = "refund_approval_conflict" }); }
    }

    [HttpGet]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> List(int orderId, CancellationToken ct)
    {
        try { return Ok(await refunds.GetOrderRequestsAsync(orderId, ct)); }
        catch (KeyNotFoundException) { return NotFound(); }
    }

    [HttpGet("{refundRequestId:guid}")]
    [Authorize(Policy = "FinancialRefundRead")]
    public async Task<IActionResult> Get(int orderId, Guid refundRequestId, CancellationToken ct)
    {
        var result = await refunds.GetRequestDetailAsync(orderId, refundRequestId, ct);
        return result is null ? NotFound() : Ok(result);
    }

    [HttpPost("{refundRequestId:guid}/reconcile")]
    [Authorize(Policy = "FinancialRefund")]
    [RequestSizeLimit(1024)]
    [EnableRateLimiting("payment-reconcile")]
    public async Task<IActionResult> Reconcile(int orderId, Guid refundRequestId, CancellationToken ct)
    {
        if (await refunds.GetRequestDetailAsync(orderId, refundRequestId, ct) is null) return NotFound();
        try { return Ok(await refunds.ReconcileAsync(refundRequestId, ct)); }
        catch (RefundServiceException ex) { return Problem(statusCode: (int)ex.StatusCode, title: ex.Code, extensions: new Dictionary<string, object?> { ["code"] = ex.Code }); }
        catch (InvalidOperationException) { return Conflict(new { code = "refund_reconciliation_conflict" }); }
    }

    [HttpPost("{refundRequestId:guid}/resolve-review")]
    [Authorize(Policy = "FinancialRefund")]
    public async Task<IActionResult> ResolveReview(int orderId, Guid refundRequestId, ResolveRefundBody body, CancellationToken ct)
    {
        var actor = User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(actor)) return Unauthorized();
        if (await refunds.GetRequestDetailAsync(orderId, refundRequestId, ct) is null) return NotFound();
        try { return Ok(await refunds.ResolveReviewAsync(refundRequestId, actor, body.Action, body.ReviewNote, ct)); }
        catch (RefundServiceException ex) { return Problem(statusCode: (int)ex.StatusCode, title: ex.Code, extensions: new Dictionary<string, object?> { ["code"] = ex.Code }); }
        catch (InvalidOperationException) { return Conflict(new { code = "refund_review_conflict" }); }
    }
}
