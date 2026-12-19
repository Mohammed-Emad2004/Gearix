# Gearix

Gearix is a full-stack computer hardware e-commerce platform designed for PC builders, enthusiasts, and buyers in Egypt. It combines a cross-platform Flutter client (English and Arabic RTL), an ASP.NET Core 9 Web API backed by SQL Server, a FastAPI content-based recommendation microservice, Stripe Hosted Checkout with flexible multi-payment workflows (Split Payment and Scheduled Installments / SNPL), an admin operations and refund dashboard, and an optional Gemini-powered hardware chat assistant.

> For Windows 11 local setup, isolated SQL Server initialization, and launcher scripts, see [docs/development/windows-setup.md](docs/development/windows-setup.md). For deeper architectural and module details, see [docs/architecture/system-overview.md](docs/architecture/system-overview.md).

## Project Overview

Buying PC hardware involves more than price comparison: substituting an existing component requires hardware compatibility awareness (socket, memory generation, storage protocol, form factor, and wattage), while high-ticket hardware purchases benefit from flexible payment options and clear settlement tracking.

Gearix addresses these needs through:

- **Single source of truth for commerce:** The ASP.NET Core API owns product catalog, pricing, inventory reservations, authentication, orders, payments, refunds, and notifications.
- **Dual-intent hardware recommendations:** A dedicated Python/FastAPI service separates in-place **Direct Replacements (DR)** from role-based **Purchase Alternatives (PA)** using TF-IDF cosine similarity combined with deterministic hardware compatibility rules.
- **Flexible payment foundation:** Built on Stripe Hosted Checkout and SQL Server transactions, supporting full single payments, two-card Split Payments referencing an Egyptian bank directory, and Scheduled Installments (SNPL) with a transactional email notification outbox.

## Key Features

### Storefront & Catalog (Flutter)
- Responsive UI across Android, iOS, and Web (`lib/app.dart`, `lib/theme/`), with Light, Dark, and System themes.
- Full English and Arabic (RTL) localization (`lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`).
- Live product browsing, client-side search, category filtering, sorting, favorites, and detailed hardware specification parsing (`lib/models/hardware_specifications.dart`).
- Persistent local cart (`SharedPreferences`), promo-code quotes, Egyptian address entry, and multi-step checkout with Stripe return handling (`/checkout/success` and `/checkout/cancel`).

### Authentication & Authorization
- Email/password registration and login via ASP.NET Core Identity issuing 3-hour HS256 JWTs (`POST /api/Auth/Register`, `POST /api/Auth/Login`, `GET /api/Auth/Me`).
- External sign-in endpoint (`POST /api/Auth/ExternalLogin`) for Google and Facebook provider tokens on Android/iOS (Web external sign-in is deliberately disabled in the current provider). See [docs/security/authentication.md](docs/security/authentication.md).
- Role-based authorization policies separating `CatalogAdmin`, `FinancialRefund` (`FinancialRefundAdmin`), and `FinancialRefundRead` (`FinancialRefundAdmin` or `FinancialAudit`).

### Commerce, Payments & Admin Operations
- Server-authoritative checkout quotes, transactional inventory reservations, and automatic expiration worker (`OrderReservationExpirationService`).
- Stripe Hosted Checkout integration (`Stripe.net 53.2.0`) with signed webhook ingestion (`POST /api/webhooks/stripe`), durable inbox retries (`PaymentWebhookRetryService`), and background reconciliation (`PaymentReconciliationService`).
- **Flexible payment plans:** Single payment, two-card Split Payment (`SplitTwoCard`), and Scheduled Installments / SNPL (`ScheduledSnpl`) with EGP minor-unit accounting.
- **Egyptian Bank Directory:** Seeded catalog of 10 Egyptian banks and 10 credit-card reference products (`GET /api/payments/egyptian-banks`).
- **Installment notifications outbox:** Transactional SQL outbox (`PaymentNotifications`) with `PaymentNotificationWorker` and SendGrid v3 email delivery adapter (opt-in behind feature flags).
- **Refund foundation & admin dashboard:** Per-charge refund capacity checks, dual-control approval option, external refund discovery, reconciliation worker (`RefundReconciliationService`), and admin views for overview metrics, orders, permissions, audit entries, and refunds.

