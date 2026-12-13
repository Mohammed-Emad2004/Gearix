# Gearix local development runbook

This guide describes the checked-in Windows development setup. It does not apply migrations or start services. Paths below assume this checkout is `C:\Users\yamim\Gearix`.

## 1. Repository layout

- Flutter app root: `C:\Users\yamim\Gearix` (`pubspec.yaml`, `lib\main.dart`).
- .NET solution: `Shopify-Backend-API\Shopify.sln`.
- API project: `Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj`.
- API startup/configuration: `Shopify-Backend-API\Shopify.Api\Program.cs`, `appsettings.json`, `Properties\launchSettings.json`.
- EF Core context and migrations: `Shopify-Backend-API\Shopify.Infrastructure\Persistence` and `Shopify-Backend-API\Shopify.Infrastructure\Migrations`.
- Repository includes `README.md` and the more detailed `README_WINDOWS_SETUP.md`; the latter describes a custom safe launcher and guarded DB initializer. The ordinary commands below are direct SDK commands and do not invoke those scripts.

## 2. Backend prerequisites and current machine

The project targets `net9.0`. Root `global.json` requests SDK `9.0.100` with latest-feature roll-forward. Install a .NET 9 SDK; the runtime alone is insufficient to restore/build/run. SQL Server Database Engine is required for normal API functionality. `appsettings.json` currently names local default instance `.` and database `GearixCheckoutIntegrationTest`, with Windows Integrated Security. Developer or Express can be used; Express commonly uses `.` + `\SQLEXPRESS` (server name `.<backslash>SQLEXPRESS`). Use the instance actually installed. The Infrastructure project references EF Core 9.0.0, but no `dotnet-tools.json` manifest was found in this checkout. Install/verify a compatible EF CLI only if using repository migration tooling; `dotnet ef --version` could not be checked because SDK resolution stops at the missing .NET 9 SDK.

Verified local versions: `dotnet --info` reports SDK 10.0.405 and ASP.NET Core/.NET runtime 10.0.16 (plus .NET Core 3.1.32); that SDK is rejected by this repo's `global.json`. Flutter is 3.50.2 stable and Dart 3.14.2. The project declares Flutter `>=3.50.2` and Dart `^3.13.1` (Dart 3.x, below 4). Android builds use Gradle/Android Gradle Plugin; use Android Studio's bundled JDK as recommended in `README_WINDOWS_SETUP.md`, install Android SDK command-line tools/platform tools and a platform supported by Flutter, and accept Android licenses. The repository doesn't specify a standalone JDK version constraint. iOS builds require macOS/Xcode; Windows has no native Windows runner checked in.

Run these from a PowerShell terminal:

```powershell
dotnet --info
dotnet --list-sdks
dotnet --list-runtimes
dotnet ef --version
```

A successful .NET setup shows an installed 9.0 SDK selected in this checkout; `dotnet --version` should be 9.0.x. The EF command should report the pinned tool version after tool restore. Currently SDK 10.0.405 is the only installed SDK and `dotnet ef` fails with “A compatible .NET SDK was not found.”

## 3. Database and local secrets

The API reads `ConnectionStrings:CS` with `GetConnectionString("CS")`. ASP.NET Core Development configuration uses normal configuration precedence: command-line/environment settings override User Secrets, which override JSON files. There is no `appsettings.Development.json` in the API project. `appsettings.json` uses `Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True`; this is a local integration-test database name, not a guarantee that the instance/database exists. The connection uses Windows Authentication. EF SQL Server is configured in `Program.cs`.

First confirm the local SQL Server service/instance using SQL Server Configuration Manager or Services, then connect in SSMS using Windows Authentication as the same Windows account. Verify the selected server name and database name in the connection dialog/query before doing anything. Use SSMS Object Explorer to confirm `GearixCheckoutIntegrationTest` exists on that exact instance. Do not connect to, migrate, seed, or experiment against the production `Shopify` database. No database command is run by this guide. The repository README's guarded `gearix.cmd init-database` flow is specifically designed for a verified isolated database; read its safety requirements before considering migrations.

