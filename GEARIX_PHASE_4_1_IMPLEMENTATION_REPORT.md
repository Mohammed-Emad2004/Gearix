# Gearix Phase 4.1 — Recommendation UX & Reliability Polish

## 1. Executive Summary

Phase 4.1 improves recommendation card readability and makes ASP.NET Core report downstream recommendation failures as failures instead of successful empty results. Direct Replacements and Purchase Alternatives remain separate, Flutter continues to call ASP.NET Core only, and the Python algorithm and database were not changed.

**Automated verification:** 326 Flutter tests passed; Flutter analysis passed; ASP.NET recommendation tests passed (50); ASP.NET API build passed; Android debug and release APK builds passed. The emulator displayed live replacement and purchase-alternative results and opened a recommended product's fresh details page.

**Live failure limitation:** the already-running ASP.NET process was started before these changes and still returned HTTP 200 with an empty list for an unknown Python catalog product. The newly built and tested code maps that Python 404 to public HTTP 404. The running service was not stopped or replaced, so live failure semantics were not re-tested against the updated server process. Simulated service-unavailable and timeout responses were verified in isolated ASP.NET tests.

## 2. Initial Audit Findings and Checklist

Before edits, `git status --short` showed pre-existing, uncommitted Phase 4 implementation files and generated emulator screenshots on branch `main`. These were preserved; no reset, clean, stash, or commit was performed.

The source audit found:

- Flutter already kept independent replacement and purchase-alternative state in `AppStore`, with retry, request deduplication, and successful-result caching.
- The existing card printed long backend reasons and warnings inside fixed-height cards, exposed the raw score, and had no interaction for reading complete warning text.
- Python scores are ranking values combining similarity with track-specific bonuses/price factors. They are not probabilities or confidence values, so showing them as scores or percentages would be misleading.
- ASP.NET `RecommendationService` previously converted HTTP failures and transport exceptions into a successful empty `RecommendationResponseDTO`; malformed response bodies/contracts had a separate 502 mapping.
- Python FastAPI uses HTTP 200 for valid empty results, 404 for an unknown source product, 503 when not ready, and 422 for request validation.

The implementation checklist was: (1) map upstream failure types to safe HTTP errors and propagate cancellation, (2) add isolated status/timeout/contract tests, (3) simplify cards while preserving full explanations and warnings, and (4) verify Flutter, ASP.NET, builds, live services, and diff.

## 3. Flutter UX Changes

`lib/widgets/catalog/recommendation_section.dart` now:

- Separates the section purposes with localized descriptions: Direct Replacements are possible product replacements; Purchase Alternatives are other choices whose price/specifications may differ.
- Prioritizes artwork, name, price, stock availability, and a two-line backend reason preview.
- Keeps lengthy reason and warning content available in an info dialog; conditional warnings are also visibly flagged on replacement cards.
- Shows a compatibility badge only when the backend provides a status. Confirmed, conditional, incompatible, and unknown values have distinct labels and colors. Missing status produces no badge. Purchase Alternatives do not show replacement compatibility labels.
- Hides the raw similarity/ranking score from the normal card UI. The value remains in the existing parsed recommendation DTO for internal use.
- Retains independent loading, empty, error, and retry presentations for each section.

The existing dark theme, angular card treatment, artwork widgets, navigation callback, horizontally scrolling sections, AppStore, and backend data flow remain in use. No recommendation result is synthesized in Flutter.

English and Arabic keys were added to `lib/l10n/app_en.arb` and `lib/l10n/app_ar.arb`; generated localization files were regenerated.

## 4. ASP.NET Core Error Handling

### Before

`Shopify.Infrastructure/Services/RecommendationService.cs` returned an empty response for non-success Python HTTP responses, `HttpRequestException`, and broad exceptions. Flutter consequently could not tell service failures from valid empty results.

### After

`RecommendationService` now uses the existing injected `HttpClient`, its existing configured timeout, and the incoming cancellation token. It validates response product identity, track, recommendation list, item IDs, required values, nonnegative price/stock, and finite scores in the supported range. It does not read or log raw upstream response bodies.

