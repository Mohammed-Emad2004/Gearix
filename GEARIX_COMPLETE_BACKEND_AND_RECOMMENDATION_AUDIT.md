# Gearix Complete Backend and Recommendation Audit

**Audit date:** 2026-11-06  
**Scope:** Read-only source inspection and safe runtime diagnostics of this repository copy. No application source/configuration, database, migrations, or seed data were intentionally changed.

| Component | Source Implemented | Starts Successfully | Runtime Tested | Integration Status |
|---|---|---|---|---|
| Flutter | Yes: UI and local state; no backend client found | Not Verified: Flutter CLI hung without output | Not Verified | Local/mock product app; backend disconnected |
| ASP.NET Core | Yes | Not Verified from fresh launch; existing listener responded | Partial: HTTP redirect only; HTTPS failed TLS | Python integration code exists; live API-to-Python request not verified |
| Python Recommendation Service | Yes | Yes: existing service served health endpoints; a second launch initialized then failed to bind occupied port | Yes: health/readiness 200; 50 products loaded; Python tests pass | Connected to configured ASP.NET product source as evidenced by startup log; source and database provenance not independently verified |
| ASP.NET Core ↔ Python | Yes: typed client/service and routes | Not Verified as a live pair | Not Verified end-to-end | Implemented in source, runtime request path not confirmed |
| Flutter ↔ ASP.NET Core | No API client found | N/A | Source search | Disconnected |
| Full Recommendation Flow | Partially implemented in backend/services | Not Verified as a whole | Not Verified | Flutter is outside the flow; backend-to-Python source path exists |

## 1. Executive Summary

Gearix currently contains three separate pieces with different runtime status:

- The Flutter application is a polished, locally driven shopping UI. `lib/main.dart` constructs `AppStore()`; `lib/state/app_store.dart` defaults its catalog to `mockProducts` from `lib/data/mock_products.dart`. No HTTP client, API base URL, product/auth/recommendation client or recommendation result UI was found in `lib/`.
- The ASP.NET Core API has product CRUD, Identity/JWT code and recommendation proxy endpoints. The source configures SQL Server and registers an HTTP client for Python. Fresh `dotnet run --launch-profile http` and build attempts ended with “The build failed” / “Build FAILED” and no compiler or restore diagnostic (0 errors reported). A listener on the configured HTTP port did return `307 Temporary Redirect` to HTTPS. HTTPS `curl` probes failed with Schannel `SEC_E_NO_CREDENTIALS`; Swagger and controller execution could not be verified.
- The Python FastAPI service is implemented and its current listener returned `200` for `/health` and `/health/ready`, with `model_loaded=true` and `products_count=50`. A new launch loaded 50 products and fitted a model, then exited because port 8000 was already occupied. `python -m pytest -q` passed all 222 collected tests.

The backend and Python source contracts are deliberately compatible: Python reads the ASP.NET product list (`id`, `name`, `price`, `description`, `stockQuantity`, `categoryId`), while the ASP.NET proxy sends snake_case fields and deserializes snake_case Python responses. The actual live recommendation request through ASP.NET was not tested successfully. No recommendation request or result display is wired into Flutter.

## 2. Project Architecture

### Locations and technology

| Area | Location | Evidence / technology |
|---|---|---|
| Flutter | `Gearix/` repository root (this nested project) | `pubspec.yaml`; Flutter/Dart app, Flutter SDK dependency, localization, `shared_preferences`, `google_generative_ai`; SDK constraint `^3.13.1` |
| ASP.NET solution | `Shopify-Backend-API/Shopify.sln` | .NET 9 solution |
| API startup project | `Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj` | ASP.NET Core Web SDK, target `net9.0`; `Program.Main` |
| Application layer | `Shopify-Backend-API/Shopify.Application/` | service interfaces, DTOs and product service |
| Domain layer | `Shopify-Backend-API/Shopify.Domain/` | Product, Category, Cart, Order entities |
| Infrastructure layer | `Shopify-Backend-API/Shopify.Infrastructure/` | EF Core context, Identity, repository, recommendation HTTP client, migration |
| Python recommendation service | `Shopify-Backend-API/recommendation-service/` | FastAPI app at `app/main.py`; Uvicorn entry point |