`Program.cs` requires a nonempty `Jwt:SecretKey` of at least 32 UTF-8 bytes plus issuer and audience. The committed JSON secret is empty; issuer/audience defaults are `Shopify.Api` / `Shopify.Client`. The API project's verified `UserSecretsId` is `24c7709e-d506-48b8-9bdc-6586b8a9db91`. Initialize/set a private local secret without putting its value in this document, source, or chat:

```powershell
$api = '.\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj'
dotnet user-secrets init --project $api
# Supply a newly generated random development value of at least 32 UTF-8 bytes
# through a local secret manager/editor; do not paste it into shared logs.
dotnet user-secrets set 'Jwt:SecretKey' '<LOCAL_RANDOM_SECRET>' --project $api
```

Replace only `<LOCAL_RANDOM_SECRET>` locally. Never run `dotnet user-secrets list` into a shared transcript. User Secrets are a development convenience, not an encrypted production vault. They take precedence over JSON in Development.

The API expects an existing compatible schema; it does not create or migrate a database on startup. Migrations in Infrastructure are `20261015140239_InitialCreate`, `20261204120000_AddOrderCheckoutFoundation`, and `20261204222301_AddSecurePaymentFoundation`. Only after confirming ownership, instance, and database identity should a developer consider the repository's documented guarded initializer. Do not automatically run `dotnet ef database update`; the repo has an offline-only design-time factory and documents a guarded SQL script approach in `README_WINDOWS_SETUP.md`. An empty database also contains no assumed catalog or user data.

## 4. Backend startup and API checks

Open PowerShell at the solution directory:

```powershell
Set-Location 'C:\Users\yamim\Gearix\Shopify-Backend-API'
dotnet restore
dotnet build
dotnet run --project '.\Shopify.Api\Shopify.Api.csproj' --launch-profile http
```

The solution includes API, Application, Domain, Infrastructure, and two test projects. `dotnet build` builds the solution; no tests are required for ordinary startup. `launchSettings.json` defines Development profiles: `http` listens on `http://0.0.0.0:5221`; `https` configures `https://localhost:7079;http://localhost:5221`; IIS Express is also defined. Use `--launch-profile https` only after the ASP.NET development HTTPS certificate is trusted. The `http` profile is the simplest local option and is also reachable by emulator via host bridge. The app enables Swagger only in Development. Look for Kestrel `Now listening on:` lines; they are authoritative if ports change. Swagger for the HTTP profile is `http://localhost:5221/swagger` (or `http://127.0.0.1:5221/swagger`).

The local API exposes:

- `GET /api/Product` and `GET /api/Product/{id}`: anonymous product list/details (`ProductController` has `AllowAnonymous`). The detail ID must be a positive integer. Example: `Invoke-RestMethod 'http://localhost:5221/api/Product'` and `Invoke-RestMethod 'http://localhost:5221/api/Product/1'`. A fresh empty DB may return an empty list or missing product.
- `POST /api/Auth/Register`: anonymous, body fields `FirstName`, `LastName`, `Email`, `Password`, `ConfirmPassword`, `PhoneNumber`. Email validation accepts Gmail/Yahoo addresses; phone, if provided, must match Egyptian mobile prefix/length. Use a made-up local test account and password locally:

```powershell
$body = @{ FirstName='Local'; LastName='Developer'; Email='local.dev@gmail.com'; Password='<LOCAL_TEST_PASSWORD>'; ConfirmPassword='<LOCAL_TEST_PASSWORD>'; PhoneNumber='01012345678' } | ConvertTo-Json
Invoke-RestMethod -Method Post -Uri 'http://localhost:5221/api/Auth/Register' -ContentType 'application/json' -Body $body
```

- `POST /api/Auth/Login`: anonymous, body `{ "email": "...", "password": "..." }`; successful response includes a JWT `Token` and `Expiration`. Do not paste the token into chat or commit it. Keep the login response in a local variable if needed:

```powershell
$loginBody = @{ Email='local.dev@gmail.com'; Password='<LOCAL_TEST_PASSWORD>' } | ConvertTo-Json
$session = Invoke-RestMethod -Method Post -Uri 'http://localhost:5221/api/Auth/Login' -ContentType 'application/json' -Body $loginBody
$token = $session.token
```

Use a token only on endpoints explicitly requiring authentication. Product list/details are anonymous. Product mutations require the `CatalogAdmin` authorization policy and must not be used casually. Orders/payment routes require `[Authorize]`.

Database-backed auth and catalog requests will fail if SQL Server/database/schema is unavailable. Swagger UI being served does not prove DB connectivity or that a product exists. A 500 in a request should be diagnosed from the backend console without sharing secrets.

## 5. Flutter prerequisites and startup

From the Flutter root (`C:\Users\yamim\Gearix`), verify:

```powershell
flutter --version
dart --version
flutter doctor -v
flutter devices
```

This machine has Flutter 3.50.2 / Dart 3.14.2; these satisfy `pubspec.yaml`. `flutter doctor -v` identifies missing Android SDK/JDK components. Install Android Studio, Android SDK command-line tools and platform tools through SDK Manager; then accept licenses with `flutter doctor --android-licenses`. Resolve the exact doctor entries it reports, and reopen the terminal after installing tools. Start an emulator from Android Studio Device Manager or list known ones:

```powershell
flutter emulators
flutter emulators --launch '<EMULATOR_ID_FROM_LIST>'
flutter devices
```

In the Flutter project directory:

```powershell
Set-Location 'C:\Users\yamim\Gearix'
flutter pub get
flutter analyze
flutter test
flutter run -d '<DEVICE_ID_FROM_FLUTTER_DEVICES>'
```

`pub get` resolves the locked dependencies; `analyze` and `test` are useful verification commands but optional for each normal edit/run cycle. `flutter run` starts a debug session. To select an emulator/device, copy its ID from `flutter devices`; do not guess. Press `r` for hot reload, `R` for hot restart, and `q` or Ctrl+C to stop. Flutter's terminal displays app logs; `flutter logs` can stream device logs separately.

## 6. API URL and client behavior

`lib/core/config/api_environment.dart` configures the base URL. Compile-time `--dart-define=API_BASE_URL=...` overrides defaults; value must be an origin URL without credentials, path, query, or fragment. Debug defaults are Android `http://10.0.2.2:5221`, Web `http://127.0.0.1:5221`, Windows/Linux `http://127.0.0.1:5221`, and other platforms `https://localhost:7079`. Release mode has no default base URL, so a release build requires an explicit HTTPS `API_BASE_URL`. Plain HTTP is accepted only in debug and only for local development hosts (`localhost`, `127.0.0.1`, `::1`, `10.0.2.2`).

For Android emulator, use the default `10.0.2.2` host bridge when backend listens on 5221. For a physical Android device, safest documented option is USB debugging with `adb reverse`, avoiding LAN firewall exposure:

```powershell
adb devices
adb -s '<DEVICE_ID>' reverse tcp:5221 tcp:5221
flutter run -d '<DEVICE_ID>' --dart-define=API_BASE_URL=http://127.0.0.1:5221
```

Recreate the reverse mapping after reconnecting. `localhost` on a phone is the phone. If using Wi-Fi instead, phone and PC must share a network; find the PC IPv4 with `ipconfig`, ensure the backend is bound to a reachable interface, and check Windows Firewall policy. Do not change firewall rules as part of this guide. Project URL parsing currently allows HTTP local hostnames only, so a LAN IPv4 address is rejected by the debug URL validator; use `adb reverse` or request an approved project change for LAN support.

