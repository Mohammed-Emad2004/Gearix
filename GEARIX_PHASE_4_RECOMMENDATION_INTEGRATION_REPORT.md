# Gearix Phase 4 — Recommendation Integration Report

## 1. Summary

Phase 4 connects Flutter Product Details to the existing recommendation GET endpoints through ASP.NET Core. Direct replacements and purchase alternatives remain separate; the existing Python recommendation service is not called by Flutter. Recommendation product details are hydrated through the existing ASP.NET Product API so cards use the correct category artwork and numeric product route.

| Acceptance item | Result | Evidence |
|---|---|---|
| Flutter consumes existing ASP.NET recommendation endpoints | PASS | Repository requests `/api/Recommendations/replacements/{id}` and `/api/Recommendations/alternatives/{id}`; emulator UI showed live results |
| Python remains behind ASP.NET Core | PASS | Flutter repository uses `ApiClient` and ASP.NET paths only; Python URL is not configured in Flutter |
| Direct Replacements and Purchase Alternatives stay separate | PASS | Separate enum tracks, AppStore states, endpoint paths, section headings, and rendered lists |
| Actual recommendation data displayed | PASS | CPU product 1 and GPU product 9 emulator UI showed response names, prices, stock, reasons, compatibility/warnings, and scores |
| Recommendation cards navigate to current product details | PASS | Emulator taps opened product 2 (CPU) and product 13 (GPU); fresh details text was visible |
| Recommendation failures preserve Product Details and actions | PASS in widget test | Failure fake kept the product, Favorite, and Add to Cart controls visible |
| All automated tests and builds pass | PASS | 323 Flutter tests, analyzer clean, debug/release APK builds succeeded |
| Live empty-result and live Python-outage UI behavior | NOT VERIFIED | Live catalog responses were non-empty. ASP.NET currently converts downstream failures to HTTP 200 empty responses, making an outage indistinguishable from a valid empty result in Flutter. |

## 2. Initial Implementation Audit

Before implementation, Flutter had no recommendation API calls, recommendation DTO/model, recommendation repository, or recommendation state. `ProductDetailsScreen._buildRelatedProducts()` generated same-family cards from the local `AppStore.products` catalog. In remote-catalog mode this could present local related products alongside real details, but they were not recommendations from either endpoint.

The existing `ApiClient`, `ApiProductRepository`, `AppStore` (`ChangeNotifier`), category-specific `ProductArtwork`, product-details route, and English/Arabic localization were suitable integration points and have been reused.

## 3. Verified ASP.NET Contract

Source inspected: `Shopify-Backend-API/Shopify.Api/Controllers/RecommendationsController.cs`, `Shopify.Application/DTO/Recommendation/RecommendationResponseDTO.cs`, `RecommendationItemDTO.cs`, and `Shopify.Infrastructure/Services/RecommendationService.cs`.

| Track | Method and route | Query defaults | Response track value |
|---|---|---|---|
| Direct replacement | `GET /api/Recommendations/replacements/{productId}` | `topK=5`, `excludeOutOfStock=false` | `direct_replacement` |
| Purchase alternative | `GET /api/Recommendations/alternatives/{productId}` | `topK=5`, `excludeOutOfStock=false` | `purchase_alternative` |

`productId` must be a positive integer. `topK`, if used, must be 1–50. Flutter uses the defaults and does not add unsupported query behavior.

The actual envelope is `{ productId, track, recommendations }`. Each item has required `productId` (integer), `name` (string), `price` (decimal), `stockQuantity` (integer), `similarityScore` (number in the backend’s validated 0–1 range), and `reason` (string); optional fields are nullable `compatibilityStatus`, `warnings` (string array), and `evidenceFeatures` (object). The Flutter parser rejects invalid IDs, required fields, price/stock values, score ranges, optional-field types, response IDs, and track values. Empty `recommendations: []` is a valid successful result.

## 4. Flutter Architecture and Changes

