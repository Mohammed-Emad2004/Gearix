<div align="center">
  <img src="assets/images/gearix_logo.png" alt="Gearix logo" width="96" />
  <h1>Gearix</h1>
  <p><strong>Full-stack computer hardware e-commerce platform with flexible multi-payment checkout, dual-intent compatibility recommendations, and English/Arabic RTL support.</strong></p>

  <p>
    <img src="https://img.shields.io/badge/Flutter-%3E%3D3.50.2-02569B?logo=flutter&logoColor=white" alt="Flutter >= 3.50.2" />
    <img src="https://img.shields.io/badge/.NET-9.0-512BD4?logo=dotnet&logoColor=white" alt=".NET 9.0" />
    <img src="https://img.shields.io/badge/FastAPI-Python%203.12%2B-009688?logo=fastapi&logoColor=white" alt="FastAPI Python 3.12+" />
    <img src="https://img.shields.io/badge/SQL%20Server-EF%20Core%209-CC2927?logo=microsoftsqlserver&logoColor=white" alt="SQL Server EF Core 9" />
    <img src="https://img.shields.io/badge/Stripe-Test%20Mode-635BFF?logo=stripe&logoColor=white" alt="Stripe Test Mode" />
    <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License" />
  </p>

  <p>
    <a href="#application-preview">Preview</a> &middot;
    <a href="#flexible-payment-innovation">Flexible Payments</a> &middot;
    <a href="#system-architecture">Architecture</a> &middot;
    <a href="#getting-started">Getting Started</a> &middot;
    <a href="#api-documentation">API</a> &middot;
    <a href="#testing-and-quality">Testing</a>
  </p>
</div>

<p align="center">
  <img src="docs/assets/screenshots/home-storefront.jpg" alt="Gearix mobile storefront" width="210" />
  &nbsp;&nbsp;&nbsp;
  <img src="docs/assets/screenshots/checkout-split-review.jpg" alt="Gearix Split Payment order review on web" width="540" />
</p>

---

## Table of Contents

