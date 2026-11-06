# Gearix Phase 6 — Authentication Integration Report

## Summary

Phase 6 now connects the existing login and registration forms to ASP.NET Core, stores Gearix JWT sessions with platform secure storage, restores unexpired local sessions on startup, and connects the existing Google and Facebook buttons to provider SDKs and a server-side external-login endpoint. Account linking is conservative: an external identity is never silently attached to an existing email account.

Email/password API integration, provider verification code, and automated tests are implemented. **Live email login/registration and live Google/Facebook OAuth are not verified.** No test account was available for a safe database write, and the current environment has no configured Google or Facebook application credentials. Android/iOS provider dashboard setup remains necessary.

## 1. Initial Audit Findings

### Flutter before changes

- `lib/screens/auth/auth_screens.dart` contained login and registration forms, but their submit handlers only navigated to Home after local validation. Login fields had prefilled demo credentials.
- Google and Facebook buttons both called the same local login submit callback. They did not invoke provider SDKs.
- `AppStore` persisted cart, favorites, theme, locale, addresses, and onboarding data with SharedPreferences. There was no authentication state or token store.
- `lib/core/network/api_client.dart` supported GET only and had no bearer token support.
- No authentication repository, authentication DTO, Google SDK, Facebook SDK, or secure-storage dependency existed.
- Existing routes were in `lib/navigation/app_routes.dart`; `GearixApp` constructed the screens in `lib/app.dart`.

### ASP.NET Core before changes

- `Shopify.Api/Controllers/AuthController.cs` already implemented `POST /api/Auth/Register` and `POST /api/Auth/Login`.
- Registration accepts `FirstName`, `LastName`, `Email`, `Password`, `ConfirmPassword`, and `PhoneNumber`. The phone value is optional under its current regular-expression validation. Email validation accepts Gmail and Yahoo addresses. Identity's default password rules require at least six characters, uppercase and lowercase letters, a digit, and a non-alphanumeric character.
- Registration hashes the password through ASP.NET Identity and returns `201 Created` without a body or JWT. The Flutter UI therefore returns to Login after successful registration.
- Login returns a PascalCase `Token` and `Expiration`; invalid credentials return `401`. JWTs are HS256 tokens with the existing issuer/audience and a three-hour lifetime.
- `Program.cs` configures bearer validation for issuer, audience, signing key, and lifetime. The existing `ProductController` marks product creation as authorized; public catalog reads are not authorized.
- No external-login endpoint, refresh-token, logout/revocation, profile, password recovery, or email verification API was present. No backend authentication test project was present before this phase.

### User schema and provider configuration

- `ApplicationUser` extends `IdentityUser` with `FirstName` and `LastName`.
- The existing `InitialCreate` migration contains the standard Identity tables, including `AspNetUserLogins` with provider/key uniqueness and a foreign key to `AspNetUsers`. This already supports external login identities; **no schema change or migration is required**.
- `appsettings.json` contains no Google or Facebook provider configuration. The ASP.NET User Secrets key names were checked without displaying their values: only `Jwt:SecretKey` was present. No provider-related environment-variable names were configured. The actual secret values were not read or reported.
- Local provider setup requires a Google client ID and Facebook App ID, App Secret, and Graph API version. These are documented in [GEARIX_AUTHENTICATION_CONFIGURATION.md](GEARIX_AUTHENTICATION_CONFIGURATION.md). Secrets must remain server-side.

## 2. Existing Contracts and Implemented Backend Contract

| Endpoint | Request | Success | Failure behavior |
|---|---|---|---|
| `POST /api/Auth/Register` | `firstName`, `lastName`, `email`, `password`, `confirmPassword`, `phoneNumber` | `201 Created`, empty body | `400` model/Identity errors |
| `POST /api/Auth/Login` | `email`, `password` | `200` with `Token`, `Expiration` | `401` invalid credentials; `400` invalid request |
| `POST /api/Auth/ExternalLogin` *(added)* | `provider` (`google` or `facebook`), `credential` | `200` with the same Gearix `Token`, `Expiration` format | `400` unsupported provider; `401` invalid provider token; `409` existing email requires secure linking; `503` provider/configuration unavailable; `504` provider timeout |

The external endpoint responds with Problem Details for failures. It does not echo provider tokens, provider response bodies, identity credentials, or secrets. Server logs include provider/outcome context without credentials.

### Provider verification

