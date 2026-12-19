# Gearix on a second Windows 11 machine

Run all commands below from the repository root unless a different directory is stated. This guide describes local development, not production hosting. The destination machine has not been tested by this change.

## Quick sequence

On the current machine, review `git status` and `git diff`, then stage, commit and push the files you intend to transfer yourself. Untracked files are not transferred by a push until you add and commit them. No script commits, pushes, resets, cleans or changes Git history.

On the second machine:

```powershell
# First checkout, in a directory you choose:
git clone https://github.com/Mohammed-Emad2004/Gearix.git
cd Gearix
# For an existing checkout instead: inspect git status, then git pull --ff-only.

.\scripts\windows\gearix.cmd doctor
.\scripts\windows\gearix.cmd setup
```

Next configure User Secrets and create the empty isolated database manually as described below. Then:

```powershell
.\scripts\windows\gearix.cmd init-database --confirm-database-name GearixCheckoutIntegrationTest
.\scripts\windows\gearix.cmd verify
.\scripts\windows\gearix.cmd run-backend
# In another terminal at the repository root:
.\scripts\windows\gearix.cmd run-flutter --device-id DEVICE_ID
```

The native `gearix.cmd` entry point uses the globally installed Python 3.12 launcher. It never invokes PowerShell or changes any execution policy. Open a new terminal after installing global tools. The optional `.ps1` implementations require an already permitted script policy; do not change policy to run them. Respect Application Control blocks. Failures return a nonzero exit code. Run doctor again after setup.

## Required software

| Component | Requirement |
| --- | --- |
| Windows / shell | Windows 11; CMD or PowerShell; global Python 3.12 (`py -3.12`) is required for the native workflow |
| Git | Available through `git` on PATH |
| Flutter | Installed normally and on PATH; the current lockfile requires Flutter **3.47.0 or newer** with Dart **3.13.1 or newer**, below Dart 4 |
| Android | Android Studio, SDK command-line tools, platform tools, an SDK/platform compatible with the installed Flutter version, and an emulator or USB device; accept Android licenses |
| Java | JDK supported by the checked-in Gradle 9.3.1 / Android Gradle Plugin 9.1.0 toolchain; Android Studio's bundled JDK is preferred. Java/Kotlin source target is 17 |
| .NET | **.NET 9 SDK**, not just the runtime; `global.json` selects an installed stable 9.0 SDK using `latestFeature` roll-forward |
| SQL Server | A local SQL Server **Developer** or **Express** Database Engine with Windows Authentication; SSMS is useful for creating the empty database and granting access |
| EF tools | Project-local `dotnet-ef` 9.0.0, restored from `.config/dotnet-tools.json` |
| Optional recommendation service | Python 3.12 and the Python launcher `py`; pinned pip requirements are supplied |
| Optional Stripe verification | Owner's Sandbox account, newly rotated Dashboard webhook secret and a working public HTTPS tunnel |