The backend has a controller/API layer, application DTO/service layer, domain entities, and infrastructure persistence/repositories/integration services. `Shopify.Api/Program.cs` registers controllers, `AppDbContext`, Identity, JWT Bearer, Swagger, the product repository/service, validation filter and typed recommendation `HttpClient`.

The API project references `Microsoft.AspNetCore.Authentication.JwtBearer` and `Microsoft.AspNetCore.OpenApi` 9.0.21, Swashbuckle 9.0.6; infrastructure uses EF Core/SQL Server/Identity packages 9.0.0. The Python `pyproject.toml` requires Python >=3.12 and pins/runtime-ranges FastAPI, Uvicorn, httpx, Pydantic v2, pydantic-settings, NumPy, pandas and scikit-learn; `requirements.txt` lists exact versions. The executing interpreter was Python 3.12.2; pandas was absent in that interpreter despite being declared, while FastAPI/httpx/Pydantic/scikit-learn/NumPy/Uvicorn/pytest imports were available. Runtime model startup nevertheless succeeded, indicating pandas is not on the exercised import/start path.

### Configuration and environment

- ASP.NET: `Shopify.Api/appsettings.json` configures SQL Server (`UseSqlServer`) against local instance `.` and database `Shopify`, with integrated authentication. The credential-bearing portion is not reproduced. The same file has an empty `Jwt:SecretKey`; `Program.Main` throws at startup when the effective key is missing. A user-secrets ID is configured on the API project, but whether a usable secret is available in the runtime instance is not verified.
- Python: `recommendation-service/.env` exists (keys only: APP_NAME, APP_VERSION, APP_ENV, API_HOST/API_PORT, BACKEND_API_BASE_URL, PRODUCTS_ENDPOINT, timeout/TLS, recommendation defaults and log level). Values are intentionally omitted. `.env.example` documents the configuration shape. Default settings in `app/core/config.py` point at `https://localhost:7079/api/Product`.
- Flutter: no backend URL or environment config was found. `pubspec.yaml` has no general HTTP client package.
- ASP.NET launch profiles in `Shopify.Api/Properties/launchSettings.json`: `http` at `http://localhost:5221`, `https` at `https://localhost:7079;http://localhost:5221`, and IIS Express (`49869`, SSL 44335); all use Development. `Program` enables Swagger only in Development and applies HTTPS redirection.
- Flutter docs and tests are under `README.md`, `docs/`, and `test/`. Backend docs include endpoint catalogs, audits, ERD, integration plan and response-mapping audit. Python docs include README/API/algorithm/architecture and evaluation artifacts.

## 3. ASP.NET Core Backend Audit

### Controllers and endpoints

`ProductController` uses `IProductService`; `ProductService` maps entities to DTOs and calls `IProductRepository`; `ProductReposatory` performs EF Core operations. Note the repository and service contain spelling inconsistencies (`Reposatory`, `productService`) but these are names, not by themselves execution failures.

`AuthController` uses ASP.NET Identity `UserManager<ApplicationUser>` and signs JWTs. `ProductController` protects only product POST with `[Authorize]`; product GET/PUT/DELETE and all recommendation routes are not marked authorized. JWT bearer validation checks issuer, audience, signing key and lifetime with zero clock skew.

`Program.Main` has no custom exception middleware, global exception handler, HTTPS/HSTS production policy, CORS setup, health endpoints or automatic migration/seed call. Framework/controller exception handling and default model validation apply. Swagger is development-only.

### API endpoint inventory

Controller class route prefixes are `/api/Product`, `/api/Auth`, `/api/Recommendations` (ASP.NET routing is case-insensitive in normal hosting).

