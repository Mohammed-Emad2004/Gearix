# Gearix Flutter–Backend Integration Analysis

**Audit date:** 2026-11-06  
**Scope:** Current Flutter implementation and current ASP.NET Core API source, cross-checked against the completed audit and stabilization reports. This is analysis only; no application code or configuration was changed.

## Executive Summary

Flutter currently makes **zero calls to the Gearix ASP.NET Core API**. Product browsing, search, category filtering, favorites, cart, checkout and order history use in-memory state, compile-time mock fixtures or local preferences. Sign-in and registration screens validate fields and navigate locally; they do not call the backend. No Flutter HTTP client, API base URL, backend DTO serializer, repository or recommendation model was found.

Backend integration is feasible through the existing architecture: `AppStore` is a `ChangeNotifier` passed to the relevant screens, and the UI already has product-grid loading and empty states. It currently has no asynchronous catalog refresh/error state, no repository and its product list is an immutable constructor argument. The primary migration challenges are string mock slugs versus integer backend IDs, missing presentation fields, the backend’s numeric category IDs with no category name in `ProductDTO`, and absent APIs for orders/cart/profile/reviews/search/paging.

Backend source currently offers a list and item product GET, two recommendation GETs, and login/register POSTs. The completed stabilization report verified 50 products, Swagger and both recommendation GET paths at that time. This document treats source contracts as authoritative and labels authentication runtime as unverified.

## 1. Flutter Architecture Audit

### Structure and app composition

- Entry: `lib/main.dart` initializes Flutter, constructs `AppStore()`, awaits local preference hydration, and runs `GearixApp`.
- Routing: `lib/navigation/app_routes.dart` defines named route constants. `lib/app.dart` uses `MaterialApp.onGenerateRoute` and passes the shared `AppStore` into screens. Product detail navigation commonly passes a whole `Product` object as a route argument, not a product ID.
- Main data/state: `lib/state/app_store.dart` is a manual `ChangeNotifier`. Screens listen using `AnimatedBuilder`; widgets receive the store via constructors. No Provider, Riverpod, Bloc, GetIt or other DI framework is present.
- Models: `lib/models/product.dart`, `cart_line.dart`, `review.dart`, and `address.dart`. Only addresses implement `toJson`/`fromJson`; Product has no JSON conversion. Cart and favorites persist local product keys/quantities in SharedPreferences, not full product records.
- Data sources: `lib/data/mock_products.dart` is a compile-time product catalog; `lib/data/mock_reviews.dart` provides local reviews. `orders_screen.dart` defines `mockOrders` containing those products. `AppStore` defaults its products parameter to `mockProducts` and initializes mock reviews.
- Local storage: `shared_preferences` stores cart, favorites, theme, onboarding state, addresses and locale. It is not secure token storage.
- Dependencies: Flutter SDK, `google_generative_ai`, `flutter_localizations`, `intl`, and `shared_preferences`. There is no declared HTTP package. Gemini chat is a separate direct third-party integration, not a Gearix backend API client.
- Localization/theme: generated English/Arabic ARB localizations; `AppTheme`, design tokens and Gearix typography/colors. Preserve these as UI presentation concerns during data integration.
- Loading/error patterns: `CatalogProductGrid` already supports skeleton loading (`isLoading`) and empty states, but `CatalogScreen` does not pass API loading/error state. Error feedback exists in chat/forms; product data has no network error state. The catalog grid has no dedicated API retry/error widget.

### Current product/state behavior

`AppStore` stores an immutable `List<Product>` set only at construction. Search, category filtering, price range, stock filtering, and sorting all execute locally in `filteredProducts`. Favorite IDs are `Set<String>`; cart quantities are `Map<String, int>` persisted as JSON string keys; product lookup scans for matching String ID. There is no method to load or replace products asynchronously.

### Best integration points

1. `main.dart` is the composition root for a configured HTTP client, repositories and the existing `AppStore`.
2. `AppStore` can retain its `ChangeNotifier` role and expose catalog loading/error state plus repository-backed products; no new state framework is needed.
3. `HomeScreen`, `CatalogScreen`, `ProductDetailsScreen`, `FavoritesScreen`, `DealsScreen` and `CartScreen` already consume the shared store/model and are the first presentation integration points.
4. `CatalogProductGrid` has a skeleton and empty presentation path that can be wired without redesign. A distinct network error/retry presentation still needs to be defined using existing surfaces.
5. `ProductDetailsScreen._buildRelatedProducts` is the local related-item implementation to replace/augment with two calls to the ASP.NET recommendation GET endpoints.
6. `app.dart` route arguments should transition from whole product objects toward stable integer product IDs for refresh/deep-link-safe details, while preserving existing visual route transitions.

