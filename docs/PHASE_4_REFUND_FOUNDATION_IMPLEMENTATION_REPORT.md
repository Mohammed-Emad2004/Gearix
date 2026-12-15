# Phase 4 — PAY-06 Refund Foundation Implementation Report

**Date:** 2026-12-15  
**Decision status:** OD-01 through OD-13 recorded as **APPROVED BY PROJECT OWNER** in the blueprint addendum.  
**Result:** **PARTIALLY IMPLEMENTED — NOT ACTIVATABLE**.  
**Scope boundaries preserved:** Phase 2 remains CLOSED — LOCKED — OUT OF SCOPE; Phase 3 remains COMPLETE — VERIFIED — CLOSED; PAY-14 remains OUT OF SCOPE.

## Executive summary

Implemented the PAY-06 backend refund foundation: dedicated financial authorization, reason validation, per-charge refund capacity, durable requests and transition history, SQL Server reservation/finalization paths, a Test Mode-only Stripe adapter, webhook and read-only recovery integration, admin APIs, metrics, and automated tests.

Refunds remain disabled by default. Release build, all runnable unit/API/fake-provider tests, and EF model/snapshot consistency passed. SQL Server integration tests were skipped because `GEARIX_CHECKOUT_TEST_CONNECTION` was not configured. No migration was applied, no database was contacted, no service was restarted, and no Stripe API or webhook was used. Consequently the key SQL concurrency and rollback guarantees have not yet been verified against SQL Server, and PAY-06 is not activatable.

## Implementation by capability

### Authorization and accountability

- Added write authorization backed only by the exact `FinancialRefundAdmin` role and read-only audit authorization for `FinancialRefundAdmin` or `FinancialAudit`. Generic `Admin` and `CatalogAdmin` do not grant refund permissions; no role is auto-seeded.
- Refund reasons are required, normalized, bounded, and restricted to the six approved categories.
- Requester, distinct approver, reason, idempotency fingerprint, stable provider idempotency key, dispatch deadline, and append-only state-transition rows are persisted by the new refund schema and service.
- Dual approval is required for every refund. `ConfirmExternalAbsence` requires a different reviewer, review note, cooling period, and live provider-read evidence.

### Financial and concurrency safety

- `ChargeRefundCapacityCalculator` uses checked integer minor units and separates succeeded, pending, unknown, and external exposure. It rejects unsupported currency, invalid evidence, duplicate provider refund references, overflow, and negative capacity without clamping.
- `RefundRepository` uses serializable transactions and locks in Order → Charge → Request → External order. It revalidates capacity under lock and commits reservations, transitions, and successful ledger creation atomically.
- Added SQL transaction-scoped `sp_getapplock` fencing keyed by provider and Stripe Refund ID to serialize cross-table deduplication across separate original charges. Ordinal identifier checks detect case-insensitive SQL collation conflicts.
- No SQL lock is held during Stripe calls. The durable reservation and second approval are committed before the single refund-creation call. Stripe SDK automatic retries are disabled. A lost/ambiguous create response becomes `Unknown`, retains capacity, and is recovered only by read operations; the worker receives `IGatewayRefundReader`, which has no create method.
- A successful ledger row is created only after retrieving and validating the provider Refund. It links to the original Charge, records provider creation separately from local verification, and leaves `ProviderCollectedAtUtc` null because Stripe Refund creation time is not collection-time evidence.
- Refund processing does not change inventory. Unknown/pending/review reservations remain capacity-consuming. Order-level refund status is not reconstructed from a single charge; an already `RequiresReview` order remains in review.

### Stripe and webhook controls

- Stripe.net 53.2.0 is used. The adapter rejects Live keys and Live resources, verifies the expected Test Mode account, resolves a PaymentIntent to exactly one captured Charge, and validates metadata, references, amount, currency, dispute status, latest-Charge relationship, and direct-account context.
- Refund events are accepted through the existing signed webhook inbox and dispatched after durable persistence. The handler retrieves the Refund object and correlates it before calling the transactional finalizer.
- External Dashboard refunds are retained as external evidence and latch financial review; they are not silently converted into Gearix ledger entries. The migration contains no historical provider-Charge-reference backfill.
- No files from Phase 2’s webhook retry worker, lease, or retry implementation were changed.