### Recommendation System
- Exposed strictly through ASP.NET Core (`GET /api/Recommendations/replacements/{productId}`, `GET /api/Recommendations/alternatives/{productId}`, `POST /api/Recommendations/similar`).
- Powered by the standalone FastAPI service (`Shopify-Backend-API/recommendation-service/`). See [Shopify-Backend-API/recommendation-service/README.md](Shopify-Backend-API/recommendation-service/README.md) for microservice details.

### AI Hardware Assistant (Optional Development Feature)
- Dedicated chat screen (`lib/features/chat/`) backed by `google_generative_ai` when explicitly enabled via compile-time flags.
- General computer hardware guidance only; explicitly isolated from the live Gearix database, inventory, and DR/PA recommendation engine.

## System Architecture

```mermaid
flowchart LR
    Flutter["Flutter Client\n(Android / iOS / Web)"]
    Api["ASP.NET Core 9 Web API\n(Shopify.Api)\n:5221 / :7079"]
    Sql["SQL Server\n(EF Core 9 + Identity)"]
    Rec["Python FastAPI\nRecommendation Service\n:8000"]
    Stripe["Stripe API\n(Hosted Checkout & Webhooks)"]
    SendGrid["SendGrid v3 API\n(Optional Email Outbox)"]
    Gemini["Gemini API\n(Optional Direct Dev Client)"]

    Flutter -->|"HTTPS / REST + JWT"| Api
    Flutter -.->|"Dev-only when explicitly enabled"| Gemini
    Api -->|"EF Core / Transactions"| Sql
    Api -->|"HTTP (typed HttpClient)"| Rec
    Rec -->|"GET /api/Product\n(catalog sync)"| Api
    Api -->|"Checkout Sessions & Refunds"| Stripe
    Stripe -->|"POST /api/webhooks/stripe\n(signed events)"| Api
    Api -.->|"Optional when enabled"| SendGrid
```

Flutter never communicates directly with SQL Server or the Python recommendation service; ASP.NET Core mediates all commerce and recommendation requests. The recommendation service never accesses SQL Server directly and syncs products from `GET /api/Product`.

## Technology Stack

Verified from project manifests and source files:

| Layer | Technologies |
|---|---|
| **Frontend** | Flutter (`>= 3.50.2`, Dart `^3.13.1`), `http`, `shared_preferences`, `flutter_secure_storage`, `flutter_localizations`, `intl`, `google_sign_in`, `flutter_facebook_auth`, `google_generative_ai`, `crypto`, `web` |
| **Backend API** | .NET 9 (`net9.0`, SDK `9.0.100` via `global.json`), ASP.NET Core Web API, ASP.NET Core Identity, JWT Bearer (`9.0.21`), Swashbuckle/OpenAPI (`9.0.6`), `Google.Apis.Auth` (`1.77.0`) |
| **Persistence** | SQL Server, Entity Framework Core `9.0.0` (Code-First migrations, 10 migrations) |
| **Payments** | `Stripe.net` `53.2.0` (Hosted Checkout, signed webhooks, refund gateway) |
| **Recommendation Service** | Python `>= 3.12`, FastAPI, Uvicorn, HTTPX, Pydantic / pydantic-settings, scikit-learn, pandas, numpy, python-dotenv |
| **Tooling & CI** | GitHub Actions (`.github/workflows/verify.yml`), xUnit (`Shopify.Auth.Tests`, `Shopify.Recommendation.Tests`), `flutter_test`, `flutter_lints`, `pytest`, `ruff`, Windows helper CLI (`scripts/windows/gearix.cmd`) |

## Recommendation System

The Python microservice (`Shopify-Backend-API/recommendation-service/`) implements a dual-intent content-based engine (**Policy V2.1**):