| HTTP Method | Endpoint | Controller | Purpose | Authentication |
|---|---|---|---|---|
| GET | `/api/Product` | ProductController | Return all products | None |
| GET | `/api/Product/{id}` | ProductController | Return one product; positive integer constraint and `ProductIdValidation` | None |
| POST | `/api/Product` | ProductController | Create/add-or-update product | `[Authorize]` |
| PUT | `/api/Product/{id}` | ProductController | Update product | None (potentially problematic) |
| DELETE | `/api/Product/{id}` | ProductController | Delete product | None (potentially problematic) |
| POST | `/api/Auth/Register` | AuthController | Register Identity user | None |
| POST | `/api/Auth/Login` | AuthController | Validate credentials and return signed JWT | None |
| GET | `/api/Recommendations/replacements/{productId}?topK=&excludeOutOfStock=` | RecommendationsController | Direct Replacement recommendations | None |
| GET | `/api/Recommendations/alternatives/{productId}?topK=&excludeOutOfStock=` | RecommendationsController | Purchase Alternative recommendations | None |
| POST | `/api/Recommendations/similar` | RecommendationsController | Recommendation query with track and filters | None |

The `POST /api/Recommendations/similar` body has `ProductId`, `Track`, `TopK`, `ExcludeOutOfStock` (camelCase public JSON under ASP.NET defaults). It rejects product IDs below 1 and `TopK` outside 1–50. The GET endpoints likewise validate topK. Recommendation transport/response validation exceptions become 502 ProblemDetails; the recommendation service otherwise can return an empty result on Python non-2xx/unreachable conditions, obscuring failure as successful empty recommendations.

The API has no endpoint for catalog synchronization explicitly; Python fetches `GET /api/Product`. No endpoint for purchases, carts, order management, profile, refresh-token or logout was found in the scanned API controllers.

### Database and entity relationships

`AppDbContext` inherits `IdentityDbContext<ApplicationUser>` and declares `Products`, `Categories`, `Carts`, `CartItems`, `Orders`, `OrderItems`. SQL Server is configured in `Program.cs`; the configured connection points to local SQL Server database `Shopify` with integrated security. Credentials are not printed.

Entity relationships from navigation/FK properties and EF conventions:

- `Category` 1—many `Product` (`Product.CategoryId`, `Product.Category`; `Category.Products`).
- `Cart` 1—many `CartItem`; `CartItem` many—1 `Product`.
- `Order` 1—many `OrderItem`; `OrderItem` many—1 `Product`.
- `Cart` and `Order` each reference `ApplicationUser` by `UserId`; `AppDbContext.OnModelCreating` explicitly configures both user relationships with restricted delete.
- Identity role/user and claim/token/login relationships come from `IdentityDbContext`.

There is one `InitialCreate` migration (`20261015140239_InitialCreate`) and a model snapshot. The migration creates SQL Server Identity tables plus domain tables. No database initialization, migration invocation (`Database.Migrate`), or seed operation exists in `Program.cs`; an existing schema/database is expected. No database was altered. Because the launched API attempt did not start cleanly and HTTPS endpoint execution was blocked by TLS, database connectivity and schema state were **Not Verified**.

## 4. Python Recommendation Service Audit

### Application, routes and contracts

`app/main.py:create_app` constructs `ProductLoader` and `ModelManager`, mounts `app/api/routes.py`, and its FastAPI lifespan attempts a best-effort catalog load. Startup does not crash on backend load failure; process liveness remains separate from model readiness.

| Method | Route | Behavior |
|---|---|---|
| GET | `/health` | Liveness response plus model readiness/product count |
| GET | `/health/live` | Process liveness |
| GET | `/health/ready` | 200 when model is ready, otherwise 503 |
| POST | `/recommendations/similar` | Recommendations for a product, optional track/top_k/stock filter |
| POST | `/recommendations/refresh` | Reload backend catalog and rebuild model; no auth guard in code despite internal/admin description |

Pydantic v2 schemas are in `app/models/schemas.py`. The recommendation request accepts `product_id >= 1`; track may be omitted; `top_k` is 1–50; stock filtering is optional. The response contains `product_id`, optional `track`, and recommendation items with ID/name/price/stock/score/reason plus optional compatibility status, warnings and evidence features.

