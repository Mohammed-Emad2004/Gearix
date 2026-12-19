# Gearix System Architecture Overview

This document summarizes the implemented runtime boundaries, module organization, data model, payment safety architecture, and recommendation pipeline for Gearix.

## High-Level Component Boundaries

| Component | Path | Responsibility |
|---|---|---|
| **Flutter Client** | `lib/` | Cross-platform storefront and admin UI (Android, iOS, Web), English/Arabic RTL localization, local cart persistence (`SharedPreferences`), secure JWT storage (`flutter_secure_storage`), checkout/Stripe return navigation, and optional development-only Gemini hardware chat. |
| **ASP.NET Core 9 API** | `Shopify-Backend-API/Shopify.Api/` | Single commerce authority: Identity & JWT issuance, authorization policies, catalog/category APIs, checkout quotes, orders, Stripe payment sessions & signed webhooks, flexible payment plans, refunds, admin endpoints, recommendation proxy, and hosted background workers. |
| **Application Layer** | `Shopify-Backend-API/Shopify.Application/` | DTOs, repository interfaces (`Interfaces/`), contracts, domain policies, state machines, schedule/balance/refund calculators, and orchestration services (`Services/`). |
| **Domain Layer** | `Shopify-Backend-API/Shopify.Domain/` | Core entities and value objects (`Entities/`). |
| **Infrastructure Layer** | `Shopify-Backend-API/Shopify.Infrastructure/` | `AppDbContext`, EF Core entity configurations (`Persistence/Configurations/`), 10 Code-First migrations (`Migrations/`), Identity user (`Identity/`), repositories (`Repositories/`, `Services/`), Stripe gateways, and typed HTTP client for the recommendation service. |
| **Recommendation Service** | `Shopify-Backend-API/recommendation-service/` | Standalone Python/FastAPI microservice that syncs catalog data over HTTP from `GET /api/Product`, computes TF-IDF + cosine similarity, and applies dual-intent Policy V2.1 rules (`direct_replacement` and `purchase_alternative`). |
| **SQL Server** | Configured via `ConnectionStrings:CS` | Relational store for Identity, catalog, orders, payment attempts, ledger transactions, webhook inbox, payment plans/installments, Egyptian bank reference directory, refund ledger/transitions, and notification outbox. |

## Backend Startup & Dependency Wiring

`Shopify.Api/Program.cs` delegates cohesive startup concerns to extension methods under `Shopify.Api/Extensions/`:

- **`ServiceCollectionExtensions.cs`** — Explicit CORS allowlist (`ConfiguredClients`), checkout policy validation and reservation worker registration, ASP.NET Core Identity + JWT Bearer + role policies (`CatalogAdmin`, `FinancialRefund`, `FinancialRefundRead`), Swagger Bearer configuration, fixed-window rate limiting (`authentication`: 10/min per IP; `payment-reconcile`: 5/min per user/IP), and typed `HttpClient` for `IRecommendationService`.
- **`PaymentServiceCollectionExtensions.cs`** — Multi-payment options, Egyptian bank directory and notification repositories, fail-closed startup validation for Stripe payments, refunds, and notifications, gateway selection (`DisabledPaymentGateway` / `MockPaymentGateway` / `StripePaymentGateway`), email sender selection (`DevelopmentFile` / `SendGrid` / `Disabled`), and controlled hosted worker registration.
- **`AuditProvisioningExtensions.cs`** — CLI-only handlers for `--provision-audit-admin` and `--reset-audit-password`, writing JSONL audit records to `artifacts/audit-provisioning-log.jsonl`.

Each background worker is independently gated by a boolean toggle (defaulting to `true`):

- `ReservationExpiration:WorkerEnabled` (`OrderReservationExpirationService`)
- `PaymentReconciliation:WorkerEnabled` (`PaymentReconciliationService`)
- `PaymentWebhookRetry:WorkerEnabled` (`PaymentWebhookRetryService`)
- `RefundReconciliation:WorkerEnabled` (`RefundReconciliationService`)
- `PaymentNotifications:WorkerEnabled` (`PaymentNotificationWorker`, also requires `MultiPayment:Enabled`, `MultiPayment:SnplEnabled`, `MultiPayment:NotificationsEnabled`, `Payments:Enabled`, and `Payments:SchemaReady`)

## Database Organization