1. **Feature extraction & vectorization:** Combines product name, description, and category token into a TF-IDF matrix (`TfidfVectorizer(sublinear_tf=True)`), excluding product ID, price, and stock from the lexical similarity computation. Deterministic hardware attributes are parsed per category (CPUs, GPUs, RAM, Motherboards, Storage, PSUs, CPU Coolers, and Laptops).
2. **Track A — Direct Replacement (`direct_replacement`):** Filters strictly to the same hardware category and enforces hard compatibility gates (e.g., matching CPU socket, RAM DDR generation, motherboard socket/DDR, storage NVMe vs. SATA protocol, and PSU wattage adequacy). Candidates are tagged as `CONFIRMED_COMPATIBLE`, `CONDITIONAL_COMPATIBLE`, or `UNKNOWN_COMPATIBILITY` with explicit warnings when catalog descriptions omit host-level specifications. Ranked deterministically by:
   `score = min(1.0, 0.7 * tfidf_cosine + compat_bonus)` (bonus: `0.2` confirmed, `0.1` conditional, `0.0` unknown), tie-broken by ascending `product_id`.
3. **Track B — Purchase Alternative (`purchase_alternative`):** Keeps candidates within the same hardware category while permitting platform changes (e.g., AM4 vs. AM5, DDR4 vs. DDR5). Combines textual similarity with a price-proximity factor:
   `price_factor = max(0.5, 1.0 - (max(p_src, p_cand) / max(1.0, min(p_src, p_cand)) - 1.0) * 0.15)`
   `score = min(1.0, 0.6 * tfidf_cosine + 0.4 * price_factor)`, tie-broken by ascending `product_id`.
4. **Legacy mode:** Omitting `track` on `POST /recommendations/similar` falls back to pure TF-IDF cosine ranking.

Additional microservice docs live in [Shopify-Backend-API/recommendation-service/](Shopify-Backend-API/recommendation-service/README.md) (`API_DOCUMENTATION.md`, `ARCHITECTURE.md`, `RECOMMENDATION_ALGORITHM.md`, `ADJUDICATION_WORKFLOW.md`), and the offline evaluation design, datasets, schemas, and reproducible audit outputs are preserved under `Shopify-Backend-API/recommendation-service/docs/` and `evaluation/`.

## Flexible Payment System

All payment capabilities default to **disabled** in `appsettings.json` (`Payments:Enabled=false`, `Payments:SchemaReady=false`, and `MultiPayment` flags `false`) and must be enabled explicitly in local configuration after schema and credential verification.

### Supported Payment Modes
- **Single (`Single`):** Full-order payment through a single Stripe Hosted Checkout Session linked to a `PaymentAttempt`.
- **Two-Card Split (`SplitTwoCard` / `Split`):** Divides an EGP order into two `SplitLeg` installments associated with two distinct declared Egyptian banks from `EgyptianBankDirectory` / `EgyptianBankCardProducts`. Each leg gets its own Stripe Checkout Session and payment attempt. Default options in `MultiPaymentOptions`: 45-minute window (`SplitWindowMinutes=45`), minimum leg 50.00 EGP (`MinimumSplitLegMinor=5000`).
- **Scheduled Installments / SNPL (`ScheduledSnpl` / `Snpl`):** Splits an EGP order into a down payment plus scheduled installments (`MinimumInstallments=2`, `MaximumInstallments=4`, `MinimumDownPaymentPercent=25`, `MaximumRepaymentDays=14`, `MinimumSnplOrderMinor=100000` / 1,000.00 EGP, `GracePeriodHours=48`).