`ProductLoader` calls only the ASP.NET product GET endpoint (not SQL directly), validates required JSON fields, rejects malformed products, and raises distinct backend unavailable/response errors. The model manager atomically swaps a rebuilt model only after successful product loading/fitting; an async lock prevents concurrent refresh. `/recommendations/refresh` is a state-changing POST and was not invoked in this audit.

### Recommendation algorithm explanation

`feature_builder.py` builds normalized tokens from product name, description and category. It also extracts heuristic structured specs from name/description and fixed product IDs (socket, generation, capacity, GPU tier, wattage, etc.). These rules are hard-coded to category IDs 1–8 and some numeric product IDs. `content_recommender.py` vectorizes the catalog with scikit-learn `TfidfVectorizer` and computes cosine-equivalent similarity using `linear_kernel` on normalized TF-IDF vectors.

For a request, the model looks up the source product ID in its in-memory index, computes similarity scores against the catalog, removes the source, filters candidates and ranks deterministically by score descending then ID ascending. No user personalization, interaction history, purchase data or persisted model is used.

- **Direct Replacement (DR):** keeps candidates in the same category and applies category-specific hardware-compatibility rules, rejecting incompatible candidates and attaching compatibility labels/warnings/evidence. Some categories remain conditional/unknown due to missing specifications; “hard compatibility filtering” is not proof of actual hardware fit.
- **Purchase Alternative (PA):** limits candidates to the same category/role, permits platform changes, combines text similarity (60%) with a price-proximity factor (40%), then emits alternative rationale and tier/spec evidence. Optional out-of-stock exclusion is applied.
- **Legacy mode:** if track is omitted or unrecognized, uses general TF-IDF similarity without category compatibility filtering and emits generic reasons.

Startup model initialization is operational in the current Python listener: `/health` said 50 products loaded, and the fresh launch log reported model fit with vocabulary size 293. This verifies source loading/model construction for the active service instance, not quality correctness or stable catalog synchronization. Refresh is manual through the POST route; no scheduled refresh or change feed exists.

## 5. Flutter Integration Audit

`main.dart` creates an `AppStore`; `AppStore` defaults to the compile-time `mockProducts`. `Product` in `lib/models/product.dart` uses `String id`, while backend `ProductDTO.Id` and recommendation DTO IDs are integers. Product names, price, description and inventory concepts overlap, but Flutter also requires fields absent from API DTOs (brand, visual, ratings, review count, visual variant, specifications and search tags), while backend has integer category IDs and `StockQuantity`. There is no adapter or JSON serialization layer connecting these representations.

| Feature | Current implementation classification | Evidence |
|---|---|---|
| Product list/search/filter | Uses mock/local data | `AppStore` defaults to `mockProducts`; filters run locally |
| Product details and related items | Uses mock/local data | `product_details_screen.dart` computes related products from `store.products` (around lines 939–970) |
| Recommendations | Not implemented against recommendation API | No API service/model found; related items are local category matches |
| Authentication | UI only, not backend-integrated | `auth_screens.dart` performs local validation and navigates to home; no AuthController request/token persistence |
| Cart/favorites/addresses/reviews | Local state/persistence | `AppStore`, mock reviews and `shared_preferences`; no API repository calls |
| Chat | Third-party AI SDK feature, not Gearix backend | `google_generative_ai` dependency; not product/recommendation API integration |

**Explicit integration answers:**

1. Flutter uses local mock products, not ASP.NET product retrieval.
2. Flutter does not call recommendation endpoints.
3. No Python/ASP.NET recommendation result appears to be rendered as recommendation data. Product detail “related” items are computed locally from store products.
4. Flutter does not communicate directly with Python or ASP.NET in the searched source; no HTTP client usage was found.
5. Flutter string slugs/IDs (e.g. mock IDs) are not compatible with positive integer backend IDs without a mapping. They are not shared catalogs.
6. ASP.NET ↔ Python product and recommendation contracts are source-compatible (see next section). Flutter DTO compatibility is absent; product models materially differ and no recommendation model exists.
7. Authentication is not integrated: UI validation/navigation does not issue registration/login HTTP requests, handle JWTs or apply bearer headers.
8. Flutter/backend field and ID mismatches are as described above; UI ratings/brand/artwork fields have no backend counterpart in `ProductDTO`.

