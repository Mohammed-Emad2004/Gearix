using System;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.IdentityModel.Tokens;
using Shopify.Api.Fillters;
using Shopify.Application.IReposatory;
using Shopify.Application.Services;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;
using Shopify.Infrastructure.Reposatory;
using Shopify.Infrastructure.Services;
using Shopify.Api.Auth;

namespace Shopify.Api
{
    public class Program
    {
        public static void Main(string[] args)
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

            // Database
            builder.Services.AddDbContext<AppDbContext>(options =>
            {
                options.UseSqlServer(
                    builder.Configuration.GetConnectionString("CS")
                );
            });

            // Identity
            builder.Services.AddIdentity<ApplicationUser, IdentityRole>()
                .AddEntityFrameworkStores<AppDbContext>()
                .AddDefaultTokenProviders();

            // JWT Configuration
            var secretKey = builder.Configuration["Jwt:SecretKey"];

            if (string.IsNullOrWhiteSpace(secretKey))
            {
                throw new InvalidOperationException(
                    "JWT SecretKey is missing from configuration."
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

            // Recommendation Service Integration
            var recBaseUrl = builder.Configuration["RecommendationService:BaseUrl"] ?? "http://localhost:8000";
            var recTimeout = int.TryParse(builder.Configuration["RecommendationService:TimeoutSeconds"], out var tSec) ? tSec : 5;

            builder.Services.AddHttpClient<IRecommendationService, RecommendationService>(client =>
            {
                client.BaseAddress = new Uri(recBaseUrl);
                client.Timeout = TimeSpan.FromSeconds(recTimeout);
            });

            var app = builder.Build();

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

            app.UseAuthentication();
            app.UseAuthorization();

            app.MapControllers();

            app.Run();
        }
    }
}