### Safety & Settlement Flow
- Checkout quotes validate pricing and plan rules server-side before creating orders and reserving inventory.
- Every attempt uses idempotency keys and request fingerprints persisted in SQL Server.
- Stripe webhooks are signature-verified against `Stripe:WebhookSecret`, persisted durably into `PaymentWebhookEvents`, and processed with lease fencing and exponential retry (`PaymentWebhookRetryService`).
- `PaymentSettlementService` computes a fail-closed `SettlementDecision` (including `canFulfill`, `providerPaymentVerified`, and webhook proof) returned on `GET /api/orders/{orderId}/payments`.
- Refund requests (`AdminRefundsController`) enforce per-charge capacity limits, optional dual-control approval (`RequireDistinctApproverForEveryRefund=true` by default), transition auditing, and reconciliation against Stripe.

### Database Structure

`AppDbContext` (`Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`) extends `IdentityDbContext<ApplicationUser>` and defines 17 application `DbSet` tables managed across 10 EF Core migrations (`Shopify-Backend-API/Shopify.Infrastructure/Migrations/`):

- **Catalog & Shopping:** `Products`, `Categories`, `Carts`, `CartItems` *(cart state in Flutter currently persists locally via `SharedPreferences`; no cart API controller is exposed)*
- **Orders & Checkout:** `Orders`, `OrderItems`
- **Payments & Webhooks:** `PaymentAttempts`, `PaymentTransactions`, `PaymentWebhookEvents`
- **Flexible Payment Plans:** `PaymentPlans`, `PaymentPlanInstallments`, `EgyptianBankDirectory`, `EgyptianBankCardProducts`
- **Refunds & Audit:** `PaymentRefundRequests`, `PaymentRefundTransitions`, `ExternalProviderRefunds`
- **Notifications:** `PaymentNotifications`

### Main Backend API Route Groups

| Controller | Base Route | Purpose |
|---|---|---|
| `AuthController` | `/api/Auth` | Register, Login, ExternalLogin, Me |
| `ProductController` | `/api/Product` | Product catalog CRUD, restock, stock adjustments |
| `CategoriesController` | `/api/categories` | Category listing, lookup, admin creation |
| `RecommendationsController` | `/api/Recommendations` | DR replacements, PA alternatives, general similar endpoint |
| `OrdersController` | `/api/orders` | Quote, SNPL preview, order creation/list/detail, payment plan, cancel |
| `PaymentsController` | `/api/orders/{orderId}` | Full/installment payment attempts, attempt status, payment history, reconcile |
| `StripeWebhookController` | `/api/webhooks/stripe` | Signature-verified Stripe webhook receiver |
| `EgyptianBankDirectoryController` | `/api/payments/egyptian-banks` | Seeded Egyptian bank and card-product reference directory |
| `AdminDashboardController` | `/api/admin` | Overview metrics, order detail, permissions, audit view |
| `AdminPaymentPlansController` | `/api/admin` | Payment-plan listing, cancellation, notifications, resend |
| `AdminRefundsController` | `/api/admin/orders` | Admin orders, refund charges/capacity/requests, approve/dispatch, reconcile |

## Repository Structure

