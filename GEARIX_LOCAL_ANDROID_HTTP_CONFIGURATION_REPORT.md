# Gearix Local Android Emulator HTTP Configuration Report

## Summary

Configured a narrowly scoped Development HTTP endpoint for Android Emulator testing. ASP.NET Core’s existing `http` launch profile now binds to `0.0.0.0:5221`; HTTPS redirection is skipped only in the Development environment. Flutter permits HTTP only in debug mode, for approved local hosts, and only when not in release mode. Android cleartext access is added through a debug-only network security config limited to `10.0.2.2`.

The Android 16 emulator successfully loaded the live catalog on Home and Catalog and opened Product Details for product ID 1. No account or database record was created. No certificate-validation behavior was changed.

## Files Modified

- `Shopify-Backend-API/Shopify.Api/Program.cs` — registers HTTPS redirection only outside Development.
- `Shopify-Backend-API/Shopify.Api/Properties/launchSettings.json` — the existing `http` Development profile binds to `http://0.0.0.0:5221`.
- `lib/core/config/api_environment.dart` — HTTP requires debug mode, non-release mode, explicit local-development permission, and a hostname in the local allowlist.
- `android/app/src/debug/AndroidManifest.xml` — references the debug-only network security configuration.
- `android/app/src/debug/res/xml/network_security_config.xml` — permits cleartext only to exact host `10.0.2.2` in the Android debug variant.
- `test/product_api_test.dart` — verifies emulator-host HTTP is accepted for debug configuration and rejected when insecure development is disallowed.
- `GEARIX_LOCAL_ANDROID_HTTP_CONFIGURATION_REPORT.md` — this report.

The main and profile Android manifests were not changed. The release merged manifest contains neither `networkSecurityConfig` nor `usesCleartextTraffic`; the debug merged manifest contains the debug network-security reference. The debug XML is absent from the release merged resources.

## Development and Release Behavior

### ASP.NET Core

- Development does not register `UseHttpsRedirection()`.
- Non-Development environments continue to register `UseHttpsRedirection()`.
- The `http` launch profile explicitly sets `ASPNETCORE_ENVIRONMENT=Development` and only exposes the existing API HTTP port on `0.0.0.0:5221`.
- The existing HTTPS launch profile and HTTPS listener configuration were not removed or changed.

### Flutter

Use this API origin for the Android Emulator:

```text
http://10.0.2.2:5221
```

`ApiEnvironment.parseBaseUrl` now independently enforces `kDebugMode && !kReleaseMode` in addition to its explicit local-development flag and hostname allowlist. HTTPS remains required when those conditions are not all true. There is no global HTTP bypass and no certificate-validation override.

### Android

The debug source set references an XML network security config permitting cleartext for the exact emulator host `10.0.2.2`. It does not use a release manifest override or globally add `usesCleartextTraffic="true"`. The release variant therefore retains Android’s default cleartext restrictions.

## Exact Commands

Run from the Flutter project root (`Gearix`):

```powershell
dotnet run --no-restore --project .\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj --launch-profile http
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5221
```

For a different emulator ID, replace `emulator-5554` with the ID printed by `flutter devices`. Do not use the HTTP origin for release builds; supply an HTTPS origin instead.

## Runtime Verification

### Backend

- Launch profile: existing `http` profile, Development environment.
- Kestrel output: `Now listening on: http://0.0.0.0:5221`.
- Host request used redirect following disabled: `GET http://localhost:5221/api/Product`.
- Result: **HTTP 200**, no `Location` header/redirect, JSON array with **50** products.
- Sample item: `AMD Ryzen 5 5600`.

### Android Emulator and Flutter

- Device: `sdk gphone64 x86 64`, Android 16 (API 36), `emulator-5554`.
- `flutter run` built and installed the debug APK using `API_BASE_URL=http://10.0.2.2:5221`.
- Home showed live catalog products including AMD Ryzen 5 5600 and AMD Ryzen 5 5600X.
- Catalog showed **50 configurations available** and live product names, stock, and prices.
- Opening product ID **1** displayed `AMD Ryzen 5 5600`, `SKU 1`, stock `10`, price `EGP 4,500`, and the ASP.NET description. The API log showed the detail query filtered by product ID 1.
- This verifies the emulator reached the API through `10.0.2.2`; it is not a mock-repository test.

## Regression and Security Checks

| Check | Result |
|---|---|
| `flutter analyze` | PASS — no issues found. |
| `flutter test` | PASS — all 298 tests passed. |
| `flutter build web --debug` | PASS — generated `build/web`. |
| Android debug run | PASS — debug APK built, installed, and live catalog/details verified. |
| Android release build | PASS — `flutter build apk --release --dart-define=API_BASE_URL=https://api.gearix.invalid`; generated `build/app/outputs/flutter-apk/app-release.apk`. |
| Release manifest inspection | PASS — merged Release manifest has no network security config or cleartext enablement; merged Debug manifest references the emulator-only config. |
| Release HTTP validation | PASS — `ApiEnvironment` rejects `http://10.0.2.2:5221` when insecure development is disabled. HTTPS remains accepted. |

Gradle printed Kotlin daemon connection retry details during the Android builds, but both debug and release builds completed successfully with exit code 0. No packages were installed or updated.

Flutter and ASP.NET generated local build artifacts under ignored `build/`, `android/.gradle`/Gradle intermediates, and backend `bin/`/`obj/`. No source files outside the listed implementation scope were changed.

## Remaining Limitations

- Plain HTTP is intentionally limited to local debug/emulator testing. Do not use it for production, a physical device, or untrusted networks.
- Flutter Web still requires backend CORS for browser API requests; this task did not change backend CORS.
- The Development HTTP profile binds to all host interfaces because the Android Emulator reaches the host through its virtual network. The production launch configuration and HTTPS redirection behavior remain unchanged.
