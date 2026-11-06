# Gearix Flutter–Backend Integration Plan

**Status:** Implementation plan only. No application code/configuration or packages were changed.  
**Guiding constraints:** Keep the current UI/theme/animations and named routes; keep Flutter calling ASP.NET Core only; reuse `AppStore`/`ChangeNotifier`; do not assume absent backend capabilities.

## 1. Recommended Architecture

```text
Flutter widgets/screens
        ↓
AppStore (existing ChangeNotifier; async state and commands)
        ↓
Repository interfaces (products, recommendations, later auth)
        ↓
ASP.NET API client (base URL, timeout, JSON, status/error mapping)
        ↓ HTTPS
ASP.NET Core API
   ├── EF Core / SQL Server
   └── Internal recommendation HTTP client → Python service
```

Flutter must not know the Python URL or request its routes. Product and recommendation reads always go through ASP.NET.

### State and dependency injection

Reuse `AppStore` rather than introducing Provider/Riverpod/Bloc. Construct the HTTP client and repositories in `main.dart` (or a small composition helper called from there), inject the repository interfaces into `AppStore`, and keep passing the same store through the existing widget constructors. Make AppStore expose explicit loading, loaded, empty and failure state; do not overload preference `isHydrated` to mean network loading.

Keep UI models separate from wire DTOs. An API DTO parses the ASP.NET JSON contract; an adapter converts that into the view/domain Product model with documented presentation fallbacks. This isolates server naming/nullability from cards, local sorting and localization.

### Proposed folder structure

    lib/
      core/
        config/api_environment.dart
        network/api_client.dart
        network/api_exception.dart
      data/
        dto/product_dto.dart
        dto/recommendation_dto.dart
        dto/auth_dto.dart                 # only in authentication phase
        repositories/product_repository.dart
        repositories/recommendation_repository.dart
        repositories/auth_repository.dart # only in authentication phase
      models/product.dart                 # mapped app model; canonical int id
      state/app_store.dart                # async catalog/recommendation state

The existing `lib/data` contains fixtures; avoid naming a new repository class/file so it is confused with those fixture files. Keep mock fixtures only for tests/design previews or an explicit development fallback; never silently present stale fixture products as an API success.

## 2. API Client Design

- **Origin:** configure an ASP.NET-only base URL per build environment. No token, database credential or Python URL in Flutter.
- **Dependency:** declare a cross-platform HTTP library as a direct dependency (for example `package:http`) when implementation is approved. Do not rely on `google_generative_ai`'s transitive packages as a hidden API client dependency. No dependency is added in this plan phase.
- **Configuration:** pass base URL through a build-time define/environment abstraction with a safe validation (scheme/host present, no embedded credentials). Use HTTPS for real devices and deployed builds.
- **Requests:** common JSON accept/content headers; query parameters encoded by URI builder; an explicit request timeout and cancellation where supported. Start with a configurable 10-second product/auth and 15-second recommendation timeout, then tune from observed target-device latency. The backend's Python timeout is 5 seconds by default, so client timeout should allow server overhead without masking backend failures indefinitely.
- **Responses:** check status before decode, parse JSON only when content type/body permits, parse known plain-text errors, and validate required fields/types. Never cast an arbitrary response directly to the UI Product model.
- **Errors:** typed categories for transport/timeout, HTTP status, invalid JSON/contract, and empty data. Retain status/body details in logs that do not include credentials/passwords/tokens. User-facing messages should be localized and safe.
- **Repositories:** screen/state code calls repository methods and receives typed data/results. Repository owns route construction and DTO mapping; widgets should not assemble URLs.
- **Loading and empty UI:** add state to AppStore; reuse CatalogProductGrid skeleton/empty widget. Add a localized retry/error surface using existing design tokens. Empty recommendations are a valid empty state, though the current backend can mask Python outages as empty 200 responses.

### Environment URL guidance

| Target | API host guidance | Important constraint |
|---|---|---|
| Android emulator | Host machine alias `10.0.2.2` with the configured API HTTPS port | `localhost` points to emulator itself. Development certificate hostname/trust must be valid for the chosen alias; do not disable TLS validation. |
| iOS simulator | Host machine loopback/API port | Trust the development certificate in the simulator; verify the chosen certificate identity. |
| Physical Android/iOS device | Developer machine's reachable LAN DNS name/IP and API port | Host firewall/network must permit connection; certificate SAN must match the hostname and be trusted by device. Do not change firewall/certificate settings without approval. |
| Windows/macOS/Linux desktop | Localhost during local development, deployed HTTPS origin otherwise | Do not ship a developer-only certificate assumption. |
| Flutter Web | HTTPS origin accessible to the browser | Current ASP.NET Program does not configure CORS. A browser web integration requires a separately reviewed backend CORS configuration; native emulator success does not prove Web works. |

