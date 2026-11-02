# BACKEND TECHNICAL AUDIT — Shopify Backend API (Gearix Hardware Store)

**Report type:** Evidence-based static source audit (read-only; no source files, migrations, configuration, or databases were modified)
**Date of audit:** 2026-10-30
**Repository root:** `Shopify-Backend-API/`
**Verification basis:** Static analysis of all source files in the repository. The live SQL Server database was **not** accessed; all schema statements are derived from entities, EF Core configuration, and migration files.

**Document set:**

| File | Sections covered |
|---|---|
| `BACKEND_TECHNICAL_AUDIT.md` (this file) | 1, 2, 3, 10, 12, 13, 14, 15, 17 |
| `DATABASE_ERD.md` | 4, 5, 6, 7 — Entity inventory, ERD, relationships, migrations |
| `API_ENDPOINT_CATALOG.md` | 8, 9 — Endpoint catalog, request/response contracts |
| `RECOMMENDATION_INTEGRATION_PLAN.md` | 11, 16 — Recommendation readiness + integration blueprint |
| `BACKEND_AUDIT_SUMMARY.md` | Condensed summary + phased action plan (Deliverable K) |

---

## 1. Executive Summary

The repository is an early-stage ASP.NET Core Web API for a hardware/e-commerce store. It implements **three business capabilities only**: user registration/login (JWT), product catalog read, and product create/update/delete. The domain layer and database schema contain additional tables (Cart, CartItem, Order, OrderItem) that have **no API, no service, and no repository** — they are dead schema today.

### 1.1 Project purpose and supported business features (verified)

- Register and log in users, returning a JWT (3-hour expiry) — `Shopify.Api/Controllers/AuthController.cs:28-148`
- List all products, get one product — `Shopify.Api/Controllers/ProductController.cs:22-41`
- Create (actually upsert), update, delete products — `Shopify.Api/Controllers/ProductController.cs:43-87`
- Categories exist only as a database table referenced by products; **there is no category endpoint, no seeding, and no way to create a category through the API** (verified by exhaustive controller inspection — only `AuthController` and `ProductController` exist).

### 1.2 Technology stack and versions (verified from `.csproj` files)

- .NET 9.0 (`net9.0`) across all 4 projects
- ASP.NET Core MVC controllers + `[ApiController]`
- EF Core 9.0.0 (SqlServer / Design / Tools), ASP.NET Core Identity 9.0.0
- JWT Bearer authentication 9.0.21, Swashbuckle 9.0.6, Microsoft.AspNetCore.OpenApi 9.0.21
- SQL Server (provider `Microsoft.EntityFrameworkCore.SqlServer`)

### 1.3 Architecture style

Clean-Architecture-style 4-project split (Api → Application → Domain, Api/Infrastructure → Application/Domain), but **only the Product aggregate is wired end-to-end**. There is no Unit of Work, no AutoMapper, no middleware pipeline beyond defaults, no background jobs, no caching, no tests, no Docker, no CI.

### 1.4 Findings by severity