- **Google:** `Google.Apis.Auth` validates the ID-token signature, issuer, expiry, and the configured audience. The backend uses the verified `sub`, email, `email_verified`, and provider name claims. Google ID tokens without a verified email are rejected.
- **Facebook:** ASP.NET Core calls Meta's Graph API `debug_token` with the server-only App ID/App Secret, validates `is_valid`, application ID, expiry when supplied, and provider user ID, then calls `/me` with the token and requires the returned ID to match the debug-token identity. Facebook email is not marked as provider-verified.
- Both provider verifications have bounded waiting behavior: Facebook uses an eight-second `HttpClient` timeout, and Google validation is awaited with an eight-second timeout and request cancellation propagation.
- Both provider identities are stored using ASP.NET Identity's existing `AddLoginAsync`/`AspNetUserLogins` support. If an account already has the same email, the API returns `409`; it does not silently link accounts. There is no account-linking endpoint in this phase.
- Provider credentials supplied by Flutter are never treated as Gearix JWTs. Flutter stores only the JWT returned by Gearix.

## 3. Flutter Architecture and Files Changed

The existing dependency direction remains:

```text
Auth screens → AppStore → ApiAuthRepository → ApiClient → ASP.NET Core
                     ↑                              ↓
        native Google/Facebook SDKs       Gearix JWT response
                     ↓                              ↓
              provider credential → external-login endpoint
                     └──────── secure session storage ────────┘
```

Flutter has no direct Python or SQL Server connection.

### Added

- `lib/data/dto/auth_dto.dart` — registration request and strict JWT session parsing.
- `lib/data/repositories/auth_repository.dart` — login/register/external-login contracts, API implementation, secure session store abstraction, and storage adapter using `flutter_secure_storage`.
- `lib/data/repositories/native_external_credential_provider.dart` — Google Sign-In and Facebook Login SDK adapter.
- `test/auth_repository_test.dart`, `test/auth_store_test.dart`, `test/auth_widgets_test.dart` — repository, state, parsing, and screen tests.
- `Shopify-Backend-API/Shopify.Api/Auth/ExternalIdentity.cs` and `ExternalCredentialVerifier.cs` — verified provider identity types and server verification.
- `Shopify-Backend-API/Shopify.Application/DTO/Auth/ExternalLoginDTO.cs` — typed external-login request.
- `Shopify-Backend-API/Shopify.Auth.Tests/` — mocked provider and controller tests.
- `GEARIX_AUTHENTICATION_CONFIGURATION.md` — local/deployment configuration and OAuth dashboard requirements.

### Modified

- `lib/core/network/api_client.dart` — JSON POST and optional bearer-authenticated requests, 401 notification, and extraction of model-state validation messages. Normal public requests do not send a token.
- `lib/state/app_store.dart` — unauthenticated/authenticating/authenticated state, current session email, login/register/social actions, duplicate-request prevention, restoration, localized error codes, and logout.
- `lib/main.dart` — constructs the existing API client/repositories and secure storage, binds unauthorized-session handling, and restores the local session before app routing.
- `lib/app.dart` — authenticated startup routes to Home; existing routes and guest access remain.
- `lib/screens/auth/auth_screens.dart` — removed prefilled credentials, connected submit/provider actions, added confirm-password validation, backend-aligned Gmail/Yahoo and password checks, optional backend-compatible Egyptian phone validation, loading state, and localized errors.
- `lib/screens/account/account_screen.dart` — sign-out clears the Gearix session before returning to Login and reports secure-storage clearing failure.
- `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`, and generated localization classes — English and Arabic auth status/error messages.
- `android/app/build.gradle.kts` and `android/app/src/main/AndroidManifest.xml` — Facebook SDK metadata, callback activity/scheme, platform query, and Internet permission. App ID and public Client Token use Gradle properties; fallback values are deliberately invalid.
- `pubspec.yaml`, `pubspec.lock` — direct dependencies: `flutter_secure_storage ^10.3.4`, `google_sign_in ^7.2.0`, and `flutter_facebook_auth ^7.3.2`.
- `Shopify.Api.csproj` — server-side `Google.Apis.Auth 1.77.0`.
- `Shopify.Api/Program.cs` — Facebook Graph `HttpClient` with an eight-second timeout and external verifier DI registration.
- `Shopify.Api/Controllers/AuthController.cs` — shared Gearix JWT creation and external-login flow.
- `test/forms_ux_test.dart` — changed the corrected email fixture from `buyer@example.com` to `buyer@gmail.com`, matching the existing backend's Gmail/Yahoo contract. Assertions were retained.