`AppDbContext` extends `IdentityDbContext<ApplicationUser>` and loads all `IEntityTypeConfiguration<T>` classes automatically from `Shopify.Infrastructure` (`Persistence/Configurations/`):

- **`CatalogConfiguration.cs`** — `Product`, `Cart`, `Order` (including payment-mode check constraint, idempotency unique index, `RowVersion`, active plan FK), and `OrderItem`.
- **`EgyptianBankDirectoryConfiguration.cs`** — `EgyptianBankDirectoryEntry` (10 seeded Egyptian banks) and `EgyptianBankCardProduct` (10 seeded credit-card reference entries with source URLs and check constraints).
- **`PaymentConfiguration.cs`** — `PaymentAttempt`, `PaymentPlan`, `PaymentPlanInstallment`, `PaymentNotification`, `PaymentTransaction`, and `PaymentWebhookEvent`.
- **`RefundConfiguration.cs`** — `PaymentRefundRequest`, `PaymentRefundTransition`, and `ExternalProviderRefund`.

Applied schema migrations (`Shopify.Infrastructure/Migrations/`):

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

The read-only diagnostic script [snpl-readiness.sql](../database/snpl-readiness.sql) inspects plans, installments, active reservations, and notification outbox counts without modifying data.

## Payment Safety & Lifecycle Model

- **Server-authoritative pricing & reservations:** `OrderCheckoutService` verifies signed checkout quotes (`IDataProtector`) and reserves stock atomically in SQL Server before payment attempts are created.
- **Idempotency & fencing:** Orders, payment attempts, refund requests, webhooks, and notifications enforce unique idempotency/deduplication keys and SQL Server `RowVersion` optimistic concurrency.
- **Payment modes:**
  - `Single` — full-order Checkout Session.
  - `SplitTwoCard` (`Split`) — 2 `SplitLeg` installments tied to 2 distinct declared Egyptian banks (`UX_PaymentPlanInstallments_Split_DifferentBanks`).
  - `ScheduledSnpl` (`Snpl`) — 2 to 4 installments (down payment + scheduled installments within configured window and grace period).
- **Durable webhook inbox:** `POST /api/webhooks/stripe` verifies the Stripe signature, persists events to `PaymentWebhookEvents`, and lets `PaymentWebhookRetryService` process them with lease fencing and exponential backoff.
- **Settlement decision:** `PaymentSettlementService` computes a fail-closed `SettlementDecision` (including `canFulfill`) returned on `GET /api/orders/{orderId}/payments`. External fulfillment dispatch is not implemented in this repository.
- **Refund foundation:** `RefundService` validates per-charge capacity via `ChargeRefundCapacityCalculator`, supports dual-control approval (`RequireDistinctApproverForEveryRefund = true` by default), writes immutable `PaymentRefundTransitions`, and reconciles external/pending refunds against Stripe.

## Recommendation Service Pipeline

- `ProductLoader` fetches products from `GET {BACKEND_API_BASE_URL}{PRODUCTS_ENDPOINT}` via HTTPX with strict record validation (never touches SQL Server).
- `FeatureBuilder` builds text features from name, description, and category token (excluding ID, price, and stock) and extracts deterministic hardware attributes across 8 categories.
- `ContentRecommender` fits a `TfidfVectorizer(sublinear_tf=True)` matrix, ranks Track A (`direct_replacement`) with hard compatibility gates and compatibility bonuses, ranks Track B (`purchase_alternative`) with TF-IDF cosine + price proximity, and keeps legacy TF-IDF ranking when `track` is omitted.
- `ModelManager` coordinates atomic swaps with an `asyncio.Lock` and periodic background sync (`GET /health/sync`).
- ASP.NET Core's `RecommendationService` validates the snake_case response contract and surfaces explicit typed ProblemDetails (`404`/`502`/`503`/`504`).

## Authentication & Security

- Passwords and accounts are managed by ASP.NET Core Identity.
- `AuthController` issues 3-hour HS256 JWTs (`ClockSkew = TimeSpan.Zero`).
- Native Android/iOS social login sends provider tokens to `POST /api/Auth/ExternalLogin` for server-side verification (`docs/security/authentication.md`).
- Flutter's optional Gemini chat (`lib/features/chat/`) is disabled by default (`GEARIX_ALLOW_DIRECT_AI=false`) and is completely isolated from the Gearix database, orders, and recommendation engine.