| # | Finding | Severity | Evidence |
|---|---|---|---|
| 1 | `PUT /api/Product/{id}` and `DELETE /api/Product/{id}` have **no `[Authorize]`** — anonymous callers can modify or delete the catalog | **Critical** | `Shopify.Api/Controllers/ProductController.cs:59,72` (only line 44 has `[Authorize]`) |
| 2 | No endpoint or seed data for `Categories`; `Products.CategoryId` is a required FK → product creation fails with an unhandled FK violation (HTTP 500) unless the table was populated manually in the database | **Critical** | `Shopify.Domain/Entities/Product.cs:19`; `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs:232-238`; no `HasData` anywhere (verified in snapshot) |
| 3 | No global exception handler; DB exceptions surface as raw 500s with default error format | **High** | `Shopify.Api/Program.cs:122-138` (no `UseExceptionHandler`/`UseDeveloperExceptionPage`) |
| 4 | `POST /api/Product` is authorized to **any authenticated user** — no roles, no admin policy; Identity roles are registered but never used, seeded, or assigned | **High** | `Program.cs:34-36`; `ProductController.cs:44`; no `RoleManager`/`[Authorize(Roles=...)]` anywhere |
| 5 | Login uses `UserManager.CheckPasswordAsync`, which does **not** increment lockout counters → account lockout/brute-force protection is effectively disabled | **High** | `AuthController.cs:79-82` (SignInManager not used) |
| 6 | `Order`/`OrderItem`/`Cart`/`CartItem` tables exist but nothing in the API ever writes them → no interaction/purchase data will ever accumulate for recommendations | **High** (for roadmap) | `AppDbContext.cs:23-26`; no controller/service/repository references (verified by full-repo search) |
| 7 | Deleting a product **cascade-deletes** related `OrderItems` and `CartItems`, destroying order history | **High** | `InitialCreate.cs:259-264, 287-292` (`onDelete: Cascade`) |
| 8 | No pagination, filtering, search, or sorting on `GET /api/Product`; entire table returned with tracking enabled | **Medium** | `ProductReposatory.cs:77-82`; `ProductController.cs:22-30` |
| 9 | `UpdateProductDTO` has **zero validation attributes** (empty name, negative price, `CategoryId = 0` all accepted → FK violation → 500) | **Medium** | `Shopify.Application/DTO/UpdateProductDTO.cs:9-21` |
| 10 | Inconsistent response contracts: JSON DTOs, bare strings (`BadRequest("...")`), anonymous objects, and RFC 7807 `ValidationProblemDetails` mixed | **Medium** | `ProductController.cs:37,51,81-85`; `AuthController.cs:54` |
| 11 | No CORS, no rate limiting, no health checks, no request logging, no `ILogger` usage in application code | **Medium** | `Program.cs:122-138` |
| 12 | Duplicate-product race: upsert matches on `Name + CategoryId` with **no unique index** → concurrent creates produce duplicates | **Medium** | `ProductReposatory.cs:39-41`; no `HasIndex(...IsUnique)` in snapshot |
| 13 | No soft deletion, no audit columns, no timestamps on products; `Order.OrderDate`/`Cart.CreatedAt` are never assigned by any code path | **Medium** | `Order.cs:13`, `Cart.cs:14`; no writer code exists |
| 14 | Interface/implementation contract mismatch: `IProductRepository.GetByIdAsync` declares non-nullable `Product`, implementation returns `Product?` | **Low** | `IProductRepository.cs:14` vs `ProductReposatory.cs:88` |
| 15 | Naming/typos: `Reposatory`, `Fillters`, `productService.cs` vs class `ProductService`, `Unitprice` casing | **Low** | folders `Shopify.Infrastructure/Reposatory/`, `Shopify.Api/Fillters/` |
| 16 | `.http` file references a non-existent `/weatherforecast/` endpoint (template leftover) | **Informational** | `Shopify.Api/Shopify.Api.http:3` |
| 17 | Swagger is enabled **only** in Development; no response-type annotations, so generated docs are weakly typed | **Informational** | `Program.cs:125-129` |
| 18 | Registration restricted to `@gmail.com`/`@yahoo.com` emails and Egyptian mobile numbers — a hard business rule, not documented anywhere | **Informational** | `RegisterDTO.cs:18-20,29-30` |
| 19 | Exactly one migration (`20261015140239_InitialCreate`); snapshot matches current entity models (no pending model changes detected statically) | **Informational** | `Migrations/` folder (3 files) |
| 20 | Password policy relies on ASP.NET Identity defaults (min 6 chars etc.); no password strength configuration in code | **Low** | `Program.cs:34-36` (no `PasswordOptions`) |

### 1.5 Readiness for Recommendation System integration

**Partially ready (baseline only).** Sufficient today: product IDs, names, prices, descriptions, stock, and `CategoryId` are available via `GET /api/Product` — enough for a **content-based baseline** (category + price + description text similarity). **Not sufficient:** brand, technical specifications, images, reviews/ratings, views, cart events, and purchase events do not exist or are unreachable (see `RECOMMENDATION_INTEGRATION_PLAN.md`). Compatibility-based recommendations (socket, VRAM, RAM generation) are **impossible** with the current schema.

---

## 2. Repository and Technology Stack

### 2.1 File inventory (100% inspected)

All files below were read in full during this audit. Build artifacts (`bin/`, `obj/`), `.git/`, and `.vs/` were excluded (per `.gitignore`).

| File | Reviewed |
|---|---|
| `Shopify.sln` | ✅ |
| `Shopify.Api/Shopify.Api.csproj` | ✅ |
| `Shopify.Api/Program.cs` | ✅ |
| `Shopify.Api/Controllers/AuthController.cs` | ✅ |
| `Shopify.Api/Controllers/ProductController.cs` | ✅ |
| `Shopify.Api/Fillters/ProductIdValidation.cs` | ✅ |
| `Shopify.Api/appsettings.json` | ✅ (secrets redacted in this report) |
| `Shopify.Api/Properties/launchSettings.json` | ✅ |
| `Shopify.Api/Shopify.Api.http` | ✅ |
| `Shopify.Application/Shopify.Application.csproj` | ✅ |
| `Shopify.Application/DTO/ProductDTO.cs` | ✅ |
| `Shopify.Application/DTO/CreateProductDTO.cs` | ✅ |
| `Shopify.Application/DTO/UpdateProductDTO.cs` | ✅ |
| `Shopify.Application/DTO/Auth/RegisterDTO.cs` | ✅ |
| `Shopify.Application/DTO/Auth/LoginDTO.cs` | ✅ |
| `Shopify.Application/Services/IProductService.cs` | ✅ |
| `Shopify.Application/Services/productService.cs` | ✅ |
| `Shopify.Application/IReposatory/IProductRepository.cs` | ✅ |
| `Shopify.Domain/Shopify.Domain.csproj` | ✅ |
| `Shopify.Domain/Entities/Product.cs` | ✅ |
| `Shopify.Domain/Entities/Category.cs` | ✅ |
| `Shopify.Domain/Entities/Cart.cs` | ✅ |
| `Shopify.Domain/Entities/CartItem.cs` | ✅ |
| `Shopify.Domain/Entities/Order.cs` | ✅ |
| `Shopify.Domain/Entities/OrderItem.cs` | ✅ |
| `Shopify.Infrastructure/Shopify.Infrastructure.csproj` | ✅ |
| `Shopify.Infrastructure/Persistence/AppDbContext.cs` | ✅ |
| `Shopify.Infrastructure/Identity/ApplicationUser.cs` | ✅ |
| `Shopify.Infrastructure/Reposatory/ProductReposatory.cs` | ✅ |
| `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs` | ✅ |
| `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.Designer.cs` | ✅ (structure verified: 13 `ToTable` calls) |
| `Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs` | ✅ (full) |
| `.gitignore` | ✅ |