## 6. Backend–Python Integration Audit

`Program.cs` registers `AddHttpClient<IRecommendationService, RecommendationService>` with configured base URL (fallback `http://localhost:8000`) and timeout (fallback 5 seconds). `RecommendationsController` calls that service. `RecommendationService` posts internally to Python `/recommendations/similar`, sends snake_case payload names, and deserializes Python snake_case response fields using `JsonSerializerOptions` with `SnakeCaseLower` and case-insensitive matching.

`GET /api/Product` returns `ProductDTO` with `id`, `name`, `price`, `description`, `stockQuantity`, `categoryId` in normal ASP.NET camelCase JSON. `ProductLoader` expects those names and converts them into Python `ProductRecord`. This is compatible by source. IDs are integer in ASP.NET and Python, allowing source-level cross-service lookup. That compatibility is independent from Flutter's string-ID catalog.

Error behavior has a risk: Python non-2xx is logged by ASP.NET and converted to a response with the requested product ID/track and an empty recommendation list; `HttpRequestException` similarly produces empty results. Invalid JSON throws `RecommendationResponseException` and becomes 502. Therefore a successful empty 200 from ASP.NET may indicate no recommendations or concealed Python failure. Python refresh is unauthenticated; it mutates in-memory model state and is described as internal/admin, so deployment exposure is a security concern.

## 7. Actual End-to-End Recommendation Workflow

Source-intended workflow:

```mermaid
sequenceDiagram
    participant UI as Flutter UI
    participant Client as Flutter API client
    participant API as ASP.NET RecommendationsController
    participant Svc as ASP.NET RecommendationService
    participant Py as Python FastAPI
    participant ProductAPI as ASP.NET ProductController
    participant DB as SQL Server / Product API
    UI->>Client: No call exists in current source
    Note over UI,Client: Flutter screens use AppStore mockProducts and local related-item filtering
    API->>Svc: GET replacement/alternative (or POST similar)
    Svc->>Py: POST /recommendations/similar with product_id, track, top_k, exclude_out_of_stock
    Py->>Py: Find ID, compute TF-IDF similarity, filter/score/rank candidates
    Note over Py,DB: Model startup/refresh loads product JSON through GET /api/Product; Python has no direct SQL connection
    Py->>ProductAPI: GET /api/Product during startup/manual refresh
    ProductAPI->>DB: EF Core query
    DB-->>ProductAPI: Product rows
    ProductAPI-->>Py: Product DTO JSON list
    Py-->>Svc: JSON product_id, track, recommendations
    Svc-->>API: Validated/mapped RecommendationResponseDTO or empty fallback
    API-->>UI: JSON response, but no Flutter request/display integration exists
```

The current running Python service returned ready (50 products). HTTP `GET /api/Product` returned 307 to HTTPS. HTTPS API requests failed client-side with `SEC_E_NO_CREDENTIALS`, so neither Swagger nor GET recommendation routes could be tested successfully from this audit client. Because ASP.NET recommendation GET internally invokes Python using POST, no successful end-to-end query was observed. The startup log from the Python process reports loading all 50 products from the configured backend URL; this is evidence of a successful catalog fetch/model build by a service process, but does not prove the fresh API launch succeeded during this audit.

## 8. Runtime Testing Results

