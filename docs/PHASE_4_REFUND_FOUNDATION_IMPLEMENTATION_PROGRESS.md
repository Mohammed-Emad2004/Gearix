# PAY-06 Refund Foundation — Implementation Progress

**Updated:** 2026-12-15  
**Decision register:** OD-01 through OD-13 approved by project owner.  
**Scope boundaries:** Phase 2 remains CLOSED — LOCKED — OUT OF SCOPE; Phase 3 remains COMPLETE — VERIFIED — CLOSED; PAY-14 remains OUT OF SCOPE.

## Approved owner decisions

The project owner approved OD-01 through OD-13. The plan contains the descriptions and selected decisions in its [approval addendum](PHASE_4_REFUND_FOUNDATION_COMPLETE_ARCHITECTURE_AND_IMPLEMENTATION_PLAN.md). There are no pending owner decisions. Stage 12 still has the blueprint's separate operational sandbox gate; no Stripe request was made during this implementation.

## Stage tracking

| Stage | Scope | Status | Evidence / remaining verification |
|---|---|---|---|
| 1 | Financial safety and per-charge capacity | IMPLEMENTED — TESTS PASS | Checked minor-unit capacity calculation covers succeeded, pending, unknown, and external evidence; duplicate references, currency mismatch, overflow, and negative capacity fail closed. Unit tests pass. |
| 2 | Authorization and audit model | IMPLEMENTED — TESTS PASS | Dedicated `FinancialRefundAdmin` write policy and `FinancialRefundAdmin`/`FinancialAudit` read policy; no auto-seeding. Unit tests prove generic roles cannot write and audit role cannot dispatch. Every state transition creates an audit row in repository code. SQL persistence remains unverified. |
| 3 | Verified Charge identity | IMPLEMENTED — TESTS PASS | Stripe Test Mode adapter resolves PaymentIntent to one captured Charge and checks order/attempt metadata, amount, currency, direct-account context, dispute state, latest Charge, and persisted reference. Fake HTTP tests pass. Actual Stripe identity remains unverified. |
| 4 | Request, reservation, audit schema | IMPLEMENTED — NOT SQL VERIFIED | Additive M3 migration generated; EF model snapshot is consistent. No migration was applied. SQL schema constraints and migration execution are not verified. |
| 5 | State machine and idempotency | IMPLEMENTED — UNIT TESTS PASS | Explicit transition table, canonical request fingerprint, stable provider idempotency key, dispatch deadline, unknown reservation retention, and probe ceilings implemented. Unit tests pass; SQL dispatch-boundary behavior remains unverified. |
| 6 | SQL concurrency and reservation | IMPLEMENTED — SQL TESTS WRITTEN, NOT RUN | Serializable transactions, stable lock order (`Order → Charge → Request → External`), SQL application-lock fencing by Stripe Refund ID, checked recalculation, and atomic audit/ledger writes implemented. C6 concurrent reservation, injected rollback, duplicate finalization, and external-refund review-latch tests exist but were skipped because the isolated SQL connection was unavailable. Zero over-refund is therefore not SQL-verified. |
| 7 | Fake-testable Stripe gateway | IMPLEMENTED — FAKE HTTP TESTS PASS | Stripe.net 53.2.0 adapter uses zero SDK automatic retries, Test Mode key validation, expected-account preflight, provider retrieval and creation methods. Fake HTTP tests cover Live-key rejection, expected-account mismatch, and identity metadata. No Stripe endpoint was contacted. |
| 8 | Refund webhook and read-only recovery worker | IMPLEMENTED — NOT SQL VERIFIED | Existing signed webhook ingestion routes refund events through the existing inbox; isolated handler retrieves provider evidence and calls the locked finalizer. Recovery worker depends only on `IGatewayRefundReader` and contains no refund-creation capability. Phase 2 files were not modified. Inbox/recovery SQL behavior remains unverified. |
| 9 | Verified finalization and manual review | IMPLEMENTED — NOT SQL VERIFIED | Only retrieved, correlated `succeeded` Refund evidence creates a linked ledger row. Refund collection time remains null; verification time remains local. Unknown outcomes keep capacity reserved. External discovery and duplicate retirement are transactionally implemented. SQL atomicity and recovery behavior remain unverified. |
| 10 | Administrative API | IMPLEMENTED — UNIT SECURITY TESTS PASS | Financial-admin-only capacity, request, approve/dispatch, history, reconciliation, and review-resolution routes added. OD-10 selected API/Swagger without Flutter. Anonymous routes are rejected by tests; role isolation is unit-tested. No runtime deployment or Swagger test performed. |
| 11 | Isolated SQL verification | IN PROGRESS — BLOCKED | `GEARIX_CHECKOUT_TEST_CONNECTION` was absent. SQL tests were skipped by the suite's existing safety guard. No database was connected, modified, migrated, or cleaned. |
| 12 | Stripe Test Mode end-to-end | NOT STARTED | No Stripe request, refund, webhook, or Test Dashboard operation performed. The blueprint defines this as a separate explicit operational sandbox gate; implementation tests used fakes only. |