`RecommendationsController` maps typed upstream outcomes to safe `ProblemDetails` responses. Replacements and alternatives still execute as independent endpoint calls.

| Upstream outcome | Public ASP.NET response |
|---|---|
| Valid response, including a genuine empty list | 200 with recommendation response |
| Python source product not found (404) | 404 ProblemDetails |
| Python unavailable (503) or transport connection failure | 503 ProblemDetails |
| Python 408/504 or configured HttpClient timeout | 504 ProblemDetails |
| Other upstream non-success status | 502 ProblemDetails |
| Malformed JSON or response contract violation | 502 ProblemDetails |
| Caller cancellation | Propagated; not mislabeled as Python timeout |
| Invalid route product ID / invalid `topK` | Existing route/400 validation behavior retained |

Problem details include a safe title and user-facing message. Internal hostnames, exception details, secrets, and upstream response text are not returned. Structured server logs include endpoint, product ID, track, and upstream status/result count as applicable; normal empty lists are logged as successful responses.

`IRecommendationService` accepts optional cancellation tokens, and the controller passes `HttpContext.RequestAborted`. No new client or unbounded wait was introduced. No Python, algorithm, database, or production transport configuration was changed.

## 5. Python Contract Compatibility

Python source inspection confirmed the existing `/recommendations/similar` POST contract accepts the two track strings and returns `product_id`, `track`, and `recommendations`; valid no-match results are HTTP 200 with an empty list. The response uses snake_case while ASP.NET's public API serializes camelCase. Optional compatibility, warnings, and evidence fields may be absent/null. Scores are bounded ranking values, not probabilities.

Error handling reuses these existing Python responses. There was no contract defect requiring Python source changes.

## 6. Tests Added or Updated

### ASP.NET Core

`Shopify-Backend-API/Shopify.Recommendation.Tests/RecommendationMappingTests.cs` now covers successful per-track operation, valid empty results, upstream 404/429/500/503/504 mapping, timeout, caller cancellation, independent replacement success when alternatives fail, malformed JSON, contract validation, secret/body redaction, and route/query validation. The existing test that asserted non-success-to-empty behavior was updated to assert a typed unavailable exception.

### Flutter

`test/recommendation_widget_test.dart` covers absent compatibility, hidden score, compact card details with long names/reasons/warnings, conditional compatibility, retry into fresh results, navigation callback behavior, and preservation of Product Details actions after recommendation failure.

`test/recommendation_store_test.dart` covers track independence, request deduplication, successful empty state, retry, late responses, and independent success/error states. Existing DTO and repository tests remain in the focused test set.

### Exact results

