using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Shopify.Application.Services;

namespace Shopify.Api.Controllers;

[ApiController]
[Authorize(Policy = "FinancialRefundRead")]
[Route("api/admin")]
public sealed class AdminDashboardController(
    IAdminDashboardService dashboard,
    IAuthorizationService authorization) : ControllerBase
{
    [HttpGet("dashboard/overview")]
    public async Task<IActionResult> Overview(CancellationToken ct) =>
        Ok(await dashboard.GetOverviewAsync(ct));

    [HttpGet("orders/{orderId:int:min(1)}")]
    public async Task<IActionResult> OrderDetail(int orderId, CancellationToken ct)
    {
        var canWrite = (await authorization.AuthorizeAsync(User, policyName: "FinancialRefund")).Succeeded;
        var detail = await dashboard.GetOrderDetailAsync(orderId, canWrite, ct);
        return detail is null ? NotFound() : Ok(detail);
    }

    [HttpGet("permissions")]
    public async Task<IActionResult> Permissions(CancellationToken ct)
    {
        var actor = User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(actor)) return Unauthorized();
        return Ok(await dashboard.GetPermissionsAsync(actor, ct));
    }

    [HttpGet("audit")]
    public async Task<IActionResult> Audit([FromQuery] int page = 1, [FromQuery] int pageSize = 25, CancellationToken ct = default)
    {
        if (page < 1 || pageSize is < 1 or > 100) return BadRequest(new { code = "audit_paging_invalid" });
        return Ok(await dashboard.GetAuditEventsAsync(page, pageSize, ct));
    }
}
