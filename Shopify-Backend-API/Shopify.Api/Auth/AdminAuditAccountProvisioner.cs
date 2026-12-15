using System.Security.Cryptography;
using System.Text.Json;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;

namespace Shopify.Api.Auth;

public sealed record AuditProvisioningResult(
    string DatabaseName,
    string UserId,
    string Email,
    string DisplayName,
    IReadOnlyList<string> Roles,
    bool UserCreated,
    bool RoleCreated,
    bool RoleAssigned,
    string? GeneratedPassword,
    DateTime ExecutedAtUtc);

public static class AdminAuditAccountProvisioner
{
    public const string AuditEmail = "gearix.audit.admin@example.test";
    public const string AuditFirstName = "Gearix";
    public const string AuditLastName = "Audit Administrator";
    public const string AuditRole = "FinancialAudit";
    public const string WriteRole = "FinancialRefundAdmin";
    public const string RequiredDatabaseName = "GearixCheckoutIntegrationTest";

    public static async Task<AuditProvisioningResult> ProvisionAsync(
        AppDbContext db,
        UserManager<ApplicationUser> userManager,
        RoleManager<IdentityRole> roleManager,
        IHostEnvironment environment,
        ILogger logger,
        string? auditRecordPath = null,
        string expectedDatabase = RequiredDatabaseName,
        CancellationToken cancellationToken = default)
    {
        if (!environment.IsDevelopment())
        {
            throw new InvalidOperationException(
                "Audit account provisioning is restricted to the Development environment.");
        }

        if (!db.Database.IsRelational())
        {
            throw new InvalidOperationException(
                "Audit account provisioning requires a relational SQL Server connection.");
        }

        var dbName = await QueryDatabaseNameAsync(db, cancellationToken);
        if (!string.Equals(dbName, expectedDatabase, StringComparison.Ordinal))
        {
            throw new InvalidOperationException(
                $"Refusing provisioning against unexpected database '{dbName ?? "<null>"}'. Expected '{expectedDatabase}'.");
        }

        var roleCreated = false;
        if (!await roleManager.RoleExistsAsync(AuditRole))
        {
            var roleResult = await roleManager.CreateAsync(new IdentityRole(AuditRole));
            if (!roleResult.Succeeded)
            {
                throw new InvalidOperationException(
                    $"Failed to create '{AuditRole}' role: {string.Join("; ", roleResult.Errors.Select(e => e.Description))}");
            }
            roleCreated = true;
        }

        var user = await userManager.FindByEmailAsync(AuditEmail);
        var userCreated = false;
        string? generatedPassword = null;

        if (user is null)
        {
            generatedPassword = GenerateStrongPassword(28);
            user = new ApplicationUser
            {
                UserName = AuditEmail,
                Email = AuditEmail,
                EmailConfirmed = true,
                FirstName = AuditFirstName,
                LastName = AuditLastName,
                LockoutEnabled = true
            };

            var createResult = await userManager.CreateAsync(user, generatedPassword);
            if (!createResult.Succeeded)
            {
                throw new InvalidOperationException(
                    $"Failed to create audit user: {string.Join("; ", createResult.Errors.Select(e => e.Description))}");
            }
            userCreated = true;
        }
        else if (!user.EmailConfirmed)
        {
            user.EmailConfirmed = true;
            var updateResult = await userManager.UpdateAsync(user);
            if (!updateResult.Succeeded)
            {
                throw new InvalidOperationException(
                    $"Failed to confirm existing audit user email: {string.Join("; ", updateResult.Errors.Select(e => e.Description))}");
            }
        }

        if (await userManager.IsInRoleAsync(user, WriteRole))
        {
            throw new InvalidOperationException(
                $"Safety violation: '{AuditEmail}' already holds privileged role '{WriteRole}'.");
        }

        var roleAssigned = false;
        if (!await userManager.IsInRoleAsync(user, AuditRole))
        {
            var addRoleResult = await userManager.AddToRoleAsync(user, AuditRole);
            if (!addRoleResult.Succeeded)
            {
                throw new InvalidOperationException(
                    $"Failed to assign '{AuditRole}' role: {string.Join("; ", addRoleResult.Errors.Select(e => e.Description))}");
            }
            roleAssigned = true;
        }

        var roles = (await userManager.GetRolesAsync(user)).OrderBy(r => r, StringComparer.Ordinal).ToArray();
        if (roles.Length != 1 || roles[0] != AuditRole)
        {
            throw new InvalidOperationException(
                $"Audit account '{AuditEmail}' must hold exclusively role '{AuditRole}', found: [{string.Join(", ", roles)}].");
        }

        var nowUtc = DateTime.UtcNow;
        var result = new AuditProvisioningResult(
            dbName!,
            user.Id,
            AuditEmail,
            $"{user.FirstName} {user.LastName}".Trim(),
            roles,
            userCreated,
            roleCreated,
            roleAssigned,
            generatedPassword,
            nowUtc);

        logger.LogInformation(
            "Audit account provisioning completed on {DatabaseName} for {Email} (UserId={UserId}, Created={UserCreated}, RoleAssigned={RoleAssigned}).",
            result.DatabaseName,
            result.Email,
            result.UserId,
            result.UserCreated,
            result.RoleAssigned);

        if (!string.IsNullOrWhiteSpace(auditRecordPath))
        {
            var dir = Path.GetDirectoryName(auditRecordPath);
            if (!string.IsNullOrWhiteSpace(dir)) Directory.CreateDirectory(dir);
            var safeAuditLine = JsonSerializer.Serialize(new
            {
                result.ExecutedAtUtc,
                result.DatabaseName,
                Operation = "ProvisionFinancialAuditAdmin",
                result.UserId,
                result.Email,
                result.DisplayName,
                result.Roles,
                result.UserCreated,
                result.RoleCreated,
                result.RoleAssigned
            });
            await File.AppendAllTextAsync(auditRecordPath, safeAuditLine + Environment.NewLine, cancellationToken);
        }

        return result;
    }