## 2. ASP.NET Core API Contract Inventory

Source: `Shopify.Api/Controllers/ProductController.cs`, `AuthController.cs`, `RecommendationsController.cs`; DTOs under `Shopify.Application/DTO/`; startup serialization/auth config in `Shopify.Api/Program.cs`.

All contracts below are served from the ASP.NET Core origin. Launch profiles currently use HTTPS port 7079 and HTTP port 5221, with HTTP redirecting to HTTPS. Flutter must call ASP.NET only; Python host/port are internal and must never be shipped in Flutter.

### Product API

| Method and path | Source | Contract |
|---|---|---|
| GET `/api/Product` | `ProductController.GetProducts` | 200 JSON array of `ProductDTO`; no query parameters, pagination, search, sort or category filter. |
| GET `/api/Product/{id}` | `ProductController.GetProduct` | Positive integer ID; 200 same `ProductDTO`; 404 string `Product not found.` when service returns no row. |

Product response properties: `id` integer, `name` string, `price` JSON number (C# decimal), `description` nullable string, `stockQuantity` integer, `categoryId` integer. No category object/name, image URL, brand, old price/discount, rating, review count, featured flag, visual asset, specifications or search tags are returned. No pagination/filter API is implemented. The item endpoint is the product-details endpoint; there is no richer separate details route.

Live verified example (stabilization report; values are actual API response fields):

    {
      "id": 1,
      "name": "AMD Ryzen 5 5600",
      "price": 4500.0,
      "description": "AMD Ryzen 5 5600 desktop processor, 6 cores, 12 threads, Zen 3 architecture, AM4 socket, suitable for gaming and everyday computing.",
      "stockQuantity": 10,
      "categoryId": 1
    }

### Recommendation APIs

| Method and path | Query parameters | Purpose |
|---|---|---|
| GET `/api/Recommendations/replacements/{productId}` | `topK` integer, default 5, range 1–50; `excludeOutOfStock` bool, default false | Direct Replacement track with compatibility filtering. |
| GET `/api/Recommendations/alternatives/{productId}` | `topK` integer, default 5, range 1–50; `excludeOutOfStock` bool, default false | Purchase Alternative track. |
| POST `/api/Recommendations/similar` | JSON body: `productId`, `track`, `topK`, `excludeOutOfStock` | General backend route; Flutter has no need to call Python directly. This POST is outside the requested GET integration path. |

The two GET routes require a positive integer product ID in route matching. Responses use camelCase:

- Top-level `productId` integer, `track` string, `recommendations` array.
- Each item: `productId` integer, `name` string, `price` number, `stockQuantity` integer, `similarityScore` number in [0,1], `reason` string, optional/null `compatibilityStatus`, `warnings` array, and `evidenceFeatures` object.
- Track strings: `direct_replacement`, `purchase_alternative`.

Live verified Direct Replacement item (stabilization report):

    {
      "productId": 1,
      "track": "direct_replacement",
      "recommendations": [
        {
          "productId": 2,
          "name": "AMD Ryzen 5 5600X",
          "price": 5200.0,
          "stockQuantity": 8,
          "similarityScore": 0.6869,
          "reason": "Drop-in replacement: matching socket and architecture.",
          "compatibilityStatus": "CONFIRMED_COMPATIBLE",
          "warnings": [],
          "evidenceFeatures": {
            "category_id": 1,
            "product_id": 2,
            "name": "AMD Ryzen 5 5600X",
            "price": 5200.0,
            "socket": "AM4",
            "arch": "Zen 3",
            "cores": 6
          }
        }
      ]
    }

Source/runtime errors:

- Invalid `topK` outside 1–50 returns 400 with a plain text string: `topK must be between 1 and 50.` (verified live).
- Invalid/non-positive or non-integer path ID may not match the route and can result in 404; exact routing response for each malformed form is not verified here.
- Controller declares 502 ProblemDetails for invalid engine response. `RecommendationService` currently converts Python non-success/unreachable errors to an empty response DTO, so these may appear as HTTP 200 with empty recommendations instead of a clear upstream failure. Missing product IDs inside the Python catalog can therefore also be masked as empty 200. A Flutter empty state must not claim a verified upstream error.
- No authentication is required by the recommendation controller.

### Authentication API

| Method and path | Request | Response and behavior |
|---|---|---|
| POST `/api/Auth/Login` | `email`, `password` | 200 `{ "token": string, "expiration": UTC date-time }`; invalid credentials 401 `{ "message": "Invalid email or password." }`; invalid model 400; missing effective JWT key 500. |
| POST `/api/Auth/Register` | `firstName`, `lastName`, `email`, `password`, `confirmPassword`, `phoneNumber` | 201 with empty body on success; 400 model-state/Identity validation errors. |

DTO requirements: login email uses `[EmailAddress]` and an additional regex limited to Gmail/Yahoo domains. Registration requires first/last name, Gmail/Yahoo email, password and matching confirmation; phone number regex permits Egyptian mobile prefixes 010/011/012/015 followed by eight digits (the property is not annotated `[Required]`). The Flutter registration form currently accepts a broader email pattern and validates phone by length, so client validation does not mirror backend constraints.

JWT is signed with HMAC-SHA256 and expires three hours after issuance; claims include user ID, username, email and JWT ID. No refresh token, refresh endpoint, logout, forgot-password, email verification, reset-password or profile endpoint exists. Bearer validation is configured in `Program.cs`; of inspected controller actions, only POST `/api/Product` has `[Authorize]`. Login/register behavior was not runtime-tested in this analysis; do not create an account as an integration test.

## 3. Product DTO Compatibility

Flutter model: `lib/models/product.dart`. Backend model: `Shopify.Application/DTO/ProductDTO.cs`.

| Flutter Product field | Flutter type / use | Backend field | Mapping / compatibility |
|---|---|---|---|
| `id` | `String`; card keys, cart/favorites, SKU text | `id` | **Incompatible type and identity**: backend integer; mock uses slugs. No mapping exists. |
| `name` | non-null String | `name` | Direct. |
| `brand` | non-null String; display/cart feedback/search | — | Missing. Do not assume brand can be parsed reliably from all names. |
| `category` | `ProductCategory` enum with Laptops, Desktop PCs, Components, Accessories | `categoryId` integer | Not directly mappable; no category name/object is included. Enum has four groups; backend category ID taxonomy is not exposed through a category API. |
| `price` | double | `price` decimal serialized as JSON number | Numeric conversion is straightforward; retain precision/formatting explicitly. |
| `originalPrice` | nullable double; discount calculations/deals | — | Missing; current Deals screen cannot calculate API-backed discounts. |
| `rating` | double; default 0 | — | Missing. |
| `reviewCount` | int; default 0 | — | Missing. |
| `stockCount` | int; default 0 | `stockQuantity` int | Direct rename. |
| `featured` | bool; default false, home sorting | — | Missing. |
| `description` | non-null String | `description` nullable string | Nullable mismatch; adapter must normalize null or model must become nullable. |
| `visual` | required ProductVisual enum; local artwork dispatch | — | Missing; UI requires local presentation fallback/mapping or backend media contract addition. |
| `visualVariant` | int | — | Missing. |
| `specifications` | Map<String,String> | — | Missing from ProductDTO (recommendation evidence does not provide full details for source product). |
| `searchTags` | List<String>; local search | — | Missing. |
| `isInStock` | derived from `stockCount > 0` | derived from `stockQuantity` | Compatible after field mapping. |
| `discountPercent` | derived from `originalPrice` | — | Cannot compute from current DTO. |
| `searchableText` | category, brand, specs, tags and name | only name/description/categoryId | Current search richness cannot be preserved exactly. |

There are no Product serialization methods or generated serializers in Flutter. The backend response uses camelCase and nullable `description`; category is only an ID. It has no image URLs. The current UI's image/illustration system is local (`ProductArtwork`, `ProductVisual`) and should be preserved with deterministic fallback mappings rather than expecting remote media that the API does not return.

### Product ID decision

Recommended target: **backend integer `id` is the canonical identity for API-backed products**. Use Dart `int` in the API/domain model, serialize as a JSON number, and pass integer IDs to item/recommendation routes. This avoids repeated parse/failure paths and aligns all three server-side contracts (ASP.NET and Python both use integer IDs).

Compatibility impact to address in implementation:

- The current `Product.id` is a `String`; product IDs are literal fixture slugs, not generated IDs.
- Navigation currently passes Product objects, so numeric IDs do not need to be inserted into route strings immediately; however, ID-based route arguments are safer for API refresh/deep links.
- `AppStore` uses `Set<String>` favorites, `Map<String,int>` cart quantities, string product lookup, and persists the keys in SharedPreferences. Numeric IDs require store/persistence changes. Existing slug-keyed favorite/cart entries cannot be reliably mapped to unrelated backend IDs; do not silently reinterpret or claim migration is possible.
- Product/review association uses `Review.productId` String and mock review slugs. Reviews have no backend endpoint; retain as mock-only or define a deliberate string representation for local associations.
- Product card keys, hero tags and localized SKU display use the ID; these can render integer IDs as strings without changing backend identity.
- Do not keep a dual “slug plus numeric ID” identity indefinitely. A temporary mock adapter may use a presentation key, but API identity must remain explicit and unambiguous.

## 4. Recommendation Model Requirements

No Flutter recommendation model or recommendation API call was found. Minimum models should represent only returned contract fields:

- `RecommendationResponse`: `int productId`, `String track`, `List<RecommendationItem> recommendations`.
- `RecommendationItem`: `int productId`, `String name`, `double price`, `int stockQuantity`, `double similarityScore`, `String reason`, nullable `String compatibilityStatus`, nullable/list-of-string `warnings`, and nullable `Map<String,dynamic> evidenceFeatures`.

Do not add image, brand, rating, category, or complete Product fields to this contract; they are not returned. If an existing product tile requires those fields, use the same explicit local presentation mapping or fetch the product by ID from GET `/api/Product/{id}`. The recommendation object already contains enough data for a compact name/price/stock/reason result without a follow-up product request.

## 5. Screen-by-Screen Integration Mapping

Classification describes current Gearix backend integration, not whether the screen UI exists.

| Flutter Screen / route | Current data source | Required API | Integration status | Required changes |
|---|---|---|---|---|
| Home `/home` | `AppStore.products` → mockProducts | GET `/api/Product` | Mock Data | Populate existing store; map absent home/deal fields with explicit presentation defaults; keep home layout. |
| Product listing `/products` | `AppStore.filteredProducts` | GET `/api/Product` | Mock Data | Repository-backed catalog; retain local sort/filter if product set remains small; loading/error/empty states. |
| Category listing (catalog mode) | Same catalog plus local ProductCategory predicate | GET `/api/Product`; no server category endpoint | Mock Data | Establish a documented CategoryId-to-UI mapping; do not infer names from absent DTO fields. |
| Search (catalog mode) | Local `searchableText` and `AppStore.setSearchQuery` | GET `/api/Product`; no search endpoint | Mock Data | Initially retain client-side filter after catalog load; note reduced fields mean lower search coverage. |
| Product details `/product-details` | Product object passed from local catalog | GET `/api/Product/{id}` | Mock Data | Pass/resolve integer ID, fetch/refresh details; handle fields absent from API and preserve local artwork. |
| Related products section | Same-category-or-brand local heuristic, first five products | GET recommendations replacements and/or alternatives | Mock Data | Add user-facing intent selection/sections, parse returned recommendation models and provide empty/error states. |
| Deals `/deals` | Local originalPrice/discountPercent | GET `/api/Product` | Mock Data | Backend lacks originalPrice/discount; cannot faithfully populate deals until a source/contract is defined. |
| Favorites `/favorites` | AppStore products + local SharedPreferences IDs | GET `/api/Product` | Mock Data | Keep favorites local unless a server favorite API is added; reconcile old slug keys. |
| Cart `/cart` | AppStore products/cart quantities + SharedPreferences | No cart endpoint exists | Mock Data | Catalog-backed product display is possible; persistence, pricing and stock validation remain local until backend cart APIs exist. |
| Checkout `/checkout` | AppStore local cart/address and local promo/payment UI | No checkout/order/payment endpoint exists | Mock Data | Do not claim order placement/payment; backend order APIs and contract required first. |
| Order confirmation `/order-success` | Local OrderModel generated by checkout | No order create endpoint | Mock Data | Requires actual order response contract; retain current screen but only navigate after a real future order API succeeds. |
| Orders `/orders` | Hard-coded `mockOrders` | No orders endpoint | Mock Data | Backend order/list endpoint and user authorization needed. |
| Order details `/order-details` | OrderModel from mock order/local checkout | No order details endpoint | Mock Data | Backend order detail endpoint and DTO required. |
| Sign in `/sign-in` | Form validation + local navigation | POST `/api/Auth/Login` | Not Implemented | Match domain email rules, parse JWT/expiration, display server errors, manage auth state. |
| Sign up `/sign-up` | Form validation + local navigation | POST `/api/Auth/Register` | Not Implemented | Split full name, mirror Gmail/Yahoo and phone constraints, send confirm password, handle 201/400. |
| Forgot/verify/reset auth screens | Local form/navigation flow | No corresponding endpoints | Not Implemented | Backend contract is missing; do not represent current screens as server-backed recovery. |
| Profile `/profile` and account `/account` | Local/static UI; no authenticated profile request | No profile endpoint | Not Implemented | Requires profile read/update API; JWT claims are not a full profile contract. |
| Addresses `/addresses` | AppStore defaults and SharedPreferences | No address endpoint | Mock Data | Remains device-local until backend address API is designed. |
| Hardware collection / category selection | Static category presentation, navigates to catalog | GET `/api/Product` indirectly | Partially Integrated | No API call today; can navigate to repository-backed catalog once category mapping exists. |
| Chat | Gemini provider through google_generative_ai | No Gearix API dependency | Not Implemented (for Gearix backend) | Out of product API scope; preserve existing separate integration. |
| Settings, About, Contact, Welcome, Splash | App preferences/static content/onboarding | None required for initial catalog work | Not Implemented (no backend needed) | No backend work needed unless account settings or onboarding persistence later changes. |

**Screen counts (route-level, with modes grouped):** 10 commerce/order route surfaces currently depend on mock catalog or local demo shopping/order state: Home, Products (including category and search modes), Product Details, Favorites, Deals, Cart, Checkout, Order Confirmation, Orders and Order Details. Six primary product-facing screens (Home, Products, Product Details, Favorites, Deals and Cart) already consume the shared AppStore and are the best incremental integration points. This means “structurally ready” only; **zero screens are currently backend-integrated**, and none is turnkey without the repository, model mapping and load/error state work.

## 6. Authentication Readiness

The backend can issue three-hour JWTs on login and supports registration with validation, so basic sign-in/register are technically integrable. They are not yet a complete account system: no refresh token, logout/revocation, password recovery, email verification, profile or order/cart APIs. Only Product POST currently has `[Authorize]`; public product and recommendation GETs need no token. Therefore JWT integration is valid for a minimal authentication milestone, but it does not currently unlock server-backed profile or commerce behavior.

The existing Flutter sign-in validator and registration form do not fully match backend rules. Login endpoint restricts email to Gmail/Yahoo; Flutter's form accepts broader domains. Flutter registration accepts broad email and only checks phone length, while backend applies Gmail/Yahoo and Egyptian phone regex. Backend Register requires confirmPassword and distinct first/last name; Flutter collects one full name. Login's token response expiration is UTC and there is no refresh endpoint. Use a platform secure-storage plugin for JWT if approved during implementation; SharedPreferences is already used for non-secret app preferences and should not be used for bearer tokens.

## 7. Current Compatibility Problems

1. No Flutter-to-ASP.NET HTTP calls or configured API origin exist.
2. String slug product IDs conflict with positive integer API/recommendation IDs; local persistence contains non-mappable keys.
3. Product DTO lacks many required presentation/search fields; category name and product image are absent.
4. Numeric CategoryId cannot map unambiguously to four Flutter categories from response data alone. No Category API/controller is implemented.
5. Product list has no server search, category filter, paging or sort. Initial integration must fetch all 50 (current verified catalog; not a promised stable count) and filter client-side, or backend contracts must be extended later.
6. Deals require originalPrice, absent from DTO; ratings and reviews are local-only.
7. Cart, checkout, order, address, favorites, profile and review persistence have no backend endpoints.
8. Recommendation model/UI is absent. The API can return compact recommendation items and two intent types, but current Related Equipment heuristic is not the same function.
9. Backend recommendation upstream errors can be represented as HTTP 200 with empty items; client cannot reliably distinguish an empty result from Python failure.
10. Auth UI/backend validation mismatch; JWT has no refresh lifecycle, and no user-profile endpoint exists.
11. Flutter Web is a supported project target, but `Program.cs` has no CORS registration. HTTPS/dev certificate trust and CORS need platform validation before Web integration.

## 8. Recommended First Implementation Task

Start with an approved **API foundation + read-only product contract slice**: define the integer-ID API-facing Product DTO/adapter, introduce a cross-platform HTTP client configured only for ASP.NET, add a ProductRepository, and wire it to existing AppStore loading/error state while leaving the current widgets/theme/navigation intact. Before replacing mock defaults, agree on numeric category mapping and explicit fallbacks for missing artwork/brand/discount fields. Then integrate Home/Catalog as the first visible vertical slice.

