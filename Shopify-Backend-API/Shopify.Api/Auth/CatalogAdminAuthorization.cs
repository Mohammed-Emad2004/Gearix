using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Shopify.Infrastructure.Identity;

namespace Shopify.Api.Auth
{
    public sealed class CatalogAdminRequirement : IAuthorizationRequirement { }

    public sealed class CatalogAdminAuthorizationHandler : AuthorizationHandler<CatalogAdminRequirement>
    {
        private readonly UserManager<ApplicationUser> _userManager;

        public CatalogAdminAuthorizationHandler(UserManager<ApplicationUser> userManager) => _userManager = userManager;

        protected override async Task HandleRequirementAsync(
            AuthorizationHandlerContext context,
            CatalogAdminRequirement requirement)
        {
            var userId = context.User.FindFirstValue(ClaimTypes.NameIdentifier);
            if (string.IsNullOrWhiteSpace(userId))
                return;

            var user = await _userManager.FindByIdAsync(userId);
            if (user is not null && await _userManager.IsInRoleAsync(user, "Admin"))
                context.Succeed(requirement);
        }
    }
}
