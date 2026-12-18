using System.Reflection;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.ApplicationParts;
using Microsoft.AspNetCore.Mvc.Controllers;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Shopify.Api;
using Shopify.Api.Controllers;
using Shopify.Api.Services;
using Xunit;

namespace Shopify.Auth.Tests;

public sealed class ReservationExpirationWorkerRegistrationTests
{
    [Theory]
    [InlineData(null, true)]
    [InlineData("true", true)]
    [InlineData("false", false)]
    public void WorkerRegistrationDefaultsToEnabledAndHonorsExplicitSetting(
        string? configuredValue, bool expectedEnabled)
    {
        var settings = new Dictionary<string, string?>();
        if (configuredValue is not null)
            settings["ReservationExpiration:WorkerEnabled"] = configuredValue;

        var configuration = new ConfigurationBuilder().AddInMemoryCollection(settings).Build();
        var services = new ServiceCollection();

        Program.AddReservationExpirationWorker(services, configuration);

        Assert.Equal(expectedEnabled, services.Any(service =>
            service.ServiceType == typeof(IHostedService) &&
            service.ImplementationType == typeof(OrderReservationExpirationService)));
    }

    [Fact]
    public void DisablingWorkerLeavesApiControllerEndpointsRegisteredAndDiscoverable()
    {
        var services = new ServiceCollection();
        var mvc = services.AddControllers();
        mvc.PartManager.ApplicationParts.Add(new AssemblyPart(typeof(OrdersController).Assembly));
        var configuration = new ConfigurationBuilder()
            .AddInMemoryCollection(new Dictionary<string, string?>
            {
                ["ReservationExpiration:WorkerEnabled"] = "false"
            })
            .Build();

        Program.AddReservationExpirationWorker(services, configuration);

        Assert.DoesNotContain(services, service =>
            service.ServiceType == typeof(IHostedService) &&
            service.ImplementationType == typeof(OrderReservationExpirationService));
        Assert.Contains(services, service => service.ServiceType == typeof(IControllerActivator));

        var feature = new ControllerFeature();
        mvc.PartManager.PopulateFeature(feature);
        Assert.Contains(feature.Controllers, controller => controller == typeof(OrdersController));
        Assert.NotNull(typeof(OrdersController).GetCustomAttribute<RouteAttribute>());
    }
}
