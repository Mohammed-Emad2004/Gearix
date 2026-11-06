# Gearix Phase 1 & 2 Implementation Report

## 1. Implementation Summary

Implemented the Flutter API foundation and ASP.NET-backed product catalog. Flutter now fetches `GET /api/Product` through a typed API client and repository, maps the six returned fields into the existing presentation model, and surfaces loading, empty, error, and retry states through the existing `AppStore` and screens.

Recommendations, product-details API calls, authentication, cart persistence APIs, orders, favorites synchronization, reviews, and backend changes were not implemented.

## 2. Architecture and Dependency Flow

```text
HomeScreen / CatalogScreen
          ↓ observes
       AppStore
          ↓
   ProductRepository
          ↓
      ApiClient
          ↓ HTTPS GET /api/Product
   ASP.NET Core API
          ↓
      SQL Server
```

The app constructs the repository and client in `lib/main.dart`, waits for local preference hydration, launches the app, and starts catalog loading asynchronously. The Python recommendation service is never referenced by Flutter.

Key files:

- API configuration and client: `lib/core/config/api_environment.dart`, `lib/core/network/api_client.dart`, `lib/core/network/api_exception.dart`
- DTO and mapping: `lib/data/dto/product_dto.dart`
- Repository: `lib/data/repositories/product_repository.dart`
- Async state and persistence compatibility: `lib/state/app_store.dart`
- UI connection: `lib/screens/home/home_screen.dart`, `lib/screens/catalog/catalog_screen.dart`

## 3. API Configuration Instructions

The URL is supplied with `--dart-define=API_BASE_URL=...`. The client validates an origin URL, rejects embedded credentials and URL paths, and requires HTTPS except for approved loopback/emulator addresses in debug builds. It does not override certificate validation.

| Target | API base URL | Conditions |
|---|---|---|
| Desktop local development | `https://localhost:7079` | This is the debug default; the local ASP.NET development certificate must be trusted. |
| Android emulator | `https://10.0.2.2:7079` | The backend must be reachable on the host port, and the certificate must be trusted and valid for the URL host. The default localhost certificate may not meet that condition. |
| Physical device | `https://<reachable-LAN-hostname-or-IP>:<port>` | Use a reachable host and trusted certificate whose SAN matches that hostname/IP. |
| Release/deployed app | `https://<deployed-api-origin>` | `API_BASE_URL` is required; there is no release localhost fallback. |
| Flutter Web | HTTPS API origin | Browser requests require backend CORS configuration. The current backend source does not configure CORS for this client, so browser integration is not established. |

Examples:

```powershell
flutter run -d emulator-5554 --dart-define=API_BASE_URL=https://10.0.2.2:7079
flutter run -d <device-id> --dart-define=API_BASE_URL=https://gearix-api.example.test
```

The checked-in project has no Windows desktop runner, and no Android emulator/device was listed by `flutter devices`. The web build compiles but does not remove the CORS requirement. No certificate workaround is included.

## 4. Product DTO and Mapping Decisions

`ProductDto` strictly parses the backend contract: integer `id`, non-empty string `name`, finite non-negative numeric `price`, nullable string `description`, non-negative integer `stockQuantity`, and positive integer `categoryId`. Missing or mistyped required fields raise `ApiContractException`; IDs are not defaulted to zero.

The API DTO keeps integer IDs. The adapter in `ProductDto.toProduct()` converts an ID once to its decimal string form because `Product.id` and existing routes/cart/favorite/review associations use strings. The UI model remains unchanged in type; details navigation and local associations continue to use the string field.

Backend fields not returned by the API receive non-claiming presentation values: empty brand and description (when null), `rating: 0`, `reviewCount: 0`, `originalPrice: null`, `featured: false`, empty specifications/tags, and a deterministic local artwork visual. Product cards suppress blank brands and zero ratings. No brand, rating, image, discount, or specification is fabricated.

### Category Mapping Evidence

The current product catalog was fetched from ASP.NET Core and contained 50 products across category IDs 1–8. The existing `Shopify-Backend-API/SQLQuery1.sql` taxonomy names CPU, GPU, RAM, Motherboards, Storage, PSU, Cooling, and Laptops. `Shopify-Backend-API/recommendation-service/app/services/feature_builder.py` explicitly identifies IDs 1–8 as CPUs, GPUs, RAM, motherboards, storage, PSUs, coolers, and laptops. Thus IDs 1–7 map to the existing broad **Components** category and ID 8 maps to **Laptops**. The live catalog group counts were 8, 8, 6, 7, 7, 5, 5, and 4 respectively.

No backend catalog records support the existing **Desktop PCs** or **Accessories** categories. They remain in the UI but do not receive guessed products. Unknown positive category IDs map to a new localized **Other** category so they are not mislabeled.

## 5. SharedPreferences, Cart, and Favorites Compatibility

Existing mock product IDs are string slugs (for example `msi-gf75-thin`), while API IDs are represented as decimal strings. The existing cart and favorites keys remain unchanged. Cart entries that do not resolve against the current catalog are retained in a separate unresolved map and merged back when persisting; they are not shown as products or attached to a different product. A previously saved key is only reconciled if the API later returns that exact ID. Existing slug favorites remain stored and do not match numeric API IDs.

The catalog starts with an empty product list in the production composition when a repository is present. Failed or empty requests never substitute `mockProducts`. Existing fixtures remain available to legacy screens/tests that construct `AppStore` without a repository.

## 6. Loading, Empty, Error, and Retry Behavior