Android main manifest includes Internet permission. Debug manifest applies `network_security_config.xml`, which permits cleartext only for `10.0.2.2`, `127.0.0.1`, and `localhost`. Do not broaden production policy or disable TLS checks. The debug Android app uses HTTP for its local defaults. HTTPS profile uses ASP.NET's development certificate; a phone/emulator may not trust the host's development certificate. Diagnose certificate errors by comparing the selected URL/profile and certificate trust. Use the HTTP debug profile for local emulator/USB workflow; never bypass certificate validation globally. iOS files exist, but iOS simulator/device execution requires macOS/Xcode and the fallback URL is HTTPS localhost; iOS-specific certificate trust was not verified here.

Flutter networking uses package `http` in `ApiClient`, with a 10-second timeout and bearer token header when authenticated calls request it. `main.dart` wires API repositories for products/auth and loads products on startup. Auth JWTs are stored through `flutter_secure_storage` (`SecureSessionStorage`); inspect `lib/data/repositories/auth_repository.dart` for the implementation. Cart/favorites/theme state is local persisted app state, not a backend cart.

## 7. Run backend and Flutter together

Start SQL Server and verify the isolated database/schema and local secret first. Then use two PowerShell terminals:

**Terminal 1 — repository root:**

```powershell
Set-Location 'C:\Users\yamim\Gearix'
dotnet run --project '.\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj' --launch-profile http
```

Leave it running and confirm the `Now listening on` line, then open `/swagger` or query `GET /api/Product` locally.

**Terminal 2 — Flutter root:**

```powershell
Set-Location 'C:\Users\yamim\Gearix'
flutter devices
flutter run -d '<DEVICE_ID_FROM_FLUTTER_DEVICES>'
```

For Android emulator the default app URL is `http://10.0.2.2:5221`; for USB phone apply `adb reverse` and pass the URL override shown above. Login through the app using a locally registered account; the app stores its returned JWT in secure storage. Product list and detail reads are public and should be populated from the backend once a catalog exists.

```text
Flutter App
    |
    | HTTP requests
    v
ASP.NET Core Web API
    |
    | Entity Framework Core
    v
SQL Server
```

## 8. Manual end-to-end checklist

- [ ] SQL Server local instance is available.
- [ ] Exact target is the isolated development database, never production `Shopify`.
- [ ] Database schema is already current and local JWT secret is configured.
- [ ] Backend starts and reports the expected listener.
- [ ] Swagger/API responds; `GET /api/Product` succeeds.
- [ ] Flutter starts on the selected emulator/device.
- [ ] Its effective base URL matches the device topology.
- [ ] Local registration/login succeeds against the backend.
- [ ] App stores the token with secure storage.
- [ ] Product list/details load from API (if rows exist).
- [ ] Add-to-cart is local Flutter state, persisted on device; it is not an API cart.
- [ ] No unexpected network, TLS, or API errors appear.

## 9. Troubleshooting

### Backend

- **`dotnet` not found:** run `Get-Command dotnet`; install .NET 9 SDK and reopen PowerShell.
- **SDK mismatch / `global.json` error:** run `dotnet --list-sdks` from repo root. This checkout requires .NET 9; current machine only had 10.0.405, which is not accepted. Install .NET 9 side-by-side; do not edit global.json to mask it.
- **Restore/build errors:** capture the first actual NuGet/compiler error; verify network/package access and SDK 9. Run restore/build again after resolving that specific issue.
- **Port occupied:** inspect `Now listening`/bind error and identify the owning process with `Get-NetTCPConnection -LocalPort 5221`; do not kill unknown processes. Select an intentional free port and keep client URL aligned.
- **SQL unavailable/login failure:** verify SQL Server service, instance spelling, Windows identity, database existence and permissions in SSMS. Confirm `DB_NAME()` after connecting. Do not point at `Shopify`.
- **Missing JWT secret:** startup reports JWT requires signing key >=32 bytes, issuer, audience. Set `Jwt:SecretKey` in API User Secrets and keep issuer/audience consistent.
- **Swagger unavailable:** confirm Development profile and actual port, then use `/swagger`. Outside Development middleware does not enable Swagger.
- **HTTP 500:** inspect backend console and determine whether it is database connectivity/schema, invalid configuration, or a controller failure before changing settings.