```text
Gearix/
├── .config/dotnet-tools.json              # Local dotnet-ef tool manifest
├── .github/workflows/verify.yml           # CI workflow (backend, Flutter, Python)
├── android/                               # Android Flutter runner & debug network config
├── artifacts/
│   └── audit-provisioning-log.jsonl       # Audit provisioning log path used by Program.cs
├── assets/                                # Brand logo and bundled Roboto / NotoSansArabic fonts
├── docs/
│   ├── architecture/
│   │   └── system-overview.md             # Module boundaries, DB, payment & recsys architecture
│   ├── database/
│   │   └── snpl-readiness.sql             # Read-only SQL diagnostic query for payment plans
│   ├── development/
│   │   └── windows-setup.md               # Detailed Windows 11 setup & troubleshooting guide
│   └── security/
│       └── authentication.md              # Google/Facebook OAuth setup reference
├── ios/                                   # iOS Flutter runner
├── lib/
│   ├── core/                              # API environment & HTTP client
│   ├── data/                              # DTOs, repositories, mock fallback fixtures
│   ├── features/chat/                     # Optional Gemini hardware assistant
│   ├── l10n/                              # English & Arabic ARB localization files
│   ├── models/                            # Domain & hardware spec parsing models
│   ├── navigation/                        # Named routes & shell navigation
│   ├── screens/                           # Auth, Home, Catalog, Cart, Checkout, Orders, Admin, Account
│   ├── state/                             # AppStore (ChangeNotifier)
│   ├── theme/                             # Design tokens, dark/light themes, shapes
│   └── widgets/                           # Reusable UI, catalog, recommendation & motion widgets
├── scripts/windows/                       # Windows launcher, setup, DB init, and verification scripts
├── Shopify-Backend-API/
│   ├── Shopify.sln
│   ├── SQLQuery1.sql                      # Catalog/category SQL reference
│   ├── Shopify.Api/                       # Controllers, auth policies, Extensions/, Filters/, workers
│   ├── Shopify.Application/               # DTOs, Interfaces/, contracts, business & settlement services
│   ├── Shopify.Domain/                    # Entities & value objects
│   ├── Shopify.Infrastructure/            # AppDbContext, Persistence/Configurations/, 10 migrations, Repositories/
│   ├── Shopify.Auth.Tests/                # xUnit unit, HTTP, security & opt-in SQL integration tests
│   ├── Shopify.Recommendation.Tests/      # xUnit recommendation DTO/mapping contract tests
│   └── recommendation-service/            # FastAPI TF-IDF + DR/PA microservice, scripts, tests, evaluation/
├── test/                                  # 50 Flutter unit, widget, localization & responsive test files
├── tools/Gearix.LocalBootstrap/           # Local bootstrap utility project
├── web/                                   # Flutter Web entrypoint & icons
├── global.json                            # Pins .NET 9.0.100 (latestFeature roll-forward)
├── l10n.yaml                              # Flutter localization config
├── pubspec.yaml                           # Flutter dependencies & assets
├── pubspec.lock                           # Locked Dart/Flutter dependencies
└── README.md
```

## Getting Started

### Prerequisites

- **Flutter SDK** `>= 3.50.2` (Dart `^3.13.1`)
- **.NET 9 SDK** (selected via `global.json`, e.g., `9.0.x`)
- **SQL Server** (local Developer or Express instance with Windows Authentication)
- **Python 3.12+** (for the recommendation service and `scripts/windows/gearix.cmd`)
- **Git**

### 1. Clone the Repository

```powershell
git clone https://github.com/Mohammed-Emad2004/Gearix.git
cd Gearix
```

### 2. Configure the Database & Backend Secrets

Use ASP.NET Core User Secrets (project ID `24c7709e-d506-48b8-9bdc-6586b8a9db91`) — never commit secrets to `appsettings.json`:

```powershell
$api = '.\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj'

# Local isolated database (must already exist as an empty database)
dotnet user-secrets set 'ConnectionStrings:CS' 'Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True' --project $api

# JWT signing key (generate a cryptographically random value of at least 32 bytes)
dotnet user-secrets set 'Jwt:SecretKey' '<YOUR_RANDOM_BASE64_KEY_AT_LEAST_32_BYTES>' --project $api

# Optional: allow Flutter Web origin
dotnet user-secrets set 'Cors:AllowedOrigins:0' 'http://localhost:5300' --project $api
```

Optional Stripe Test Mode / Sandbox settings (required only if enabling payments):