- `AppStore` exposes `isLoadingProducts`, `productsLoaded`, and `productsError` separately from local `isHydrated`.
- Simultaneous loads share one in-flight request. Retry forces a new request after failure.
- API/contract/network/timeout failures leave the API product list unchanged and do not fall back to mock products.
- Home and Catalog use the existing catalog skeleton and empty-state components; Catalog and Home show a localized retry action after an initial load failure.
- Successful empty arrays are treated as a loaded empty catalog.
- Home uses the first six API products in backend order because the API does not provide a `featured` flag. API catalog cards do not imply discounts or ratings.
- Search and price/stock sorting/filtering remain local. Searchable API text is limited to name, description, and mapped category label. API mode preserves backend order for the neutral “Catalog order” option and omits rating sort because ratings are not in the DTO. There is no backend pagination, search, or filtering request.
- The Home category shortcuts retain their existing design. Desktop and Accessories currently return no catalog products because the backend has no matching categories in the live 50-product catalog.

## 7. Files Created

- `lib/core/config/api_environment.dart`
- `lib/core/network/api_client.dart`
- `lib/core/network/api_exception.dart`
- `lib/data/dto/product_dto.dart`
- `lib/data/repositories/product_repository.dart`
- `test/product_api_test.dart`
- `test/product_catalog_store_test.dart`
- `test/product_catalog_widget_test.dart`
- This report.

## 8. Files Modified

- `pubspec.yaml`, `pubspec.lock` — declare the existing resolved `http` 1.6.0 package as a direct dependency.
- `lib/main.dart` — construct API dependencies and load catalog after app launch.
- `lib/state/app_store.dart` — async catalog state, request deduplication, retry, and preservation of unresolved saved cart IDs.
- `lib/models/product.dart` — add an unclassified category and neutral generic hardware artwork type; include description in local searchable text.
- `lib/widgets/catalog/product_artwork.dart`, `lib/widgets/catalog/product_card.dart` — deterministic generic fallback and suppression of unsupported brand/rating display.
- `lib/widgets/catalog/catalog_product_grid.dart`, `lib/widgets/catalog/catalog_formatters.dart` — reuse loading/empty states and localize the fallback category/order label.
- `lib/screens/home/home_screen.dart`, `lib/screens/catalog/catalog_screen.dart` — connect existing screens to AppStore catalog state while retaining their layout.
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`, and generated localization classes — add bilingual category, catalog, error, and retry strings.

No ASP.NET Core, Python, database, certificate, or backend configuration file was modified. No migrations, data writes, package updates, or dependency version upgrades were performed. `flutter pub get` resolved the already locked HTTP package and updated its lockfile dependency classification. Flutter produced local build artifacts under ignored `build/` and package metadata under `.dart_tool/`.

## 9. Tests and Verification

| Check | Result |
|---|---|
| `flutter pub get` | PASS — dependencies resolved; `http` 1.6.0 is direct. Four unrelated packages have newer versions outside current constraints. |
| `flutter analyze` | PASS — no issues found. |
| Focused Phase 1/2 tests | PASS — 14 tests across API/DTO/repository, AppStore, Home, and Catalog. Covers success/empty/error response, invalid JSON/contract fields, HTTP details, timeout/network errors, invalid origins, retry, no mock fallback, saved cart-key preservation, and widget rendering/retry. |
| Full `flutter test` | PASS — 291 tests passed in the full suite on the final application source state. |
| Flutter Web debug build | PASS — `flutter build web --debug`; generated `build/web`. Browser-to-API use is still subject to CORS and TLS. |
| Windows debug build | NOT AVAILABLE — `flutter build windows --debug` reported: “No Windows desktop project configured.” |
| `flutter devices` | Windows, Chrome, and Edge available; no Android emulator/device available. |

No live Flutter browser/device request was claimed. Flutter widget tests use injected local fake repositories and do not rely on a live API/database.

## 10. Live Backend Verification

A safe read-only GET to `https://localhost:7079/api/Product` succeeded using the operating system HTTP client with normal TLS validation:

- HTTP status: **200**
- JSON root: array
- Product count: **50**
- Sample record: `id: 1`, `name: AMD Ryzen 5 5600`

The API origin returned the expected product contract and the catalog contains the category IDs used by the mapping above. This confirms the live endpoint response independently of the Flutter widget tests. It does not verify Flutter transport on Android or in a browser, nor does it re-test database connectivity separately from the successful API response.

## 11. Known Limitations

- Browser catalog calls require CORS support in ASP.NET Core; it is absent in the inspected backend configuration. Web compilation is not evidence of browser connectivity.
- Android emulator and physical-device transport were not tested because no Android device was available. TLS certificate host matching/trust must be resolved in the development environment without disabling validation.
- The project does not include a Windows desktop runner. The Web debug build was used as the available compilation target.
- API DTO properties do not include brand, rating, images, discounts, or specifications. Those remain absent in the integrated UI. Search over API catalog data is correspondingly limited.
- No catalog mapping exists for desktop PCs or accessories in the current backend catalog; those existing UI filters currently return empty results.
- Product details navigation still receives the catalog `Product` object and is not backed by a separate details endpoint in this phase.
- Existing local cart/favorites behavior remains local and does not imply backend persistence.

## 12. Recommended Next Phase

Proceed to Phase 3 (Product Details Integration) only after deciding how unavailable details fields should be represented. Before enabling Flutter Web or mobile device integration, configure a reachable HTTPS origin and the required trusted certificate; add backend CORS policy only as a separately approved backend change.