### Administrative API and monitoring

- Added authenticated administrative capacity, request, approve-and-dispatch, history, reconcile, and review-resolution routes. No Flutter changes or customer refund UI were added, matching OD-10.
- Added low-cardinality `System.Diagnostics.Metrics` refund counters, histograms, and durable backlog gauges. Tests observe instruments with `MeterListener`; no external exporter or alert delivery is configured or claimed.

## Schema and migration

Created additive EF migration `20261215065536_AddRefundFoundationM3` and updated the EF snapshot. It adds nullable `PaymentTransactions.ProviderChargeReference`, a stable five-column charge identity alternate key, and `PaymentRefundRequests`, `PaymentRefundTransitions`, and `ExternalProviderRefunds` with checks, indexes, uniqueness constraints, and restrictive foreign keys. `Down()` refuses to drop the refund schema if any refund request, transition, or external refund row exists.

`dotnet ef migrations has-pending-model-changes` passed with “No changes have been made to the model since the last migration.” The migration itself was not applied. The actual SQL schema and migration-history state are therefore **NOT VERIFIED**.

## Verification evidence

| Verification | Result |
|---|---|
| Release build, isolated output | **PASS** — all projects including `Shopify.Api` and `Shopify.Auth.Tests`, 0 warnings, 0 errors. |
| Full `Shopify.Auth.Tests` Release suite | **PASS for runnable tests** — 199 passed, 0 failed, 58 skipped (257 total). Skips are SQL Server tests guarded by the missing isolated test connection. |
| Refund capacity, policy, state, fingerprint tests | **PASS** within the full suite. |
| Dedicated-role authorization tests | **PASS** — 5 checks across role cases, including FinancialAudit read-only access. |
| Stripe fake HTTP boundary tests | **PASS** — Test Mode account, account mismatch, Live-key rejection, and conflicting order metadata. No network request was sent. |
| Lost create response service test | **PASS** — one simulated create call, result remains Unknown, subsequent reconciliation does not create again. |
| Metrics observation and redaction regression | **PASS** in full suite. |
| Anonymous refund API rejection | **PASS** in full suite. |
| EF migration/model consistency | **PASS** — no pending model changes. |
| SQL migration execution, SQL schema, refund concurrency/rollback/lifecycle | **NOT RUN** — `GEARIX_CHECKOUT_TEST_CONNECTION` was absent; existing safety guard skipped SQL tests. |
| Stripe Test Mode E2E | **NOT RUN** — fake gateway only; no Stripe request, refund, or webhook operation. |
| Runtime deployment/activation | **NOT RUN** — existing API process was preserved. |
| `git diff --check` | **PASS** — no whitespace errors. Git emitted only its LF-to-CRLF advisory for `PaymentLifecycleMetrics.cs`. |

The SQL tests written are `C6_ParallelReservationsCannotExceedCapturedCharge`, `SqlServerRollbackLeavesNoRefundLedgerOrPartialState`, `CorrelatedDuplicateSuccessCreatesExactlyOneRefundLedgerRow`, and `UncorrelatedExternalRefundIsPersistedAndLatchesFinancialReview`. They compile, but none executed. No test fixtures were created in any database, so there was no test-record cleanup to perform.

Commands executed:

```powershell
dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release -p:BaseOutputPath=C:\Users\yamim\Gearix\artifacts\phase4\bin\
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release -p:BaseOutputPath=C:\Users\yamim\Gearix\artifacts\phase4\bin\ --no-build --logger "console;verbosity=minimal"
dotnet ef migrations has-pending-model-changes --project .\Shopify-Backend-API\Shopify.Infrastructure\Shopify.Infrastructure.csproj --startup-project .\Shopify-Backend-API\Shopify.Infrastructure\Shopify.Infrastructure.csproj --context AppDbContext
git diff --check
```

## Files created or modified

**Backend implementation and schema:**