Request path:

```text
ProductDetailsScreen
  -> AppStore (separate state by product ID and track)
  -> ApiRecommendationRepository
  -> existing ApiClient
  -> ASP.NET recommendations GET
  -> existing ProductRepository for product hydration
  -> ASP.NET GET /api/Product/{recommendedId}
```

| File | Change |
|---|---|
| `lib/data/dto/recommendation_dto.dart` | Strict DTO parsing for the actual response envelope and item fields |
| `lib/models/product_recommendation.dart` | Separate recommendation track, result, and state types |
| `lib/data/repositories/recommendation_repository.dart` | ASP.NET GET integration; validates response track/product, excludes self, de-duplicates IDs in backend order, hydrates product presentation using existing Product API repository |
| `lib/state/app_store.dart` | Independent keyed loading/data/error states, in-flight request deduplication, retry, late-response isolation, and five-minute in-memory success cache |
| `lib/main.dart` | Shares one existing `ApiClient` between the product and recommendation repositories and injects both into `AppStore` |
| `lib/screens/catalog/product_details_screen.dart` | Loads both tracks independently; reloads on route product ID changes; uses recommendation sections in remote mode while preserving local Related Equipment in mock mode |
| `lib/widgets/catalog/recommendation_section.dart` | Reusable localized loading, empty, retry/error, and recommendation-card UI |
| `lib/l10n/app_en.arb`, `app_ar.arb`, `lib/l10n/generated/*` | English/Arabic titles and state labels |
| `test/recommendation_*_test.dart` | DTO, repository, state, and widget coverage |

No Python, ASP.NET, SQL Server, schema, API contract, or Flutter HTTP-client implementation was changed. No SharedPreferences formats were changed, and recommendation responses are not persisted.

## 5. Recommendation Behavior and UI

Remote Product Details now renders two independent sections:

- **Direct Replacements / بدائل مباشرة** communicates replacement suggestions. It displays compatibility only when the backend supplies it and translates the known `CONFIRMED_COMPATIBLE` and `CONDITIONAL_COMPATIBLE` values. Warnings are shown when supplied.
- **Purchase Alternatives / بدائل للشراء** remains a separate purchase-choice list. It does not display alternative status as a compatibility guarantee.

Cards show backend name, price, stock, reason, optional status/warnings, and similarity as a decimal score (for example `0.69`), not a percentage. Product artwork comes from the hydrated current product model; it uses the existing category-specific neutral artwork when there is no matching real image. Cards open `ProductDetailsScreen` using the hydrated numeric product ID, which triggers the existing fresh-detail request.

The remote mode no longer shows locally generated Related Equipment beside actual recommendation sections. Mock/preview mode retains the previous local Related Equipment behavior. Product reviews, cart, favorite, quantity, and sticky purchase UI are unchanged.

Track state is keyed by `(productId, track)`. Duplicate simultaneous calls coalesce; the two tracks do not share state or cached values. Successful results are cached in memory for five minutes. Errors are not cached as empty results. A product A response remains in A’s state and cannot replace product B’s state. Each track has an independent retry button. Recommendation loading does not block the existing product content.

## 6. Runtime and Live Integration Results

### Services and API

| Check | Result |
|---|---|
| Python `GET /health` | HTTP 200; `model_loaded=true`; 50 products loaded |
| Python `GET /health/ready` | HTTP 200; ready; 50 products |
| ASP.NET `GET /api/Product` | HTTP 200; 50 products |
| CPU ID 1 replacements | HTTP 200; `direct_replacement`; 2 items, including product IDs 2 and 3 |
| CPU ID 1 alternatives | HTTP 200; `purchase_alternative`; 5 items |
| GPU ID 9 replacements | HTTP 200; `direct_replacement`; 5 items |
| GPU ID 9 alternatives | HTTP 200; `purchase_alternative`; 5 items |

