# Gearix Backend Stabilization Report

**Date:** 2026-11-06  
**Scope:** ASP.NET Core runtime, configured SQL Server, Python recommendation service, and recommendation GET endpoints. No source/configuration, SQL data/schema, certificates, migrations, or Python service data were changed. No POST/PUT/PATCH/DELETE requests were sent.

| Component/Test | Status | Evidence |
|---|---|---|
| ASP.NET Core Startup | PASS | Live Shopify.Api Kestrel process listened on 5221 and 7079 and served API requests. A second launch/build could not replace locked output DLLs. |
| Swagger | PASS | GET https://localhost:7079/swagger/index.html returned HTTP 200 using Python's configured CA verification. Development-only Swagger is enabled, confirming Development behavior for the live instance. |
| SQL Server Connection | PASS | GET /api/Product returned 50 records through the configured API/database path. SQL Server service and port 1433 are active. Standalone metadata queries were inconclusive due diagnostic-client TLS/SSPI failures. |
| Product API | PASS | HTTPS GET /api/Product returned HTTP 200 and 50 actual product records; IDs were captured before recommendation requests. |
| Python Health | PASS | GET http://127.0.0.1:8000/health returned HTTP 200, healthy, model_loaded=true, products_count=50. |
| Python Readiness | PASS | GET http://127.0.0.1:8000/health/ready returned HTTP 200, ready, products_count=50. |
| Direct Replacements API | PASS | HTTPS GET /api/Recommendations/replacements/1 returned HTTP 200 and 2 valid results with track=direct_replacement. |
| Purchase Alternatives API | PASS | HTTPS GET /api/Recommendations/alternatives/1 returned HTTP 200 and 5 valid results with track=purchase_alternative. |

## 1. Current Environment

- Startup project: Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj; target framework net9.0.
- Installed SDKs: .NET 9.0.320, 10.0.100-rc.2.25502.107, and 10.0.303. The selected CLI SDK was 10.0.303. .NET 9 runtime 9.0.22 is installed.
- Visual Studio Community 18 and Build Tools are installed. Visual Studio Community MSBuild was used after the CLI build attempt failed without useful diagnostic details.
- Existing profiles in Shopify.Api/Properties/launchSettings.json: http at http://localhost:5221; https at https://localhost:7079 and http://localhost:5221; IIS Express at 49869 / SSL 44335. Both Project profiles set ASPNETCORE_ENVIRONMENT=Development.
- No appsettings.Development.json exists. appsettings.json configures SQL Server local default instance (Server=.), database Shopify, integrated Windows authentication and TrustServerCertificate=True. Credentials are omitted.
- Program.cs requires a non-empty effective Jwt:SecretKey. A user-secrets entry for this key exists; its value was not read or disclosed. No relevant environment overrides were present.
- Recommendation client fallback in Program.cs is http://localhost:8000 with 5-second timeout. The Python service .env config is Development, host 127.0.0.1, port 8000, backend host localhost, port 7079, and products endpoint /api/Product. A CA file is configured and was used for TLS verification; its path/value is omitted.
- SQL Server services MSSQLSERVER and MSSQL$MSSQLSERVER01 were running; a SQL listener was observed on TCP 1433. Configured Server=. targets the local default instance.

## 2. ASP.NET Core Startup Results

At audit time, a live process named Shopify.Api listened on 127.0.0.1:5221 and 127.0.0.1:7079, plus IPv6 loopback addresses. Its start time was 11:25 on the audit date. Swagger, products and both recommendation endpoints responded successfully over HTTPS. Swagger is configured only in Development, which confirms Development behavior for this live instance.

A second launch/build attempt used the existing http profile:

    dotnet run --project Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj --launch-profile http --no-restore
    Using launch settings from ...\launchSettings.json...
    Building...
    The build failed. Fix the build errors and run again.

The CLI did not emit the underlying detail. Visual Studio Community MSBuild built Domain, Application and Infrastructure, then failed copying API dependencies because the live process held them open. Exact underlying errors included:

- MSB3027: Could not copy Shopify.Infrastructure.dll; exceeded retry count of 10.
- MSB3021: Unable to copy Shopify.Infrastructure.dll; the process cannot access the file because it is being used by another process.
- The same MSB3027 / MSB3021 errors occurred for Shopify.Application.dll and Shopify.Domain.dll.

Therefore the current API runtime passes, but a fresh rebuild/restart was blocked by the already-running process locking Shopify.Api/bin/Debug/net9.0 assemblies. No server process was stopped. Swagger URL https://localhost:7079/swagger/index.html returned 200 (735-byte HTML response).

## 3. SQL Server Connectivity and Database Verification

### Verified

- The configured target is local default SQL Server instance . and database Shopify. SQL Server services were running and TCP 1433 was listening.
- HTTPS GET /api/Product returned HTTP 200 and 50 product records through the live API. The first record was ID 1, AMD Ryzen 5 5600, price 4500.0, stock 10, category ID 1. This demonstrates that the live API process can read the configured Products table/database using its effective identity/configuration.
- Python independently called the configured product API using its configured CA verification and loaded the same 50 products.
- Migration source Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs defines Identity and domain tables; model snapshot is AppDbContextModelSnapshot.cs. Program.cs does not auto-migrate or seed.

### Direct metadata query limitation

Standalone SQL metadata queries could not be completed with the available command-line/legacy client tools:

- sqlcmd -S . -d Shopify -E failed with: “Encryption not supported on the client”; “SSL Provider: No credentials are available in the security package”; and “Client unable to establish connection.”
- A read-only direct connection through PowerShell System.Data.SqlClient failed with: “The target principal name is incorrect. Cannot generate SSPI context.”
- Loading the API's Microsoft.Data.SqlClient.dll into Windows PowerShell failed with ReflectionTypeLoadException because dependent runtime types could not be loaded.

These are diagnostic-client failures, not evidence that the API's SQL access failed: the live API successfully returned database products. Products table availability is verified through API execution. Live existence/online status and columns for every Identity, Cart, Order and Category table, and a complete live-schema comparison to every EF entity, remain NOT VERIFIED by direct metadata query. No database or data was altered.

## 4. Python Service Runtime Results

The Python service was already listening on 127.0.0.1:8000 and was reused instead of launching a second copy on its occupied port. Results:

- GET /health: 200; status healthy; model_loaded=true; products_count=50.
- GET /health/ready: 200; status ready; products_count=50.
- A fresh read through ProductLoader using current .env settings returned 50 products and their IDs/names (IDs 1–50).
- Recommendations were returned through the ASP.NET proxy for both algorithm tracks, verifying model availability beyond health status.
- No model refresh was sent because /recommendations/refresh is POST and changes in-memory model state.

Relevant sources: recommendation-service/app/api/routes.py, app/models/schemas.py, app/main.py, app/services/model_manager.py, app/services/product_loader.py, and app/services/content_recommender.py.

## 5. ASP.NET Core ↔ Python Integration Results

Source flow: RecommendationsController → typed IRecommendationService / RecommendationService → Python POST /recommendations/similar. ASP.NET sends product_id, track, top_k and exclude_out_of_stock; it deserializes Python snake_case fields into RecommendationResponseDTO. Public ASP.NET response JSON is camelCase.

Product ID 1 was confirmed from live GET /api/Product before requests. All recommendation IDs were checked against that catalog. Names, reasons, stock/price, score range and expected track were verified. Non-empty results confirm that ASP.NET called a functioning Python model and returned actual recommendations.

| Request | HTTP | Track | Result count | Validation |
|---|---:|---|---:|---|
| GET /api/Recommendations/replacements/1 | 200 | direct_replacement | 2 | Both IDs occur in live catalog; scores in [0,1]; names/reasons and compatibility evidence returned. |
| GET /api/Recommendations/alternatives/1 | 200 | purchase_alternative | 5 | All IDs occur in live catalog; scores in [0,1]; names/reasons and alternative evidence returned. |