- `Shopify-Backend-API/Shopify.Api/Auth/FinancialRefundAuthorization.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/AdminRefundsController.cs`
- `Shopify-Backend-API/Shopify.Api/Program.cs`
- `Shopify-Backend-API/Shopify.Api/Services/RefundReconciliationService.cs`
- `Shopify-Backend-API/Shopify.Api/Services/RefundWebhookHandler.cs`
- `Shopify-Backend-API/Shopify.Application/Services/ChargeRefundCapacityCalculator.cs`
- `Shopify-Backend-API/Shopify.Application/Services/ChargeRefundContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentLifecycleMetrics.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/RefundContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/RefundIdempotencyFingerprint.cs`
- `Shopify-Backend-API/Shopify.Application/Services/RefundPolicy.cs`
- `Shopify-Backend-API/Shopify.Application/Services/RefundService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/RefundStateMachine.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentRefundRequest.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentTransaction.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripeRefundGateway.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215065536_AddRefundFoundationM3.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215065536_AddRefundFoundationM3.Designer.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`

**Tests:**

- `Shopify-Backend-API/Shopify.Auth.Tests/ApiSecurityTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/ChargeRefundCapacityCalculatorTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/RefundAuthorizationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/RefundMetricsTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/RefundPolicyTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/RefundServiceRecoveryTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerRefundFoundationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/StripeRefundGatewayBoundaryTests.cs`

**Documentation:**

- `docs/PHASE_4_REFUND_FOUNDATION_COMPLETE_ARCHITECTURE_AND_IMPLEMENTATION_PLAN.md` — appended owner-approval addendum; prior blueprint and audit content retained.
- `docs/PHASE_4_REFUND_FOUNDATION_IMPLEMENTATION_PROGRESS.md`
- `docs/PHASE_4_REFUND_FOUNDATION_IMPLEMENTATION_REPORT.md`

The pre-implementation audit was preserved unchanged. No Flutter, Phase 2 worker, prior-phase report, application configuration, Stripe secret, database record, or running service was modified.

## Remaining verification and activation blockers

1. Provide/configure the existing test harness with a connection that passes `SqlTestDatabase`'s isolated SQL Server validation. Then run migration verification, refund constraint tests, C6 concurrency, rollback injection, webhook correlation, external-refund deduplication, unknown recovery, and the relevant full SQL payment regression tests. Do not point this at a production or shared application database.
2. The generated M3 migration must be reviewed and applied to the isolated integration database by the authorized migration workflow. No migration has been applied during this task.
3. Stage 12 Test Mode E2E remains unperformed. The blueprint makes this a separate operational sandbox gate. No customer or Live Mode refund is authorized or performed here.

Until the isolated SQL evidence is available, zero-over-refund and transaction rollback guarantees are implemented but **not verified**. Keep `Refunds:Enabled=false`; do not activate the refund feature.

---

## Stage 12 Stripe Test Mode E2E Execution Report — 2026-12-15

**Final Stage 12 Decision:** **`C. STAGE 12 BLOCKED — SPECIFIC TECHNICAL FIXES REQUIRED.`**  
**Scope Boundaries:** Phase 2 remains CLOSED — LOCKED — OUT OF SCOPE; Phase 3 remains COMPLETE — VERIFIED — CLOSED; PAY-14 remains OUT OF SCOPE; PAY-06 remains disabled (`Refunds:Enabled = false`).

### 1. Environment safety verification