- [Project Overview](#project-overview)
- [Application Preview](#application-preview)
- [Core Features](#core-features)
- [Flexible Payment Innovation](#flexible-payment-innovation)
- [System Architecture](#system-architecture)
- [Technology Stack](#technology-stack)
- [Repository Structure](#repository-structure)
- [Getting Started](#getting-started)
- [API Documentation](#api-documentation)
- [Testing and Quality](#testing-and-quality)
- [Security](#security)
- [Project Limitations and Future Improvements](#project-limitations-and-future-improvements)
- [License](#license)

---

## Project Overview

**Gearix** is a computer hardware e-commerce platform built for PC builders, gamers, and buyers in Egypt. It pairs a cross-platform Flutter client (Android, iOS, and Web) with an ASP.NET Core 9 commerce backend, SQL Server persistence, Stripe Hosted Checkout, and a standalone Python/FastAPI recommendation microservice.

**Problem addressed:** Buying PC components presents two practical barriers beyond standard e-commerce browsing:

1. **Compatibility uncertainty:** Replacing an existing component requires hardware compatibility awareness (CPU socket, DDR generation, storage protocol, PSU wattage), not just lexical product search.
2. **High-ticket payment friction:** Graphics cards, laptops, and full builds often exceed single-card spending limits or benefit from structured short-term repayment tracking.

**Value delivered:**

- **For customers:** Clear bilingual (English and Arabic RTL) hardware shopping, deterministic Direct Replacement vs. Purchase Alternative recommendations, server-verified EGP pricing, and transparent checkout options supporting single payments, two-card Split Payments, and Scheduled Multi-Day Payments (SNPL).
- **For merchants and evaluators:** A single backend source of truth governing inventory reservations, idempotent payment attempts, durable Stripe webhook ingestion, per-charge refund capacity checks, fail-closed settlement decisions, and role-separated admin operations.

---

## Application Preview

All screenshots below are real captures from the Gearix Flutter application (mobile and web). Personal email text on the sign-in screen has been redacted for privacy; no UI screens have been fabricated.

### Onboarding, Branding, and Account

| Sign In (Mobile) | About Gearix (Mobile) | My Account (Mobile) |
| :---: | :---: | :---: |
| <img src="docs/assets/screenshots/auth-sign-in.jpg" alt="Gearix sign-in screen with email redacted" width="215" /> | <img src="docs/assets/screenshots/about-gearix.jpg" alt="About Gearix branding screen" width="215" /> | <img src="docs/assets/screenshots/account-profile.jpg" alt="Gearix customer account screen" width="215" /> |

### Shopping Experience

| Storefront Home (Mobile) | Shopping Cart (Mobile) | Checkout Step 1 — Shipping (Mobile) |
| :---: | :---: | :---: |
| <img src="docs/assets/screenshots/home-storefront.jpg" alt="Gearix home storefront screen" width="215" /> | <img src="docs/assets/screenshots/shopping-cart.jpg" alt="Gearix shopping cart screen" width="215" /> | <img src="docs/assets/screenshots/checkout-shipping.jpg" alt="Gearix checkout shipping step" width="215" /> |

### Flexible Payment Experience

| Payment Mode Selection (Mobile) | Two-Card Split Allocation (Web) |
| :---: | :---: |
| <img src="docs/assets/screenshots/checkout-payment-methods.jpg" alt="Gearix payment method selection showing Pay full now, Split across 2 cards, and Scheduled installments" width="215" /> | <img src="docs/assets/screenshots/checkout-split-two-cards.jpg" alt="Gearix two-card split payment form with Egyptian bank selectors" width="520" /> |

### Orders and Payment Tracking

| Order History (Mobile) | Order Details — Active SNPL Plan (Mobile) |
| :---: | :---: |
| <img src="docs/assets/screenshots/orders-history.jpg" alt="Gearix My Orders screen showing Partially paid and Paid orders" width="215" /> | <img src="docs/assets/screenshots/order-details-snpl-plan.png" alt="Gearix Order Details showing active Scheduled Multi-Day Payment installments" width="208" /> |

*Note: Dedicated product-detail, recommendation-list, and desktop admin-dashboard screens are implemented in code (`lib/screens/catalog/`, `lib/widgets/`, `lib/screens/admin/`) but were not part of the supplied screenshot capture set, so they are omitted from the gallery above. The optional AI assistant chat screen is omitted because its supplied capture showed only an empty initial prompt state.*

---

## Core Features

### Implemented Capabilities

- **Catalog and storefront:** Live product browsing, search, category filtering, sorting, favorites, hardware specification parsing (`lib/models/hardware_specifications.dart`), Dark/Light/System themes, and full English/Arabic (RTL) localization (`lib/l10n/`).
- **Shopping cart and checkout:** Persistent local cart (`SharedPreferences`), server-verified promo-code quotes (`POST /api/orders/quote`), Egyptian governorate/city shipping entry, transactional inventory reservation, and expiration worker (`OrderReservationExpirationService`).
- **Customer accounts and authorization:** ASP.NET Core Identity with 3-hour HS256 JWTs (`Register`, `Login`, `Me`), native Android/iOS external sign-in endpoint (`ExternalLogin` for Google and Facebook; see [docs/security/authentication.md](docs/security/authentication.md)), and role-based policies (`CatalogAdmin`, `FinancialRefund`, `FinancialRefundRead`).
- **Stripe payment integration:** Hosted Checkout (`Stripe.net 53.2.0`) using Test Mode keys, idempotency keys, request fingerprinting, signature-verified webhook ingestion (`POST /api/webhooks/stripe`), durable inbox retries (`PaymentWebhookRetryService`), and background reconciliation (`PaymentReconciliationService`).
- **Flexible payment plans:** Independent **Multi-Card Split Payment** (`SplitTwoCard`) and **Scheduled Multi-Day Payments / SNPL** (`ScheduledSnpl`) backed by EGP minor-unit accounting and a seeded Egyptian bank directory (10 banks, 10 credit-card reference products).
- **Order management and payment tracking:** Owner-scoped order history, detail views, payment-plan progress, installment checkout links, fail-closed `SettlementDecision` reporting, and cancellation with inventory release.
- **Installment notifications outbox:** Transactional SQL outbox (`PaymentNotifications`) with `PaymentNotificationWorker` and opt-in SendGrid v3 email adapter (defaults to `DevelopmentFile` in Development when enabled).
- **Refund foundation and admin dashboard:** Per-charge refund capacity checks, dual-control approval option (`RequireDistinctApproverForEveryRefund=true` by default), external refund discovery, reconciliation worker (`RefundReconciliationService`), and admin views for overview metrics, orders, permissions, audit entries, payment plans, and refunds.
- **Dual-intent recommendation engine:** Content-based TF-IDF + cosine similarity service (Policy V2.1) exposed exclusively through ASP.NET Core, separating **Direct Replacements (DR)** from **Purchase Alternatives (PA)**.
- **Optional development hardware chat:** Dedicated chat screen (`lib/features/chat/`) powered by `google_generative_ai` when explicitly enabled via compile-time flags. General hardware Q&A only; isolated from live Gearix catalog, inventory, orders, and DR/PA recommendations.

---

## Flexible Payment Innovation

Gearix implements two **distinct** multi-payment mechanisms inside the backend domain model (`PaymentPlans` / `PaymentPlanInstallments`) and Flutter checkout flow. All payment and multi-payment flags default to `false` in `appsettings.json` and require explicit local enablement after schema verification.

### 1. Multi-Card Split Payment (`SplitTwoCard` / `Split`)

Lets a customer pay a **single purchase immediately across two separate cards** instead of relying on one card's available limit:

- Divides an EGP order into two `SplitLeg` installments tied to **two distinct declared Egyptian banks** from `EgyptianBankDirectory` / `EgyptianBankCardProducts`.
- Customer chooses the amount allocated to the first card; the backend validates both legs against `MinimumSplitLegMinor=5000` (50.00 EGP) and exact order-total conservation.
- Each leg receives its own `PaymentAttempt` and Stripe Hosted Checkout Session within a 45-minute completion window (`SplitWindowMinutes=45`).
- The second leg cannot be initiated until the first leg is verified as `Paid` (`split_first_leg_unpaid`).
- Bank and card selections are **customer-declared reference metadata** — Gearix does not verify the actual card issuer against live bank APIs, and card numbers are entered exclusively on Stripe.

<p align="center">
  <img src="docs/assets/screenshots/checkout-split-review.jpg" alt="Gearix Split Payment order review showing QNB Egypt 5000.00 EGP and CIB 19900.00 EGP totaling 24900 EGP" width="680" />
</p>

### 2. Scheduled Multi-Day Payments (`ScheduledSnpl` / `Snpl`)

Lets a customer **split a purchase into a down payment plus scheduled installments over multiple days**, managed from **Order Details**:

- Configured via `MultiPaymentOptions`: `MinimumInstallments=2`, `MaximumInstallments=4`, `MinimumDownPaymentPercent=25`, `MaximumRepaymentDays=14`, `MinimumSnplOrderMinor=100000` (1,000.00 EGP), and `GracePeriodHours=48`.
- Buyers preview the exact server-computed schedule before placing an order (`POST /api/orders/snpl-preview`).
- Once created, each installment is tracked independently as `Unpaid`, `Paid`, `Canceled`, or `NeedsReview` with its own Stripe Checkout Session on demand.
- Paired with the transactional `PaymentNotifications` outbox for schedule creation, reminder, due, overdue, receipt, cancellation, and admin-resend notifications (when notifications are enabled).
- Full fulfillment eligibility (`canFulfill`) remains `false` until **every** installment is paid and verified by webhook evidence.

---

## System Architecture

```mermaid
flowchart LR
    Flutter["Flutter Client\n(Android / iOS / Web)"]
    Api["Shopify.Api\nASP.NET Core 9\n:5221 / :7079"]
    App["Shopify.Application &\nShopify.Domain"]
    Infra["Shopify.Infrastructure\nEF Core 9 & Gateways"]
    Sql["SQL Server\n(Identity + Commerce +\nPayment Ledger)"]
    Rec["recommendation-service\nPython FastAPI\n:8000"]
    Stripe["Stripe API\n(Hosted Checkout\n& Webhooks)"]
    SendGrid["SendGrid v3 API\n(Optional Outbox)"]

    Flutter -->|"HTTPS / REST + JWT"| Api
    Api --> App
    Api --> Infra
    Infra --> App
    Infra -->|"EF Core / Serializable Tx"| Sql
    Infra -->|"Typed HttpClient"| Rec
    Rec -->|"GET /api/Product\n(catalog sync)"| Api
    Infra -->|"Checkout Sessions &\nRefund API"| Stripe
    Stripe -->|"POST /api/webhooks/stripe\n(signed events)"| Api
    Infra -.->|"Optional when enabled"| SendGrid
```

Key architectural boundaries:

- **Flutter never connects directly** to SQL Server or the Python recommendation service; ASP.NET Core mediates all commerce, payment, and recommendation calls.
- **The recommendation service never accesses SQL Server directly**; it builds an in-memory TF-IDF index synced over HTTP from `GET /api/Product`.
- **Clean backend layering:** `Shopify.Domain` has zero project dependencies; `Shopify.Application` references only `Domain`; `Shopify.Infrastructure` references `Application` and `Domain`; `Shopify.Api` wires DI and background workers through `Extensions/`.
- **Optional development chat** (`lib/features/chat/`) calls the Gemini API directly only when `GEARIX_ALLOW_DIRECT_AI=true` is passed at compile time (disabled by default; not shown as a core backend flow).

See [docs/architecture/system-overview.md](docs/architecture/system-overview.md) for worker flags, startup extensions, and all 10 applied migrations.

### Recommendation Methodology (Policy V2.1)

The FastAPI microservice (`Shopify-Backend-API/recommendation-service/`) computes recommendations from product name, description, and category token via `TfidfVectorizer(sublinear_tf=True)` combined with deterministic hardware attribute extraction (CPUs, GPUs, RAM, Motherboards, Storage, PSUs, CPU Coolers, Laptops):

- **Direct Replacement (`direct_replacement`):** Same category only, enforcing hard compatibility gates (socket, DDR generation, NVMe vs. SATA protocol, PSU wattage). Ranked by `min(1.0, 0.7 * tfidf_cosine + compat_bonus)` (`0.2` confirmed, `0.1` conditional, `0.0` unknown), tie-broken by ascending `product_id`.
- **Purchase Alternative (`purchase_alternative`):** Same category allowing platform shifts (e.g., AM4 vs. AM5), blending lexical similarity and price proximity: `min(1.0, 0.6 * tfidf_cosine + 0.4 * price_factor)`.
- **Legacy mode:** Omitting `track` on `POST /recommendations/similar` falls back to pure TF-IDF cosine ranking.

---

## Technology Stack

| Layer | Technologies (verified in manifests) |
|---|---|
| **Frontend** | Flutter `>= 3.50.2`, Dart `^3.13.1`, `http`, `shared_preferences`, `flutter_secure_storage`, `flutter_localizations`, `intl`, `google_sign_in`, `flutter_facebook_auth`, `google_generative_ai`, `crypto`, `web` |
| **Backend API** | .NET 9 (`net9.0`, SDK `9.0.100` via `global.json`), ASP.NET Core Web API, Identity, JWT Bearer `9.0.21`, Swashbuckle/OpenAPI `9.0.6`, `Google.Apis.Auth 1.77.0` |
| **Database** | SQL Server, Entity Framework Core `9.0.0` (10 Code-First migrations, Identity schema + 17 app `DbSet` tables) |
| **Payments** | `Stripe.net 53.2.0` (Hosted Checkout, signed webhooks, refund gateway), `Microsoft.Bcl.Cryptography 10.0.16` |
| **Recommendation Engine** | Python `>= 3.12`, FastAPI, Uvicorn, HTTPX, Pydantic / pydantic-settings, scikit-learn, pandas, numpy, python-dotenv |
| **Testing** | xUnit (`Shopify.Auth.Tests`, `Shopify.Recommendation.Tests`), `flutter_test`, `flutter_lints`, `pytest`, `ruff`, Python `unittest` |
| **CI & Tooling** | GitHub Actions (`.github/workflows/verify.yml`), Windows helper CLI (`scripts/windows/gearix.cmd`), `.config/dotnet-tools.json` |

---

## Repository Structure

```text
Gearix/
├── .config/dotnet-tools.json              # Local dotnet-ef tool manifest
├── .github/workflows/verify.yml           # CI: backend, Flutter, Python, and script tests
├── android/  ios/  web/                   # Flutter platform runners
├── artifacts/
│   └── audit-provisioning-log.jsonl       # Audit provisioning log path used by AuditProvisioningExtensions
├── assets/                                # Brand logo and bundled Roboto / NotoSansArabic fonts
├── docs/
│   ├── architecture/system-overview.md    # Module boundaries, migrations, and payment model
│   ├── assets/screenshots/                # Curated README application screenshots
│   ├── database/snpl-readiness.sql        # Read-only SQL diagnostic query for payment plans
│   ├── development/windows-setup.md       # Detailed Windows 11 setup and troubleshooting guide
│   └── security/authentication.md         # Google/Facebook OAuth setup reference
├── lib/
│   ├── core/                              # API environment resolution & HTTP client
│   ├── data/                              # DTOs, repositories, mock fallback fixtures
│   ├── features/chat/                     # Optional dev-only Gemini hardware chat
│   ├── l10n/                              # English & Arabic ARB localization resources
│   ├── models/                            # Domain models & hardware specification parsing
│   ├── navigation/                        # Named routes & shell navigation
│   ├── screens/                           # Auth, Home, Catalog, Cart, Checkout, Orders, Admin, Account
│   ├── state/                             # AppStore (ChangeNotifier)
│   ├── theme/                             # Design tokens, light/dark themes, shapes
│   └── widgets/                           # Reusable UI, catalog, recommendation & motion widgets
├── scripts/windows/                       # Guarded setup, DB init, launch & verification scripts
├── Shopify-Backend-API/
│   ├── Shopify.sln                        # .NET solution file
│   ├── SQLQuery1.sql                      # Catalog/category SQL reference
│   ├── Shopify.Api/                       # Controllers, auth policies, Extensions/, Filters/, workers
│   ├── Shopify.Application/               # DTOs, Interfaces/, calculators, state machines, services
│   ├── Shopify.Domain/                    # Core entities and value objects
│   ├── Shopify.Infrastructure/            # AppDbContext, Persistence/Configurations/, 10 migrations, gateways
│   ├── Shopify.Auth.Tests/                # Unit, HTTP, security & opt-in SQL integration tests
│   ├── Shopify.Recommendation.Tests/      # Recommendation DTO/mapping contract tests
│   └── recommendation-service/            # FastAPI TF-IDF + DR/PA microservice, docs, tests, evaluation/
├── test/                                  # 50 Flutter unit, widget, localization & responsive test files
├── tools/Gearix.LocalBootstrap/           # Machine-specific local bootstrap utility
├── global.json  l10n.yaml  pubspec.yaml   # Root SDK, localization & package manifests
├── LICENSE                                # MIT License
└── README.md
```

---

## Getting Started

For step-by-step Windows 11 instructions and launcher scripts, see [docs/development/windows-setup.md](docs/development/windows-setup.md).

### Prerequisites

- **Flutter SDK** `>= 3.50.2` (Dart `^3.13.1`)
- **.NET 9 SDK** (pinned to `9.0.100` with `latestFeature` roll-forward in `global.json`)
- **SQL Server** (local Developer or Express instance with Windows Authentication)
- **Python 3.12+**
- **Git**

### 1. Clone and Restore

```powershell
git clone https://github.com/Mohammed-Emad2004/Gearix.git
cd Gearix
dotnet restore Shopify-Backend-API/Shopify.sln
flutter pub get --enforce-lockfile
```

### 2. Configure Database and Backend Secrets

Use ASP.NET Core User Secrets (project ID `24c7709e-d506-48b8-9bdc-6586b8a9db91`). Never commit secrets or local connection strings to `appsettings.json`:

```powershell
$api = '.\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj'

# Point to an existing empty isolated database
dotnet user-secrets set 'ConnectionStrings:CS' 'Server=<SERVER>;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True' --project $api

# Generate a cryptographically random signing key (>= 32 UTF-8 bytes)
dotnet user-secrets set 'Jwt:SecretKey' '<YOUR_RANDOM_BASE64_KEY_AT_LEAST_32_BYTES>' --project $api

# Allow Flutter Web origin
dotnet user-secrets set 'Cors:AllowedOrigins:0' 'http://localhost:5300' --project $api
```

Key optional environment/User Secret groups (all payment flags default to `false`):

| Section | Keys |
|---|---|
| `Payments:*` | `Enabled`, `SchemaReady`, `Provider` (`Stripe` or dev-only `Mock`), `SuccessUrl` (must contain `{CHECKOUT_SESSION_ID}`), `CancelUrl` |
| `Stripe:*` | `SecretKey` (`sk_test_...` or `rk_test_...`), `RestrictedKeyPermissionsConfirmed`, `WebhookSecret` (`whsec_...`), `WebhookSecretRotationConfirmed`, `WebhookApiVersion` (`2026-11-18.endive`), `ExpectedAccountId` (`acct_...`, 21 chars for refunds) |
| `MultiPayment:*` | `Enabled`, `BankDirectoryEnabled`, `SplitEnabled`, `SnplEnabled`, `NotificationsEnabled` |
| `Refunds:*` | `Enabled`, `SchemaReady` |
| `PaymentNotifications:*` | `ClientBaseUrl`, `EmailProvider` (`DevelopmentFile` or `SendGrid`), `SendGrid:ApiKey`, `SendGrid:FromAddress`, `SendGrid:FromName`, `SendGrid:AllowedRecipientEmail` |
| `*:WorkerEnabled` | `ReservationExpiration`, `PaymentReconciliation`, `PaymentWebhookRetry`, `RefundReconciliation`, `PaymentNotifications` (default `true`) |
| `Authentication:*` | `Google:ClientId`, `Facebook:AppId`, `Facebook:AppSecret`, `Facebook:GraphApiVersion` — see [docs/security/authentication.md](docs/security/authentication.md) |

### 3. Apply EF Core Migrations

The design-time factory blocks direct `dotnet ef database update` to protect non-isolated databases. Use the guarded Windows initializer against an existing empty database named `GearixCheckoutIntegrationTest`:

```powershell
.\scripts\windows\gearix.cmd init-database --confirm-database-name GearixCheckoutIntegrationTest
```

### 4. Start the Backend API

```powershell
dotnet run --project Shopify-Backend-API/Shopify.Api
# Or via the guarded Windows launcher (http://127.0.0.1:5221):
.\scripts\windows\gearix.cmd run-backend
```

In Development, Swagger UI is served at `http://127.0.0.1:5221/swagger/index.html` (or `https://localhost:7079/swagger/index.html`).

### 5. Start the Recommendation Service

```powershell
cd Shopify-Backend-API/recommendation-service
py -3.12 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt -r requirements-dev.txt
Copy-Item .env.example .env
# Set BACKEND_API_BASE_URL=http://127.0.0.1:5221 in .env for the HTTP dev profile
python -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Interactive OpenAPI docs: `http://127.0.0.1:8000/docs`. Health endpoints: `/health`, `/health/live`, `/health/ready`, `/health/sync`.

### 6. Start the Flutter Client

```powershell
# Flutter Web (requires matching Cors:AllowedOrigins entry in backend config)
flutter run -d chrome --web-port 5300 --dart-define=API_BASE_URL=http://127.0.0.1:5221

# Android emulator
flutter run -d emulator-5554 --dart-define=API_BASE_URL=http://10.0.2.2:5221
```

In release builds, `API_BASE_URL` must be an explicit `https://` origin (`lib/core/config/api_environment.dart`).

### 7. Optional Gemini Chat (Development Only)

Direct Gemini access is disabled by default (`GEARIX_ALLOW_DIRECT_AI=false`). To enable locally, pass a gitignored `chat.local.json`:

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

---

## API Documentation

### Main ASP.NET Core Route Groups

| Controller | Base Route | Summary |
|---|---|---|
| `AuthController` | `/api/Auth` | `Register`, `Login`, `ExternalLogin`, `Me` |
| `ProductController` | `/api/Product` | Catalog browsing (anonymous) and admin CRUD/restock/stock adjustments (`CatalogAdmin`) |
| `CategoriesController` | `/api/categories` | Category listing, lookup, and admin creation (`CatalogAdmin`) |
| `RecommendationsController` | `/api/Recommendations` | `replacements/{productId}`, `alternatives/{productId}`, `similar` |
| `OrdersController` | `/api/orders` | `quote`, `snpl-preview`, order create/list/detail, `payment-plan`, `cancel` |
| `PaymentsController` | `/api/orders/{orderId}` | Full/installment payment attempts, attempt lookup, payment history, `reconcile` |
| `StripeWebhookController` | `/api/webhooks/stripe` | Signature-verified Stripe webhook receiver |
| `EgyptianBankDirectoryController` | `/api/payments/egyptian-banks` | Seeded Egyptian bank and card-product reference directory |
| `AdminDashboardController` | `/api/admin` | Overview metrics, order detail, permissions matrix, audit view |
| `AdminPaymentPlansController` | `/api/admin` | Payment-plan listing, cancellation, notifications, resend |
| `AdminRefundsController` | `/api/admin/orders` | Admin orders, refund charges/capacity/requests, approve/dispatch, reconcile |

### Detailed Documentation Links

- [System Architecture Overview](docs/architecture/system-overview.md)
- [Windows Setup & Troubleshooting](docs/development/windows-setup.md)
- [Authentication & OAuth Configuration](docs/security/authentication.md)
- [SNPL Readiness Diagnostic SQL](docs/database/snpl-readiness.sql)
- Recommendation Service: [README](Shopify-Backend-API/recommendation-service/README.md) &middot; [API Docs](Shopify-Backend-API/recommendation-service/API_DOCUMENTATION.md) &middot; [Architecture](Shopify-Backend-API/recommendation-service/ARCHITECTURE.md) &middot; [Algorithm](Shopify-Backend-API/recommendation-service/RECOMMENDATION_ALGORITHM.md) &middot; [Adjudication Workflow](Shopify-Backend-API/recommendation-service/ADJUDICATION_WORKFLOW.md)

---

## Testing and Quality

### Commands

```powershell
# Backend (.NET)
dotnet build Shopify-Backend-API/Shopify.sln -c Release --no-restore
dotnet test Shopify-Backend-API/Shopify.sln -c Release --no-build

# Flutter
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub

# Recommendation Service (inside activated .venv)
cd Shopify-Backend-API/recommendation-service
python -m pip check
python -m ruff check app tests
python -m pytest

# Windows Helper Scripts (from repo root)
python -m unittest discover -s scripts/windows -p test_native.py
```

### Latest Verified Results (commit `4da8bb5`)

| Suite | Result | Notes |
|---|---|---|
| `Shopify.Auth.Tests` | 273 passed, 0 failed, 89 skipped | SQL Server integration tests skip unless `GEARIX_CHECKOUT_TEST_CONNECTION` targets `GearixCheckoutIntegrationTest`. Includes `CheckoutModelSnapshotTests`. |
| `Shopify.Recommendation.Tests` | 52 passed, 0 failed | Recommendation DTO and track-mapping contract tests. |
| `dart format` / `flutter analyze` | 137 formatted (0 changed), 0 issues | Checked across `lib/` and `test/`. |
| `flutter test --no-pub` | 461 passed, 0 failed, 1 skipped | Unit, widget, checkout, localization, and responsive layout suites. |
| Recommendation `ruff` / `pip check` | All checks passed / 0 broken deps | Python 3.12+ virtual environment. |
| Recommendation `pytest` | 229 passed, 1 warning | 1 pre-existing `StarletteDeprecationWarning` (`httpx` vs `httpx2`). |
| `scripts/windows/test_native.py` | 6 passed, 0 failed | Native Windows helper verification. |

GitHub Actions (`.github/workflows/verify.yml`) runs backend Release build/tests (SQL integration tests skipped on Linux), Flutter format/analyze/test/debug APK build, recommendation service `pip check`/`ruff`/`pytest`, and `scripts/windows/test_native.py`.

---

## Security

- **Fail-closed financial configuration:** Payment, multi-payment, refund, and notification features default to `false` and validate required flags, HTTPS/loopback return URLs, webhook versions, and Test Mode key prefixes (`sk_test_` / `rk_test_`) at startup.
- **Database consistency and idempotency:** Checkout reservations, payment attempts, refunds, and notifications enforce SQL Server `Serializable` transactions, ordered `UPDLOCK, HOLDLOCK` locks, unique idempotency keys, and `RowVersion` optimistic concurrency.
- **Webhook verification:** Incoming Stripe events are verified against `Stripe:WebhookSecret` before entering the durable `PaymentWebhookEvents` inbox; mismatches quarantine affected attempts and orders into `NeedsReview`/`RequiresReview`.
- **Dual-control refunds and RBAC:** `CatalogAdmin`, `FinancialRefund`, and `FinancialRefundRead` isolate catalog management, refund auditing, and refund execution. Refund requests require a distinct approver by default.
- **Rate limiting and CORS:** Fixed-window rate limiters protect authentication (`10/min` per IP) and payment reconciliation (`5/min` per user/IP). CORS allows only explicit origins from `Cors:AllowedOrigins` (never wildcards).
- **Secret handling:** Local credentials (`chat.local.json`, `.env`, User Secrets) stay gitignored and out of source control.

---

## Project Limitations and Future Improvements

### Current Limitations

- **Development / graduation-project delivery:** Configured for Stripe Test Mode and local SQL Server. Production hosting, persistent Data Protection key rings, backups, TLS termination, secret-vault management, and store signing are separate deployment steps.
- **Bank directory scope:** `EgyptianBankDirectory` holds published reference metadata for 10 Egyptian banks and 10 credit-card products; it does not connect to live bank APIs or check customer credit limits.
- **Fulfillment boundary:** `PaymentSettlementService` computes fail-closed `canFulfill` decisions on payment-history endpoints, but there is no external warehouse, shipping-carrier, or fulfillment execution module.
- **Client-side Gemini credentials:** If `GEARIX_ALLOW_DIRECT_AI=true` is enabled, `GEMINI_API_KEY` is bundled into the client binary and is extractable. Do not ship direct client keys in production.
- **Authentication lifecycle:** JWTs expire after 3 hours. Refresh tokens, server-side revocation, password-reset/recovery, and account linking are not implemented. Google and Facebook buttons are native Android/iOS only (not Flutter Web).
- **Recommendation scope:** In-memory TF-IDF index synced from `GET /api/Product` without user-behavior signals or collaborative filtering; missing product descriptions yield `UNKNOWN_COMPATIBILITY` with explicit warnings. Outside `development`/`test`, `POST /recommendations/refresh` requires `REFRESH_API_KEY` via `X-Admin-Key`.
- **Local Windows verification notes:** 5 pre-existing `CS8618` nullable warnings remain in `CartItem.cs`, `OrderItem.cs`, and `Product.cs`; `flutter build apk --debug` hits a Windows cross-drive Kotlin incremental cache issue between the `C:` pub cache and `D:` workspace (CI builds APK on Linux).

### Planned Enhancements

- Server-side cart synchronization API (connecting Flutter to existing `Cart`/`CartItem` tables).
- Authenticated backend proxy replacing direct client-side Gemini API calls.
- Token refresh, server-side logout/revocation, and password-recovery flows.
- External carrier and warehouse fulfillment integration consuming `canFulfill`.
- Live Egyptian bank issuer/limit verification APIs (subject to banking partnerships).
- Hybrid recommendation signals combining content similarity with behavioral feedback.
- Production containerization, observability dashboards, and managed secret storage.

---

## License

This project is licensed under the MIT License — see [LICENSE](LICENSE).
