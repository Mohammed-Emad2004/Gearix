using System.ComponentModel.DataAnnotations;
using System.Data;
using System.Text;
using Microsoft.AspNetCore.Identity;
using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using Shopify.Application.DTO.Auth;
using Shopify.Infrastructure.Identity;
using Shopify.Infrastructure.Persistence;

const string database = "GearixCheckoutIntegrationTest";
if (args.Length != 0 || Console.IsInputRedirected ||
    Environment.GetEnvironmentVariable("ASPNETCORE_ENVIRONMENT") != "Development" ||
    Environment.GetEnvironmentVariable("DOTNET_ENVIRONMENT") is string environment && environment != "Development")
{
    Console.Error.WriteLine("Run interactively in Development from the API project directory.");
    return 1;
}

try
{
    var config = new ConfigurationBuilder().SetBasePath(Directory.GetCurrentDirectory())
        .AddJsonFile("appsettings.json").AddJsonFile("appsettings.Development.json", optional: true)
        .AddUserSecrets<Program>().AddEnvironmentVariables().Build();
    var target = new SqlConnectionStringBuilder(config.GetConnectionString("CS"));
    if (target.DataSource != "." || target.InitialCatalog != database || !target.IntegratedSecurity ||
        target.AttachDBFilename.Length != 0 || target.FailoverPartner.Length != 0)
        throw new InvalidOperationException();
    await using var connection = new SqlConnection(target.ConnectionString);
    await connection.OpenAsync();
    using var check = connection.CreateCommand();
    check.CommandText = "SELECT @@SERVERNAME, DB_NAME(), CONVERT(nvarchar(32), DATABASEPROPERTYEX(DB_NAME(),'Status')), CONNECTIONPROPERTY('auth_scheme')";
    using (var reader = await check.ExecuteReaderAsync())
    {
        if (!await reader.ReadAsync() || reader.GetString(0) != "AmirMohamed" ||
            reader.GetString(1) != database || reader.GetString(2) != "ONLINE" ||
            reader.GetString(3) is not ("NTLM" or "KERBEROS"))
            throw new InvalidOperationException();
    }
    Console.WriteLine("Verified AmirMohamed / GearixCheckoutIntegrationTest ONLINE with Windows authentication.");
    Console.Write("Local Admin email: ");
    var email = Console.ReadLine()?.Trim() ?? "";
    Console.Write("Local Admin password (hidden): ");
    var password = new StringBuilder();
    while (true)
    {
        var key = Console.ReadKey(intercept: true);
        if (key.Key == ConsoleKey.Enter) break;
        if (key.Key == ConsoleKey.Backspace && password.Length > 0) password.Length--;
        if (!char.IsControl(key.KeyChar)) password.Append(key.KeyChar);
    }
    Console.WriteLine();
    var login = new LoginDTO { Email = email, Password = password.ToString() };
    password.Clear();
    Validator.ValidateObject(login, new ValidationContext(login), true);

    var services = new ServiceCollection();
    services.AddLogging();
    services.AddDbContext<AppDbContext>(o => o.UseSqlServer(connection));
    services.AddIdentityCore<ApplicationUser>().AddRoles<IdentityRole>().AddEntityFrameworkStores<AppDbContext>();
    await using var provider = services.BuildServiceProvider();
    await using var scope = provider.CreateAsyncScope();
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    var users = scope.ServiceProvider.GetRequiredService<UserManager<ApplicationUser>>();
    var roles = scope.ServiceProvider.GetRequiredService<RoleManager<IdentityRole>>();
    await using var tx = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
    if (await users.FindByEmailAsync(email) != null || await users.FindByNameAsync(email) != null)
    {
        Console.Error.WriteLine("Account already exists. Provisioning aborted.");
        return 1;
    }
    var role = await roles.FindByNameAsync("Admin");
    bool createdRole = role == null;
    if (role == null)
    {
        role = new IdentityRole("Admin");
        Require(await roles.CreateAsync(role));
    }
    var user = new ApplicationUser { Email = email, UserName = email, FirstName = "Local", LastName = "Test" };
    Require(await users.CreateAsync(user, login.Password));
    Require(await users.AddToRoleAsync(user, "Admin"));
    await tx.CommitAsync();
    Console.WriteLine($"Created user {user.Id}. Role {role.Id}. Created role: {createdRole}.");
    return 0;
}
catch (Exception error)
{
    Console.Error.WriteLine($"Provisioning failed ({error.GetType().Name}).");
    return 1;
}

static void Require(IdentityResult result)
{
    if (!result.Succeeded)
    {
        Console.Error.WriteLine(string.Join(", ", result.Errors.Select(e => e.Code)));
        throw new InvalidOperationException();
    }
}
