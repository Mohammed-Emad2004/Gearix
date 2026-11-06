# Gearix Phase 5 — Search & Categories

## 1. Summary

Phase 5 builds on the existing API-backed catalog, `AppStore`, and catalog UI. Search now handles case and repeated whitespace safely, remains local, and is debounced for 180 ms while typing. The existing verified category mapping is reused; the UI exposes only All Gear plus the four user-facing categories. Empty Desktop PC and Accessories selections now have a localized category-specific message.

**Verification:** `flutter analyze` passed; all **336 Flutter tests** passed; `flutter build web --debug` passed; `flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:5221` passed; `git diff --check` passed. The updated catalog was also tested against the live ASP.NET API on Android Emulator.

## 2. Initial Audit Findings

Before editing, the working tree was clean on branch `main`.

The source audit found that the project already had:

- `AppStore.filteredProducts`, `setSearchQuery`, `selectCategory`, local sorting and stock/price filters.
- Catalog search UI, clear action, category pills, a category filter sheet, Home category shortcuts, and empty/loading/error/retry states.
- API catalog products in the same `AppStore._products` collection used by these filters. No parallel catalog state or network search exists.
- A central category conversion in `ProductDto.toProduct()`: IDs 1–7 map to Components, ID 8 maps to Laptops, and other IDs remain Unclassified.
- Existing name, description, brand/tags/specification and localized category text search. API records have backend name and description; absent presentation fields are empty/default and are not created for search.

Two gaps remained. Search used a direct substring after trimming/lowercasing, so repeated internal spaces could prevent a match, and every key change immediately notified the whole catalog screen. Also, the category selectors iterated every enum value, exposing the internal Unclassified fallback in the selectable list, and empty categories used the generic “no products found” state.

The backend `Category` entity stores numeric IDs and names, but no category seed mapping was found in backend source. The approved mapping already in the Flutter DTO was retained. A read-only request to the current catalog verified 50 live products grouped by IDs 1–8.

## 3. Implementation

### Search

`AppStore.filteredProducts` now normalizes both the query and searchable text using trim, lowercase, and whitespace collapse. This preserves the existing searchable fields and Arabic category-label matching, handles null descriptions through the existing DTO-to-model adapter, and returns the full loaded set for an empty or whitespace-only query.

`CatalogScreen` now debounces keystroke-driven store updates by 180 ms. Search is still entirely local and performs no catalog request. Submitting commits immediately. Pending text is committed when leaving the screen, and canceled when the screen receives a different store. Category changes remain immediate and do not clear the query. Clearing the search field preserves the selected category.

### Category filtering

`ProductDto.toProduct()` remains the single ID-to-category mapping; `AppStore` filters by the mapped `Product.category`, so widgets contain no category ID checks. All Gear clears the selected category and includes all fetched products, including an unknown category fallback. Components and Laptops use the existing conversion. Unknown backend IDs are not assigned to either supported category.

A shared `catalogCategories` list now contains exactly Laptops, Desktop PCs, Components, and Accessories. Both the catalog toolbar and filter sheet reuse it; the internal Unclassified model fallback is not shown as a selectable category.

When the loaded catalog has no results for a selected category and the query is empty, the catalog shows its own localized “No products in this category yet” message. Search misses continue to use the existing search empty state. An API load failure continues to take precedence over filtered-empty states and keeps the existing retry action.

## 4. Category Evidence and Live Catalog

The existing adapter maps `categoryId` values 1–7 to Components and 8 to Laptops. A read-only `GET /api/Product` response returned 50 products with this distribution:

| Backend category IDs | Flutter category | Live products |
|---|---|---:|
| 1–7 | Components | 46 |
| 8 | Laptops | 4 |
| No matching IDs | Desktop PCs | 0 |
| No matching IDs | Accessories | 0 |

This mapping is supported by the current DTO mapping plus the live product catalog. Backend product DTOs do not contain a category name; no category name is inferred for individual records.

## 5. Localization

Added `catNoCategoryProductsTitle` and `catNoCategoryProductsMessage` in English and Arabic ARB files. Generated localization classes were regenerated with `flutter gen-l10n`. Existing search placeholder, no-results text, clear-search label, and category names were reused.

