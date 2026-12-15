using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Shopify.Application.Services;
using Shopify.Infrastructure.Identity;

namespace Shopify.Api.Auth;

public sealed class FinancialRefundRequirement : IAuthorizationRequirement;
public sealed class FinancialRefundReadRequirement : IAuthorizationRequirement;

public sealed class FinancialRefundAuthorizationHandler(UserManager<ApplicationUser> users)
    : AuthorizationHandler<FinancialRefundRequirement>
{
    protected override async Task HandleRequirementAsync(AuthorizationHandlerContext context, FinancialRefundRequirement requirement)
    {
        var id = context.User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(id)) return;
        var user = await users.FindByIdAsync(id);
        if (user is null || await users.IsLockedOutAsync(user)) return;
        if (await users.IsInRoleAsync(user, "FinancialRefundAdmin")) context.Succeed(requirement);
    }
}

public sealed class FinancialRefundReadAuthorizationHandler(UserManager<ApplicationUser> users)
    : AuthorizationHandler<FinancialRefundReadRequirement>
{
    protected override async Task HandleRequirementAsync(AuthorizationHandlerContext context, FinancialRefundReadRequirement requirement)
    {
        var id = context.User.FindFirstValue(ClaimTypes.NameIdentifier);
        if (string.IsNullOrWhiteSpace(id)) return;
        var user = await users.FindByIdAsync(id);
        if (user is null || await users.IsLockedOutAsync(user)) return;
        if (await users.IsInRoleAsync(user, "FinancialRefundAdmin") || await users.IsInRoleAsync(user, "FinancialAudit"))
            context.Succeed(requirement);
    }
}