**Coverage statement:** every `.cs`, `.csproj`, `.sln`, `.json`, and `.http` file in the repository was inspected. No files were skipped. The **live database** and any `appsettings.Development.json`/user-secrets on the developer machine were **not** available → "Not verified" (see §17).

### 2.2 Project references (verified)

```
Shopify.Api ──► Shopify.Application ──► Shopify.Domain
Shopify.Api ──► Shopify.Infrastructure ──► Shopify.Application
                                     └──► Shopify.Domain
```

### 2.3 Configuration surface

- `appsettings.json` keys: `ConnectionStrings:CS` (value redacted — Windows integrated/trusted connection to a local server, **no password embedded**), `Jwt:Issuer`, `Jwt:Audience`, `Jwt:SecretKey` (committed value is an **empty string**; `UserSecretsId` is present in `Shopify.Api.csproj:7`, so the real secret is presumed to live in user-secrets — **Not verified**), `Logging`, `AllowedHosts`.
- Startup **fails fast** with `InvalidOperationException` if `Jwt:SecretKey` is missing — `Program.cs:41-46`. Same check in `AuthController.cs:109-115`.
- Launch profiles: `http://localhost:5221`, `https://localhost:7079` (+ http), IIS Express — `Properties/launchSettings.json:9,17`.
- No environment-specific settings files exist in the repo (`.gitignore:9` excludes `appsettings.Development.json`).

---

## 3. Architecture and Project Structure

### 3.1 Folder responsibilities (actual, not aspirational)

| Project / folder | Actual responsibility | Evidence |
|---|---|---|
| `Shopify.Api/Controllers` | 2 MVC controllers (Auth, Product) | file listing |
| `Shopify.Api/Fillters` | 1 action filter (`ProductIdValidation`) | `ProductIdValidation.cs` |
| `Shopify.Api` root | Composition root (`Program.cs`) — all DI, auth, Swagger | `Program.cs` |
| `Shopify.Application/DTO` | 5 DTOs (3 product, 2 auth) | folder listing |
| `Shopify.Application/Services` | `IProductService`/`ProductService` — manual DTO↔entity mapping | `productService.cs` |
| `Shopify.Application/IReposatory` | `IProductRepository` contract | `IProductRepository.cs` |
| `Shopify.Domain/Entities` | 6 POCOs: Product, Category, Cart, CartItem, Order, OrderItem | folder listing |
| `Shopify.Infrastructure/Persistence` | `AppDbContext : IdentityDbContext<ApplicationUser>` | `AppDbContext.cs` |
| `Shopify.Infrastructure/Identity` | `ApplicationUser` (+`FirstName`,`LastName`) | `ApplicationUser.cs` |
| `Shopify.Infrastructure/Reposatory` | `ProductReposatory` — the **only** repository | `ProductReposatory.cs` |
| `Shopify.Infrastructure/Migrations` | 1 migration + designer + snapshot | folder listing |

**Not present anywhere:** Unit of Work, MediatR, AutoMapper, FluentValidation, health checks, background services, message bus, Redis/cache, file storage, email sender, logging abstraction, tests, Dockerfile, CI config, README.

### 3.2 Dependency injection and service registration (all registrations, verified)

`Shopify.Api/Program.cs`:

- `AddControllers()` — line 23
- `AddDbContext<AppDbContext>` with `UseSqlServer(Configuration.GetConnectionString("CS"))` — lines 26-31 (scoped by default)
- `AddIdentity<ApplicationUser, IdentityRole>` + EF stores + token providers — lines 34-36 (**roles type registered, but no role is ever created, assigned, or checked — verified repo-wide**)
- JWT Bearer: issuer/audience/signing-key validation, `ClockSkew = Zero` — lines 48-79
- `AddEndpointsApiExplorer` + `AddSwaggerGen` with Bearer security definition — lines 82-109
- `AddScoped<IProductRepository, ProductReposatory>` — lines 112-114
- `AddScoped<IProductService, ProductService>` — lines 116-118
- `AddScoped<ProductIdValidation>` — line 120