Install the SDK from [Microsoft's .NET 9 download page](https://dotnet.microsoft.com/download/dotnet/9.0). Scripts never search a Temp directory or install SDKs. .NET 9 is the existing project's target; production deployment needs a separate review of the framework's support lifecycle, HTTPS, credentials and operational configuration.

Check the normal installed commands after opening a new terminal:

```powershell
git --version
flutter --version
dart --version
flutter doctor -v
flutter doctor --android-licenses
dotnet --list-sdks
dotnet --version
```

No native Windows desktop runner is checked in (`windows/` is absent). Develop Android or Web from Windows. Adding a Windows runner would be a separate platform change, including plugin validation and Visual Studio C++ tooling. The iOS sources are retained; building iOS requires macOS/Xcode. Native social login is currently Android/iOS functionality, and Google/Facebook login is deliberately unavailable on Web in the existing credential provider. Email/password login uses the backend on supported targets.

## Dependency restoration

```powershell
.\scripts\windows\gearix.cmd setup
# Equivalent dependency commands:
flutter pub get --enforce-lockfile
dotnet tool restore
dotnet restore .\Shopify-Backend-API\Shopify.sln
dotnet restore .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj
```

`Shopify.Auth.Tests` is included in `Shopify.sln`, and the scripts also restore and run it explicitly. `pubspec.lock` stays tracked, and locked restoration fails rather than silently upgrading it. Use a compatible Flutter SDK when the lockfile's SDK constraints fail. Android's generated `local.properties` and wrapper launcher files are recreated by Flutter and remain ignored; never copy another machine's SDK paths. No `pub upgrade` or package-version upgrades are part of setup.

## Local User Secrets

The API uses User Secrets ID `24c7709e-d506-48b8-9bdc-6586b8a9db91`. The second machine has its own secret store: Git does not transfer it. Do not copy the first machine's secret file into the repository. Setup does not create, replace or print User Secrets.

Set the nonsecret local database selection explicitly. Choose **one** instance:

```powershell
$api = '.\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj'
# Developer/default instance:
dotnet user-secrets set 'ConnectionStrings:CS' 'Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True' --project $api
# OR Express/named instance:
# dotnet user-secrets set 'ConnectionStrings:CS' 'Server=.\SQLEXPRESS;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True' --project $api
```

Generate a new JWT key without displaying it or putting its value in shell history/command arguments:

```powershell
$keyBytes = New-Object byte[] 64
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try {
    $rng.GetBytes($keyBytes)
    @{ 'Jwt:SecretKey' = [Convert]::ToBase64String($keyBytes) } |
        ConvertTo-Json -Compress | dotnet user-secrets set --project $api
    if ($LASTEXITCODE -ne 0) { throw 'JWT secret configuration failed.' }
} finally {
    $rng.Dispose()
    [Array]::Clear($keyBytes, 0, $keyBytes.Length)
}
```

This is an explicit owner action that sets that key; do not run it when you intend to preserve an already configured JWT key. Never run `dotnet user-secrets list` in shared logs. User Secrets are a local development store, not an encrypted production vault.

| Setting | Required behavior / current default |
| --- | --- |
| `Jwt:SecretKey` | Required before API startup; at least 32 random bytes, generated locally |
| `Jwt:Issuer`, `Jwt:Audience` | Checked-in defaults `Shopify.Api`, `Shopify.Client`; keep token issuer/consumer configuration consistent |
| `ConnectionStrings:CS` | Isolated local database, Windows Authentication, `Encrypt=True`; local self-signed SQL certificate may use `TrustServerCertificate=True` |
| `Payments:Enabled` | **false** by default; leave false during this transfer/setup |
| `Payments:SchemaReady` | false by default; set true only after the payment migration is verified as applied |
| `Payments:Provider` | Stripe; preserve the existing gateway/service architecture |
| `Payments:SuccessUrl` | Required if enabling payments: HTTPS return URL containing literal `{CHECKOUT_SESSION_ID}`; loopback HTTP is permitted in Development |
| `Payments:CancelUrl` | Required if enabling payments: HTTPS return URL; Development loopback exception also applies |
| `Stripe:SecretKey` | Sandbox `sk_test_…`, or restricted `rk_test_…` with the necessary permissions; all live keys rejected |
| `Stripe:RestrictedKeyPermissionsConfirmed` | Required true for a restricted key only after verifying Checkout Sessions read/write and PaymentIntents read in Stripe; does not establish account identity |
| `Stripe:WebhookSecret` | Newly rotated **Dashboard endpoint** secret beginning `whsec_`; never an API key or old CLI listener secret |
| `Stripe:WebhookSecretRotationConfirmed` | true only after that rotation and local replacement |
| `Stripe:WebhookApiVersion` | `2026-11-18.endive` for Stripe.NET 53.2.0; SDK release-family compatibility is preserved |
| `Cors:AllowedOrigins:0`, `:1`, etc. | Empty by default. Explicit browser origins without trailing slash; e.g. `http://localhost:5300` for the Web launcher |
| `RecommendationService:BaseUrl`, `:TimeoutSeconds` | `http://localhost:8000`, 5 seconds; optional Python service address/timeout |
| `Authentication:Google:ClientId` | Optional Google server/client audience used by backend token verification |
| `Authentication:Facebook:AppId`, `:AppSecret`, `:GraphApiVersion` | Optional Facebook credentials/version required for Facebook verification; choose a currently supported Graph version in your Meta app |

Other payment policy defaults are `RequestTimeoutSeconds=15` (allowed 3–60), `SessionLifetimeMinutes=31` (30–1440), `ResolutionGraceMinutes=5` (0–60), `WebhookToleranceSeconds=300` (60–600), `ReconciliationIntervalSeconds=30` (10–3600), `ReconciliationBatchSize=50` (1–200), all under `Payments`.

Checkout Development defaults are `ReservationMinutes=30`, `QuoteLifetimeMinutes=5`, `MaxQuantityPerLine=100`, `MaxLines=50`, `StandardShippingAmount=0`, `ExpressShippingAmount=120`, `TaxRate=0`, under `Checkout`. Development demo promotions are enabled by the existing service configuration. Outside Development, reservation/shipping/tax configuration must be explicit and demo promotions are disabled. Nonzero tax is currently unsupported.

For optional secrets, use an editor's **Manage User Secrets** action, or pipe a JSON object to `dotnet user-secrets set --project $api` from memory. Do not put real secret values into tracked examples, command arguments, terminal transcripts or chat. Existing exposed webhook secrets are compromised: rotate them in the intended Sandbox Dashboard before any payment verification. This workflow never creates a Checkout Session. Phase 7.3.1 account, tunnel and manual-payment gates remain required before enabling payments.

## SQL Server and database initialization

Developer supports full local development features; Express is suitable for smaller local databases and is commonly installed as `.\SQLEXPRESS`. Choose your actual instance, start its Database Engine service, and connect in SSMS using Windows Authentication as the same Windows user that will run Gearix. Ask the SQL administrator to grant that login access **only to the isolated database**, with rights sufficient for migrations. Do not enable `sa`, change server authentication or grant production access as part of this setup.

The startup/init scripts allow only local server names (`.`, `localhost`, loopback, or this computer's name, with optional instance/port), encrypted Windows Authentication and the exact database name **GearixCheckoutIntegrationTest**. Remote servers, SQL credentials, attached database files, `Shopify` and other database names are refused before connection.

If the isolated database does not exist, use SSMS **Databases → New Database** to create an **empty** database named exactly `GearixCheckoutIntegrationTest` on the chosen local instance. This is a manual administrator action. Do not restore over another database or copy a production database. Initialization refuses a missing/inaccessible database and never falls back to creating it through `master`.

Then explicitly invoke:

```powershell
.\scripts\windows\gearix.cmd init-database --confirm-database-name GearixCheckoutIntegrationTest
```

Initialization validates the connection string, checks `SELECT DB_NAME()`, generates an idempotent SQL script from existing EF migrations **offline**, and checks the database identity again before every SQL batch. It does not execute `SQLQuery1.sql`, seed products/users/orders/payments, restore a backup or delete a database. Re-running applies only missing migrations. Back up valuable test data manually before an intentional schema change.

Existing migrations:

1. `20261015140239_InitialCreate`
2. `20261204120000_AddOrderCheckoutFoundation`
3. `20261204222301_AddSecurePaymentFoundation`
4. `20261214184256_AddWebhookCorrelationMetadata`
5. `20261214213414_AddPaymentTimestampEvidence`
6. `20261215065536_AddRefundFoundationM3`
7. `20261215224825_AddEgyptianBankDirectory`
8. `20261215234208_AddMultiPaymentPlans`
9. `20261217130718_AddPaymentNotificationsOutbox`
10. `20261217150808_AddInstallmentReminderNotification`

A fresh database is intentionally empty: there are no assumed users, product 338, order 380 or financial history. Register users through the normal API and provision any catalog test data deliberately through authorized flows. ASP.NET Identity Admin roles are not created or granted automatically. Order 380 from another machine is not portable state.

EF tooling uses an offline-only design-time factory. Discovery and model checks require no JWT/Stripe secrets and cannot open a database connection:

```powershell
dotnet ef migrations list --no-connect --project .\Shopify-Backend-API\Shopify.Infrastructure --startup-project .\Shopify-Backend-API\Shopify.Api
dotnet ef migrations has-pending-model-changes --project .\Shopify-Backend-API\Shopify.Infrastructure --startup-project .\Shopify-Backend-API\Shopify.Api
```

Direct `dotnet ef database update` is deliberately blocked by that factory; use the guarded initializer. No new migration was introduced for portability.

## Backend and Flutter startup

Start the backend in one terminal:

```powershell
.\scripts\windows\gearix.cmd run-backend
# Expected Kestrel address: http://127.0.0.1:5221
# Open http://127.0.0.1:5221/swagger/index.html
```

The script forces Development, validates configuration and checks the isolated database before starting the existing API and workers. It respects local User Secrets/environment settings. Kestrel's `Now listening on` lines are the actual listening addresses. An occupied port causes failure; scripts do not kill existing processes. Optional binding example: `-Urls 'https://localhost:7079;http://127.0.0.1:5221'` after explicitly trusting your development certificate with `dotnet dev-certs https --trust`.

In another terminal:

```powershell
flutter devices
.\scripts\windows\gearix.cmd run-flutter --device-id DEVICE_ID
# Or select an id shown by flutter devices:
.\scripts\windows\gearix.cmd run-flutter --device-id emulator-5554
```

| Client | Backend origin |
| --- | --- |
| Android emulator | `http://10.0.2.2:5221` (host computer loopback) |
| Physical Android through USB | `http://127.0.0.1:5221` after `adb reverse`, below |
| Flutter Web on this Windows machine | `http://127.0.0.1:5221`; configure the Web client's CORS origin |
| Device over a network/tunnel | Explicit trusted HTTPS origin through `--api-base-url`; do not commit a machine LAN address |
| Release builds | Explicit HTTPS `API_BASE_URL` is required; there is no release fallback |

For a physical Android device, enable USB debugging, accept the computer authorization, then use the actual device ID:

```powershell
adb devices
adb -s DEVICE_ID reverse tcp:5221 tcp:5221
.\scripts\windows\gearix.cmd run-flutter --device-id DEVICE_ID --api-base-url http://127.0.0.1:5221
```

The reverse mapping belongs to that device connection; recreate it after reconnecting. It avoids opening the backend to the LAN. Android debug-only cleartext exceptions cover `10.0.2.2`, `127.0.0.1` and `localhost`. No release cleartext exception or TLS-verification bypass was added. For a LAN/tunnel HTTPS origin, ensure the backend is intentionally reachable and the device trusts its certificate.

For Web, configure the frontend origin before starting/restarting the backend:

```powershell
dotnet user-secrets set 'Cors:AllowedOrigins:0' 'http://localhost:5300' --project $api
.\scripts\windows\gearix.cmd run-flutter --device-id chrome --web-port 5300
# edge or web-server may be used instead of chrome.
```

Do not use wildcard CORS or disable browser security. An HTTPS frontend requires an HTTPS backend to avoid mixed-content blocking. Social provider setup additionally needs new-machine Android debug-signing fingerprints/provider registration, Flutter `GOOGLE_SERVER_CLIENT_ID` (and iOS `GOOGLE_CLIENT_ID`), and Android Gradle properties `FACEBOOK_APP_ID`/`FACEBOOK_CLIENT_TOKEN` if those features are used. Keep private provider secrets on the backend. The launcher accepts `-DartDefineFile .\client.local.json` for public client configuration; this ignored file's values become part of the app binary and must not contain Stripe/JWT/backend secrets. Direct AI remains disabled by default; existing `GEARIX_ALLOW_DIRECT_AI`, `GEMINI_API_KEY`, and `GEMINI_MODEL` options are development-only, and client-bundled keys are not secret storage.

## Optional Python recommendation service

```powershell
.\scripts\windows\gearix.cmd setup --include-recommendations
# Configure only if needed; never replace an existing .env:
$service = '.\Shopify-Backend-API\recommendation-service'
if (-not (Test-Path "$service\.env")) { Copy-Item "$service\.env.example" "$service\.env" }
# Edit .env: BACKEND_API_BASE_URL=http://127.0.0.1:5221 for the Development HTTP backend.
.\scripts\windows\gearix.cmd run-recommendations
# Optional service tests:
Push-Location $service
try { .\.venv\Scripts\python.exe -m pytest } finally { Pop-Location }
```

The existing `.env.example` uses HTTPS `localhost:7079`; override it for the HTTP workflow above. Development no longer redirects HTTP to HTTPS. For HTTPS, use the documented local certificate trust procedure; never disable TLS verification. A fresh empty catalog cannot produce meaningful recommendations. This optional environment is re-created per machine and is never committed.

## Tests and troubleshooting

```powershell
py -3.12 -m unittest discover -s scripts/windows -p test_native.py
.\scripts\windows\gearix.cmd verify
```

Verification runs available restores, Release build, backend unit suites (including Stripe/authentication), EF discovery/model checks, Flutter analysis and tests. It never starts the backend, applies migrations or contacts Stripe. SQL integration tests are skipped by default even if the parent terminal contains a SQL test connection. Reports go into a fresh ignored `.artifacts/windows-verification/<run-id>/` directory. TRX/Flutter completed-test counts distinguish passes, failures and skips; an unavailable SDK is reported as unavailable, not a passing test.

SQL tests require a deliberate opt-in and successful identity check first:

```powershell
$env:GEARIX_CHECKOUT_TEST_CONNECTION = 'Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
.\scripts\windows\gearix.cmd verify --run-sql-integration-tests --confirm-database-name GearixCheckoutIntegrationTest
Remove-Item Env:GEARIX_CHECKOUT_TEST_CONNECTION
```

Use that database exclusively for integration testing. Existing integration fixtures create temporary users/orders and clean up their own rows; they also exercise reservation expiration. The migration regression additionally expects the historical `gearix-legacy-phase72-user` legacy-order fixture, which is absent from a fresh empty database. That test may fail for a missing fixture; setup does not manufacture historical records to make it pass. Preserve existing fixtures and evaluate such failures explicitly.

| Problem | Action |
| --- | --- |
| `No .NET SDKs were found` | Install the normal .NET 9 **SDK**, reopen PowerShell and verify `dotnet --list-sdks`; do not add a Temp SDK path to scripts |
| Dart/Flutter lockfile SDK mismatch | Use Flutter >=3.47.0 with Dart >=3.13.1; keep the tracked lockfile intact |
| Android wrapper/local.properties absent after clone | Run locked Flutter restore and `flutter run`; Flutter regenerates machine-local Android tooling. Check Android Studio SDK/JDK and licenses |
| SQL login/database unavailable | Confirm local instance/service, exact database name, Windows user access and encrypted connection; never change the target to `Shopify` |
| New database has no products/users | Expected; initialization applies schema only and never copies application data or account passwords |
| Windows `0x800711C7`, Code Integrity 3033/3077 | Application Control rejected an assembly. Ask the administrator to approve the trusted build or use an approved development environment; do not disable policy |
| Emulator cannot reach backend | Use `10.0.2.2`, verify Swagger locally and confirm port 5221 is listening |
| Physical device cannot reach backend | Recreate `adb reverse`, use the correct device ID and loopback API URL |
| Web CORS errors | Match the browser origin's scheme/host/port exactly in `Cors:AllowedOrigins`, then restart the backend |
| Stripe configuration error | Keep payments disabled until the actual Sandbox account, newly rotated Dashboard secret, compatible event version and public webhook path are verified |
| Existing quotes/tokens fail after transfer | User Secrets, Identity users, secure-storage sessions and Data Protection keys are local state; register/login and obtain fresh quotes on the new machine |

Root phase/audit reports and evaluation artifacts describe historical machines and test runs. Their absolute paths are evidence, not setup dependencies. Follow this guide for a new checkout. Release signing, app-store deployment, production SQL, persistent production Data Protection keys, backups and production payment enablement are separate tasks.


## Native workflow and current verification boundaries

`gearix.cmd` discovers installed global tools from normal or persistent Windows PATH without modifying PATH. SDKs resolved from the repository or Temp are rejected. Recommendation dependencies use a Python 3.12 environment under `%USERPROFILE%\DevTools\Environments\GearixRecommendations`; SDKs remain global. Restore the pinned local EF tooling with `dotnet tool restore` (`.config/dotnet-tools.json` pins `dotnet-ef` `9.0.0`).

`verify` runs native safety tests, backend restore/build/tests, locked Flutter restore, formatting, analysis, Flutter tests, Android debug build, and Python dependency/tests. Reports and individual command logs go to a fresh `.artifacts/windows-verification/` directory. It never silently enables SQL tests: use the exact confirmation and explicit connection shown above. SQL fixtures verify actual `DB_NAME()` and create unique synthetic data, constrain expiration scans to the current test run, and delete only their own rows. Migration verification reads schema/history and inspects rollback guards without executing a rollback against existing data.

For the native migration initializer, the existing database must already be present. It checks Windows authentication, encryption, local server, exact database and actual identity, generates an idempotent offline migration script, rejects database/SQLCMD directives, adds an identity guard to every batch, and applies only that script. No automatic database creation or seeding occurs. Review the generated SQL before applying schema changes to an owned test database.

The native Flutter launcher requires an explicit device. For an Android emulator use `--api-base-url http://10.0.2.2:5221`; for a physical device use `adb reverse tcp:5221 tcp:5221` and `--api-base-url http://127.0.0.1:5221`. Web uses `--device-id chrome --web-port 5300`, plus a matching backend CORS origin. Native launcher options are shown by `gearix.cmd --help`; optional PowerShell-specific flags are not native options.

CI runs backend unit/HTTP tests, Flutter checks/Android build, recommendation tests and native safety tests. SQL facts report skipped on hosted Linux runners. Full SQL verification requires the existing local Windows-auth isolated database. Actual Stripe Sandbox verification additionally needs owner-provided credentials and a reachable Dashboard webhook endpoint; local mock/signed-fixture results do not count as that external verification.
