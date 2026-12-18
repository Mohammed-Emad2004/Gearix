using System;
using System.Net.Mail;
using System.Text;
using System.Security.Claims;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.AspNetCore.RateLimiting;
using System.Threading.RateLimiting;
using Microsoft.IdentityModel.Tokens;
using Shopify.Api.Fillters;
using Shopify.Application.IReposatory;
using Shopify.Application.Services;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Reposatory;
using Shopify.Infrastructure.Services;
using Shopify.Api.Auth;
using Shopify.Api.Services;
using Shopify.Application.DTO.Orders;

namespace Shopify.Api
{
    public class Program
    {
        internal static IServiceCollection AddReservationExpirationWorker(
            IServiceCollection services, IConfiguration configuration)
        {
            return AddControlledWorker<OrderReservationExpirationService>(services, configuration,
                "ReservationExpiration:WorkerEnabled");
        }

        internal static bool IsWorkerEnabled(IConfiguration configuration, string key) =>
            configuration.GetValue<bool?>(key) ?? true;

        internal static IServiceCollection AddControlledWorker<T>(
            IServiceCollection services, IConfiguration configuration, string key) where T : class, IHostedService
        {
            if (IsWorkerEnabled(configuration, key))
                services.AddHostedService<T>();
            return services;
        }