**Middleware pipeline (in order):** Swagger (Development only) → `UseHttpsRedirection` → `UseAuthentication` → `UseAuthorization` → `MapControllers` (lines 125-136). Nothing else.

### 3.3 Request lifecycle (GET /api/Product/{id} as concrete example)

```
HTTP GET /api/Product/5
 1. Routing                 → route template "api/[controller]/{id:int:min(1)}"
 2. Model binding           → int id (route constraint enforces int, min 1)
 3. Action filter           → [ServiceFilter(typeof(ProductIdValidation))] runs first
                              (ProductController.cs:32; filter logic ProductIdValidation.cs:9-23.
                               Note: ActionArguments lookup is case-insensitive, so the "Id"
                               key matches the "id" parameter — verified against ASP.NET Core docs)
 4. Controller              → IProductService.GetByIdAsync(id)      (ProductController.cs:35)
 5. Service                 → maps entity → ProductDTO manually      (productService.cs:89-109)
 6. Repository              → _context.Products.FirstOrDefaultAsync  (ProductReposatory.cs:88-93)
 7. EF Core 9               → parameterized SQL against SQL Server
 8. Response                → Ok(dto) 200, or NotFound("Product not found.") 404 (bare string)
```

### 3.4 Architecture diagram (as implemented)

```mermaid
flowchart TD
    Client[HTTP Client / Swagger UI] -->|"HTTP/HTTPS :5221 / :7079"| Api[Shopify.Api<br/>Program.cs - composition root]

    subgraph Api_Layer[Shopify.Api]
        AuthC[AuthController<br/>api/Auth/Register, api/Auth/Login]
        ProdC[ProductController<br/>api/Product CRUD]
        Filter[ProductIdValidation<br/>action filter]
        Swagger[Swagger / SwaggerUI<br/>Development only]
    end

    Api --> AuthC
    Api --> ProdC
    ProdC -.ServiceFilter.-> Filter
    Api --> Swagger

    subgraph App_Layer[Shopify.Application]
        ProdSvc[IProductService / ProductService<br/>manual DTO mapping]
        ProdRepoIf[IProductRepository]
        DTOs[(DTOs: ProductDTO, CreateProductDTO,<br/>UpdateProductDTO, RegisterDTO, LoginDTO)]
    end

    AuthC -->|"UserManager and IConfiguration"| Identity[ASP.NET Core Identity<br/>JWT token issuance]
    ProdC --> ProdSvc
    ProdSvc --> DTOs
    ProdSvc --> ProdRepoIf

    subgraph Infra_Layer[Shopify.Infrastructure]
        ProdRepo[ProductReposatory]
        Ctx[(AppDbContext : IdentityDbContext)]
        Mig[(Migrations: InitialCreate only)]
        AppUser[ApplicationUser]
    end

    ProdRepoIf --> ProdRepo
    ProdRepo --> Ctx
    Ctx --> Mig
    Ctx --> AppUser

    subgraph Domain_Layer[Shopify.Domain]
        Ents[Entities: Product, Category,<br/>Cart, CartItem, Order, OrderItem]
    end

    Ctx -.->|"maps"| Ents
    ProdSvc -.->|"uses"| Ents

    Ctx -->|"EF Core 9 - parameterized SQL"| SQL[(SQL Server<br/>Database: Shopify)]

    JWT[(JWT SecretKey<br/>config / user-secrets)] -.-> AuthC
    JWT -.-> Api

    style Order fill:#555,stroke:#999,color:#fff
    style Cart fill:#555,stroke:#999,color:#fff
```

Greyed entities (`Order`, `Cart` — plus `OrderItem`, `CartItem`): **exist in the database schema but have no reachable code path** (no controller, service, or repository writes them).

### 3.5 External services and integrations

**None.** No SMTP, no payment gateway, no storage provider, no HTTP client (`IHttpClientFactory` is never registered), no third-party API calls. The only external dependency is SQL Server.

---

## 10. Product Catalog and Hardware Specification Audit (Deliverable F)

> Detailed attribute-by-attribute classification for a hardware store is in `RECOMMENDATION_INTEGRATION_PLAN.md` §1 (Product Catalog & Hardware Specification Audit). Summary below.

### 10.1 How the current implementation represents the product domain (verified)

