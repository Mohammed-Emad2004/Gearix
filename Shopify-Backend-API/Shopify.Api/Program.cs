using Microsoft.EntityFrameworkCore;
using Shopify.Api.Extensions;
using Shopify.Api.Filters;
using Shopify.Api.Services;
using Shopify.Application.Interfaces;
using Shopify.Application.Services;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Repositories;

namespace Shopify.Api;

public class Program
{
    private static readonly string[] WorkerFlagKeys =
    [
        "ReservationExpiration:WorkerEnabled",
        "PaymentReconciliation:WorkerEnabled",
        "PaymentWebhookRetry:WorkerEnabled",
        "RefundReconciliation:WorkerEnabled",
        "PaymentNotifications:WorkerEnabled",
    ];

    internal static IServiceCollection AddReservationExpirationWorker(
        IServiceCollection services,
        IConfiguration configuration) =>
        AddControlledWorker<OrderReservationExpirationService>(
            services,
            configuration,
            "ReservationExpiration:WorkerEnabled");

    internal static bool IsWorkerEnabled(IConfiguration configuration, string key) =>
        configuration.GetValue<bool?>(key) ?? true;

    internal static IServiceCollection AddControlledWorker<T>(
        IServiceCollection services,
        IConfiguration configuration,
        string key) where T : class, IHostedService
    {
        if (IsWorkerEnabled(configuration, key))
            services.AddHostedService<T>();
        return services;
    }

    public static async Task<int> Main(string[] args)
    {
        var builder = WebApplication.CreateBuilder(args);

        // Windows Event Log source may be unavailable to non-admin developers.
        if (builder.Environment.IsDevelopment())
        {
            builder.Logging.ClearProviders();
            builder.Logging.AddConsole();
            builder.Logging.AddDebug();
        }

        builder.Services.AddControllers();
        builder.Services.AddProblemDetails();
        builder.Services.AddGearixCors(builder.Configuration);
        builder.Services.AddDbContext<AppDbContext>(options =>
            options.UseSqlServer(builder.Configuration.GetConnectionString("CS")));

        builder.Services.AddGearixCheckout(builder.Configuration, builder.Environment);
        builder.Services.AddGearixAuthenticationAndAuthorization(builder.Configuration);
        builder.Services.AddGearixSwagger();

        builder.Services.AddScoped<IProductRepository, ProductRepository>();
        builder.Services.AddScoped<IProductService, ProductService>();
        builder.Services.AddScoped<ProductIdValidation>();

        builder.Services.AddGearixPaymentsAndRefunds(builder.Configuration, builder.Environment);
        builder.Services.AddGearixRateLimiting();
        builder.Services.AddGearixRecommendations(builder.Configuration);

        var app = builder.Build();

        foreach (var key in WorkerFlagKeys)
        {
            if (!IsWorkerEnabled(builder.Configuration, key))
                app.Logger.LogWarning("Worker disabled by {ConfigurationKey}. Review pending work before re-enabling.", key);
        }

        if (await app.TryHandleAuditProvisioningAsync(args))
            return 0;

        app.UseExceptionHandler();

        if (app.Environment.IsDevelopment())
        {
            app.UseSwagger();
            app.UseSwaggerUI();
        }
        else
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