Input error validation, using valid source ID 1 and out-of-range topK=51:

- GET /api/Recommendations/replacements/1?topK=51 → 400, “topK must be between 1 and 50.”
- GET /api/Recommendations/alternatives/1?topK=51 → 400, “topK must be between 1 and 50.”

This verifies controller input validation. Python-unavailable and malformed-response paths were not induced. Source review shows Python non-success/unreachable conditions become an empty recommendation response in RecommendationService; malformed JSON/contract errors throw RecommendationResponseException and map to 502. That fallback is a code-level risk, not a tested runtime failure.

## 6. Acceptance Tests

| Test | Status | Verified response |
|---|---|---|
| Products API | PASS | GET /api/Product returned 200 and 50 actual product DTOs. |
| Direct Replacements | PASS | GET /api/Recommendations/replacements/1 returned 200 and 2 populated results for an ID confirmed in the current catalog. |
| Purchase Alternatives | PASS | GET /api/Recommendations/alternatives/1 returned 200 and 5 populated results for an ID confirmed in the current catalog. |

## 7. Exact Errors, Causes, and Prioritized Blockers

1. **Rebuild/restart blocked by active API file locks (High operational blocker, not a functional outage).** MSBuild could not overwrite output DLLs because the live Shopify.Api process had them open. The existing process is healthy and requests pass. Smallest proposed action: coordinate a normal stop of the existing API before a clean rebuild/restart, then rerun the existing profile. No project-file change is indicated.
2. **Standalone SQL metadata tooling could not negotiate TLS/SSPI (Medium verification limitation).** Exact errors are listed in Section 3. API SQL access succeeds; broader live-table verification is incomplete. Smallest proposed action: use a read-only query through the same Microsoft.Data.SqlClient runtime/provider and effective API identity after the running process is safely available for diagnostics. Do not change SQL or certificate settings based on these client errors alone.
3. **All three acceptance tests pass.** There is no functional blocker evidenced for Products, Direct Replacements, Purchase Alternatives, Python health/readiness, or the live proxy flow.

## 8. Minimum Proposed Fixes / Next Actions

No code or configuration fix is supported by the observed endpoint results. Minimum diagnostic follow-up:

1. Schedule a controlled stop/rebuild/restart of the currently running API to confirm a clean startup independently of the pre-existing listener.
2. Complete a read-only SQL catalog query with a client/provider compatible with the application's Microsoft.Data.SqlClient version, listing database state, required tables and columns. Keep the current connection string and TLS settings unchanged.
3. Optionally verify Python-unavailable behavior in an isolated test environment; do not take the active recommendation service down to induce failure.

No fixes were implemented.

## 9. Temporary Artifacts

Visual Studio MSBuild created/updated normal bin/Debug/net9.0 and obj build artifacts for backend projects. It did not modify tracked source/configuration. The detailed .NET CLI diagnostic log was written under %TEMP%\gearix-dotnet-diag.txt. No database or Python service data artifacts were generated.

## 10. Evidence Paths

- Startup and configuration: Shopify-Backend-API/Shopify.Api/Program.cs, appsettings.json, Properties/launchSettings.json, Shopify.Api.csproj.
- API endpoints/proxy: Shopify-Backend-API/Shopify.Api/Controllers/ProductController.cs, RecommendationsController.cs, Shopify.Infrastructure/Services/RecommendationService.cs.
- EF/database source: Shopify.Infrastructure/Persistence/AppDbContext.cs, Shopify.Domain/Entities/, Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs, AppDbContextModelSnapshot.cs.
- Python config/service: Shopify-Backend-API/recommendation-service/.env.example, app/core/config.py, app/main.py, app/api/routes.py, app/services/product_loader.py, app/services/model_manager.py, app/services/content_recommender.py.