    public static async Task<AuditProvisioningResult> ResetPasswordAsync(
        AppDbContext db,
        UserManager<ApplicationUser> userManager,
        IHostEnvironment environment,
        ILogger logger,
        string newPassword,
        string? auditRecordPath = null,
        string expectedDatabase = RequiredDatabaseName,
        CancellationToken cancellationToken = default)
    {
        if (!environment.IsDevelopment())
        {
            throw new InvalidOperationException(
                "Audit account password reset is restricted to the Development environment.");
        }
        if (string.IsNullOrWhiteSpace(newPassword))
        {
            throw new ArgumentException("A non-empty password is required.", nameof(newPassword));
        }
        if (!db.Database.IsRelational())
        {
            throw new InvalidOperationException(
                "Audit account password reset requires a relational SQL Server connection.");
        }

        var dbName = await QueryDatabaseNameAsync(db, cancellationToken);
        if (!string.Equals(dbName, expectedDatabase, StringComparison.Ordinal))
        {
            throw new InvalidOperationException(
                $"Refusing password reset against unexpected database '{dbName ?? "<null>"}'. Expected '{expectedDatabase}'.");
        }

        var user = await userManager.FindByEmailAsync(AuditEmail)
            ?? throw new InvalidOperationException($"Existing audit user '{AuditEmail}' was not found.");

        if (await userManager.IsInRoleAsync(user, WriteRole))
        {
            throw new InvalidOperationException(
                $"Safety violation: '{AuditEmail}' holds privileged role '{WriteRole}'.");
        }

        var roles = (await userManager.GetRolesAsync(user)).OrderBy(r => r, StringComparer.Ordinal).ToArray();
        if (roles.Length != 1 || roles[0] != AuditRole)
        {
            throw new InvalidOperationException(
                $"Audit account '{AuditEmail}' must hold exclusively role '{AuditRole}', found: [{string.Join(", ", roles)}].");
        }

        var token = await userManager.GeneratePasswordResetTokenAsync(user);
        var resetResult = await userManager.ResetPasswordAsync(user, token, newPassword);
        if (!resetResult.Succeeded)
        {
            throw new InvalidOperationException(
                $"Failed to reset password via UserManager: {string.Join("; ", resetResult.Errors.Select(e => e.Description))}");
        }

        if (!user.EmailConfirmed)
        {
            user.EmailConfirmed = true;
            await userManager.UpdateAsync(user);
        }

        var nowUtc = DateTime.UtcNow;
        var result = new AuditProvisioningResult(
            dbName!,
            user.Id,
            AuditEmail,
            $"{user.FirstName} {user.LastName}".Trim(),
            roles,
            UserCreated: false,
            RoleCreated: false,
            RoleAssigned: false,
            GeneratedPassword: null,
            nowUtc);

        logger.LogInformation(
            "Audit account password reset completed via UserManager on {DatabaseName} for {Email} (UserId={UserId}).",
            result.DatabaseName,
            result.Email,
            result.UserId);

        if (!string.IsNullOrWhiteSpace(auditRecordPath))
        {
            var dir = Path.GetDirectoryName(auditRecordPath);
            if (!string.IsNullOrWhiteSpace(dir)) Directory.CreateDirectory(dir);
            var safeAuditLine = JsonSerializer.Serialize(new
            {
                result.ExecutedAtUtc,
                result.DatabaseName,
                Operation = "ResetFinancialAuditAdminPassword",
                result.UserId,
                result.Email,
                result.DisplayName,
                result.Roles
            });
            await File.AppendAllTextAsync(auditRecordPath, safeAuditLine + Environment.NewLine, cancellationToken);
        }

        return result;
    }

    private static async Task<string?> QueryDatabaseNameAsync(AppDbContext db, CancellationToken cancellationToken)
    {
        var conn = db.Database.GetDbConnection();
        var shouldClose = conn.State != System.Data.ConnectionState.Open;
        if (shouldClose) await conn.OpenAsync(cancellationToken);
        try
        {
            await using var cmd = conn.CreateCommand();
            cmd.CommandText = "SELECT DB_NAME()";
            return (await cmd.ExecuteScalarAsync(cancellationToken))?.ToString();
        }
        finally
        {
            if (shouldClose) await conn.CloseAsync();
        }
    }

    internal static string GenerateStrongPassword(int length = 28)
    {
        if (length < 24) throw new ArgumentOutOfRangeException(nameof(length), "Password length must be >= 24.");
        const string upper = "ABCDEFGHJKLMNPQRSTUVWXYZ";
        const string lower = "abcdefghijkmnopqrstuvwxyz";
        const string digits = "23456789";
        const string symbols = "!@#$%^&*-_=+?";
        const string all = upper + lower + digits + symbols;

        var chars = new char[length];
        chars[0] = upper[RandomNumberGenerator.GetInt32(upper.Length)];
        chars[1] = lower[RandomNumberGenerator.GetInt32(lower.Length)];
        chars[2] = digits[RandomNumberGenerator.GetInt32(digits.Length)];
        chars[3] = symbols[RandomNumberGenerator.GetInt32(symbols.Length)];

        for (var i = 4; i < length; i++)
        {
            chars[i] = all[RandomNumberGenerator.GetInt32(all.Length)];
        }

        for (var i = chars.Length - 1; i > 0; i--)
        {
            var j = RandomNumberGenerator.GetInt32(i + 1);
            (chars[i], chars[j]) = (chars[j], chars[i]);
        }

        return new string(chars);
    }
}
