using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Configuration;
using Microsoft.IdentityModel.Tokens;
using Shopify.Application.DTO.Auth;
using Shopify.Infrastructure.Identity;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Text;

namespace Shopify.Api.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class AuthController : ControllerBase
    {
        private readonly UserManager<ApplicationUser> _userManager;
        private readonly IConfiguration _configuration;

        public AuthController(UserManager<ApplicationUser> userManager, IConfiguration configuration)
        {
            _userManager = userManager;
            _configuration = configuration;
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
            var userClaims = new List<Claim>
    {
        new Claim(ClaimTypes.NameIdentifier, userDb.Id),
        new Claim(ClaimTypes.Name, userDb.UserName ?? string.Empty),
        new Claim(ClaimTypes.Email, userDb.Email ?? string.Empty),
        new Claim(
            JwtRegisteredClaimNames.Jti,
            Guid.NewGuid().ToString()
        )
    };

            // 5. Read JWT settings from configuration
            var secretKey = _configuration["Jwt:SecretKey"];
            var issuer = _configuration["Jwt:Issuer"];
            var audience = _configuration["Jwt:Audience"];

            if (string.IsNullOrWhiteSpace(secretKey))
            {
                return StatusCode(500, new
                {
                    Message = "JWT secret key is not configured."
                });
            }

            // 6. Create the signing key and credentials
            var authSigningKey = new SymmetricSecurityKey(
                Encoding.UTF8.GetBytes(secretKey)
            );

            var signingCredentials = new SigningCredentials(
                authSigningKey,
                SecurityAlgorithms.HmacSha256
            );

            // 7. Set token expiration
            var expiration = DateTime.UtcNow.AddHours(3);

            // 8. Create the JWT
            var token = new JwtSecurityToken(
                issuer: issuer,
                audience: audience,
                claims: userClaims,
                expires: expiration,
                signingCredentials: signingCredentials
            );

            // 9. Convert the JWT object into a string
            var tokenString = new JwtSecurityTokenHandler().WriteToken(token);

            // 10. Return the token to the client
            return Ok(new
            {
                Token = tokenString,
                Expiration = token.ValidTo
            });
        }

    }
}