## 6. Tests

Added `test/catalog_search_category_test.dart` covering:

- Case-insensitive matching, names, descriptions, repeated/outer whitespace, empty query, null descriptions, and Arabic text/category labels.
- IDs 1–7, ID 8, and unknown-ID mapping.
- All Gear, Components, Laptops, Desktop PCs and Accessories outcomes.
- Search/category combinations, category changes preserving query, clearing query preserving category, switching to All Gear, and unknown-category exclusion.
- One initial repository catalog request and no additional requests for search/category changes.

Updated `test/product_catalog_widget_test.dart` with combined search/category behavior, a localized empty category state, and confirmation that Unclassified is not visible in the selector. Existing catalog load/error/retry assertions remain.

Results:

- Focused search/category, catalog, discovery, and localization run: **29 passed** before the final no-refetch assertion; subsequent focused catalog tests passed, and the updated catalog widget file passed **4/4**.
- `flutter analyze`: **No issues found**.
- Full `flutter test`: **336 passed, 0 failed**. This run includes the no-refetch test; the later UI assertion was rerun in its affected widget file.
- `git diff --check`: **Pass**; Git emitted only a line-ending conversion notice for the edited test file.

## 7. Live Android Emulator Verification

The app was run on `emulator-5554` with `API_BASE_URL=http://10.0.2.2:5221`. The loaded catalog was the actual ASP.NET response, not a fake repository:

- All Gear: **50 configurations**.
- Components: **46 configurations**.
- Laptops: **4 configurations**.
- Desktop PCs: **0**, with the new category-specific empty state.
- Accessories: **0**, with the same honest empty state.
- “Ryzen” under Components: **5 results** from the live catalog.
- “ASUS” under Laptops: **1 result**. Clearing the query retained Laptops and restored **4** products.
- An All Gear search for “ASUS” returned live products. Selecting `ASUS PRIME B550M-A` opened its details page (live product ID 23).

Screenshots captured during this run:

- `build/gearix_phase5_home.png`
- `build/gearix_phase5_catalog.png` (50 live results)
- `build/gearix_phase5_components.png` (46)
- `build/gearix_phase5_laptops.png` (4)
- `build/gearix_phase5_desktops.png` (0 and category-specific state)
- `build/gearix_phase5_accessories.png` (0 and category-specific state)
- `build/gearix_phase5_search.png` (Components + Ryzen)
- `build/gearix_phase5_laptop_asus.png` (Laptops + ASUS)
- `build/gearix_phase5_laptop_clear.png` (cleared query retains Laptops)
- `build/gearix_phase5_product_detail.png` (selected API result details)

The API origin and emulator HTTP configuration were unchanged. No POST/PUT/PATCH/DELETE request or backend/database operation was performed. A pre-existing local cart badge remained visible; no cart action was taken.

## 8. Builds and Changed Files

Successful build commands:

```text
flutter gen-l10n
flutter analyze
flutter test
flutter build web --debug
flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:5221
git diff --check
```

Files modified:

- `lib/models/product.dart`
- `lib/state/app_store.dart`
- `lib/screens/catalog/catalog_screen.dart`
- `lib/widgets/catalog/catalog_filter_sheet.dart`
- `lib/l10n/app_en.arb`
- `lib/l10n/app_ar.arb`
- Generated files in `lib/l10n/generated/`
- `test/product_catalog_widget_test.dart`

File added:

- `test/catalog_search_category_test.dart`

No Home layout, product details, card design, navigation, API contract, backend, Python service, or database code was changed.

## 9. Remaining Limitations

- Search is limited to fields already present in the Flutter product model. The backend currently returns only product ID, name, price, description, stock quantity, and category ID; it does not provide structured brand/specification search fields.
- Desktop PCs and Accessories remain empty until corresponding products are added to the backend catalog.
- The category label/ID relationship is a client adapter rather than a category-name API contract. A backend category-name endpoint would be needed if taxonomy becomes editable or IDs change.
- Flutter Web compiled successfully, but live Web requests were not tested; backend CORS support remains a separate deployment concern.

No out-of-scope backend, database, recommendation, authentication, cart, favorites, or Product Details change was made.