| Concept | Implementation status | Evidence |
|---|---|---|
| Product | Implemented: `Id, Name, Price, Description, StockQuantity, CategoryId` | `Product.cs:11-20` |
| Category | Table + FK only; **no endpoint, no seed, no admin UI path** | `Category.cs`; no controller |
| Brand / manufacturer | **Not implemented** — no entity, column, or table | repo-wide verified |
| Prices & discounts | Single `decimal Price`; **no discount, sale price, or currency field** | `Product.cs:13` |
| Stock | `StockQuantity int`, incremented on upsert, **never decremented** (no checkout flow) | `ProductReposatory.cs:44` |
| Product images | **Not implemented** | verified |
| Product variants | **Not implemented** | verified |
| Technical specifications | **Not implemented** — not typed columns, not spec tables, not JSON; only free-text `Description` | `Product.cs:14` |
| Reviews & ratings | **Not implemented** | verified |
| Search / filter / sort | **Not implemented** — `GET /api/Product` returns the whole table | `ProductReposatory.cs:77-82` |
| Attributes / category-specific properties | **Not implemented** | verified |

### 10.2 Hardware specification storage mode

Answer to the required question: **(5) Not implemented.** There are no typed specification columns, no specification/attribute tables, no JSON columns, and specifications are not even embedded in a structured way in `Description` (free text, max length unbounded at `nvarchar(max)`, DTO-capped at 2000 chars).

Consequently, **every hardware attribute** the recommendation system needs (CPU socket, GPU VRAM, RAM generation, SSD interface/motherboard chipset, laptop panel size, etc.) is classified **Missing**, and product variants (color/capacity/model) are **Missing**. The full classification table and the minimum schema changes required are documented in `RECOMMENDATION_INTEGRATION_PLAN.md`.

---

## 12. Security Findings (Deliverable H)

All values (secrets, tokens, connection strings, passwords) are redacted; none are reproduced here.

| ID | Finding | Severity | Evidence | Notes |
|---|---|---|---|---|
| S-1 | **Anonymous write access**: `PUT`/`DELETE` on products lack `[Authorize]` | **Critical** | `ProductController.cs:59,72` (contrast line 44) | Any anonymous client can delete/modify the catalog |
| S-2 | **No authorization granularity**: only one `[Authorize]` exists; no roles, policies, or `[Authorize(Roles=...)]`; `IdentityRole` registered but unused | **High** | `Program.cs:34-36`; repo-wide search | Any logged-in user can POST products |
| S-3 | **Brute-force protection disabled**: login uses `CheckPasswordAsync` (no lockout counter increment) instead of `SignInManager.CheckPasswordSignInAsync` | **High** | `AuthController.cs:79-82` | `AccessFailedCount` never grows; lockout never triggers |
| S-4 | **No global exception handling** → unhandled `DbUpdateException` (e.g., FK violation on nonexistent `CategoryId`) returns a raw 500; response format undocumented | **High** | `Program.cs:122-138` | Error-handling contract: only explicit returns exist (see API catalog §Error Handling) |
| S-5 | **Input validation gap on update**: `UpdateProductDTO` has no DataAnnotations; negative prices / empty names / invalid CategoryId accepted | **Medium** | `UpdateProductDTO.cs:9-21` | POST DTO and Auth DTOs *are* annotated |
| S-6 | **No rate limiting** (no `AddRateLimiter`) on login/register | **Medium** | `Program.cs` (absent) | Amplifies S-3 |
| S-7 | **No CORS configuration** | **Medium** | `Program.cs` (absent) | Browser-based clients are blocked; also means no explicit origin allow-list policy exists |
| S-8 | **JWT**: HS256 symmetric key from config, 3-hour expiry, `ClockSkew = Zero`, issuer+audience validated, `jti` issued — but no refresh tokens, no revocation/logout, no `aud`/`iss` values committed | **Medium** | `AuthController.cs:93-147`; `Program.cs:57-79` | Config values in `appsettings.json:11-15` (secret committed as empty — good; presumed user-secrets — Not verified) |
| S-9 | **Connection string committed** in `appsettings.json` (local trusted connection, **no password embedded**; value redacted here) | **Low** | `appsettings.json:8-10` | Environment-specific override recommended; `TrustServerCertificate=True` noted in value |
| S-10 | **SQL injection**: none found — all data access is LINQ/EF Core; no `FromSqlRaw`, `ExecuteSqlRaw`, string-built SQL anywhere (verified repo-wide) | Informational | `ProductReposatory.cs` (all methods) | Parameterization guaranteed by EF |
| S-11 | **Over-posting/mass assignment**: mitigated — inputs bind only to DTOs (`CreateProductDTO`, `UpdateProductDTO`); `Id` not bindable from body (route `id` used) | Informational | `ProductController.cs:45,62` | `UpdateProductDTO.cs:11` shows Id explicitly commented out |
| S-12 | **File upload**: no file upload endpoints exist → no upload validation risks | Informational | verified | |
| S-13 | **Sensitive data exposure**: custom `BadRequest(string)`/`NotFound(string)` leak no internals; JWT-secret-missing path returns a 500 with a descriptive message | **Low** | `AuthController.cs:111-114` | |
| S-14 | **Logging of secrets/PII**: no application logging at all (no `ILogger` usage) — nothing is logged, so nothing sensitive leaks, but also zero security observability | **Medium** | verified repo-wide | Trade-off, not a positive |
| S-15 | **API docs exposure**: Swagger UI is Development-only | Informational | `Program.cs:125-129` | Correct default |
| S-16 | **Overly permissive input rules as business rules**: email limited to gmail/yahoo, phone to Egyptian networks — enforced by regex; not a vulnerability but a documented constraint | Informational | `RegisterDTO.cs:18-20,29-30`; `LoginDTO.cs:14-16` | |
| S-17 | **Internal recommendation service exposure** (future): no such service exists today; integration guidance in `RECOMMENDATION_INTEGRATION_PLAN.md` §2 (service-to-service auth, non-public routes) | Informational | n/a | |

