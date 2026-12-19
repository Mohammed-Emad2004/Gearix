using System.Security.Claims;
using System.Text;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using Microsoft.OpenApi.Models;
using Shopify.Api.Auth;
using Shopify.Application.DTO.Orders;
using Shopify.Application.Services;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Services;

namespace Shopify.Api.Extensions;

internal static class ServiceCollectionExtensions
{
    public static IServiceCollection AddGearixCors(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        var corsOrigins = configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
        if (corsOrigins.Any(origin => !Uri.TryCreate(origin, UriKind.Absolute, out var uri) ||
            uri.Scheme is not ("https" or "http") || !string.IsNullOrEmpty(uri.UserInfo) ||
            uri.AbsolutePath != "/" || !string.IsNullOrEmpty(uri.Query) || !string.IsNullOrEmpty(uri.Fragment) ||
            origin.EndsWith('/') || origin.Contains('*')))
        {
            throw new InvalidOperationException(
                "Cors:AllowedOrigins must contain explicit HTTP(S) origins without trailing slashes.");
        }

        services.AddCors(options => options.AddPolicy("ConfiguredClients", policy =>
        {
            if (corsOrigins.Length > 0)
                policy.WithOrigins(corsOrigins).AllowAnyHeader().AllowAnyMethod();
        }));
        return services;
    }

    public static IServiceCollection AddGearixCheckout(
        this IServiceCollection services,
        IConfiguration configuration,
        IHostEnvironment environment)
    {
        // Demo promotions are enabled only in Development; non-Development must configure policy explicitly.
        services.AddDataProtection().SetApplicationName("Gearix");
        services.AddOptions<OrderCheckoutOptions>()
            .Bind(configuration.GetSection("Checkout"))
            .PostConfigure(options =>
            {
                if (environment.IsDevelopment())
                {
                    options.ReservationMinutes ??= 30;
                    options.QuoteLifetimeMinutes = options.QuoteLifetimeMinutes > 0 ? options.QuoteLifetimeMinutes : 5;
                    options.MaxQuantityPerLine = options.MaxQuantityPerLine > 0 ? options.MaxQuantityPerLine : 100;
                    options.MaxLines = options.MaxLines > 0 ? options.MaxLines : 50;
                    options.StandardShippingAmount ??= 0m;
                    options.ExpressShippingAmount ??= 120m;
                    options.TaxRate ??= 0m;
                    options.EnableDemoPromotions = true;
                }
                else
                {
                    options.EnableDemoPromotions = false;
                }
            })
            .Validate(options => options.ReservationMinutes is > 0 and <= 1440,
                "Checkout:ReservationMinutes must be explicitly configured from 1 to 1440 outside Development.")
            .Validate(options => options.QuoteLifetimeMinutes is > 0 and <= 60,
                "Checkout:QuoteLifetimeMinutes must be from 1 to 60.")
            .Validate(options => options.MaxQuantityPerLine is > 0 and <= 100 && options.MaxLines is > 0 and <= 50,
                "Checkout quantity and line limits are invalid.")
            .Validate(options => options.StandardShippingAmount is >= 0 && options.ExpressShippingAmount is >= 0,
                "Checkout shipping amounts must be configured as non-negative values.")
            .Validate(options => options.TaxRate == 0m,
                "Phase 7.2 supports explicit zero tax only; non-zero tax requires an approved tax rule before checkout is enabled.")
            .ValidateOnStart();

        services.AddSingleton(sp => sp.GetRequiredService<IOptions<OrderCheckoutOptions>>().Value);
        services.AddScoped<IOrderCheckoutRepository, OrderCheckoutRepository>();
        services.AddScoped<ICheckoutQuoteTokenService, DataProtectionCheckoutQuoteTokenService>();
        services.AddScoped<IOrderCheckoutService, OrderCheckoutService>();
        Program.AddReservationExpirationWorker(services, configuration);
        return services;
    }