## 4. Email/Password UI and State Behavior

- Login sends the backend contract and navigates to Home only after the API returns a well-formed Gearix JWT session.
- Registration splits the existing full-name UI input into the backend's required first and last name fields, sends confirm-password, and navigates back to Login only after `201 Created`.
- The registration screen now validates the current backend's password policy, email domain rule, optional phone rule, and password confirmation before submitting. Server-side errors are mapped to localized, non-sensitive messages; raw validation text is not shown.
- During a request, duplicate submissions are blocked and the button is disabled with its loading indicator. Network, timeout, invalid-credential, duplicate-account, provider-unavailable, malformed-response, and generic validation paths have user-facing localized states.
- Existing guest navigation remains available. Cart and favorites persistence formats were not changed and are not synchronized with the account.

## 5. OAuth and Platform Support

- Google uses `google_sign_in 7.2.0`; Flutter sends the returned Google ID token to ASP.NET Core.
- Facebook uses `flutter_facebook_auth 7.3.2`; Flutter sends the returned Facebook access token to ASP.NET Core. Android native configuration is wired through Gradle properties.
- Web social buttons fail closed with a localized unavailable state. Google Web requires a provider-rendered button; Facebook Web needs JS SDK initialization, HTTPS/localhost, app ID, and allowed domains. Those flows are not enabled.
- iOS setup is documented. Facebook Limited Login may return an OIDC token instead of the access token this backend verifies; that token is rejected rather than treated as successful. Classic access-token configuration is required for the current iOS path.
- Current source identifiers are Android `com.example.hardware_app` and iOS `com.example.hardwareApp`. These are template/example IDs and must be replaced/registered for production OAuth before release.
- App IDs/client IDs and Facebook Client Token are public platform configuration, not server secrets. Google client secrets and the Facebook App Secret must never enter Flutter or be committed.
- Provider SDKs and source code are present, but provider credentials are not configured in this environment. Therefore real OAuth sign-in is **NOT VERIFIED**.