| Safety Gate | Status | Observed Result (secrets redacted) |
|---|---|---|
| Source configuration discovery | **PASS** | Verified keys in `Program.cs`, `StripeRefundGateway.cs`, `RefundService.cs`: `Stripe:SecretKey`, `Stripe:ExpectedAccountId`, `Stripe:WebhookSecret`, `Stripe:WebhookApiVersion`, `Stripe:WebhookSecretRotationConfirmed`, `Payments:*`, `Refunds:*`, `ConnectionStrings:CS`. |
| Stripe Secret Key (`sk_test_`) | **PASS** | `Shopify.Api` User Secrets `Stripe:SecretKey` uses prefix `sk_test_` (length 107). |
| Expected Stripe Account ID (`VerifyConfiguredAccountAsync`) | **FAIL / BLOCKED** | `Stripe:ExpectedAccountId` is **unset** across User Secrets, `appsettings.json`, and environment variables. Existing validation (`Program.cs:239`, `StripeRefundGateway.cs:22`) fails closed without it. Execution stopped before any Stripe HTTP call. |
| Test Mode Webhook Endpoint & Signing Secret | **BLOCKED / NOT VERIFIED** | `Stripe:WebhookSecret` (`whsec_***`, length 38) and `Stripe:WebhookApiVersion` (`2026-11-18.endive`) are set. `ngrok` (PID `20016`) forwards `https://compactly-headlamp-laboring.ngrok-free.dev` -> `http://localhost:5221` with `Inspect=False`. However, no process is listening on port `5221`, Stripe CLI (`stripe`) is absent, and Stripe webhook endpoint subscriptions (`refund.created`, `refund.updated`, `refund.failed`) and `whsec_` endpoint ownership were not queried/verified due to the Check #3 STOP gate. |
| Isolated SQL Server Database | **PASS** | `GearixCheckoutIntegrationTest` on `.` verified via Windows Auth + Encrypt; M3 migration applied; isolated Release build (`0` warnings, `0` errors) and `SqlServerRefundFoundationTests` passed **8/8**. |
| Feature Flags & Role Provisioning | **BLOCKED** | `Refunds:SchemaReady` and `Refunds:Enabled` are `false`. `AspNetRoles` in `GearixCheckoutIntegrationTest` contains only `Admin`; `FinancialRefundAdmin` and dual-control admin accounts (`Requester != Approver`) are not provisioned. `PaymentRefundRequests` row count is `0`. |

### 2. Scenario execution summary

| Scenario | Status | Evidence / Reason |
|---|---|---|
| Scenario A — Test Payment | **NOT RUN** | Stopped at Section 2 Environment Safety Check #3 (`Stripe:ExpectedAccountId` missing). |
| Scenario B — Partial Refund | **NOT RUN** | Blocked by missing `Stripe:ExpectedAccountId`, `Refunds:Enabled`/`Refunds:SchemaReady = false`, and absent `FinancialRefundAdmin` dual-control accounts. |
| Scenario C — Webhook Delivery | **NOT RUN** | Blocked at preflight; no API host listening on port `5221`, no Stripe CLI, `refund.*` Test Mode endpoint subscription unverified. |
| Scenario D — Recovery and Idempotency | **NOT RUN** | Stopped at preflight (`SqlServerRefundFoundationTests` 8/8 covers local SQL invariants only). |
| Scenario E — Stripe and SQL Reconciliation | **NOT RUN** | Zero Stripe Test Mode refund calls or Stage 12 ledger rows created. |

### 3. Stripe, Webhook, Database & Reconciliation Evidence

- **Stripe Test Mode identifiers:** None (`0` Stripe API requests executed).
- **Database evidence:** `GearixCheckoutIntegrationTest` verified; `SqlServerRefundFoundationTests` **8/8 passed**; no test schema or existing order rows modified (`Order 1342`, `Order 3` untouched; `PaymentRefundRequests` = `0`).
- **Webhook & signature evidence:** `NOT RUN` (tunnel `Inspect=False` confirmed, API host offline, endpoint subscription unverified).
- **Recovery, idempotency & reconciliation:** `NOT RUN` at Stripe Test Mode E2E level.
- **Application source/migration changes:** None (`0` source/test/migration/config modifications during Stage 12).

### 4. Required fixes to unblock Stage 12

1. Configure `Stripe:ExpectedAccountId` (`acct_...`, 21 chars) for the verified Test Mode Stripe account in `Shopify.Api` User Secrets.
2. Verify in Stripe Test Dashboard that the Test Mode webhook endpoint (`https://compactly-headlamp-laboring.ngrok-free.dev/api/webhooks/stripe`) matches the configured `Stripe:WebhookSecret` and is subscribed to `refund.created`, `refund.updated`, and `refund.failed`.
3. Provision `FinancialRefundAdmin` and two distinct test admin users (`Requester != Approver`) in `GearixCheckoutIntegrationTest`.
4. Start an isolated Test Mode `Shopify.Api` instance on port `5221` with `Refunds:SchemaReady = true` and explicit Stage 12 authorization for `Refunds:Enabled = true`.