## Build and test evidence

- Release build of `Shopify.Auth.Tests` and all project references: **PASS**, zero warnings, zero errors. Build output was redirected to an isolated `artifacts/phase4/bin` path because the existing API Release executable was locked by a running `Shopify.Api` process. No service was stopped or restarted.
- Full Release test suite: **199 passed, 0 failed, 58 skipped** (257 total). The skipped tests are SQL Server integration tests; the suite reported that `GEARIX_CHECKOUT_TEST_CONNECTION` must be set to enable them.
- Refund-focused tests include capacity math, policy/state machine/idempotency, dedicated role authorization, fake Stripe account/key/metadata validation, request timeout recovery without a second create call, observable metrics, and anonymous API rejection.
- EF Core `migrations has-pending-model-changes`: **PASS** — no model changes after the generated M3 migration.
- SQL Server integration/concurrency: **NOT RUN**; exact isolated database identity could not be verified because no test connection was configured.
- Stripe Test Mode API/E2E: **NOT RUN**; no outbound request was made.

## Activation decision

Refunds remain disabled by default and require both payment and refund schema readiness, a Stripe Test Mode key, an explicitly configured expected Stripe account, and validated refund limits before enabling. PAY-06 is **PARTIALLY IMPLEMENTED — NOT ACTIVATABLE** until Stage 11 SQL Server migration, concurrency, rollback, webhook and lifecycle tests execute against the verified isolated database. Stage 12 operational Test Mode E2E remains unperformed.

## M3 pre-application hardening addendum — 2026-12-15

This addendum records a source/model/script review only. Migration `20261215065536_AddRefundFoundationM3` was **not applied** and no database connection or SQL DDL was executed.

### Findings and corrections

- **Rollback protection:** the original M3 `Down()` guard protected refund tables but omitted populated `PaymentTransactions.ProviderChargeReference`. The guard now refuses rollback if any refund request, transition, external refund, or populated charge reference exists. The generated reverse SQL was inspected; `THROW 51002` precedes all `DROP TABLE` and `DROP COLUMN` statements.
- **Composite referential integrity:** `PaymentRefundRequests.ResultTransactionId` and `ExternalProviderRefunds.LinkedTransactionId` now reference the stable `PaymentTransactions (Id, OrderId, PaymentAttemptId, Provider, CurrencyCode)` alternate key. No mutable transaction `Type` or `Status` is part of the key; the locked finalization path remains responsible for verifying refund type and successful status.
- **External refund constraints:** added checks for `ch_` / `re_` reference shapes, bounded provider status values (`pending`, `requires_action`, `succeeded`, `failed`, `canceled`, `unknown`), known reconciliation states, and consistent linkage/capacity state. Unrecognized provider status strings are normalized to `unknown` by repository discovery and remain review-required/capacity-preserving.
- **Cross-table refund-ID deduplication:** remains serialized through the existing transaction-owned SQL application lock and exact-reference checks across the request, external-refund, and payment-transaction tables. This is an application-path guarantee; SQL Server does not provide one declarative unique constraint spanning these tables. No trigger was added.
- EF entity configuration, generated migration target model, model snapshot, and M3 operations were reconciled. `dotnet ef migrations has-pending-model-changes` reported no model changes since the latest migration.