- `Payments:Enabled`, `Payments:SchemaReady`, `Payments:Provider` (`Stripe`)
- `Payments:SuccessUrl` (must include `{CHECKOUT_SESSION_ID}`, e.g., `http://localhost:5300/#/checkout/success?session_id={CHECKOUT_SESSION_ID}`)
- `Payments:CancelUrl` (e.g., `http://localhost:5300/#/checkout/cancel`)
- `Stripe:SecretKey` (`sk_test_...` or `rk_test_...`; live keys are rejected in this configuration)
- `Stripe:RestrictedKeyPermissionsConfirmed` (required `true` when using an `rk_test_` restricted key)
- `Stripe:WebhookSecret` (`whsec_...`)
- `Stripe:WebhookSecretRotationConfirmed` (required `true` when `Payments:Enabled=true`)
- `Stripe:WebhookApiVersion` (`2026-11-18.endive` for `Stripe.net 53.2.0`)
- `Stripe:ExpectedAccountId` (`acct_...`, 21 characters; required when `Refunds:Enabled=true`)
- Multi-payment flags under `MultiPayment:*` (`Enabled`, `BankDirectoryEnabled`, `SplitEnabled`, `SnplEnabled`, `NotificationsEnabled`)
- Refund flags under `Refunds:*` (`Enabled`, `SchemaReady`)
- Optional notification settings under `PaymentNotifications:*` (`ClientBaseUrl`, `EmailProvider` — defaults to `DevelopmentFile` in Development or accepts `SendGrid`, `SendGrid:ApiKey`, `SendGrid:FromAddress`, `SendGrid:FromName`, `SendGrid:AllowedRecipientEmail`)
- Background worker toggles (all default `true` when absent): `ReservationExpiration:WorkerEnabled`, `PaymentReconciliation:WorkerEnabled`, `PaymentWebhookRetry:WorkerEnabled`, `RefundReconciliation:WorkerEnabled`, `PaymentNotifications:WorkerEnabled`
- Optional OAuth settings (`Authentication:Google:ClientId`, `Authentication:Facebook:AppId`, `Authentication:Facebook:AppSecret`, `Authentication:Facebook:GraphApiVersion`) — see [docs/security/authentication.md](docs/security/authentication.md).

### 3. Apply EF Core Migrations

The design-time factory deliberately blocks direct `dotnet ef database update`. Use the guarded Windows initializer against an existing empty database named `GearixCheckoutIntegrationTest`:

```powershell
.\scripts\windows\gearix.cmd init-database --confirm-database-name GearixCheckoutIntegrationTest
```

### 4. Start the ASP.NET Core Backend

```powershell
dotnet restore Shopify-Backend-API/Shopify.sln
dotnet run --project Shopify-Backend-API/Shopify.Api
# Or using the guarded Windows launcher (defaults to http://127.0.0.1:5221):
.\scripts\windows\gearix.cmd run-backend
```

In Development, Swagger UI is served at `http://127.0.0.1:5221/swagger/index.html` (or `https://localhost:7079/swagger/index.html` under the HTTPS launch profile).

### 5. Start the Recommendation Service

```powershell
cd Shopify-Backend-API/recommendation-service
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt -r requirements-dev.txt
Copy-Item .env.example .env
# Edit .env: set BACKEND_API_BASE_URL=http://127.0.0.1:5221 for the HTTP dev profile
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Interactive OpenAPI docs: `http://127.0.0.1:8000/docs`. Health checks: `/health`, `/health/live`, `/health/ready`, `/health/sync`.

### 6. Start the Flutter Application

```powershell
flutter pub get --enforce-lockfile

# Flutter Web (requires matching Cors:AllowedOrigins entry in backend config)
flutter run -d chrome --web-port 5300 --dart-define=API_BASE_URL=http://127.0.0.1:5221

# Android emulator
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5221
```

In release builds, `API_BASE_URL` must be an explicit `https://` origin (`lib/core/config/api_environment.dart`).

### 7. Optional Gemini Chatbot Configuration (Development Only)

Direct Gemini access is disabled by default (`GEARIX_ALLOW_DIRECT_AI=false` in `lib/features/chat/chat_service.dart`). To test it locally, supply compile-time defines (or pass a gitignored `--dart-define-from-file=chat.local.json`):

```json
{
  "GEARIX_ALLOW_DIRECT_AI": true,
  "GEMINI_API_KEY": "<YOUR_GEMINI_API_KEY>",
  "GEMINI_MODEL": "gemini-3.1-flash-lite"
}
```

```powershell
flutter run -d chrome --web-port 5300 --dart-define-from-file=chat.local.json
```

Never commit `chat.local.json` or embed real API keys in source control.