Product ID 9 was confirmed in the live catalog as `NVIDIA GeForce RTX 4060 8GB`. The backend returned distinct real GPU candidates and reasons for the two tracks.

### Android Emulator

The available device was `emulator-5554`. A debug APK was built with `--dart-define=API_BASE_URL=http://10.0.2.2:5221`, installed, and launched. Home displayed catalog products, including AMD Ryzen 5 5600 and 5600X. On product 1, both live recommendation sections displayed two replacement cards and five purchase alternatives. On GPU product 9, both sections displayed five recommendations each. Tapping replacement cards opened product 2 (Ryzen 5 5600X) and product 13 (RTX 4060 Ti) with fresh API product detail data.

Reproduction command for the emulator:

```bash
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5221
```

Visual evidence captured from the emulator:

- [Home with API catalog products](phase4_emulator_home.png)
- [CPU live recommendation sections](phase4_emulator_cpu_recommendations.png)
- [GPU live recommendation sections](phase4_emulator_gpu_recommendations.png)

No account was created and no database-mutating endpoint was called. The emulator’s existing local cart/preferences remained intact.

Live empty recommendations and live Python outage were not induced. Empty state, a failing recommendation repository, retry, track independence, and product-ID late-response isolation were covered with test fakes. The UI continues to show the main product and its actions in the simulated failure test.

## 7. Error-Handling Limitation

The Flutter implementation can show an independent retryable error when ASP.NET returns a non-2xx status, malformed data, timeout, or network error. However, the current backend masks some downstream errors: `RecommendationService.GetRecommendationsAsync` catches `HttpRequestException` and other exceptions and returns a `RecommendationResponseDTO` with the requested product/track and an empty recommendations list (see `Shopify.Infrastructure/Services/RecommendationService.cs`, catch blocks around lines 65–82). `RecommendationsController.RecommendationResultAsync` wraps that result in `Ok(...)`.

Therefore Flutter receives HTTP 200 with an empty list and must display the valid empty state; it cannot know that Python may be unavailable. Treating all empty responses as errors would be incorrect because the same response is the legitimate empty-result contract. No backend change was made. To make the outage retryable in Flutter, the backend would need to return a distinguishable non-success/error contract for downstream failures; that is outside this Flutter-only phase.

The backend-generated recommendation reasons and warnings are currently English. Flutter localizes their labels but preserves the backend text to avoid changing recommendation meaning. Localized backend reason data is not part of the current contract.

## 8. Automated Verification

| Command | Result |
|---|---|
| Focused recommendation tests | PASS — 12 tests in the final focused run |
| Product Details/API and hardware specification regression tests | PASS — 7 tests in the combined focused regression run |
| `flutter test` | PASS — 323 tests |
| `flutter analyze --no-pub` | PASS — no issues found |
| `flutter gen-l10n` | PASS — localization bindings generated from English and Arabic ARB files |
| `flutter build apk --debug` | PASS — `build/app/outputs/flutter-apk/app-debug.apk` |
| `flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:5221` | PASS — emulator-configured debug APK built |
| `flutter build apk --release` | PASS — `build/app/outputs/flutter-apk/app-release.apk` (56.7 MB) |

The release build did not receive the local HTTP define. Existing `ApiEnvironment` still restricts HTTP to debug builds and approved local addresses; production/release configuration remains HTTPS-only. Android cleartext permission remains in the existing debug-only manifest/network-security configuration for `10.0.2.2`; no release cleartext setting was introduced.

## 9. Limitations and Next Steps

1. Resolve backend error transparency separately so Flutter can distinguish Python outages from valid empty results without changing the existing empty-result semantics.
2. If localized recommendation prose is required, extend the backend response contract with localized content or a localization key in a separately approved backend phase.
3. Keep recommendation behavior and compatibility decisions in the existing Python service; Flutter only validates, presents, and navigates.

No unresolved Flutter build, analyzer, automated test, or successful-path live integration blocker remains. The downstream error/empty ambiguity is the known backend limitation above.