### Generated SQL review

- Forward review script: [`PHASE_4_M3_PREAPPLICATION_REVIEW.sql`](PHASE_4_M3_PREAPPLICATION_REVIEW.sql), generated idempotently from `20261214213414_AddPaymentTimestampEvidence` through `20261215065536_AddRefundFoundationM3`.
- Full script inspection: 254 lines; transaction begins before DDL and commits after the migration-history insert. Refund tables are created before dependent indexes; transaction identity alternate key precedes dependent foreign keys. The filtered charge-reference and refund-reference indexes use SQL Server dynamic `EXEC` quoting. No unexpected `DROP`, destructive data transformation, or non-history data insert/update/delete was found.
- The reverse script was generated under the ignored `artifacts/phase4-m3-review/M3-down-review.sql` path for inspection only. It contains the expanded rollback guard before destructive statements. Neither script was executed against SQL Server.

### Verification results

- Release build command `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release -p:BaseOutputPath=C:\Users\yamim\Gearix\artifacts\phase4-m3-review\bin\`: **PASS**, 0 warnings, 0 errors.
- Refund-focused unit command filtered `ChargeRefundCapacityCalculatorTests`, `RefundAuthorizationTests`, `RefundMetricsTests`, `RefundPolicyTests`, `RefundServiceRecoveryTests`, and `StripeRefundGatewayBoundaryTests`: **18 passed, 0 failed, 0 skipped**.
- SQL Server command filtered `SqlServerRefundFoundationTests|SqlServerMigrationVerificationTests`: **6 skipped by the existing `GEARIX_CHECKOUT_TEST_CONNECTION` safety guard, 0 failed**. The variable was not configured, so no SQL test connection was attempted; the new composite-FK database assertion and migration schema test remain unverified against SQL Server.
- `dotnet ef migrations has-pending-model-changes` (Infrastructure project, `AppDbContext`): **PASS**, no pending model changes.
- `git diff --check`: **PASS**; Git emitted only the existing `PaymentLifecycleMetrics.cs` LF-to-CRLF advisory.
- Forward and reverse SQL generation: **PASS**; source/script inspection only, not database execution.
- Database integrity and fixture cleanup: **NOT RUN**; no database was connected or modified.

### Files changed for this addendum

- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215065536_AddRefundFoundationM3.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215065536_AddRefundFoundationM3.Designer.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerRefundFoundationTests.cs`
- `docs/PHASE_4_REFUND_FOUNDATION_IMPLEMENTATION_PROGRESS.md`
- `docs/PHASE_4_M3_PREAPPLICATION_REVIEW.sql`

### Recommendation

**DO NOT APPLY M3 yet.** The migration and reverse guard have been hardened and generated SQL reviewed, but the SQL Server integration/schema tests—including the new cross-identity FK rejection test—were skipped because the isolated connection was not configured. Before application, configure the guarded test connection for the verified isolated `GearixCheckoutIntegrationTest` database and run the migration verification plus refund foundation integration tests. Keep M3 unapplied until those SQL Server results pass. No historical records were read or changed by this review.

## EF Core transition-sequence translation fix — 2026-12-15

### Root cause and correction

`PaymentRefundTransition.SequenceNumber` is an `int`. `AddTransition()` used `DefaultIfEmpty(0).Max()` over a non-nullable database projection. The SQL Server EF Core provider could not translate that aggregate shape. The persisted query now casts the projection to nullable `int`, applies `Max()`, and coalesces the empty-table result to zero. The ChangeTracker-local maximum remains in place, and the next value uses `checked(Math.Max(persistedMax, localMax) + 1)` to reject overflow.

All current transition writers remain inside their existing `Serializable` repository transactions and established order/request locking flow. Audit transitions are saved by the same `SaveChangesAsync` and transaction commit/rollback as the associated refund state. The unique index `IX_PaymentRefundTransitions_RefundRequestId_SequenceNumber` is unchanged. Source review found no additional concurrency weakness.