## Testing

### Backend (.NET)

```powershell
dotnet restore Shopify-Backend-API/Shopify.sln
dotnet build Shopify-Backend-API/Shopify.sln -c Release --no-restore
dotnet test Shopify-Backend-API/Shopify.sln -c Release --no-build
```

- `Shopify.Recommendation.Tests`: unit tests for recommendation DTO deserialization and track mapping.
- `Shopify.Auth.Tests`: unit, security, API, payment-state, refund-policy, notification, and opt-in SQL Server integration tests (89 SQL integration tests skip automatically unless `GEARIX_CHECKOUT_TEST_CONNECTION` is explicitly configured for the isolated `GearixCheckoutIntegrationTest` database).

### Flutter

```powershell
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
```

### Python Recommendation Service & Windows Scripts

```powershell
# Recommendation service (inside activated .venv)
cd Shopify-Backend-API/recommendation-service
python -m ruff check app tests
python -m pytest

# Windows launcher helper tests (from repo root)
python -m unittest discover -s scripts/windows -p test_native.py
```

### CI Workflow

GitHub Actions (`.github/workflows/verify.yml`) runs backend Release build/tests (SQL integration tests skipped on Linux runners), Flutter format/analyze/test/debug APK build, recommendation service `pip check`/`ruff`/`pytest`, and `scripts/windows/test_native.py`.

## Security and Current Limitations

- **Development / test-mode status:** Gearix is a local-development and graduation-project delivery, not a hardened production deployment. Production hosting, persistent Data Protection keys, backups, TLS termination, secret-vault management, and app-store signing are separate tasks.
- **Payments & bank directory:** Stripe integration targets Test Mode (`sk_test_` / `rk_test_`). Payment, multi-payment, refund, and notification flags default to `false` in `appsettings.json`. The seeded Egyptian bank directory stores published credit-card reference ranges (not live bank credit-line checks or bank API integrations).
- **Fulfillment boundary:** `PaymentSettlementService` computes a fail-closed `CanFulfill` decision on payment-history read endpoints, but there is no external shipment, warehouse, or carrier fulfillment execution controller inside this repository.
- **Client-side Gemini credentials:** When `GEARIX_ALLOW_DIRECT_AI` is enabled, the Gemini API key is compiled into the Flutter client bundle and is extractable. A production deployment must replace direct calls with an authenticated backend proxy.
- **Chatbot scope:** The Gemini assistant has no access to Gearix's live SQL catalog, pricing, inventory, user orders, or DR/PA recommendation engine.
- **Authentication lifecycle:** JWTs expire after 3 hours. There are no refresh-token, server-side logout/revocation, password-reset/recovery, or account-linking endpoints. Google and Facebook login buttons are enabled for native Android/iOS only, not Flutter Web.
- **Planned / not yet implemented:** Server-side cart synchronization API, backend proxy for Gemini chat, external warehouse/carrier fulfillment execution, live Egyptian bank credit-line APIs, collaborative filtering / user-behavior recommendations, and production hosting infrastructure.
- **Recommendation engine:** Runs an in-memory TF-IDF index synced periodically from `GET /api/Product` without user-behavior signals or collaborative filtering. Hardware compatibility checks rely solely on attributes stated in product names/descriptions; missing specifications produce `UNKNOWN_COMPATIBILITY` and warnings rather than assumed compatibility. Outside `development`/`test`, `POST /recommendations/refresh` requires `REFRESH_API_KEY` via the `X-Admin-Key` header.
- **Known test baselines:** Two tests currently fail in the repository baseline without backend test credentials/prior flow updates:
  - `Shopify.Auth.Tests.ApiSecurityTests.ProtectedRoutesRejectAnonymousRequestsAndUnsignedWebhookIsRejected` (returns `500` instead of `400` on unsigned webhook when `Payments:Enabled=false`).
  - `test/hosted_checkout_widget_test.dart`: `Split return preserves first settlement and continues leg two` (expects updated installment continuation prompt text).

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE).