        public static async Task<int> Main(string[] args)
        {
            var builder = WebApplication.CreateBuilder(args);

            // The Windows Event Log source may be unavailable to non-admin developers.
            // Keep local diagnostics without registering the Event Log provider.
            if (builder.Environment.IsDevelopment())
            {
                builder.Logging.ClearProviders();
                builder.Logging.AddConsole();
                builder.Logging.AddDebug();
            }

            // Controllers
            builder.Services.AddControllers();
            builder.Services.AddProblemDetails();

            // Explicit origins support Flutter Web without opening every origin.
            var corsOrigins = builder.Configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [];
            if (corsOrigins.Any(origin => !Uri.TryCreate(origin, UriKind.Absolute, out var uri) ||
                uri.Scheme is not ("https" or "http") || !string.IsNullOrEmpty(uri.UserInfo) ||
                uri.AbsolutePath != "/" || !string.IsNullOrEmpty(uri.Query) || !string.IsNullOrEmpty(uri.Fragment) ||
                origin.EndsWith('/') || origin.Contains('*')))
                throw new InvalidOperationException("Cors:AllowedOrigins must contain explicit HTTP(S) origins without trailing slashes.");
            builder.Services.AddCors(options => options.AddPolicy("ConfiguredClients", policy =>
            {
                if (corsOrigins.Length > 0) policy.WithOrigins(corsOrigins).AllowAnyHeader().AllowAnyMethod();
            }));

            // Database
            builder.Services.AddDbContext<AppDbContext>(options =>
            {
                options.UseSqlServer(
                    builder.Configuration.GetConnectionString("CS")
                );
            });

            // Checkout pricing and reservation policy. Existing client demo rules
            // are enabled only in Development; production values must be explicit.
            builder.Services.AddDataProtection().SetApplicationName("Gearix");
            var checkoutSection = builder.Configuration.GetSection("Checkout");
            builder.Services.AddOptions<OrderCheckoutOptions>()
                .Bind(checkoutSection)
                .PostConfigure(options =>
                {
                    if (builder.Environment.IsDevelopment())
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
            builder.Services.AddSingleton(serviceProvider =>
                serviceProvider.GetRequiredService<Microsoft.Extensions.Options.IOptions<OrderCheckoutOptions>>().Value);

            // Identity
            builder.Services.AddIdentity<ApplicationUser, IdentityRole>()
                .AddEntityFrameworkStores<AppDbContext>()
                .AddDefaultTokenProviders();

            builder.Services.AddAuthorization(options =>
            {
                options.AddPolicy("CatalogAdmin", policy =>
                    policy.RequireAuthenticatedUser().AddRequirements(new CatalogAdminRequirement()));
                options.AddPolicy("FinancialRefund", policy =>
                    policy.RequireAuthenticatedUser().AddRequirements(new FinancialRefundRequirement()));
                options.AddPolicy("FinancialRefundRead", policy =>
                    policy.RequireAuthenticatedUser().AddRequirements(new FinancialRefundReadRequirement()));
            });
            builder.Services.AddScoped<IAuthorizationHandler, CatalogAdminAuthorizationHandler>();
            builder.Services.AddScoped<IAuthorizationHandler, FinancialRefundAuthorizationHandler>();
            builder.Services.AddScoped<IAuthorizationHandler, FinancialRefundReadAuthorizationHandler>();

            // JWT Configuration
            var secretKey = builder.Configuration["Jwt:SecretKey"];

            if (string.IsNullOrWhiteSpace(secretKey) || Encoding.UTF8.GetByteCount(secretKey) < 32 ||
                string.IsNullOrWhiteSpace(builder.Configuration["Jwt:Issuer"]) ||
                string.IsNullOrWhiteSpace(builder.Configuration["Jwt:Audience"]))
            {
                throw new InvalidOperationException(
                    "JWT requires a signing key of at least 32 UTF-8 bytes, issuer, and audience."
                );
            }

            builder.Services
                .AddAuthentication(options =>
                {
                    options.DefaultAuthenticateScheme =
                        JwtBearerDefaults.AuthenticationScheme;

                    options.DefaultChallengeScheme =
                        JwtBearerDefaults.AuthenticationScheme;
                })
                .AddJwtBearer(options =>
                {
                    options.TokenValidationParameters =
                        new TokenValidationParameters
                        {
                            ValidateIssuer = true,
                            ValidIssuer =
                                builder.Configuration["Jwt:Issuer"],

                            ValidateAudience = true,
                            ValidAudience =
                                builder.Configuration["Jwt:Audience"],

                            ValidateIssuerSigningKey = true,
                            IssuerSigningKey =
                                new SymmetricSecurityKey(
                                    Encoding.UTF8.GetBytes(secretKey)
                                ),

                            ValidateLifetime = true,
                            ClockSkew = TimeSpan.Zero
                        };
                });

            // Swagger
            builder.Services.AddEndpointsApiExplorer();
            builder.Services.AddSwaggerGen(options =>
            {
                options.AddSecurityDefinition("Bearer", new Microsoft.OpenApi.Models.OpenApiSecurityScheme
                {
                    Name = "Authorization",
                    Type = Microsoft.OpenApi.Models.SecuritySchemeType.Http,
                    Scheme = "Bearer",
                    BearerFormat = "JWT",
                    In = Microsoft.OpenApi.Models.ParameterLocation.Header,
                    Description = "Enter your JWT token here."
                });

                options.AddSecurityRequirement(new Microsoft.OpenApi.Models.OpenApiSecurityRequirement
                {
                    {
                        new Microsoft.OpenApi.Models.OpenApiSecurityScheme
                        {
                            Reference = new Microsoft.OpenApi.Models.OpenApiReference
                            {
                                Type = Microsoft.OpenApi.Models.ReferenceType.SecurityScheme,
                                Id = "Bearer"
                            }
                        },
                        Array.Empty<string>()
                    }
                });
            });

            // Repositories and Services
            builder.Services.AddScoped<
                IProductRepository,
                ProductReposatory>();

            builder.Services.AddScoped<
                IProductService,
                ProductService>();

            builder.Services.AddScoped<ProductIdValidation>();
            builder.Services.AddHttpClient("FacebookGraph", client =>
            {
                client.BaseAddress = new Uri("https://graph.facebook.com");
                client.Timeout = TimeSpan.FromSeconds(8);
            });
            builder.Services.AddScoped<IExternalCredentialVerifier, ExternalCredentialVerifier>();

            builder.Services.AddScoped<IOrderCheckoutRepository, OrderCheckoutRepository>();
            builder.Services.AddScoped<ICheckoutQuoteTokenService, DataProtectionCheckoutQuoteTokenService>();
            builder.Services.AddScoped<IOrderCheckoutService, OrderCheckoutService>();
            AddReservationExpirationWorker(builder.Services, builder.Configuration);

            builder.Services.Configure<MultiPaymentOptions>(builder.Configuration.GetSection("MultiPayment"));
            var multiPaymentOptions = builder.Configuration.GetSection("MultiPayment").Get<MultiPaymentOptions>() ?? new MultiPaymentOptions();
            builder.Services.AddSingleton(multiPaymentOptions);
            builder.Services.AddScoped<IEgyptianBankDirectoryRepository, EgyptianBankDirectoryRepository>();
            builder.Services.AddScoped<IPaymentNotificationRepository, PaymentNotificationRepository>();

            var paymentOptions = builder.Configuration.GetSection("Payments").Get<PaymentGatewayOptions>() ?? new PaymentGatewayOptions();
            paymentOptions.SchemaReady = bool.TryParse(builder.Configuration["Payments:SchemaReady"], out var paymentSchemaReady) && paymentSchemaReady;
            paymentOptions.SuccessUrl = builder.Configuration["Payments:SuccessUrl"];
            paymentOptions.CancelUrl = builder.Configuration["Payments:CancelUrl"];
            var stripeSecrets = new StripeSecrets
            {
                SecretKey = builder.Configuration["Stripe:SecretKey"],
                WebhookSecret = builder.Configuration["Stripe:WebhookSecret"]
            };
            var refundOptions = builder.Configuration.GetSection("Refunds").Get<RefundOptions>() ?? new RefundOptions();
            var notificationOptions = builder.Configuration.GetSection("PaymentNotifications").Get<PaymentNotificationOptions>() ?? new PaymentNotificationOptions();
            notificationOptions.EmailProvider = builder.Configuration["PaymentNotifications:EmailProvider"] ?? "DevelopmentFile";
            notificationOptions.SendGridApiKey = builder.Configuration["PaymentNotifications:SendGrid:ApiKey"];
            notificationOptions.SendGridFromAddress = builder.Configuration["PaymentNotifications:SendGrid:FromAddress"];
            notificationOptions.SendGridFromName = builder.Configuration["PaymentNotifications:SendGrid:FromName"];
            notificationOptions.AllowedRecipientEmail = builder.Configuration["PaymentNotifications:SendGrid:AllowedRecipientEmail"];
            refundOptions.SchemaReady = bool.TryParse(builder.Configuration["Refunds:SchemaReady"], out var refundsSchemaReady) && refundsSchemaReady;
            refundOptions.ExpectedAccountId = builder.Configuration["Stripe:ExpectedAccountId"];
            if (refundOptions.Enabled)
            {
                var restrictedRefundKeyConfirmed = bool.TryParse(builder.Configuration["Stripe:RestrictedKeyPermissionsConfirmed"], out var restrictedConfirmed) && restrictedConfirmed;
                var validRefundConfiguration = paymentOptions.Enabled && paymentOptions.SchemaReady && refundOptions.SchemaReady &&
                    StripeConfigurationValidator.IsTestApiKey(stripeSecrets.SecretKey, restrictedRefundKeyConfirmed) &&
                    refundOptions.ExpectedAccountId is { Length: 21 } expectedAccount && expectedAccount.StartsWith("acct_", StringComparison.Ordinal) &&
                    refundOptions.DispatchWindowMinutes is >= 1 and <= 60 &&
                    refundOptions.MinAbsenceCoolingMinutes > refundOptions.DispatchWindowMinutes &&
                    refundOptions.MaxAutoProbeAttempts is >= 1 and <= 12 && refundOptions.MaxUnknownDurationMinutes is > 0 and <= 30 &&
                    refundOptions.MaxPendingHours is > 0 and <= 72;
                if (!validRefundConfiguration)
                    throw new InvalidOperationException("Refund configuration is incomplete or unsafe; refunds remain disabled.");
            }
            if (paymentOptions.Enabled)
            {
                var webhookVersion = builder.Configuration["Stripe:WebhookApiVersion"];
                var rotationConfirmed = bool.TryParse(builder.Configuration["Stripe:WebhookSecretRotationConfirmed"], out var rotated) && rotated;
                var restrictedKeyPermissionsConfirmed = bool.TryParse(builder.Configuration["Stripe:RestrictedKeyPermissionsConfirmed"], out var permissionsConfirmed) && permissionsConfirmed;
                var mockSelected = string.Equals(paymentOptions.Provider, "Mock", StringComparison.OrdinalIgnoreCase);
                var secureUrls = Uri.TryCreate(paymentOptions.SuccessUrl, UriKind.Absolute, out var successUri) &&
                                 Uri.TryCreate(paymentOptions.CancelUrl, UriKind.Absolute, out var cancelUri) &&
                                 (builder.Environment.IsDevelopment() && successUri.IsLoopback && cancelUri.IsLoopback ||
                                  successUri.Scheme == Uri.UriSchemeHttps && cancelUri.Scheme == Uri.UriSchemeHttps);
                var stripeValid = string.Equals(paymentOptions.Provider, "Stripe", StringComparison.OrdinalIgnoreCase) &&
                    StripeConfigurationValidator.IsValid(stripeSecrets, webhookVersion, rotationConfirmed,
                        restrictedKeyPermissionsConfirmed) && secureUrls;
                var mockValid = mockSelected && builder.Environment.IsDevelopment() && secureUrls;
                if (!paymentOptions.SchemaReady || !(stripeValid || mockValid) ||
                    string.IsNullOrWhiteSpace(paymentOptions.SuccessUrl) ||
                    !paymentOptions.SuccessUrl.Contains("{CHECKOUT_SESSION_ID}", StringComparison.Ordinal) ||
                    paymentOptions.RequestTimeoutSeconds is < 3 or > 60 || paymentOptions.WebhookToleranceSeconds is < 60 or > 600 ||
                    paymentOptions.SessionLifetimeMinutes is < 30 or > 1440 || paymentOptions.ResolutionGraceMinutes is < 0 or > 60 ||
                    paymentOptions.ReconciliationIntervalSeconds is < 10 or > 3600 || paymentOptions.ReconciliationBatchSize is < 1 or > 200 ||
                    paymentOptions.WebhookBatchSize is < 1 or > 100 || paymentOptions.WebhookPollIntervalSeconds is < 1 or > 60 ||
                    paymentOptions.WebhookLeaseSeconds is < 30 or > 300)
                    throw new InvalidOperationException("Payment configuration is incomplete or incompatible; payments remain disabled until corrected.");
            }
            var notificationsEnabled = multiPaymentOptions.Enabled && multiPaymentOptions.SnplEnabled &&
                multiPaymentOptions.NotificationsEnabled && paymentOptions.Enabled && paymentOptions.SchemaReady;
            notificationOptions.Enabled = notificationsEnabled;
            if (notificationsEnabled)
            {
                var developmentFileSelected = string.Equals(notificationOptions.EmailProvider, "DevelopmentFile", StringComparison.OrdinalIgnoreCase);
                var sendGridSelected = string.Equals(notificationOptions.EmailProvider, "SendGrid", StringComparison.OrdinalIgnoreCase);
                var sendGridConfigured = !string.IsNullOrWhiteSpace(notificationOptions.SendGridApiKey) &&
                    MailAddress.TryCreate(notificationOptions.SendGridFromAddress, out var configuredFrom) &&
                    string.Equals(configuredFrom.Address, notificationOptions.SendGridFromAddress, StringComparison.OrdinalIgnoreCase) &&
                    MailAddress.TryCreate(notificationOptions.AllowedRecipientEmail, out var configuredRecipient) &&
                    string.Equals(configuredRecipient.Address, notificationOptions.AllowedRecipientEmail, StringComparison.OrdinalIgnoreCase);
                if ((!developmentFileSelected || !builder.Environment.IsDevelopment()) &&
                    (!sendGridSelected || !sendGridConfigured))
                    throw new InvalidOperationException("Payment notification sender configuration is incomplete or unsafe.");
                if (notificationOptions.PollIntervalSeconds is < 10 or > 3600 ||
                    notificationOptions.BatchSize is < 1 or > 100 || notificationOptions.LeaseSeconds is < 30 or > 600 ||
                    notificationOptions.MaximumAttempts is < 1 or > 12 ||
                    !Uri.TryCreate(notificationOptions.ClientBaseUrl, UriKind.Absolute, out var notificationClientUri) ||
                    !string.IsNullOrEmpty(notificationClientUri.UserInfo) || notificationClientUri.Scheme is not ("http" or "https") ||
                    (!builder.Environment.IsDevelopment() && notificationClientUri.Scheme != Uri.UriSchemeHttps) ||
                    (builder.Environment.IsDevelopment() && notificationClientUri.Scheme == Uri.UriSchemeHttp && !notificationClientUri.IsLoopback))
                    throw new InvalidOperationException("Payment notification configuration is incomplete or unsafe.");
            }
            builder.Services.AddSingleton(paymentOptions);
            builder.Services.AddSingleton(refundOptions);
            builder.Services.AddSingleton(notificationOptions);
            if (string.Equals(notificationOptions.EmailProvider, "SendGrid", StringComparison.OrdinalIgnoreCase))
                builder.Services.AddHttpClient<IEmailSender, SendGridEmailSender>(client => client.Timeout = TimeSpan.FromSeconds(20));
            else if (builder.Environment.IsDevelopment()) builder.Services.AddSingleton<IEmailSender, DevelopmentFileEmailSender>();
            else builder.Services.AddSingleton<IEmailSender, DisabledEmailSender>();
            if (notificationsEnabled)
                AddControlledWorker<PaymentNotificationWorker>(builder.Services, builder.Configuration, "PaymentNotifications:WorkerEnabled");
            builder.Services.AddSingleton(TimeProvider.System);
            builder.Services.AddSingleton<PaymentLifecycleMetrics>();
            builder.Services.AddSingleton(stripeSecrets);
            builder.Services.AddHttpClient("StripeGateway", client => client.Timeout = Timeout.InfiniteTimeSpan);
            builder.Services.AddHttpClient("StripeRefundGateway", client => client.Timeout = TimeSpan.FromSeconds(30));
            builder.Services.AddScoped<IPaymentGateway>(serviceProvider =>
            {
                if (!paymentOptions.Enabled) return new DisabledPaymentGateway();
                if (string.Equals(paymentOptions.Provider, "Mock", StringComparison.OrdinalIgnoreCase)) return new MockPaymentGateway();
                return new StripePaymentGateway(stripeSecrets, paymentOptions,
                    serviceProvider.GetRequiredService<IHttpClientFactory>());
            });
            builder.Services.AddScoped<IPaymentRepository, PaymentRepository>();
            builder.Services.AddScoped<IRefundRepository, RefundRepository>();
            builder.Services.AddScoped<IAdminDashboardRepository, AdminDashboardRepository>();
            builder.Services.AddScoped<IAdminDashboardService, AdminDashboardService>();
            builder.Services.AddScoped<IRefundGateway, StripeRefundGateway>();
            builder.Services.AddScoped<IGatewayRefundReader>(sp => sp.GetRequiredService<IRefundGateway>());
            builder.Services.AddScoped<IRefundService, Shopify.Application.Services.RefundService>();
            builder.Services.AddScoped<IRefundWebhookHandler, RefundWebhookHandler>();
            AddControlledWorker<RefundReconciliationService>(builder.Services, builder.Configuration, "RefundReconciliation:WorkerEnabled");
            builder.Services.AddScoped<IPaymentWebhookInboxRepository>(sp => (IPaymentWebhookInboxRepository)sp.GetRequiredService<IPaymentRepository>());
            builder.Services.AddScoped<IPaymentService, PaymentService>();
            AddControlledWorker<PaymentWebhookRetryService>(builder.Services, builder.Configuration, "PaymentWebhookRetry:WorkerEnabled");
            AddControlledWorker<PaymentReconciliationService>(builder.Services, builder.Configuration, "PaymentReconciliation:WorkerEnabled");
            builder.Services.AddRateLimiter(options =>
            {
                options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
                options.AddPolicy("authentication", context =>
                    RateLimitPartition.GetFixedWindowLimiter(
                        context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
                        _ => new FixedWindowRateLimiterOptions
                        {
                            PermitLimit = 10, Window = TimeSpan.FromMinutes(1), QueueLimit = 0,
                            AutoReplenishment = true
                        }));
                options.AddPolicy("payment-reconcile", context =>
                RateLimitPartition.GetFixedWindowLimiter(
                    context.User.FindFirstValue(System.Security.Claims.ClaimTypes.NameIdentifier) ??
                    context.Connection.RemoteIpAddress?.ToString() ?? "anonymous",
                    _ => new FixedWindowRateLimiterOptions
                    {
                        PermitLimit = 5, Window = TimeSpan.FromMinutes(1), QueueLimit = 0, AutoReplenishment = true
                    }));
            });

            // Recommendation Service Integration
            var recBaseUrl = builder.Configuration["RecommendationService:BaseUrl"] ?? "http://localhost:8000";
            var recTimeout = int.TryParse(builder.Configuration["RecommendationService:TimeoutSeconds"], out var tSec) ? tSec : 5;

            builder.Services.AddHttpClient<IRecommendationService, RecommendationService>(client =>
            {
                client.BaseAddress = new Uri(recBaseUrl);
                client.Timeout = TimeSpan.FromSeconds(recTimeout);
            });

            var app = builder.Build();
            foreach (var key in new[]
            {
                "ReservationExpiration:WorkerEnabled", "PaymentReconciliation:WorkerEnabled",
                "PaymentWebhookRetry:WorkerEnabled", "RefundReconciliation:WorkerEnabled",
                "PaymentNotifications:WorkerEnabled"
            })
            {
                if (!IsWorkerEnabled(builder.Configuration, key))
                    app.Logger.LogWarning("Worker disabled by {ConfigurationKey}. Review pending work before re-enabling.", key);
            }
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
                return 0;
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
                return 0;
            }
            app.UseExceptionHandler();

            // Middleware
            if (app.Environment.IsDevelopment())
            {
                app.UseSwagger();
                app.UseSwaggerUI();
            }

            if (!app.Environment.IsDevelopment())
            {
                app.UseHttpsRedirection();
            }

            app.UseCors("ConfiguredClients");
            app.UseAuthentication();
            app.UseRateLimiter();
            app.UseAuthorization();

            app.MapControllers();

            await app.RunAsync();
            return 0;
        }
    }
}
