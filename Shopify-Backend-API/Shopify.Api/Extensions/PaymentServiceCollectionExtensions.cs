using System.Net.Mail;
using Shopify.Api.Services;
using Shopify.Application.Services;
using Shopify.Infrastructure.Services;

namespace Shopify.Api.Extensions;

internal static class PaymentServiceCollectionExtensions
{
    public static IServiceCollection AddGearixPaymentsAndRefunds(
        this IServiceCollection services,
        IConfiguration configuration,
        IHostEnvironment environment)
    {
        services.Configure<MultiPaymentOptions>(configuration.GetSection("MultiPayment"));
        var multiPaymentOptions = configuration.GetSection("MultiPayment").Get<MultiPaymentOptions>() ?? new MultiPaymentOptions();
        services.AddSingleton(multiPaymentOptions);
        services.AddScoped<IEgyptianBankDirectoryRepository, EgyptianBankDirectoryRepository>();
        services.AddScoped<IPaymentNotificationRepository, PaymentNotificationRepository>();

        var paymentOptions = configuration.GetSection("Payments").Get<PaymentGatewayOptions>() ?? new PaymentGatewayOptions();
        paymentOptions.SchemaReady = bool.TryParse(configuration["Payments:SchemaReady"], out var paymentSchemaReady) && paymentSchemaReady;
        paymentOptions.SuccessUrl = configuration["Payments:SuccessUrl"];
        paymentOptions.CancelUrl = configuration["Payments:CancelUrl"];
        var stripeSecrets = new StripeSecrets
        {
            SecretKey = configuration["Stripe:SecretKey"],
            WebhookSecret = configuration["Stripe:WebhookSecret"],
        };

        var refundOptions = configuration.GetSection("Refunds").Get<RefundOptions>() ?? new RefundOptions();
        refundOptions.SchemaReady = bool.TryParse(configuration["Refunds:SchemaReady"], out var refundsSchemaReady) && refundsSchemaReady;
        refundOptions.ExpectedAccountId = configuration["Stripe:ExpectedAccountId"];

        var notificationOptions = configuration.GetSection("PaymentNotifications").Get<PaymentNotificationOptions>() ?? new PaymentNotificationOptions();
        notificationOptions.EmailProvider = configuration["PaymentNotifications:EmailProvider"] ?? "DevelopmentFile";
        notificationOptions.SendGridApiKey = configuration["PaymentNotifications:SendGrid:ApiKey"];
        notificationOptions.SendGridFromAddress = configuration["PaymentNotifications:SendGrid:FromAddress"];
        notificationOptions.SendGridFromName = configuration["PaymentNotifications:SendGrid:FromName"];
        notificationOptions.AllowedRecipientEmail = configuration["PaymentNotifications:SendGrid:AllowedRecipientEmail"];

        ValidateRefundConfiguration(configuration, paymentOptions, refundOptions, stripeSecrets);
        ValidatePaymentConfiguration(configuration, environment, paymentOptions, stripeSecrets);

        var notificationsEnabled = multiPaymentOptions.Enabled && multiPaymentOptions.SnplEnabled &&
            multiPaymentOptions.NotificationsEnabled && paymentOptions.Enabled && paymentOptions.SchemaReady;
        notificationOptions.Enabled = notificationsEnabled;
        if (notificationsEnabled)
            ValidateNotificationConfiguration(environment, notificationOptions);

        services.AddSingleton(paymentOptions);
        services.AddSingleton(refundOptions);
        services.AddSingleton(notificationOptions);

        if (string.Equals(notificationOptions.EmailProvider, "SendGrid", StringComparison.OrdinalIgnoreCase))
            services.AddHttpClient<IEmailSender, SendGridEmailSender>(client => client.Timeout = TimeSpan.FromSeconds(20));
        else if (environment.IsDevelopment())
            services.AddSingleton<IEmailSender, DevelopmentFileEmailSender>();
        else
            services.AddSingleton<IEmailSender, DisabledEmailSender>();

        if (notificationsEnabled)
            Program.AddControlledWorker<PaymentNotificationWorker>(services, configuration, "PaymentNotifications:WorkerEnabled");

        services.AddSingleton(TimeProvider.System);
        services.AddSingleton<PaymentLifecycleMetrics>();
        services.AddSingleton(stripeSecrets);
        services.AddHttpClient("StripeGateway", client => client.Timeout = Timeout.InfiniteTimeSpan);
        services.AddHttpClient("StripeRefundGateway", client => client.Timeout = TimeSpan.FromSeconds(30));
        services.AddScoped<IPaymentGateway>(sp =>
        {
            if (!paymentOptions.Enabled)
                return new DisabledPaymentGateway();
            if (string.Equals(paymentOptions.Provider, "Mock", StringComparison.OrdinalIgnoreCase))
                return new MockPaymentGateway();
            return new StripePaymentGateway(
                stripeSecrets,
                paymentOptions,
                sp.GetRequiredService<IHttpClientFactory>());
        });

        services.AddScoped<IPaymentRepository, PaymentRepository>();
        services.AddScoped<IRefundRepository, RefundRepository>();
        services.AddScoped<IAdminDashboardRepository, AdminDashboardRepository>();
        services.AddScoped<IAdminDashboardService, AdminDashboardService>();
        services.AddScoped<IRefundGateway, StripeRefundGateway>();
        services.AddScoped<IGatewayRefundReader>(sp => sp.GetRequiredService<IRefundGateway>());
        services.AddScoped<IRefundService, RefundService>();
        services.AddScoped<IRefundWebhookHandler, RefundWebhookHandler>();
        Program.AddControlledWorker<RefundReconciliationService>(services, configuration, "RefundReconciliation:WorkerEnabled");
        services.AddScoped<IPaymentWebhookInboxRepository>(sp => (IPaymentWebhookInboxRepository)sp.GetRequiredService<IPaymentRepository>());
        services.AddScoped<IPaymentService, PaymentService>();
        Program.AddControlledWorker<PaymentWebhookRetryService>(services, configuration, "PaymentWebhookRetry:WorkerEnabled");
        Program.AddControlledWorker<PaymentReconciliationService>(services, configuration, "PaymentReconciliation:WorkerEnabled");
        return services;
    }