ASP.NET's current HTTP profile redirects to HTTPS. Do not assume the redirect makes an untrusted HTTPS development certificate acceptable. Certificate trust and device connectivity are acceptance tests, not reasons to bypass TLS.

## 3. Repository and Model Strategy

### Product DTO to view model

Parse backend fields exactly: integer `id`, `name`, numeric `price`, nullable `description`, integer `stockQuantity`, integer `categoryId`. Map `stockQuantity` to the view model's stock concept. Do not fabricate brand, rating, review count, original price, featured status, specs, tags, image URL or full category metadata. Preserve the existing artwork system using an explicit, reviewable local fallback based on documented data mapping; where mapping is ambiguous use a generic artwork rather than fabricated product facts.

Recommended canonical Product identity is `int id`, matching ASP.NET/Python. Before the conversion, enumerate every usage and decide handling of old SharedPreferences keys. Existing mock slugs cannot be converted to backend IDs without a product mapping. Do not silently migrate them or collide mock items with real products. Keep mock-only reviews marked local and unrelated to the backend until a reviews contract exists.

Category is a gating decision: ProductDTO returns `categoryId` only. The UI has four categories, while current backend/recommendation source uses numeric hardware categories. No Category GET endpoint or category name is available. Before enabling category navigation for backend data, either approve a static mapping grounded in the current catalog/domain taxonomy or separately request an API contract that includes category metadata. Do not invent a route.

Search initially runs locally over the fetched list because no search endpoint exists. Its match quality will be reduced: backend sends name/description only (no tags, brand, specs or category name). Sorting/stock filtering can remain local; paging is not relevant to the currently verified 50-item catalog but must be revisited if the catalog grows.

### Recommendation repositories and models

Use two methods on RecommendationRepository, both calling ASP.NET GET paths. The response item already contains name, price, stock and reason, so render a recommendation card without another product request. Optional product detail enrichment can call ASP.NET GET item by integer ID if needed. Show `similarityScore` only if the product design explains that it is the model score, not a hardware compatibility guarantee. For Direct Replacements, show compatibility status and warnings prominently; Purchase Alternatives may show its reason/alternative status. Preserve separate empty, loading and error states for each track.

## 4. Detailed Phases and Dependencies

| Phase | Scope and likely file areas | Dependencies / acceptance criteria |
|---|---|---|
| 1. API Foundation | Add config/base URL abstraction, HTTP client, typed exceptions, direct HTTP dependency, DTO/repository conventions. Likely add `lib/core/config`, `lib/core/network`, `lib/data/dto`, `lib/data/repositories`; compose in `main.dart`. | No UI redesign. Unit-test URL construction, timeout/status handling, malformed JSON and no secret logging. A mocked GET returns validated JSON; no request can target Python URL. Environment URLs work in local desktop/emulator builds. |
| 2. Product Catalog | Add ProductDTO + mapper/repository; extend `AppStore` with catalog load/retry/status and mutable replacement of products; wire Home/Catalog using current store. Likely update `lib/models/product.dart`, `lib/state/app_store.dart`, `lib/main.dart`, `lib/screens/home/home_screen.dart`, `lib/screens/catalog/catalog_screen.dart`, catalog grid. | Resolve integer ID and category mapping first. Success shows API DTO-derived products; loading skeleton; empty state; network/invalid-contract error with retry; mock fixtures are not silently shown as successful backend data. UI snapshots retain theme/layout. |
| 3. Product Details | Change route contract to integer ID or an explicit Product argument containing int ID; use GET `/api/Product/{id}` and keep existing details screen sections. Update `app.dart`, `app_routes.dart`, navigation call sites, `product_details_screen.dart`, store/repository tests. | Phase 2 model mapping. Existing local artwork fallback works when image URL absent; nullable description handled; not-found/error state does not crash or show unrelated product. |
| 4. Recommendations | Add response/item DTO, repository methods for Direct Replacement and Purchase Alternative; load state on details view/AppStore; add result sections/cards with reason/status/warnings. Update `product_details_screen.dart` and reusable catalog/recommendation widgets. | Phase 3 canonical ID. Mock tests assert URL/query params and parse fields; widget tests cover loading, nonempty, empty and failure. Validate all returned IDs are integers and score range. No direct Python base URL. |
| 5. Search and Categories | Retain client-side search/filter/sort over fetched products; implement explicit category mapping only after taxonomy decision. Document lack of search/pagination endpoint. | Phase 2 catalog. Tests cover category mapping, local filtering, empty categories and filters after refresh. If server-side search/paging is required, stop and define a separate backend API contract; do not invent one in Flutter. |
| 6. Authentication | Add Login/Register DTO/repository/state and token lifecycle. Change auth forms to call API, map server errors/localized messages, use secure platform token storage if approved. Update `auth_screens.dart`, `main.dart`, AppStore/auth state and HTTP client bearer handling. | Separate decision: Gmail/Yahoo backend email restriction and Egyptian phone format are product requirements; UI must match or backend contract change must be approved. JWT has three-hour expiry and no refresh/logout/profile API. Do not create test accounts in live DB. Mock tests only. |
| 7. Cart and Remaining Features | Inventory missing cart, checkout, order, address, favorites-sync and review APIs. Product cards can consume backend product fields while cart remains device-local, but this is not server-persistent commerce. | Requires separately approved backend contracts for cart/order/payment/account features. No implementation should claim payment, inventory reservation or order persistence without those APIs. Keep local-only UI explicit until then. |

