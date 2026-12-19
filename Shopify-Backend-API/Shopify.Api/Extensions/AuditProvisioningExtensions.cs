using Microsoft.AspNetCore.Identity;
using Shopify.Api.Auth;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Api.Extensions;

internal static class AuditProvisioningExtensions
{
    public static async Task<bool> TryHandleAuditProvisioningAsync(this WebApplication app, string[] args)
    {
        if (args.Contains("--provision-audit-admin", StringComparer.Ordinal))
        {
            await using var scope = app.Services.CreateAsyncScope();
            var sp = scope.ServiceProvider;
            var db = sp.GetRequiredService<AppDbContext>();
            var userManager = sp.GetRequiredService<UserManager<ApplicationUser>>();
            var roleManager = sp.GetRequiredService<RoleManager<IdentityRole>>();
            var logger = sp.GetRequiredService<ILoggerFactory>().CreateLogger("AuditProvisioning");
            var auditLogPath = Path.GetFullPath(Path.Combine(app.Environment.ContentRootPath, "..", "..", "artifacts", "audit-provisioning-log.jsonl"));
            var provisioned = await AdminAuditAccountProvisioner.ProvisionAsync(
                db, userManager, roleManager, app.Environment, logger, auditLogPath);
            Console.WriteLine($"Provisioned: Email={provisioned.Email}, UserId={provisioned.UserId}, DB={provisioned.DatabaseName}, UserCreated={provisioned.UserCreated}, Roles=[{string.Join(",", provisioned.Roles)}]");
            if (provisioned.GeneratedPassword is not null)
                Console.WriteLine($"ONE_TIME_GENERATED_PASSWORD={provisioned.GeneratedPassword}");
            return true;
        }

        if (args.Contains("--reset-audit-password", StringComparer.Ordinal))
        {
            await using var scope = app.Services.CreateAsyncScope();
            var sp = scope.ServiceProvider;
            var db = sp.GetRequiredService<AppDbContext>();
            var userManager = sp.GetRequiredService<UserManager<ApplicationUser>>();
            var logger = sp.GetRequiredService<ILoggerFactory>().CreateLogger("AuditProvisioning");
            var newPassword = Environment.GetEnvironmentVariable("GEARIX_AUDIT_RESET_PASSWORD")
                ?? throw new InvalidOperationException("GEARIX_AUDIT_RESET_PASSWORD environment variable is required.");
            var auditLogPath = Path.GetFullPath(Path.Combine(app.Environment.ContentRootPath, "..", "..", "artifacts", "audit-provisioning-log.jsonl"));
            var updated = await AdminAuditAccountProvisioner.ResetPasswordAsync(
                db, userManager, app.Environment, logger, newPassword, auditLogPath);
            Console.WriteLine($"PasswordReset: Email={updated.Email}, UserId={updated.UserId}, DB={updated.DatabaseName}, Roles=[{string.Join(",", updated.Roles)}]");
            return true;
        }

        return false;
    }
}