    private static void ValidateRefundConfiguration(
        IConfiguration configuration,
        PaymentGatewayOptions paymentOptions,
        RefundOptions refundOptions,
        StripeSecrets stripeSecrets)
    {
        if (!refundOptions.Enabled)
            return;

        var restrictedRefundKeyConfirmed =
            bool.TryParse(configuration["Stripe:RestrictedKeyPermissionsConfirmed"], out var confirmed) && confirmed;
        var valid = paymentOptions.Enabled && paymentOptions.SchemaReady && refundOptions.SchemaReady &&
            StripeConfigurationValidator.IsTestApiKey(stripeSecrets.SecretKey, restrictedRefundKeyConfirmed) &&
            refundOptions.ExpectedAccountId is { Length: 21 } expectedAccount &&
            expectedAccount.StartsWith("acct_", StringComparison.Ordinal) &&
            refundOptions.DispatchWindowMinutes is >= 1 and <= 60 &&
            refundOptions.MinAbsenceCoolingMinutes > refundOptions.DispatchWindowMinutes &&
            refundOptions.MaxAutoProbeAttempts is >= 1 and <= 12 &&
            refundOptions.MaxUnknownDurationMinutes is > 0 and <= 30 &&
            refundOptions.MaxPendingHours is > 0 and <= 72;

        if (!valid)
            throw new InvalidOperationException("Refund configuration is incomplete or unsafe; refunds remain disabled.");
    }

