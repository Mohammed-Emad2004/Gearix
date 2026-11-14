using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Identity;
using System.IdentityModel.Tokens.Jwt;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Shopify.Api.Auth;
using Shopify.Api.Controllers;
using Shopify.Application.DTO.Auth;
using Shopify.Infrastructure.Identity;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class AuthControllerTests
{
    [Fact]
    public async Task RegisterUsesCurrentContractAndReturnsCreatedWithoutToken()
    {
        var users = new FakeUserManager();
        var result = await CreateController(users).Register(new RegisterDTO
        {
            FirstName = "Ada", LastName = "Lovelace", Email = "ada@gmail.com",
            Password = "P@ssword123", ConfirmPassword = "P@ssword123", PhoneNumber = "01012345678"
        });
        Assert.Equal(StatusCodes.Status201Created, ((StatusCodeResult)result).StatusCode);
        Assert.Single(users.AllUsers);
        Assert.Null(users.AllUsers[0].PasswordHash);
    }

    [Fact]
    public async Task LoginReturnsGearixJwtAndRejectsInvalidCredentials()
    {
        var users = new FakeUserManager();
        users.AddExisting(new ApplicationUser { Id = "u-1", UserName = "ada@gmail.com", Email = "ada@gmail.com" }, "P@ssword123");
        var controller = CreateController(users);
        var valid = Assert.IsType<OkObjectResult>(await controller.Login(new LoginDTO { Email = "ada@gmail.com", Password = "P@ssword123" }));
        var token = valid.Value!.GetType().GetProperty("Token")!.GetValue(valid.Value) as string;
        Assert.False(string.IsNullOrWhiteSpace(token));
        var parsed = new JwtSecurityTokenHandler().ReadJwtToken(token);
        Assert.Equal("gearix-tests", parsed.Issuer);
        Assert.Contains("gearix-test-client", parsed.Audiences);
        Assert.Equal(StatusCodes.Status401Unauthorized,
            ((ObjectResult)await controller.Login(new LoginDTO { Email = "ada@gmail.com", Password = "wrong" })).StatusCode);
    }

    [Fact]
    public async Task ExternalLoginCreatesUserAndLinksOnlyVerifiedProviderIdentity()
    {
        var users = new FakeUserManager();
        var result = Assert.IsType<OkObjectResult>(await CreateController(users, new FakeVerifier(
            new VerifiedExternalIdentity("Google", "google-subject", "ada@gmail.com", true, "Ada", "Lovelace")))
            .ExternalLogin(new ExternalLoginDTO { Provider = "google", Credential = "provider-token" }, CancellationToken.None));
        Assert.NotNull(result.Value!.GetType().GetProperty("Token")!.GetValue(result.Value));
        var user = Assert.Single(users.AllUsers);
        Assert.Equal("google_google-subject", user.UserName);
        Assert.DoesNotContain(':', user.UserName!);
        Assert.True(user.EmailConfirmed);
        Assert.Equal("Ada", user.FirstName);
        var login = Assert.Single(users.Logins).Login;
        Assert.Equal("Google", login.LoginProvider);
        Assert.Equal("google-subject", login.ProviderKey);
    }

    [Fact]
    public async Task ExistingEmailRequiresSecureManualLinkingAndIsNotSilentlyLinked()
    {
        var users = new FakeUserManager();
        users.AddExisting(new ApplicationUser { Id = "existing", UserName = "ada@gmail.com", Email = "ada@gmail.com" }, "P@ssword123");
        var result = Assert.IsType<ObjectResult>(await CreateController(users, new FakeVerifier(
            new VerifiedExternalIdentity("Google", "google-subject", "ada@gmail.com", true, "Ada", "Lovelace")))
            .ExternalLogin(new ExternalLoginDTO { Provider = "google", Credential = "provider-token" }, CancellationToken.None));
        Assert.Equal(StatusCodes.Status409Conflict, result.StatusCode);
        Assert.Empty(users.Logins);
        Assert.Single(users.AllUsers);
    }

    [Fact]
    public async Task ExistingExternalIdentityReturnsItsUserWithoutCreatingDuplicates()
    {
        var users = new FakeUserManager();
        var controller = CreateController(users, new FakeVerifier(
            new VerifiedExternalIdentity("Google", "google-subject", "ada@gmail.com", true, "Ada", "Lovelace")));
        var request = new ExternalLoginDTO { Provider = "google", Credential = "provider-token" };
        await controller.ExternalLogin(request, CancellationToken.None);
        var repeated = Assert.IsType<OkObjectResult>(await controller.ExternalLogin(request, CancellationToken.None));
        Assert.NotNull(repeated.Value!.GetType().GetProperty("Token")!.GetValue(repeated.Value));
        Assert.Single(users.AllUsers);
        Assert.Single(users.Logins);
    }

    [Fact]
    public async Task ProviderConfigurationAndTimeoutFailuresUseGatewayStatuses()
    {
        var request = new ExternalLoginDTO { Provider = "google", Credential = "provider-token" };
        var unavailable = CreateController(new FakeUserManager(), new FakeVerifier(null, configurationFailure: true));
        Assert.Equal(StatusCodes.Status503ServiceUnavailable,
            ((ObjectResult)await unavailable.ExternalLogin(request, CancellationToken.None)).StatusCode);
        var timeout = CreateController(new FakeUserManager(), new FakeVerifier(null, timeout: true));
        Assert.Equal(StatusCodes.Status504GatewayTimeout,
            ((ObjectResult)await timeout.ExternalLogin(request, CancellationToken.None)).StatusCode);
    }

    [Fact]
    public async Task UnsupportedProviderAndInvalidTokenAreRejected()
    {
        var controller = CreateController(new FakeUserManager(), new FakeVerifier(
            new VerifiedExternalIdentity("Google", "sub", "user@gmail.com", true, null, null)));
        Assert.Equal(StatusCodes.Status400BadRequest,
            ((ObjectResult)await controller.ExternalLogin(new ExternalLoginDTO { Provider = "apple", Credential = "token" }, CancellationToken.None)).StatusCode);
        controller = CreateController(new FakeUserManager(), new FakeVerifier(null, invalid: true));
        Assert.Equal(StatusCodes.Status401Unauthorized,
            ((ObjectResult)await controller.ExternalLogin(new ExternalLoginDTO { Provider = "google", Credential = "bad" }, CancellationToken.None)).StatusCode);
    }

    private static AuthController CreateController(FakeUserManager users, IExternalCredentialVerifier? verifier = null)
    {
        var configuration = new ConfigurationBuilder().AddInMemoryCollection(new Dictionary<string, string?>
        {
            ["Jwt:SecretKey"] = "unit-test-signing-key-at-least-32-characters",
            ["Jwt:Issuer"] = "gearix-tests",
            ["Jwt:Audience"] = "gearix-test-client"
        }).Build();
        return new AuthController(users, configuration,
            verifier ?? new FakeVerifier(new VerifiedExternalIdentity("Google", "sub", "user@gmail.com", true, null, null)),
            NullLogger<AuthController>.Instance);
    }

    private sealed class FakeVerifier(
        VerifiedExternalIdentity? identity,
        bool invalid = false,
        bool configurationFailure = false,
        bool timeout = false) : IExternalCredentialVerifier
    {
        public Task<VerifiedExternalIdentity> VerifyAsync(string provider, string credential, CancellationToken cancellationToken)
        {
            if (invalid) return Task.FromException<VerifiedExternalIdentity>(new InvalidExternalCredentialException());
            if (configurationFailure) return Task.FromException<VerifiedExternalIdentity>(new ExternalProviderConfigurationException());
            if (timeout) return Task.FromException<VerifiedExternalIdentity>(new ExternalProviderTimeoutException());
            return Task.FromResult(identity!);
        }
    }

    private sealed class FakeUserManager : UserManager<ApplicationUser>
    {
        private readonly Dictionary<string, string> _passwords = new(StringComparer.OrdinalIgnoreCase);
        private readonly List<(ApplicationUser User, UserLoginInfo Login)> _logins = [];
        public List<ApplicationUser> AllUsers { get; } = [];
        public IReadOnlyList<(ApplicationUser User, UserLoginInfo Login)> Logins => _logins;

        public FakeUserManager() : base(new EmptyUserStore(), Microsoft.Extensions.Options.Options.Create(new IdentityOptions()),
            new PasswordHasher<ApplicationUser>(), Array.Empty<IUserValidator<ApplicationUser>>(),
            Array.Empty<IPasswordValidator<ApplicationUser>>(), new UpperInvariantLookupNormalizer(),
            new IdentityErrorDescriber(), new ServiceCollection().BuildServiceProvider(),
            NullLogger<UserManager<ApplicationUser>>.Instance) { }

        public void AddExisting(ApplicationUser user, string password)
        {
            AllUsers.Add(user);
            _passwords[user.Email!] = password;
        }

        public override Task<ApplicationUser?> FindByEmailAsync(string email) =>
            Task.FromResult(AllUsers.FirstOrDefault(user => string.Equals(user.Email, email, StringComparison.OrdinalIgnoreCase)));

        public override Task<bool> CheckPasswordAsync(ApplicationUser user, string password) =>
            Task.FromResult(user.Email != null && _passwords.TryGetValue(user.Email, out var expected) && expected == password);

        public override Task<IdentityResult> CreateAsync(ApplicationUser user, string password)
        {
            user.Id = string.IsNullOrEmpty(user.Id) ? Guid.NewGuid().ToString("N") : user.Id;
            AllUsers.Add(user);
            _passwords[user.Email!] = password;
            return Task.FromResult(IdentityResult.Success);
        }

        public override Task<IdentityResult> CreateAsync(ApplicationUser user)
        {
            user.Id = string.IsNullOrEmpty(user.Id) ? Guid.NewGuid().ToString("N") : user.Id;
            AllUsers.Add(user);
            return Task.FromResult(IdentityResult.Success);
        }

        public override Task<ApplicationUser?> FindByLoginAsync(string loginProvider, string providerKey) =>
            Task.FromResult<ApplicationUser?>(_logins.FirstOrDefault(item => item.Login.LoginProvider == loginProvider && item.Login.ProviderKey == providerKey).User);

        public override Task<IdentityResult> AddLoginAsync(ApplicationUser user, UserLoginInfo login)
        {
            _logins.Add((user, login));
            return Task.FromResult(IdentityResult.Success);
        }

        public override Task<IdentityResult> DeleteAsync(ApplicationUser user)
        {
            AllUsers.Remove(user);
            return Task.FromResult(IdentityResult.Success);
        }
    }

    private sealed class EmptyUserStore : IUserStore<ApplicationUser>
    {
        public void Dispose() { }
        public Task<IdentityResult> CreateAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult(IdentityResult.Success);
        public Task<IdentityResult> UpdateAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult(IdentityResult.Success);
        public Task<IdentityResult> DeleteAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult(IdentityResult.Success);
        public Task<ApplicationUser?> FindByIdAsync(string userId, CancellationToken cancellationToken) => Task.FromResult<ApplicationUser?>(null);
        public Task<ApplicationUser?> FindByNameAsync(string normalizedUserName, CancellationToken cancellationToken) => Task.FromResult<ApplicationUser?>(null);
        public Task<string> GetUserIdAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult(user.Id);
        public Task<string?> GetUserNameAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult<string?>(user.UserName);
        public Task SetUserNameAsync(ApplicationUser user, string? userName, CancellationToken cancellationToken) { user.UserName = userName; return Task.CompletedTask; }
        public Task<string?> GetNormalizedUserNameAsync(ApplicationUser user, CancellationToken cancellationToken) => Task.FromResult<string?>(user.NormalizedUserName);
        public Task SetNormalizedUserNameAsync(ApplicationUser user, string? normalizedName, CancellationToken cancellationToken) { user.NormalizedUserName = normalizedName; return Task.CompletedTask; }
    }
}