- Focused recommendation tests across four files: **PASS** (14 tests before the added retry assertion); the updated recommendation widget file was rerun separately and **5/5 passed**.
- Full Flutter suite: **PASS — 326 tests, 0 failures**.
- `flutter analyze`: **PASS — no issues found**.
- ASP.NET recommendation test project: **PASS — 50 passed, 0 failed, 0 skipped**.
- ASP.NET API project build: **PASS — 0 errors**. Existing warning `CS8613` remains in `Shopify.Infrastructure/Reposatory/ProductReposatory.cs:88`, outside this phase.
- `git diff --check`: **PASS** (only a line-ending conversion warning for the edited C# service file).

Commands used:

```text
flutter test test/recommendation_widget_test.dart test/recommendation_store_test.dart test/recommendation_dto_test.dart test/recommendation_repository_test.dart
flutter test
flutter analyze
flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:5221
flutter build apk --release --dart-define=API_BASE_URL=https://localhost:7079
dotnet test Shopify-Backend-API/Shopify.Recommendation.Tests/Shopify.Recommendation.Tests.csproj --no-restore --verbosity minimal -m:1 -p:BaseOutputPath=build/phase41-dotnet/bin/
dotnet build Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj --no-restore --verbosity minimal -m:1 -p:BaseOutputPath=build/phase41-api/bin/
git diff --check
```

Isolated .NET output directories avoided locking assemblies used by the pre-existing running API process. These build/test outputs are temporary artifacts under `build/`.

## 7. Live Service and Emulator Verification

Read-only requests to the running local services returned:

| Request | Result |
|---|---|
| Python `GET /health` | 200; model loaded; 50 products reported |
| Python `GET /health/ready` | 200; ready; 50 products reported |
| ASP.NET `GET /api/Recommendations/replacements/1` | 200; actual records returned, including product IDs, names, prices, stock, reason, score, status, warnings, and evidence where present |
| ASP.NET `GET /api/Recommendations/alternatives/1` | 200; actual records returned |
| ASP.NET `GET /api/Recommendations/replacements/999999999` | 200 with empty list from the **pre-existing running API process**; not evidence for the updated implementation |

The updated server was built and its error mapping tested with mocked upstream responses. It was not launched beside the existing service because the latter is a user-running process; controlled failure was tested without stopping/reconfiguring that service.

Flutter launched on emulator `emulator-5554` with `API_BASE_URL=http://10.0.2.2:5221`. The app was continued as guest (no account or order was created). The CPU Product Details view rendered Direct Replacements and Purchase Alternatives separately; live replacement cards showed price, stock, concise reason, confirmed/conditional compatibility, and warning affordance. Similarity scores were not shown. Tapping a replacement opened fresh details for product ID 2. The main product actions remained visible. This manually verified normal CPU results and recommendation navigation; a controlled live service failure/retry on emulator was **NOT VERIFIED**. GPU was not rechecked in this refinement phase.

Saved emulator captures:

- `build/gearix_phase41_home.png`
- `build/gearix_phase41_details_top.png`
- `build/gearix_phase41_recommendations.png`
- `build/gearix_phase41_recommended_detail.png`

The app session's pre-existing local cart badge was visible during testing and was left intact.

## 8. Files Created or Modified

Phase 4.1 backend edits:

- Modified `Shopify-Backend-API/Shopify.Api/Controllers/RecommendationsController.cs`.
- Modified `Shopify-Backend-API/Shopify.Application/Services/IRecommendationService.cs`.
- Added `Shopify-Backend-API/Shopify.Application/Services/RecommendationServiceExceptions.cs`.
- Modified `Shopify-Backend-API/Shopify.Infrastructure/Services/RecommendationService.cs`.
- Modified `Shopify-Backend-API/Shopify.Recommendation.Tests/RecommendationMappingTests.cs`.

Phase 4.1 Flutter edits:

- Modified the existing Phase 4 recommendation widget `lib/widgets/catalog/recommendation_section.dart`.
- Modified `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`, and generated localization files under `lib/l10n/generated/`.
- Modified `test/recommendation_widget_test.dart` and `test/recommendation_store_test.dart`.

`lib/main.dart`, `lib/screens/catalog/product_details_screen.dart`, `lib/state/app_store.dart`, recommendation DTO/repository/model files, and the Phase 4 report were already present as uncommitted work before this refinement began. Their existing Phase 4 behavior was preserved. The earlier Phase 4 emulator screenshots were also preserved.

## 9. Known Limitations and Security

- The currently running API executable has not been restarted, so live Python-failure status behavior reflects the old loaded assembly. The new behavior is verified by build and ASP.NET tests, not by a live updated server process.
- Emulator retry under a real service outage was not verified. Widget retry and ASP.NET timeout/unavailability behavior were verified with isolated fakes.
- Recommendation descriptions remain backend-provided English prose. Section labels and compatibility states are localized; the backend reason/warning text itself is shown intact because Flutter does not generate or rewrite claims.
- Existing API startup log might not include all structured recommendation event examples until the updated build is deployed/restarted.
- No certificate validation was disabled, no global cleartext policy was changed, and no upstream response body or secret is returned to clients.

## 10. Recommended Remaining Work

After approval, restart/deploy the updated ASP.NET API in its normal development process and verify a Python 404, unavailable response, and timeout against that instance. Then test retry from the emulator with a controlled safe test dependency/configuration. These steps require control of the running service and were not performed here.