    private static void ValidatePaymentConfiguration(
        IConfiguration configuration,
        IHostEnvironment environment,
        PaymentGatewayOptions paymentOptions,
        StripeSecrets stripeSecrets)
    {
        if (!paymentOptions.Enabled)
            return;

        var webhookVersion = configuration["Stripe:WebhookApiVersion"];
        var rotationConfirmed = bool.TryParse(configuration["Stripe:WebhookSecretRotationConfirmed"], out var rotated) && rotated;
        var restrictedKeyPermissionsConfirmed =
            bool.TryParse(configuration["Stripe:RestrictedKeyPermissionsConfirmed"], out var permissionsConfirmed) && permissionsConfirmed;
        var mockSelected = string.Equals(paymentOptions.Provider, "Mock", StringComparison.OrdinalIgnoreCase);
        var secureUrls = Uri.TryCreate(paymentOptions.SuccessUrl, UriKind.Absolute, out var successUri) &&
            Uri.TryCreate(paymentOptions.CancelUrl, UriKind.Absolute, out var cancelUri) &&
            ((environment.IsDevelopment() && successUri.IsLoopback && cancelUri.IsLoopback) ||
             (successUri.Scheme == Uri.UriSchemeHttps && cancelUri.Scheme == Uri.UriSchemeHttps));
        var stripeValid = string.Equals(paymentOptions.Provider, "Stripe", StringComparison.OrdinalIgnoreCase) &&
            StripeConfigurationValidator.IsValid(
                stripeSecrets,
                webhookVersion,
                rotationConfirmed,
                restrictedKeyPermissionsConfirmed) &&
            secureUrls;
        var mockValid = mockSelected && environment.IsDevelopment() && secureUrls;

        if (!paymentOptions.SchemaReady || !(stripeValid || mockValid) ||
            string.IsNullOrWhiteSpace(paymentOptions.SuccessUrl) ||
            !paymentOptions.SuccessUrl.Contains("{CHECKOUT_SESSION_ID}", StringComparison.Ordinal) ||
            paymentOptions.RequestTimeoutSeconds is < 3 or > 60 ||
            paymentOptions.WebhookToleranceSeconds is < 60 or > 600 ||
            paymentOptions.SessionLifetimeMinutes is < 30 or > 1440 ||
            paymentOptions.ResolutionGraceMinutes is < 0 or > 60 ||
            paymentOptions.ReconciliationIntervalSeconds is < 10 or > 3600 ||
            paymentOptions.ReconciliationBatchSize is < 1 or > 200 ||
            paymentOptions.WebhookBatchSize is < 1 or > 100 ||
            paymentOptions.WebhookPollIntervalSeconds is < 1 or > 60 ||
            paymentOptions.WebhookLeaseSeconds is < 30 or > 300)
        {
            throw new InvalidOperationException(
                "Payment configuration is incomplete or incompatible; payments remain disabled until corrected.");
        }
    }

    private static void ValidateNotificationConfiguration(
        IHostEnvironment environment,
        PaymentNotificationOptions options)
    {
        var developmentFileSelected = string.Equals(options.EmailProvider, "DevelopmentFile", StringComparison.OrdinalIgnoreCase);
        var sendGridSelected = string.Equals(options.EmailProvider, "SendGrid", StringComparison.OrdinalIgnoreCase);
        var sendGridConfigured = !string.IsNullOrWhiteSpace(options.SendGridApiKey) &&
            MailAddress.TryCreate(options.SendGridFromAddress, out var configuredFrom) &&
            string.Equals(configuredFrom.Address, options.SendGridFromAddress, StringComparison.OrdinalIgnoreCase) &&
            MailAddress.TryCreate(options.AllowedRecipientEmail, out var configuredRecipient) &&
            string.Equals(configuredRecipient.Address, options.AllowedRecipientEmail, StringComparison.OrdinalIgnoreCase);

        if ((!developmentFileSelected || !environment.IsDevelopment()) &&
            (!sendGridSelected || !sendGridConfigured))
        {
            throw new InvalidOperationException("Payment notification sender configuration is incomplete or unsafe.");
        }

        if (options.PollIntervalSeconds is < 10 or > 3600 ||
            options.BatchSize is < 1 or > 100 ||
            options.LeaseSeconds is < 30 or > 600 ||
            options.MaximumAttempts is < 1 or > 12 ||
            !Uri.TryCreate(options.ClientBaseUrl, UriKind.Absolute, out var clientUri) ||
            !string.IsNullOrEmpty(clientUri.UserInfo) ||
            clientUri.Scheme is not ("http" or "https") ||
            (!environment.IsDevelopment() && clientUri.Scheme != Uri.UriSchemeHttps) ||
            (environment.IsDevelopment() && clientUri.Scheme == Uri.UriSchemeHttp && !clientUri.IsLoopback))
        {
            throw new InvalidOperationException("Payment notification configuration is incomplete or unsafe.");
        }
    }
}
