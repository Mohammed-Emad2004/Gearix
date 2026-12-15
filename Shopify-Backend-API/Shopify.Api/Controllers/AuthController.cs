using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.IdentityModel.Tokens;
using Shopify.Application.DTO.Auth;
using Shopify.Infrastructure.Identity;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;
using Shopify.Api.Auth;
using Microsoft.AspNetCore.RateLimiting;

namespace Shopify.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [EnableRateLimiting("authentication")]
    public class AuthController : ControllerBase
    {
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly IConfiguration _configuration;
        private readonly IExternalCredentialVerifier _externalCredentialVerifier;
        private readonly ILogger<AuthController> _logger;

        public AuthController(
            UserManager<ApplicationUser> userManager,
            IConfiguration configuration,
            IExternalCredentialVerifier externalCredentialVerifier,
            ILogger<AuthController> logger)
        {
            _userManager = userManager;
            _configuration = configuration;
            _externalCredentialVerifier = externalCredentialVerifier;
            _logger = logger;
        }

        

        [HttpPost("Register")]
        public async Task<IActionResult> Register([FromBody]RegisterDTO model)
        {
            if (ModelState.IsValid)
            {
                ApplicationUser user = new ApplicationUser
                {
                    FirstName = model.FirstName,
                    LastName = model.LastName,
                    Email = model.Email,
                    UserName = model.Email,
                    PhoneNumber = model.PhoneNumber
                };

                var Result=await _userManager.CreateAsync(user,model.Password);
                if (Result.Succeeded)
                {
                    return StatusCode(StatusCodes.Status201Created);
                }

                foreach (var item in Result.Errors)
                {
                    ModelState.AddModelError(string.Empty, item.Description);
                }

            }
            return BadRequest(ModelState);
        }


        [HttpPost("Login")]
        public async Task<IActionResult> Login([FromBody] LoginDTO model)
        {
            // 1. Validate the incoming data
            if (!ModelState.IsValid)
            {
                return BadRequest(ModelState);
            }

            // 2. Find the user by email
            var userDb = await _userManager.FindByEmailAsync(model.Email);

            if (userDb == null)
            {
                return Unauthorized(new
                {
                    Message = "Invalid email or password."
                });
            }

            // 3. Verify the password without changing it
            var isPasswordValid = await _userManager.CheckPasswordAsync(
                userDb,
                model.Password
            );

            if (!isPasswordValid)
            {
                return Unauthorized(new
                {
                    Message = "Invalid email or password."
                });
            }

            // 4. Create the user's claims
            return CreateGearixToken(userDb);
        }

        [HttpPost("ExternalLogin")]
        public async Task<IActionResult> ExternalLogin(
            [FromBody] ExternalLoginDTO model,
            CancellationToken cancellationToken)
        {
            var provider = model.Provider.Trim();
            if (!provider.Equals("google", StringComparison.OrdinalIgnoreCase) &&
                !provider.Equals("facebook", StringComparison.OrdinalIgnoreCase))
                return Problem(statusCode: StatusCodes.Status400BadRequest,
                    title: "Unsupported sign-in provider.");

            VerifiedExternalIdentity identity;
            try
            {
                identity = await _externalCredentialVerifier.VerifyAsync(
                    provider, model.Credential, cancellationToken);
            }
            catch (InvalidExternalCredentialException)
            {
                _logger.LogInformation("External authentication rejected for provider {Provider}.", provider);
                return Problem(statusCode: StatusCodes.Status401Unauthorized,
                    title: "External credential is invalid or expired.");
            }
            catch (ExternalProviderConfigurationException)
            {
                _logger.LogError("External authentication provider {Provider} is unavailable or not configured.", provider);
                return Problem(statusCode: StatusCodes.Status503ServiceUnavailable,
                    title: "External sign-in is currently unavailable.");
            }
            catch (ExternalProviderTimeoutException)
            {
                _logger.LogWarning("External authentication provider {Provider} timed out.", provider);
                return Problem(statusCode: StatusCodes.Status504GatewayTimeout,
                    title: "External sign-in timed out. Please retry.");
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
            {
                throw;
            }

            var loginProvider = identity.Provider;
            var existingLogin = await _userManager.FindByLoginAsync(loginProvider, identity.ProviderUserId);
            if (existingLogin != null) return CreateGearixToken(existingLogin);

            if (!string.IsNullOrWhiteSpace(identity.Email) &&
                await _userManager.FindByEmailAsync(identity.Email) is not null)
            {
                _logger.LogInformation("External sign-in for provider {Provider} requires account linking.", loginProvider);
                return Problem(statusCode: StatusCodes.Status409Conflict,
                    title: "An account already exists for this email. Sign in with that account first.");
            }

            var user = new ApplicationUser
            {
                UserName = $"{loginProvider.ToLowerInvariant()}_{identity.ProviderUserId}",
                Email = identity.Email,
                EmailConfirmed = identity.EmailVerified,
                FirstName = identity.FirstName ?? string.Empty,
                LastName = identity.LastName ?? string.Empty
            };
            var created = await _userManager.CreateAsync(user);
            if (!created.Succeeded)
            {
                foreach (var error in created.Errors)
                    _logger.LogWarning(
                        "External account creation was rejected for provider {Provider} with Identity error code {IdentityErrorCode}.",
                        loginProvider,
                        error.Code);
                return Problem(statusCode: StatusCodes.Status409Conflict,
                    title: "The external account could not be created.");
            }

            var linked = await _userManager.AddLoginAsync(user,
                new UserLoginInfo(loginProvider, identity.ProviderUserId, loginProvider));
            if (!linked.Succeeded)
            {
                await _userManager.DeleteAsync(user);
                var concurrentLogin = await _userManager.FindByLoginAsync(loginProvider, identity.ProviderUserId);
                if (concurrentLogin != null) return CreateGearixToken(concurrentLogin);
                foreach (var error in linked.Errors)
                    _logger.LogWarning(
                        "External identity could not be linked for provider {Provider} with Identity error code {IdentityErrorCode}.",
                        loginProvider,
                        error.Code);
                return Problem(statusCode: StatusCodes.Status409Conflict,
                    title: "The external identity could not be linked.");
            }

            _logger.LogInformation("External account authenticated with provider {Provider}.", loginProvider);
            return CreateGearixToken(user);
        }

        [HttpGet("Me")]
        [Authorize]
        public async Task<IActionResult> Me()
        {
            var userId = User.FindFirstValue(ClaimTypes.NameIdentifier);
            if (string.IsNullOrWhiteSpace(userId)) return Unauthorized();

            var user = await _userManager.FindByIdAsync(userId);
            if (user is null || await _userManager.IsLockedOutAsync(user))
                return Unauthorized();

            var roles = (await _userManager.GetRolesAsync(user))
                .OrderBy(r => r, StringComparer.Ordinal)
                .ToArray();
            var canReadFinancial = roles.Contains("FinancialAudit", StringComparer.Ordinal) ||
                                   roles.Contains("FinancialRefundAdmin", StringComparer.Ordinal);
            var canWriteRefunds = roles.Contains("FinancialRefundAdmin", StringComparer.Ordinal);
            var canManageCatalog = roles.Contains("Admin", StringComparer.Ordinal);
            var displayName = $"{user.FirstName} {user.LastName}".Trim();
            if (string.IsNullOrWhiteSpace(displayName)) displayName = user.Email ?? user.UserName ?? user.Id;

            return Ok(new
            {
                UserId = user.Id,
                Email = user.Email ?? string.Empty,
                DisplayName = displayName,
                Roles = roles,
                CanAccessAdminDashboard = canReadFinancial,
                CanWriteRefunds = canWriteRefunds,
                CanManageCatalog = canManageCatalog
            });
        }

        private IActionResult CreateGearixToken(ApplicationUser user)
        {
            var secretKey = _configuration["Jwt:SecretKey"];
            var issuer = _configuration["Jwt:Issuer"];
            var audience = _configuration["Jwt:Audience"];
            if (string.IsNullOrWhiteSpace(secretKey))
                return Problem(statusCode: StatusCodes.Status500InternalServerError,
                    title: "Authentication is not configured.");

            var claims = new List<Claim>
            {
                new(ClaimTypes.NameIdentifier, user.Id),
                new(ClaimTypes.Name, user.UserName ?? string.Empty),
                new(ClaimTypes.Email, user.Email ?? string.Empty),
                new(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
            };
            var signingKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(secretKey));
            var credentials = new SigningCredentials(signingKey, SecurityAlgorithms.HmacSha256);
            var token = new JwtSecurityToken(
                issuer: issuer,
                audience: audience,
                claims: claims,
                expires: DateTime.UtcNow.AddHours(3),
                signingCredentials: credentials);
            return Ok(new
            {
                Token = new JwtSecurityTokenHandler().WriteToken(token),
                Expiration = token.ValidTo
            });
        }

    }
}