    public static IServiceCollection AddGearixAuthenticationAndAuthorization(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        services.AddIdentity<ApplicationUser, IdentityRole>()
            .AddEntityFrameworkStores<AppDbContext>()
            .AddDefaultTokenProviders();

        services.AddAuthorization(options =>
        {
            options.AddPolicy("CatalogAdmin", policy =>
                policy.RequireAuthenticatedUser().AddRequirements(new CatalogAdminRequirement()));
            options.AddPolicy("FinancialRefund", policy =>
                policy.RequireAuthenticatedUser().AddRequirements(new FinancialRefundRequirement()));
            options.AddPolicy("FinancialRefundRead", policy =>
                policy.RequireAuthenticatedUser().AddRequirements(new FinancialRefundReadRequirement()));
        });
        services.AddScoped<IAuthorizationHandler, CatalogAdminAuthorizationHandler>();
        services.AddScoped<IAuthorizationHandler, FinancialRefundAuthorizationHandler>();
        services.AddScoped<IAuthorizationHandler, FinancialRefundReadAuthorizationHandler>();

        var secretKey = configuration["Jwt:SecretKey"];
        if (string.IsNullOrWhiteSpace(secretKey) || Encoding.UTF8.GetByteCount(secretKey) < 32 ||
            string.IsNullOrWhiteSpace(configuration["Jwt:Issuer"]) ||
            string.IsNullOrWhiteSpace(configuration["Jwt:Audience"]))
        {
            throw new InvalidOperationException(
                "JWT requires a signing key of at least 32 UTF-8 bytes, issuer, and audience.");
        }

        services
            .AddAuthentication(options =>
            {
                options.DefaultAuthenticateScheme = JwtBearerDefaults.AuthenticationScheme;
                options.DefaultChallengeScheme = JwtBearerDefaults.AuthenticationScheme;
            })
            .AddJwtBearer(options =>
            {
                options.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidateIssuer = true,
                    ValidIssuer = configuration["Jwt:Issuer"],
                    ValidateAudience = true,
                    ValidAudience = configuration["Jwt:Audience"],
                    ValidateIssuerSigningKey = true,
                    IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(secretKey)),
                    ValidateLifetime = true,
                    ClockSkew = TimeSpan.Zero,
                };
            });

        services.AddHttpClient("FacebookGraph", client =>
        {
            client.BaseAddress = new Uri("https://graph.facebook.com");
            client.Timeout = TimeSpan.FromSeconds(8);
        });
        services.AddScoped<IExternalCredentialVerifier, ExternalCredentialVerifier>();
        return services;
    }

    public static IServiceCollection AddGearixSwagger(this IServiceCollection services)
    {
        services.AddEndpointsApiExplorer();
        services.AddSwaggerGen(options =>
        {
            options.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme
            {
                Name = "Authorization",
                Type = SecuritySchemeType.Http,
                Scheme = "Bearer",
                BearerFormat = "JWT",
                In = ParameterLocation.Header,
                Description = "Enter your JWT token here.",
            });

            options.AddSecurityRequirement(new OpenApiSecurityRequirement
            {
                {
                    new OpenApiSecurityScheme
                    {
                        Reference = new OpenApiReference
                        {
                            Type = ReferenceType.SecurityScheme,
                            Id = "Bearer",
                        },
                    },
                    Array.Empty<string>()
                },
            });
        });
        return services;
    }

    public static IServiceCollection AddGearixRateLimiting(this IServiceCollection services)
    {
        services.AddRateLimiter(options =>
        {
            options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            options.AddPolicy("authentication", context =>
                RateLimitPartition.GetFixedWindowLimiter(
                    context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                    _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 10,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0,
                        AutoReplenishment = true,
                    }));
            options.AddPolicy("payment-reconcile", context =>
                RateLimitPartition.GetFixedWindowLimiter(
                    context.User.FindFirstValue(ClaimTypes.NameIdentifier) ??
                    context.Connection.RemoteIpAddress?.ToString() ?? "anonymous",
                    _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 5,
                        Window = TimeSpan.FromMinutes(1),
                        QueueLimit = 0,
                        AutoReplenishment = true,
                    }));
        });
        return services;
    }

    public static IServiceCollection AddGearixRecommendations(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        var recBaseUrl = configuration["RecommendationService:BaseUrl"] ?? "http://localhost:8000";
        var recTimeout = int.TryParse(configuration["RecommendationService:TimeoutSeconds"], out var seconds)
            ? seconds
            : 5;

        services.AddHttpClient<IRecommendationService, RecommendationService>(client =>
        {
            client.BaseAddress = new Uri(recBaseUrl);
            client.Timeout = TimeSpan.FromSeconds(recTimeout);
        });
        return services;
    }
}