### Test coverage and execution

Added SQL Server coverage for persisted-plus-local sequence ordering (including the initial sequence), checked overflow rollback, and concurrent duplicate finalization. The existing injected persistence-failure test now also asserts that the audit-transition count remains unchanged after rollback. The ordering test stages two transitions in the same DbContext through the private helper, covering multiple locally pending rows without changing production visibility.

- Release build command: `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` — **PASS**, 0 warnings, 0 errors.
- Focused command: `dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~SqlServerRefundFoundationTests" --logger "console;verbosity=normal"` — **NOT RUN against SQL Server**; all 8 discovered facts were skipped by the existing guard because `GEARIX_CHECKOUT_TEST_CONNECTION` is not configured. Skips are not passing verification.
- Full Release suite command: `dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --logger "console;verbosity=normal"` — **199 passed, 0 failed, 62 skipped**. SQL Server facts were skipped by the same safety guard.
- `git diff --check` — **PASS**, with only the existing line-ending advisory for `PaymentLifecycleMetrics.cs`.

### Changed files for this fix

- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerRefundFoundationTests.cs`
- `docs/PHASE_4_REFUND_FOUNDATION_IMPLEMENTATION_PROGRESS.md`

### Status and remaining risk

The translation fix is **FIX IMPLEMENTED** and **BUILD VERIFIED**. The full suite passed its non-skipped tests, but the SQL Server aggregate translation and new sequence/concurrency cases are not verified against SQL Server. Re-run the focused class against the approved, M3-applied isolated database when its guarded connection variable is configured. PAY-06 remains **PARTIALLY IMPLEMENTED — NOT ACTIVATABLE**; this fix does not alter that decision.

---

## Stage 12 Stripe Test Mode E2E preflight & execution report — 2026-12-15

**Final Decision:** **`C. STAGE 12 BLOCKED — SPECIFIC TECHNICAL FIXES REQUIRED.`**  
**Phase Boundaries:** Phase 2 remains CLOSED — LOCKED — OUT OF SCOPE; Phase 3 remains COMPLETE — VERIFIED — CLOSED; PAY-14 remains OUT OF SCOPE; refunds remain disabled (`Refunds:Enabled = false`).

### 1. Strict environment safety preflight (Section 2)

| Check | Status | Evidence (secrets redacted) |
|---|---|---|
| 1. Configuration discovery | **PASS** | Inspected `Program.cs`, `StripeRefundGateway.cs`, `RefundService.cs`, `StripeConfigurationValidator.cs`. Required keys: `Stripe:SecretKey`, `Stripe:ExpectedAccountId`, `Stripe:WebhookSecret`, `Stripe:WebhookApiVersion`, `Stripe:WebhookSecretRotationConfirmed`, `Payments:*`, `Refunds:*`, `ConnectionStrings:CS`. |
| 2. Stripe Test Mode key (`sk_test_`) | **PASS** | `Shopify.Api` User Secrets `Stripe:SecretKey` begins with `sk_test_` (length 107). No Live key present. |
| 3. Expected Stripe account ID validation (`VerifyConfiguredAccountAsync`) | **FAIL / BLOCKED** | `Stripe:ExpectedAccountId` is **not configured** in `Shopify.Api` User Secrets, `appsettings.json`, or environment variables. `StripeRefundGateway.VerifyConfiguredAccountAsync` and `Program.cs:239` fail closed when `Stripe:ExpectedAccountId` is absent. Per Section 2 STOP rule, **zero Stripe API requests were executed**. |
| 4. Test Mode webhook endpoint & signing secret | **BLOCKED / NOT VERIFIED** | `Stripe:WebhookSecret` (`whsec_***`, length 38) and `Stripe:WebhookApiVersion` (`2026-11-18.endive`) are present in User Secrets, and `ngrok` (PID `20016`) is forwarding `https://compactly-headlamp-laboring.ngrok-free.dev` to `http://localhost:5221` with `Inspect=False`. However: (a) Check #3 stopped preflight before querying `/v1/webhook_endpoints`, so Test Mode subscription to `refund.created`, `refund.updated`, and `refund.failed` and `whsec_` endpoint ownership remain unverified; (b) no `Shopify.Api` process is listening on port `5221`; (c) Stripe CLI (`stripe`) is not installed. |
| 5. Isolated SQL Server database | **PASS** | `appsettings.json` `ConnectionStrings:CS` targets `GearixCheckoutIntegrationTest` on local `.` (Windows Auth + Encrypt). M3 migration (`20261215065536_AddRefundFoundationM3`) is confirmed applied (`1`). Isolated Release build (`artifacts/phase4-stage12/bin`) succeeded (`0` warnings, `0` errors) and `SqlServerRefundFoundationTests` passed **`8/8`** against `GearixCheckoutIntegrationTest`. |
| 6. Runtime refund activation & dual-control roles | **BLOCKED** | `Refunds:Enabled` and `Refunds:SchemaReady` are both `false` (not configured; auto-activation prohibited). `GearixCheckoutIntegrationTest` `AspNetRoles` contains only `Admin` — `FinancialRefundAdmin` role and two distinct dual-control users (`RequestedByUserId != ApprovedByUserId`) are not provisioned (`PaymentRefundRequests` count = `0`). |