---

## 13. Performance and Code Quality Findings (Deliverable I)

| ID | Finding | Severity | Impact | Evidence | Remediation |
|---|---|---|---|---|---|
| Q-1 | `GetAllAsync` returns **all** products, tracked, no `AsNoTracking`, no projection, no paging | **Medium** | Grows linearly; JSON payload + memory grow unbounded | `ProductReposatory.cs:77-82` | Add `AsNoTracking()`, projection, `Skip/Take` |
| Q-2 | Upsert query filters on `Name` (`nvarchar(max)`) + `CategoryId` with **no index** | **Medium** | Table scan on every product create | `ProductReposatory.cs:39-41` | Unique index on `(Name, CategoryId)` + rewrite |
| Q-3 | `ProductService.UpdateAsync` loads entity, mutates it, then repository loads it **again** (identity map returns the same instance) and calls `SetValues` on itself — redundant round trip and misleading code | **Low** | Extra query per update; confusing intent | `productService.cs:114-131`; `ProductReposatory.cs:124-129` | Single SaveChanges path |
| Q-4 | `DeleteAsync` in service fetches, maps DTO, then deletes via a **second fetch** | **Low** | Two queries per delete | `productService.cs:39-57` | Pass entity to repository |
| Q-5 | No `CancellationToken` propagation in any async method (controller → service → repository) | **Medium** | Client disconnects don't cancel DB work | all signatures in `IProductService.cs`, `IProductRepository.cs` | Add tokens end-to-end |
| Q-6 | No `ILogger<T>` anywhere; no request/response logging, no correlation IDs | **Medium** | Zero observability in production | verified repo-wide | Structured logging + middleware |
| Q-7 | Async usage itself is **correct** — no `.Result`/`.Wait()`/sync-over-async found (verified) | Informational | — | all files | — |
| Q-8 | DI lifetimes are consistent (scoped DbContext/repo/service/filter, no singletons capturing scoped services) | Informational | — | `Program.cs:112-120` | — |
| Q-9 | Manual DTO mapping repeated 4× in `ProductService` (GetById/GetAll/Delete/Create) — drift risk; no mapper | **Low** | Maintenance cost | `productService.cs` | Extract mapping helper |
| Q-10 | Validation inconsistency: DataAnnotations on 4 DTOs, **none** on `UpdateProductDTO`; manual `ModelState.IsValid` checks in Auth despite `[ApiController]` auto-validation (redundant but harmless) | **Medium** | Invalid updates reach DB | `UpdateProductDTO.cs`; `AuthController.cs:31,62` | Annotate update DTO |
| Q-11 | Race condition in upsert (read-then-insert, no transaction/unique constraint) | **Medium** | Duplicate products | `ProductReposatory.cs:37-56` | Unique index + retry |
| Q-12 | No optimistic concurrency (except Identity's own `ConcurrencyStamp`) | **Low** | Lost updates on concurrent edits | `AppDbContext.cs` | `RowVersion` if needed |
| Q-13 | Cascading deletes wipe order history when a product is removed | **High** | Data loss for analytics/recommendations | `InitialCreate.cs:287-292` | Restrict/soft-delete |
| Q-14 | No test project; zero automated coverage | **High** | No safety net for refactors | `Shopify.sln` (4 projects only) | See §14 |
| Q-15 | `ProductIdValidation` filter is redundant with the `{id:int:min(1)}` route constraint (both reject id ≤ 0); the filter's case-insensitive `"Id"` lookup works correctly — verified against ASP.NET Core `ActionArguments` semantics | **Low** | Dead-ish code | `ProductController.cs:31-32`; `ProductIdValidation.cs:12-14` | Remove or keep one |

**Design choices that are NOT labeled bugs:** single-project-per-layer Clean Architecture on a small codebase, manual mapping without AutoMapper, upsert semantics on product create (surprising but deliberate — see `productService.cs:20-34` calling `AddOrUpdateAsync`), and the gmail/yahoo restriction.

---

## 14. Testing and Operational Setup (Deliverable J)

### 14.1 Existing tests

**None.** The solution contains 4 projects; no test project, no xUnit/NUnit/MSTest references exist (verified in all `.csproj` and `Shopify.sln`). No tests were executed — therefore **no claim of passing tests is made**.

### 14.2 How to run the backend locally (inferred from project files; not executed in this audit)

- **SDK required:** .NET 9 SDK (`<TargetFramework>net9.0</TargetFramework>`, all 4 projects).
- **Run:** `dotnet run --project Shopify.Api` (or Visual Studio launch profiles `http`/`https`/`IIS Express` from `Properties/launchSettings.json`).
- **Swagger:** Development environment only → `https://localhost:7079/swagger`, `http://localhost:5221/swagger` (`Program.cs:125-129`; URLs from `launchSettings.json:9,17`).
- **SQL Server:** required. Connection target is configured via `ConnectionStrings:CS` (`appsettings.json:8-10`, value redacted). It points to a **local server using trusted (Windows) authentication** with `TrustServerCertificate=True`; no password is embedded in the committed file.
- **Migrations commands (supported by the project; not executed):**
  - `dotnet ef database update` — apply `20261015140239_InitialCreate`
  - `dotnet ef migrations add <Name>` — required design-time packages are referenced (`Microsoft.EntityFrameworkCore.Design` + `Tools` in `Shopify.Infrastructure.csproj:11-19`, `Shopify.Api.csproj:13-16`)
  - Note: `Program.cs` does **not** call `Database.Migrate()` — migrations must be applied manually. Whether they have been applied to the local database is **Not verified**.
- **Required environment variables (sensitive values omitted):**

  | Variable | Purpose | Committed value |
  |---|---|---|
  | `ASPNETCORE_ENVIRONMENT` | Enables Swagger in `Development` | set by launch profiles |
  | `ConnectionStrings__CS` | SQL Server target | present in `appsettings.json` (redacted) |
  | `Jwt__SecretKey` | HS256 signing key (**sensitive**) | empty in repo; presumed user-secrets — Not verified |
  | `Jwt__Issuer` / `Jwt__Audience` | Token validation | `Shopify.Api` / `Shopify.Client` |

- **User Secrets:** enabled via `UserSecretsId` in `Shopify.Api.csproj:7`.

### 14.3 Docker / deployment

**No** Dockerfile, docker-compose, Kubernetes, or CI/CD configuration exists in the repository (verified). `.gitignore` covers `bin/`, `obj/`, `.env*`, `appsettings.Development.json`, `secrets.json` (`.gitignore:1-10`).

### 14.4 Missing tests for important workflows (recommended)

1. Auth: register valid/invalid, login success/failure, JWT expiry/malformed-token rejection.
2. Authorization: **anonymous PUT/DELETE must return 401** (currently would succeed — regression test for S-1).
3. Product CRUD happy paths + validation failures (negative price, missing category, unknown id → 404).
4. Upsert: same name+category increments stock rather than duplicating.
5. Integration tests with a testcontainer SQL Server for FK behavior (product → nonexistent category).
6. **For the Python recommendation service (recommended):** contract tests (schema of exchanged JSON), latency/timeout behavior, fallback-to-default when Python is down, ID validation/filtering of unavailable products — see `RECOMMENDATION_INTEGRATION_PLAN.md` §2.

---

## 15. Prioritized Remediation Plan (defect-driven; rec-system roadmap in `BACKEND_AUDIT_SUMMARY.md`)

| Priority | Action | Findings fixed | Est. complexity* |
|---|---|---|---|
| P0 | Add `[Authorize]` to `PUT`/`DELETE` product endpoints (and decide on a write policy/role) | S-1, #1 | Low |
| P0 | Add a Category management endpoint **or** seed data (`HasData`) for the 8 hardware categories; verify `Products.CategoryId` FK behavior | #2 | Low–Medium |
| P0 | Add global exception handler with a stable error contract (`UseExceptionHandler` + ProblemDetails) | S-4, #3 | Medium |
| P1 | Enable lockout: switch to `SignInManager.CheckPasswordSignInAsync` or increment `AccessFailedCount`; add rate limiting on auth endpoints | S-3, S-6 | Medium |
| P1 | Add DataAnnotations to `UpdateProductDTO` (price ≥ 0.01, name 2–100, CategoryId ≥ 1) | S-5, Q-10 | Low |
| P1 | Change `OrderItems`/`CartItems` FK from `Cascade` to `Restrict` (or soft-delete products) to preserve order history | Q-13, #7 | Medium (new migration) |
| P1 | Add pagination + `AsNoTracking` to `GET /api/Product` | #8, Q-1 | Medium |
| P2 | Unique index on `Products(Name, CategoryId)`; harden upsert | #12, Q-2, Q-11 | Medium |
| P2 | Add `ILogger` + request logging; CORS policy; health check endpoint | #11, Q-6, S-7 | Medium |
| P2 | Unify response contracts (ProblemDetails everywhere; stop returning bare strings) | #10, Q-10 | Medium |
| P3 | Implement Order/Cart flows (prerequisite for personalized/FTB recommendations) | #6 | High |
| P3 | Introduce hardware specification tables (see `RECOMMENDATION_INTEGRATION_PLAN.md`) | §10 | High |
| P3 | Add test project (xUnit + WebApplicationFactory) covering §14.4 | Q-14 | High |

\* Estimates are rough engineering estimates, not commitments.

---

## 16. Recommendation System Integration Blueprint

Full blueprint — architecture options, endpoint contracts, data flows, auth, timeouts, fallbacks, caching, and phased plan — is in **`RECOMMENDATION_INTEGRATION_PLAN.md`**. Executive positioning: keep ASP.NET Core + SQL Server as the source of truth for products/users; Python (FastAPI) owns only scoring; exchange happens via internal batch endpoints with product-ID lists; final product details are always re-hydrated and validated from SQL Server; unavailable products filtered by `StockQuantity > 0`.

---

## 17. Appendix — Evidence, Coverage, and Unverified Areas

### 17.1 Fully inspected

- ✅ Solution and all 4 project files.
- ✅ All 24 C# source files (2 controllers, 1 filter, 1 `Program.cs`, 6 entities, 1 `ApplicationUser`, 1 `DbContext`, 1 repository, 2 service files, 1 repository interface, 5 DTOs).
- ✅ All migration artifacts (initial migration, designer, model snapshot).
- ✅ `appsettings.json`, `launchSettings.json`, `.http` file, `.gitignore`.

### 17.2 Could not be verified (explicitly "Not verified")

1. **Live SQL Server database** — whether `Database=Shopify` exists, whether the migration has been applied, and what data (categories, users, products) it contains. All schema statements are static-analysis-derived.
2. **JWT secret** — presumed stored in .NET user-secrets (empty in repo; `UserSecretsId` present). Never read or printed.
3. **`appsettings.Development.json`** — gitignored, not present in the working tree.
4. **Runtime behavior** — no build, no test execution, no HTTP calls were made (per read-only mandate). Status codes documented are those *explicitly returned in code*; framework-generated codes (400 model validation, 401 challenge, 405/404 routing) are labeled as framework behavior, not observed responses.
5. **Build success** — not executed; therefore not claimed.

### 17.3 Inconsistencies between code, migrations, and documentation

- Code ↔ migrations: **consistent** — snapshot matches all 6 entities + `ApplicationUser` (property-by-property verified). One migration only; no pending model delta detected statically.
- Swagger ↔ code: Swagger reflects actual routes (generated from attributes) but has **no response-code annotations**, and is Development-only; `.http` file references a **non-existent** `/weatherforecast/` endpoint (`Shopify.Api.http:3`).
- Interface ↔ implementation: `IProductRepository.GetByIdAsync` non-nullable vs implementation nullable (`IProductRepository.cs:14` / `ProductReposatory.cs:88`).

### 17.4 Key evidence index

| Claim | Location |
|---|---|
| Anonymous PUT/DELETE | `Shopify.Api/Controllers/ProductController.cs:59-70, 72-87` |
| Only product write authorization | `Shopify.Api/Controllers/ProductController.cs:44` |
| JWT issuance & 3h expiry | `Shopify.Api/Controllers/AuthController.cs:128-147` |
| No lockout on login | `Shopify.Api/Controllers/AuthController.cs:79-82` |
| DI registrations | `Shopify.Api/Program.cs:112-120` |
| No exception middleware | `Shopify.Api/Program.cs:122-138` |
| Restrict delete on user FKs | `Shopify.Infrastructure/Persistence/AppDbContext.cs:33-43` |
| Cascade deletes to CartItems/OrderItems | `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs:253-265, 278-293` |
| Upsert by name+category | `Shopify.Infrastructure/Reposatory/ProductReposatory.cs:37-56` |
| No pagination | `Shopify.Infrastructure/Reposatory/ProductReposatory.cs:77-82` |
| Validation attributes | `Shopify.Application/DTO/CreateProductDTO.cs:12-26`, `Auth/RegisterDTO.cs:12-32`, `UpdateProductDTO.cs` (none) |
| Migration inventory | `Shopify.Infrastructure/Migrations/` (1 migration, 2026-10-15) |

---
*End of `BACKEND_TECHNICAL_AUDIT.md`. Companion files: `DATABASE_ERD.md`, `API_ENDPOINT_CATALOG.md`, `RECOMMENDATION_INTEGRATION_PLAN.md`, `BACKEND_AUDIT_SUMMARY.md`.*