| Check | Result |
|---|---|
| Python environment | Python 3.12.2. Core imports available; pandas absent. `python -m app.main` logged 50 valid products, model fit, readiness, then failed binding because `127.0.0.1:8000` was already in use. This means an existing listener was active; no service process was intentionally killed. |
| `GET http://127.0.0.1:8000/health` | **200 OK**, `healthy`, `model_loaded: true`, `products_count: 50` |
| `GET http://127.0.0.1:8000/health/ready` | **200 OK**, `ready`, `products_count: 50` |
| Python recommendation POST | Not called directly; GET proxy endpoints could not be reached over HTTPS. No recommendation request was needed to validate service health. |
| Python refresh POST | Not called; refresh changes in-memory model state. |
| ASP.NET launch | `dotnet run --project ... --launch-profile http` exited 1 with “The build failed.” A subsequent build gave “Build FAILED”, 0 warnings, 0 errors. Restore/build diagnostic details were not emitted by this environment. |
| Existing ASP.NET HTTP listener | `GET http://localhost:5221/api/Product` returned **307 Temporary Redirect** to `https://localhost:7079/api/Product`. |
| ASP.NET HTTPS product/Swagger/recommendation | `curl.exe -k` failed each with Schannel `SEC_E_NO_CREDENTIALS`; endpoint status after TLS was therefore Not Verified. |
| Database connectivity | Not Verified. No successful API product result was retrieved directly; Python startup indicates one process did fetch the catalog through the backend URL, but fresh API startup/DB was not established. |
| Swagger | Not Verified due HTTPS handshake failure. Development middleware is configured in source. |
| Flutter CLI | `flutter.bat --version` produced no output and remained running for over 60 seconds; it was interrupted. Flutter tests could not be executed. |

No POST/PUT/PATCH/DELETE requests were sent. Only GET diagnostics were issued. No database writes, migration or seed command was run.

## 9. Existing Test Coverage

- Flutter has 24 Dart test files under `test/`, covering navigation, onboarding/splash, localization, catalog/product details, home/discovery, cart/address/account forms and chat. These tests could not run because Flutter CLI hung with no version output. Test pass count in README is a repository badge, not verified execution in this environment.
- ASP.NET has `Shopify.Recommendation.Tests` with `RecommendationMappingTests.cs` and JSON fixtures for direct-replacement and purchase-alternative responses. Tests exercise recommendation response mapping/contracts through a fake handler/test host; they do not cover SQL connectivity, actual Python process communication or Flutter integration. .NET test execution was not successful/verified due build/restore failure.
- Python has tests for health/routes, recommender behavior, dual intent, response contract, product loading, compatibility validation and evaluation dataset/correction rules. `python -m pytest -q` completed successfully: **222 passed**.
- Critical gaps: no verified real SQL Server integration test; no verified live ASP.NET-to-Python request test; no Flutter API contract or end-to-end test; no auth token/client tests; no model quality test against current production catalog beyond offline/evaluation artifacts; no test for unauthorized access to refresh route.

## 10. Integration Problems and Incompatibilities

1. Flutter has no backend API integration and runs its own static catalog/state.
2. Flutter product IDs are string slugs while backend/Python require positive integer IDs; no shared catalog or mapping exists.
3. Flutter UI expects product attributes absent from backend DTOs and backend categories do not map to Flutter's four-category enum through any adapter.
4. Flutter authentication screens do not call backend auth routes or manage JWTs.
5. Recommendation UI is absent; local “related” products do not represent algorithm output.
6. ASP.NET launch is currently unverified due build/restore failure; HTTPS handshake blocked direct endpoint testing. Python's configured backend source uses HTTPS, while its docs explain the development certificate requirement.
7. The API can suppress Python non-2xx/unreachable errors as an empty 200 recommendation response, reducing observability.
8. Python refresh is a state-changing route without authentication/authorization.
9. Selected write endpoints are unauthenticated: product PUT/DELETE; registration is intentionally unauthenticated. Product POST alone is protected.
10. No automatic migration/seed means first-run SQL Server availability and schema are prerequisites.
11. pandas is declared and pinned but missing from the inspected Python interpreter. It did not prevent service startup in this environment, but any optional code path depending on it may fail.

## 11. Missing Features and Dependencies