### 2. Scenario-by-scenario results

Because Environment Safety Check #3 (`Stripe:ExpectedAccountId`) failed prior to any Stripe request, all live Test Mode E2E scenarios stopped per Section 2:

| Scenario | Status | Details |
|---|---|---|
| Scenario A — Test Payment | **NOT RUN** | Blocked at preflight Check #3 (`Stripe:ExpectedAccountId` absent). Zero Stripe requests made. Existing pre-Stage-12 DB records (`Order 1342`, `Order 3`) were preserved untouched. |
| Scenario B — Partial Refund | **NOT RUN** | Blocked by missing `Stripe:ExpectedAccountId`, `Refunds:SchemaReady`/`Refunds:Enabled = false`, and absent `FinancialRefundAdmin` dual-control users. |
| Scenario C — Webhook Delivery | **NOT RUN** | Blocked at preflight; no `Shopify.Api` listener on port `5221`, Stripe CLI absent, and `refund.*` Test Mode webhook subscription unverified. |
| Scenario D — Recovery and Idempotency | **NOT RUN** | Stage 12 Test Mode E2E not run (isolated SQL foundation tests passed `8/8`). |
| Scenario E — Stripe and SQL Reconciliation | **NOT RUN** | No Stage 12 Stripe Test Mode refund or ledger records created. |

### 3. Evidence & blockers summary

- **Stripe Test Mode evidence identifiers:** None (`0` Stripe API calls executed; `0` Charge/Refund/Event IDs created).
- **Database verification results:** `GearixCheckoutIntegrationTest` reachable; M3 applied; `SqlServerRefundFoundationTests` **8/8 passed**; `AspNetRoles` = `Admin` only; `PaymentRefundRequests` = `0`.
- **Remaining blockers before Stage 12 re-execution:**
  1. Owner/operator must configure the verified Test Mode `Stripe:ExpectedAccountId` (`acct_...`, 21 chars) in `Shopify.Api` configuration/User Secrets.
  2. Confirm in Stripe Test Mode Dashboard that the webhook endpoint (`https://compactly-headlamp-laboring.ngrok-free.dev/api/webhooks/stripe`) is Test Mode, matches the configured `Stripe:WebhookSecret`, and subscribes to `refund.created`, `refund.updated`, and `refund.failed` alongside the existing payment events.
  3. Provision the `FinancialRefundAdmin` role and two distinct test admin accounts (`Requester != Approver`) in `GearixCheckoutIntegrationTest` via the approved out-of-band provisioning process (`OD-02`/`OD-03`).
  4. Explicitly authorize and configure `Refunds:SchemaReady = true` and `Refunds:Enabled = true` on an isolated Stage 12 `Shopify.Api` Test Mode host listening on `http://localhost:5221`.