### Flutter

- **`flutter` not found:** use `Get-Command flutter`; install Flutter stable and add its `bin` to user PATH via normal SDK setup, then reopen terminal.
- **Android licenses:** run `flutter doctor --android-licenses` and accept only after reviewing the SDK license prompts.
- **Emulator missing:** start it in Android Studio Device Manager, then `flutter emulators` and `flutter devices`.
- **Missing Android SDK/JDK:** use `flutter doctor -v` to see detected paths; install SDK components in Android Studio and prefer its bundled JDK as repository docs recommend.
- **Gradle failure:** first inspect the reported Java/Gradle/AGP compatibility or dependency error. Ensure a compatible JDK and allow dependency downloads; don't delete user data/builds as a first step.
- **Dependency resolution failure:** inspect the first package/SDK constraint error; verify Flutter 3.50.2+ and Dart 3.13.1+ and run `flutter pub get`.
- **App crashes at startup:** inspect `flutter run` output/logs. A missing `API_BASE_URL` is a release-mode configuration error; API/database connectivity may show catalog loading errors.

### Flutter to backend

- **Connection refused / SocketException:** verify backend is running and its actual listener port, then test that URL from the PC. Check selected emulator/device and effective base URL.
- **Android emulator uses localhost:** use `http://10.0.2.2:5221`; `localhost` points to emulator itself.
- **USB phone cannot reach PC:** check `adb devices`, rerun `adb reverse tcp:5221 tcp:5221`, and use `127.0.0.1:5221` override. `localhost` refers to the phone.
- **LAN device cannot reach PC:** URL validator doesn't allow LAN IPv4 as an HTTP development host. Use USB reverse. Diagnose network/firewall only if an approved LAN-capable setup is added.
- **Cleartext blocked:** verify debug build and debug manifest/config; only listed local hosts are permitted. Do not relax release policy.
- **HTTPS certificate error:** compare URL and profile; trust/recreate the ASP.NET development certificate as appropriate. Do not turn off certificate validation.
- **401:** inspect whether endpoint requires auth and whether login yielded a fresh token. Public product GETs don't require auth; orders do.
- **404:** verify route capitalization/path and that requested product ID exists; missing product detail returns 404.
- **500:** read API console error. A DB/schema problem is likely if it occurs on data-backed endpoints; don't assume Swagger success proves DB is healthy.

## 10. Optional builds

From Flutter root:

```powershell
flutter build apk --debug
flutter build apk --release --dart-define=API_BASE_URL=https://<YOUR_HTTPS_API_ORIGIN>
```

Debug APK is for development. The repo does not document complete release signing configuration here; verify Android signing setup before distribution. Release mode requires explicit HTTPS API origin and a reachable deployed backend. A developer's local backend is not automatically reachable by people installing the APK. Do not call a release artifact production-ready until signing, API, credentials, TLS, and service deployment have been reviewed.

## Verification boundaries and known limitations

**Verified by repository inspection:** project paths, net9.0/global.json constraint, launch profiles (5221 HTTP and 7079 HTTPS), appsettings DB/JWT keys, UserSecretsId, migration filenames, endpoint routes/auth attributes, Flutter URL selection/override and debug Android cleartext config, local cart behavior. No EF CLI tool manifest was present.

**Verified on this machine:** .NET SDK 10.0.405 only (incompatible with repo's requested 9.0); Flutter 3.50.2 and Dart 3.14.2. `dotnet ef --version` could not execute because compatible SDK is missing.

**Not verified:** SQL Server instance/database availability or schema, secrets configured on this machine, successful backend build/start, API responses, Android SDK/emulator/device status (`flutter doctor -v` not run), Flutter build/run, iOS certificate behavior, and end-to-end login/catalog. No service was started and no database or migration was touched. Optional recommendation service and external social/payment integrations are outside the basic run workflow; payments are disabled by default.