### Required future file changes by feature

- Foundation/catalog: `pubspec.yaml` (HTTP dependency only when approved), new `lib/core/config/*`, `lib/core/network/*`, `lib/data/dto/product_dto.dart`, `lib/data/repositories/product_repository.dart`, `lib/models/product.dart`, `lib/state/app_store.dart`, `lib/main.dart`, Home/Catalog and localized loading/error text in both ARB files.
- Details/recommendations: new `recommendation_dto.dart`, `recommendation_repository.dart`; `app.dart`, route/navigation files, `product_details_screen.dart`, related widgets; recommendation localization and tests.
- Authentication: new auth DTO/repository and token-store abstraction; `auth_screens.dart`, app composition/state and secure storage dependency; requires product decision on backend email/phone constraints.
- Cart/orders are blocked pending APIs; do not change backend schema as part of this Flutter plan.

## 5. Testing Strategy

### Unit and repository tests

- API client: correct base URL, HTTPS scheme, path/query encoding, headers, timeout, non-2xx conversion, plain-text and ProblemDetails errors, invalid JSON, empty response, redacted diagnostics.
- Product DTO: integer ID, decimal JSON number to Dart double, nullable description, stockQuantity/categoryId, missing/extra properties; assert no accidental defaults are misrepresented as backend fields.
- Product mapper: explicit category/presentation fallback, `isInStock`, absence of originalPrice/rating/image and any agreed category mapping.
- ProductRepository: 200 list, empty list, 500/plain text, timeout, malformed root (object instead of array), malformed product entry.
- Recommendation DTO/repository: both exact endpoint paths, default/query params, status/track, empty recommendations, optional/null warnings/evidenceFeatures, score bounds, malformed recommendation item and transport failure.
- Auth: request field mapping and success/error parsing with fake responses only; no actual user creation.

### Widget/state tests

- AppStore transitions loading → success, loading → empty, loading → error → retry; no setState-after-dispose; retained local preferences do not break model load.
- Home/catalog/category/search: preserve layout/localization, loading skeleton, empty list, error/retry, product cards and local filtering against fetched fixtures.
- Details: integer route ID, detail success/not-found/error, recommendations loading/empty/success/error, warning/reason rendering, existing cart animation and artwork fallback.
- Favorites/cart: current-device state with new IDs; old slug preference entries handled deliberately and without accidental association.
- Auth form contract tests for email/phone mismatch decisions, backend 400/401 feedback, token expiry and secure storage abstraction.

### Device/network acceptance

- Android emulator reaches ASP.NET through emulator host alias over trusted HTTPS and gets product JSON; HTTP redirect is not treated as success.
- Physical device on a development LAN reaches the configured host, trusts the certificate identity and retrieves products/recommendations without weakening TLS.
- iOS simulator/device certificate behavior verified separately.
- Flutter Web test is blocked until approved CORS configuration exists in ASP.NET; document it as a backend dependency rather than a Flutter workaround.
- Smoke-test product list, detail by int ID, both recommendation GETs, safe handling of offline API and local cart/favorite persistence. No destructive backend requests or test account creation.

## 6. Cross-Phase Acceptance and Dependencies

1. Phase 1 must complete before any network-backed screen work; all client tests use injected fakes, and the configured host is always ASP.NET.
2. Phase 2 depends on integer IDs and category/presentation decisions; it is the first visible vertical slice.
3. Phase 3 depends on ProductRepository and route argument migration.
4. Phase 4 depends on canonical integer IDs and a product detail screen capable of asynchronous sections.
5. Phase 5 depends on category mapping and does not imply backend search exists.
6. Phase 6 can be built independently after the contract mismatch decision, but full profile/authenticated commerce remains blocked by missing endpoints.
7. Phase 7 requires backend contracts and is not acceptance-complete with local SharedPreferences.

## 7. Complexity Estimate

Overall Flutter catalog + details + recommendations + basic login/register integration is **medium-high** because model identity and category/display contracts must be reconciled across numerous screens and local persistence. Rough initial frontend-only estimate: approximately **10–18 engineering days** for Phases 1–6, assuming one developer, existing API availability, decisions on category/artwork fields, and no backend endpoint changes. Testing on physical devices/Web, product taxonomy decisions, and any backend API/schema additions can increase this. Cart/order/payment/account persistence is out of scope for that estimate because the necessary backend APIs do not currently exist.