- Flutter: API base URL/environment configuration, HTTP client, API DTOs and serializers, repositories, auth/token storage, product/recommendation loading states/errors, catalog ID reconciliation, recommendation UI and integration tests.
- ASP.NET: verified startup/build pipeline in this environment; database health diagnostics; authorization coverage for product mutations; authentication integration with client; policies for internal Python refresh; explicit consistent error propagation; integration tests against actual services.
- Python: pandas dependency installation in active environment; authentication boundary for refresh if reachable outside a trusted network; operational refresh scheduling/catalog update mechanism.
- Cross-system: a verified shared product catalog and stable product-ID strategy, plus end-to-end contract verification.

## 12. Prioritized Technical Risks

| Priority | Risk | Evidence / impact |
|---|---|---|
| Critical | Flutter storefront is disconnected from backend | All catalog and auth paths are local; no actual shopping data/account integration |
| High | Product ID/catalog incompatibility | Flutter string slugs vs integer backend IDs; recommendation lookup cannot address mock IDs |
| High | Backend runtime and database unverified | Fresh .NET run failed without diagnostic; TLS prevents API requests; schema/database not established |
| High | Backend error masking | Python unavailable or non-2xx returns empty recommendations from service layer |
| High | Unprotected operations | Product PUT/DELETE and Python refresh have no authorization attributes/checks |
| Medium | Recommendation specs are heuristic and ID-dependent | Category rules infer from text and fixed IDs; incomplete specs lead to conditional/unknown outcomes |
| Medium | No automatic model freshness | Python uses an in-memory catalog loaded at startup/manual refresh only |
| Medium | Dependency/environment drift | pandas missing from active Python despite declared runtime requirement; Flutter CLI hung |

## 13. Recommended Next Steps

1. Establish a reproducible local .NET build and determine the exact restore/build failure; then verify the configured SQL Server instance and existing schema without applying migrations.
2. Verify ASP.NET product GET and recommendation GET through a trusted development HTTPS configuration; capture Python forwarding logs and response semantics.
3. Decide the canonical catalog and ID mapping, then specify Flutter DTO/serialization mapping for product/category fields.
4. Add Flutter API repositories and wire catalog/auth/recommendations into UI with loading/error states, keeping local mock behavior explicit for development.
5. Integrate login/register, secure token storage and bearer requests; apply appropriate authorization to mutations and internal refresh.
6. Make Python failure distinguishable from a valid empty recommendation list and define model refresh/freshness operations.
7. Add and run cross-service and Flutter integration tests against read-only test fixtures/services; retain pure unit tests for algorithm rules.

## 14. Evidence Index

- Backend startup/configuration: `Shopify-Backend-API/Shopify.Api/Program.cs`, `appsettings.json`, `Properties/launchSettings.json`.
- API routes: `Shopify-Backend-API/Shopify.Api/Controllers/ProductController.cs`, `AuthController.cs`, `RecommendationsController.cs`.
- Backend persistence/DTOs: `Shopify.Infrastructure/Persistence/AppDbContext.cs`, `Shopify.Domain/Entities/*.cs`, `Shopify.Infrastructure/Migrations/20261015140239_InitialCreate.cs`, `Shopify.Application/DTO/`.
- Backend-to-Python client: `Shopify.Infrastructure/Services/RecommendationService.cs`, `Shopify.Application/Services/IRecommendationService.cs`.
- Python service/config/schema: `recommendation-service/app/main.py`, `app/api/routes.py`, `app/core/config.py`, `app/models/schemas.py`.
- Python data/model/algorithm: `recommendation-service/app/services/product_loader.py`, `model_manager.py`, `feature_builder.py`, `content_recommender.py`.
- Flutter catalog/state/UI: `lib/main.dart`, `lib/state/app_store.dart`, `lib/data/mock_products.dart`, `lib/models/product.dart`, `lib/screens/auth/auth_screens.dart`, `lib/screens/catalog/product_details_screen.dart`.
- Tests/docs: `test/`, `Shopify-Backend-API/Shopify.Recommendation.Tests/`, `recommendation-service/tests/`, repository README and backend/recommendation documentation.