Package API/setup references: [Google Sign-In Flutter package](https://pub.dev/packages/google_sign_in), [Facebook Auth Flutter package and platform setup](https://pub.dev/packages/flutter_facebook_auth), and [Flutter Secure Storage](https://pub.dev/packages/flutter_secure_storage).

## 6. Session Lifecycle and Security

- The Gearix JWT is stored as one JSON session value in platform secure storage (Android Keystore-backed encrypted storage and Apple Keychain), never in SharedPreferences. Provider tokens are not persisted by Gearix.
- Session parsing rejects a malformed JWT shape, malformed payload, missing `exp`, invalid/expired response expiry, and expired token. The earlier of the response `Expiration` and JWT `exp` is used.
- Startup restores the local session before initial routing. An unexpired stored session routes to Home; an expired or malformed one is removed. This is local expiry validation, not a server profile/session validation call.
- `ApiClient` can add `Authorization: Bearer <Gearix JWT>` only for calls marked `authenticated: true`; a 401 on such a call clears local session state. Existing catalog and recommendation reads remain unauthenticated and do not send the JWT.
- Logout clears the in-memory session, bearer token, and secure-storage entry. There is no backend logout/revocation or refresh-token endpoint. A previously issued JWT remains usable server-side until its three-hour expiry; local logout does not revoke it.
- Provider email collisions are rejected with `409`. A dedicated account-linking flow would be needed to link accounts after the user proves control of the existing Gearix account.
- Authentication endpoints have no observed rate-limiting/lockout policy; the current login implementation uses `CheckPasswordAsync` directly. Add abuse protection before public production exposure.

## 7. Database and Migration Status

- Existing SQL Server configuration and schema were not changed or queried with write operations.
- The existing Identity migration already creates `AspNetUserLogins`; backend code uses that table for provider IDs.
- No migration was created or applied. No database records were added or modified.
- No ASP.NET configuration, connection strings, appsettings files, Python files, or SQL data were changed.

## 8. Tests and Build Results

| Check | Command | Result |
|---|---|---|
| Dependency resolution | `flutter pub get` | PASS — dependencies resolved; 11 unrelated packages have newer incompatible versions |
| Localization generation | `flutter gen-l10n` | PASS |
| Flutter static analysis | `flutter analyze` | PASS — no issues |
| Focused Flutter auth tests | `flutter test test/auth_repository_test.dart test/auth_store_test.dart test/auth_widgets_test.dart` | PASS — 14 tests |
| Full Flutter suite | `flutter test --reporter expanded` | PASS — 350 tests |
| Web debug build | `flutter build web --debug` | PASS — `build/web` generated |
| Android debug build | `flutter build apk --debug` | PASS — `build/app/outputs/flutter-apk/app-debug.apk` generated |
| Android release build | `flutter build apk --release` | PASS — `build/app/outputs/flutter-apk/app-release.apk` generated (57.9 MB) |
| ASP.NET Core build | `dotnet build Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj --no-restore -m:1 -p:BuildProjectReferences=false -p:OutputPath=C:\Users\amir\Downloads\Gearix\.tmp\GearixPhase6Api\` | PASS — zero warnings/errors |
| Backend authentication tests | `dotnet test Shopify-Backend-API/Shopify.Auth.Tests/Shopify.Auth.Tests.csproj --no-restore -m:1 -p:BaseOutputPath=C:\Users\amir\Downloads\Gearix\.tmp\GearixAuthTests\` | PASS — 12 tests |
| Diff whitespace check | `git diff --check` | PASS |

The backend test project covers mocked provider token outcomes, Facebook app/audience/subject validation, registration and login controller contracts, JWT issuer/audience, invalid credentials, unsupported providers, provider outage/timeout status, existing-email collision behavior, and duplicate external identity handling. These tests do not use SQL Server or real Google/Facebook credentials.

The first clean API build using the normal output directory could not overwrite the running API's locked `Shopify.Application.dll` and `Shopify.Infrastructure.dll`. The API was not stopped. Builds were rerun successfully to isolated temporary output paths outside the repository under `C:\Users\amir\Downloads\Gearix\.tmp\`. The first Android builds printed Kotlin daemon connection retry diagnostics but exited successfully and generated both APKs; subsequent incremental debug/release builds also succeeded.

Generated local artifacts include Flutter's ignored `build/web` and APK build outputs, normal Flutter/Gradle caches, .NET `obj` restore assets, and temporary .NET outputs under `C:\Users\amir\Downloads\Gearix\.tmp\GearixPhase6Api` and `C:\Users\amir\Downloads\Gearix\.tmp\GearixAuthTests`. No source/configuration file was created outside the repository except those temporary build outputs.

## 9. Live Verification

| Flow | Status | Evidence / limitation |
|---|---|---|
| Flutter → ASP.NET registration → SQL Server | **NOT VERIFIED** | Would create a user record. No dedicated test account was provided; no database writes were attempted. |
| Flutter → ASP.NET login → Gearix JWT | **NOT VERIFIED** | No dedicated existing test-user credentials were provided; no credentials were invented or tested. |
| Google SDK → ASP.NET token verification → Gearix JWT | **NOT VERIFIED** | No Google app/client configuration or test account exists in the inspected environment. |
| Facebook SDK → ASP.NET token verification → Gearix JWT | **NOT VERIFIED** | No Facebook App ID, Client Token, App Secret, Graph API version, or test account exists in the inspected environment. |
| Emulator sign-in flows | **NOT VERIFIED** | Automated widget and repository tests use fakes; no real provider sign-in was performed. |

No account was created, no login was performed against the live database, no migrations were run, and no provider tokens or personal accounts were used.

## 10. Remaining Work / Recommended Next Steps

1. Replace the template Android/iOS application identifiers with registered product identifiers and calculate/register all debug/release signing fingerprints.
2. Configure Google Cloud Android/iOS/Web OAuth clients and Meta Android/iOS app settings; set server values using User Secrets locally and a secret manager in deployment. Keep Google Web client ID audiences consistent.
3. Decide whether iOS Facebook Limited Login should be supported by adding server-side OIDC/JWKS verification, or whether the product intentionally supports Facebook classic access-token login only.
4. Supply dedicated test accounts and run live registration/login/session restart/logout checks against a non-production database. Verify real Google/Facebook test accounts after provider dashboards are configured.
5. Add safe server-side logout/revocation or short-lived access tokens with refresh-token rotation if revocable sessions are required. Do not treat local token deletion as revocation.
6. Add login rate limiting/lockout and consider a secure account-linking flow with proof of existing-account ownership before production launch.
7. Add a server profile/session-validation endpoint only if the application needs server-confirmed user details at startup. Current session restore relies on local JWT expiry until a protected call receives 401.
