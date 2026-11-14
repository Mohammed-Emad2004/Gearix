# Gearix ASP.NET Core Development Event Log fix

## Confirmed cause

The Development API started on `http://0.0.0.0:5221`, but requests to `GET /api/Product` closed without an HTTP response. The process remained alive. Its request stack trace showed `Microsoft.Extensions.Logging.EventLog.EventLogLogger` attempting to write an EF Core warning to the Windows `.NET Runtime` Event Log source. Windows returned `Win32Exception (5): Access is denied`; logging then raised `AggregateException` during request processing, including Kestrel's error logging. This is the confirmed cause of the connection closure.

The API did not register Event Log explicitly in `Program.cs`; the Windows default logging setup supplied the provider. There is no `appsettings.Development.json`. The `http` launch profile selects `Development` and binds `0.0.0.0:5221`.

## Change

Only `Shopify-Backend-API/Shopify.Api/Program.cs` was changed in application source. Immediately after `WebApplication.CreateBuilder(args)`, Development now clears the default logging providers and registers Console and Debug. The conditional runs only when `builder.Environment.IsDevelopment()`. Non-Development logging registration and HTTPS behavior are unchanged. No SQL Server, FastAPI, Flutter, authentication, or API contract files were changed for this fix.

An initial Development-only `AddFilter("EventLog", LogLevel.None)` attempt did not suppress the provider; the same exception recurred. It was replaced by the explicit provider list above.

## Verification

| Check | Actual result |
|---|---|
| API build: `dotnet build .\Shopify.Api\Shopify.Api.csproj --no-restore -m:1 -nr:false -v:minimal` | PASS, 0 warnings, 0 errors on final build |
| Auth tests: `dotnet test .\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -m:1 -nr:false -v:minimal` | PASS, 12/12 |
| Recommendation tests: `dotnet test .\Shopify.Recommendation.Tests\Shopify.Recommendation.Tests.csproj --no-restore -m:1 -nr:false -v:minimal` | PASS, 50/50 |
| API startup | PASS, Development, listening on `http://0.0.0.0:5221` |
| Three successive `GET http://127.0.0.1:5221/api/Product` requests | HTTP 500 each; the connection no longer closes unexpectedly |
| API process after the requests | Still listening on port 5221 (PID 12876 at verification) |
| Product count | NOT VERIFIED; no successful catalog response |

## Remaining issue outside this change

With Event Log no longer masking the error, Console logging shows the Product API failing to connect to SQL Server database `Shopify` on the configured local server. The inner exception is: `The instance of SQL Server you attempted to connect to requires encryption but this machine does not support it.` This is a separate database/client environment failure and explains the current HTTP 500. No database or connection-string setting was changed. FastAPI cannot load the catalog while this endpoint returns 500; its configuration and process were not changed in this task.

The backend repository already contained extensive uncommitted user changes before this task. Only the stated `Program.cs` edit was made within that repository for this fix; no Git reset, clean, stash, commit, or push was performed.
