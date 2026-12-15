# Gearix — Phase 4: PAY-06 Refund Foundation
# Complete Refund Architecture & Implementation Blueprint

**Document Type:** Engineering Architecture, Financial Safety & Implementation Plan (Design & Planning Only)  
**Target Requirement:** `PAY-06` — Refund Foundation (Phase 4)  
**Date:** 2026-12-15  
**Workspace Reference:** Branch `main`, HEAD `01f33ad9d231e2e7112b3354686a144669b95e03`  
**Execution Status:** **DESIGN ONLY — NO CODE, TESTS, MIGRATIONS, DATABASE, OR STRIPE STATE MODIFIED; REFUND EXECUTION DISABLED**

---

## Epistemic & Scope Legend

Throughout this blueprint, every statement is classified into one of the following categories so future implementers and reviewers never confuse existing code with proposed design or unverified runtime state:

| Label | Meaning |
|---|---|
| **[VERIFIED SOURCE]** | Directly observed in current workspace files, EF Core model, migrations, SDK XML metadata, or tests during this planning session. |
| **[HISTORICAL EVIDENCE]** | Recorded in prior project reports (`docs/PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md`, `docs/PHASE_3_COMPLIANCE_AUDIT.md`, `docs/PHASE_4_REFUND_FOUNDATION_PRE_IMPLEMENTATION_AUDIT.md`) and not re-executed here. |
| **[PROPOSED ARCHITECTURE]** | New design, contracts, schema, state machine, concurrency algorithm, or operational procedures specified by this blueprint for future authorized implementation. |
| **[INFERRED RISK]** | Engineering failure mode or race condition deduced from code inspection and distributed-systems analysis. |
| **[UNVERIFIED EXTERNAL]** | Live Stripe runtime behavior, actual deployed SQL Server database schema/collation, or Stripe account dashboard identity/permissions (never probed in this task). |
| **[OWNER DECISION]** | Business, security, or scope decision that cannot be safely assumed from code and requires explicit project-owner approval. |
| **[BLOCKER]** | Hard prerequisite that prevents implementation or activation until resolved. |

### Permanent Project Boundaries (Mandatory)

- **Phase 2:** **CLOSED — LOCKED — OUT OF SCOPE.** The Phase 2 durable webhook worker (`PaymentWebhookRetryService`), lease claiming, retry backoff, and fencing implementation must not be reopened, modified, or refactored.
- **Phase 3:** **COMPLETE — VERIFIED — CLOSED.** Phase 3 deliverables (`PAY-05`, `PAY-09`, `PAY-10`, `PAY-12`, `PAY-13`, `PAY-16`, `PAY-17`) are closed and must not be reopened.
- **PAY-14 (Unified Financial Projection):** **OUT OF SCOPE.** Excluded from Phase 3 and must not be silently activated, nor may Shadow Mode restrictions on `PaymentBalanceShadow` / `OrderPaymentBalanceCalculator` be removed.
- **Partial Payments (`PAY-07`):** **OUT OF SCOPE.** Full-order payment collection (`FULL_ORDER_EGP_V1`) remains unchanged.
- **Live Mode (`PAY-17`):** **PROHIBITED.** All provider design and future verification remain strictly Test Mode (`sk_test_` / `rk_test_`, `livemode == false`).

---

## 1. Executive Architecture Decision

### 1.1 Architectural Thesis

**[PROPOSED ARCHITECTURE]** Gearix will implement `PAY-06` (Refund Foundation) as an **isolated, fail-closed, per-charge refund command and ledger subsystem** layered cleanly beside—not replacing—the existing Phase 1–3 checkout and payment collection pipeline.

Core architectural pillars:

1. **Per-Charge Capacity Anchor:** Every refund request targets a specific, verified, captured original `Charge` (`PaymentTransactions` row with `Type = 'Charge'`, `Status = 'Succeeded'`), resolved to an explicit Stripe Charge ID (`ch_...`) via provider retrieval without rewriting historical `PaymentIntent` (`pi_...`) references in `PaymentTransaction.ProviderTransactionReference`.
2. **Narrowly Scoped Refund-Capacity Projection (PAY-14 Separation):** Refund initiation and over-refund prevention are governed by a dedicated, immutable, pure `ChargeRefundCapacityCalculator` operating under SQL `Serializable` order-then-charge-then-request locks. It remains strictly isolated from `OrderSummaryResponse`, `PaymentRepository.GetHistoryAsync`, `PaymentBalanceShadow`, and `OrderPaymentBalanceCalculator`.
3. **Reservation-Before-Network Protocol:** No Stripe API call is ever executed inside a SQL transaction, and no Stripe API call is ever executed without first committing a durable `PaymentRefundRequests` reservation under `Orders -> OriginalCharge -> RefundRequests` `UPDLOCK, HOLDLOCK` locks.
4. **Evidence-Backed Ledger Finalization:** `PaymentTransactions` (`Type = 'Refund'`, `Status = 'Succeeded'`) is written **only** after retrieving and validating an actual succeeded Stripe `Refund` resource (or correlated signed webhook followed by authoritative resource verification), never on HTTP 2xx from `RefundService.CreateAsync` alone.
5. **Dedicated Financial Authorization & Append-Only Audit:** Refund operations require a newly introduced `FinancialRefund` policy backed by server-side Identity role/permission checks (`UserManager<ApplicationUser>`), never satisfied by `CatalogAdmin`, generic `Admin`, or customer auth. Every state transition writes an immutable `PaymentRefundTransitions` audit row.
6. **Phase 2 Worker Preservation:** Stripe refund webhooks (`refund.created`, `refund.updated`, `refund.failed`) enter through the existing `StripeWebhookController` and `PaymentWebhookEvents` durable inbox, are claimed and retried by the **unmodified** `PaymentWebhookRetryService`, and are dispatched inside `PaymentService.ProcessWebhookEventAsync` to an isolated `IRefundWebhookHandler`.

### 1.2 Critical Gate: PAY-14 Dependency Resolution

**[PROPOSED ARCHITECTURE] + [OWNER DECISION]**

| Evaluation Question | Architectural Determination |
|---|---|
| **Can PAY-06 execute safely without activating PAY-14?** | **YES — for per-charge refund eligibility, capacity reservation, concurrency locking, and ledger recording.** |
| **Why does a per-charge refund projection NOT constitute PAY-14 activation?** | `PAY-14` (`docs/PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md`, `OrderPaymentBalanceCalculator.cs`, `PaymentBalanceShadow.cs`) governs *order-level unified financial projections* across `OrderSummaryResponse`, `PaymentHistoryResponse`, `CanInitiatePayment`, `CanFulfill`, and removal of `Math.Max(0, total - paid)` clamping on order history. `PAY-06` refund execution does **not** read `OrderSummaryResponse`, `PaymentHistoryResponse`, or `OrderPaymentBalanceCalculator.Calculate(...)` to authorize a refund. Instead, it evaluates an isolated, per-charge projection (`ChargeRefundCapacityCalculator.Calculate(ChargeRefundSnapshot)`). |
| **Where does PAY-14 still intersect PAY-06?** | **Read-side consistency on refunded orders:** Today, `PaymentSettlementService.Decide` (`PaymentSettlementService.cs:24-25`) routes any order where `PaymentStateMachine.Reversed(order.PaymentStatus)` or `ledger.Any(t => t.Type == "Refund")` to `SettlementStatus = "RequiresReview"`, and `PaymentRepository.GetHistoryAsync` (`PaymentRepository.cs:143-146`) sums succeeded transactions and clamps `RemainingMinor` with `Math.Max(0, total - paid)`. `OrderCheckoutRepository.ToResponse` (`OrderCheckoutRepository.cs:228-231`) returns `null` for `ConfirmedPaidAmount` and `RemainingAmount` when `PaymentStatus` is `PartiallyRefunded` or `Refunded`. |
| **Required Owner Gate (`OD-01`)** | Owner must approve either: **(A)** keeping `OrderSummaryResponse` / `PaymentSettlementService` unchanged (returning `null` / `RequiresReview` for reversed orders until PAY-14 is separately authorized) while exposing authoritative refund balances via the dedicated admin refund endpoints; OR **(B)** authorizing a strictly bounded PAY-06 update to `PaymentSettlementService.Decide` solely for verified `PartiallyRefunded` / `Refunded` orders without activating `OrderPaymentBalanceCalculator` or removing Shadow Mode elsewhere. **Option (A) or a narrowly scoped `PaymentHistoryResponse` refund list without changing `OrderSummaryResponse` is recommended** until PAY-14 is explicitly authorized. |

No refund execution capability may be enabled in configuration until `OD-01` and all `[BLOCKER]` gates in Section 19 are explicitly approved.

---

## 2. Current-State Evidence and Gaps

### 2.1 Verified Current-Source Facts

All line references below were directly inspected in the current workspace checkout (`main` @ `01f33ad9d231e2e7112b3354686a144669b95e03`):

| Area | Verified Source Evidence | Current Behavior & Limitation |
|---|---|---|
| **Domain: Order** | `Shopify.Domain/Entities/Order.cs:9-65` | `Order` has `Id` (`int`), `UserId` (`string`), `Status` (`PendingPayment`, `Confirmed`, `Processing`, `Shipped`, `Delivered`, `Cancelled`, `Expired`), `TotalAmount` (`decimal(18,2)`), `CurrencyCode`, `PaymentStatus` (`Unpaid`, `PartiallyPaid`, `Paid`, `PartiallyRefunded`, `Refunded`, `RequiresReview`), `RowVersion`. |
| **Domain: Money** | `Shopify.Domain/Entities/Money.cs:4-42` | `MaximumEgpPaymentMinorUnits = 99_999_999`. `ToMinorUnits(decimal, int)` uses `checked` decimal scaling to `long`. `ToPaymentMinorUnits` enforces `EGP` and `1..99_999_999` minor units. |
| **Domain: PaymentAttempt** | `Shopify.Domain/Entities/PaymentAttempt.cs:3-63` | Defines `PaymentTransactionTypes` (`Charge`, `Refund`) and `PaymentTransactionStatuses` (`Succeeded`, `Failed`). No `Pending` or `Unknown` status exists for `PaymentTransaction`. |
| **Domain: PaymentTransaction** | `Shopify.Domain/Entities/PaymentTransaction.cs:3-23` | Has `Id` (`Guid`), `OrderId` (`int`), `PaymentAttemptId` (`Guid`), `Provider`, `ProviderTransactionReference`, `Type`, `Status`, `AmountMinor` (`long`), `CurrencyCode`, `ProviderTransactionAtUtc`, `ProviderCreatedAtUtc?`, `ProviderCollectedAtUtc?`, `VerifiedAtUtc`, `RelatedTransactionId?`. **Has no `RowVersion` and no typed Charge ID column.** |
| **Legacy Charge Reference** | `PaymentRepository.cs:344`; `PaymentSettlementService.cs:36-37`; `StripePaymentGateway.cs:145` | Successful `Charge` rows persist `pi.PaymentIntentReference` (`pi_...`) in `PaymentTransaction.ProviderTransactionReference`. `PaymentSettlementService.Decide` explicitly requires `a.ProviderPaymentIntentReference == t.ProviderTransactionReference`. |
| **EF Core Schema & Constraints** | `AppDbContext.cs:87-156`; `20261204222301_AddSecurePaymentFoundation.cs:14-205` | `PaymentAttempts` has alternate key `AK_PaymentAttempts_Id_OrderId` (`Id, OrderId`). `PaymentTransactions` has composite FK `(PaymentAttemptId, OrderId)` to `PaymentAttempts(Id, OrderId)` (`Restrict`), unique `(Provider, ProviderTransactionReference)`, nullable self-FK `RelatedTransactionId` (`Restrict`), and CHECK constraints for `AmountMinor` (`1..99999999`), 3-char uppercase `CurrencyCode`, `Type IN ('Charge','Refund')`, `Status IN ('Succeeded','Failed')`. **Self-FK does NOT enforce `RelatedTransaction.Type = 'Charge'`, `Status = 'Succeeded'`, or same `OrderId`/`Provider`/`CurrencyCode`.** |
| **Balance Calculator (Shadow)** | `OrderPaymentBalanceCalculator.cs:29-198`; `PaymentBalanceShadow.cs:13-135` | Pure calculator handles linked `Refund` entries and quarantines unlinked/excess refunds (`OrderPaymentBalanceCalculator.cs:142-156`). However, `PaymentBalanceShadow` is diagnostic-only (`PaymentBalanceShadow.cs:12`) and returns nothing to callers. |
| **Settlement & History** | `PaymentSettlementService.cs:15,24-25`; `PaymentRepository.cs:111-150` | `PaymentSettlementService` is full-payment-only and sends any `Reversed(order.PaymentStatus)` or `Type == "Refund"` to `RequiresReview`. `GetHistoryAsync` clamps `RemainingMinor` with `Math.Max(0, total - paid)`. |
| **Payment State Machine** | `PaymentStateMachine.cs:23-31` | `Reversed(payment)` checks `Refunded` / `PartiallyRefunded`; `AfterCollection` preserves `Reversed(payment)` so stale checkout observations never overwrite a refund status. |
| **Webhook Inbox & Worker** | `PaymentsController.cs:70-111`; `PaymentService.cs:79-211`; `PaymentWebhookRetryService.cs:9-136`; `PaymentRepository.cs:401-548` | `StripeWebhookController` reads raw UTF-8 body (`<= 131072` bytes). `StripePaymentGateway.VerifyWebhook` checks `whsec_`, `EventUtility.ConstructEvent(..., throwOnApiVersionMismatch: true)`, and rejects non-empty `ev.Context` (`StripePaymentGateway.cs:24-29`), plus `PaymentService.ProcessWebhookAsync` rejects `IsLiveMode` and `Account is not null` (`PaymentService.cs:86-88`). Event allowlist accepts only 5 `checkout.session.*` / `payment_intent.*` events (`PaymentService.cs:89-90`). `PaymentWebhookRetryService` claims due rows using `UPDLOCK, READPAST, ROWLOCK` and lease `NextAttemptAtUtc` (`PaymentRepository.cs:410-431`) and delegates to `IPaymentService.ProcessWebhookEventAsync`. |
| **Authorization** | `Program.cs:112-115`; `CatalogAdminAuthorization.cs:8-28`; `AuthController.cs:199-228` | Only `CatalogAdmin` policy exists, requiring `Admin` Identity role via `UserManager.IsInRoleAsync`. JWTs generated by `CreateGearixToken` contain only `NameIdentifier`, `Name`, `Email`, `Jti` (no role/permission claims). |
| **Stripe SDK** | `Shopify.Infrastructure.csproj:26`; `Stripe.net.xml` (`53.2.0`) | Installed package is `Stripe.net` **53.2.0**. Verified XML members include `RefundService` (`CreateAsync`, `GetAsync`, `ListAsync`, `ListAutoPagingAsync`), `RefundCreateOptions` (`Amount`, `Charge`, `PaymentIntent`, `Currency`, `Metadata`, `Reason`, `Origin`), `RefundListOptions` (`Charge`, `PaymentIntent`, `Created`), `Refund` (`Id`, `Amount`, `ChargeId`, `PaymentIntentId`, `Currency`, `Status`, `Reason`, `FailureReason`, `PendingReason`, `Created`, `Metadata`), `PaymentIntent` (`LatestChargeId`, `LatestCharge`), `ChargeService` (`GetAsync`, `ListAsync`), and `Charge` (`Id`, `Amount`, `AmountCaptured`, `AmountRefunded`, `Captured`, `Paid`, `Refunded`, `Currency`, `Livemode`, `PaymentIntentId`, `Status`, `Created`, `Metadata`). |
| **Flutter Client** | `lib/app.dart`; `lib/models/order_summary.dart`; `lib/models/settlement_decision.dart`; `lib/screens/orders/order_details_screen.dart` | Customer storefront only; zero admin routes, zero role checks, zero refund UI. `OrderSummary` parses `OrderPayment.partiallyRefunded` and `OrderPayment.refunded`, but `_money` rejects negative numbers (`order_summary.dart:42-45`). `SettlementDecision.validateConsistency()` (`settlement_decision.dart:71-109`) only permits 11 non-refunded statuses (`Paid`, `RequiresReview`, etc.). |

### 2.2 Reconciled Gaps vs Remediation Plan & Pre-Implementation Audit

- **Original Remediation Plan (`docs/PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md` §4 `PAY-06`, §6.6, §8, §11 M3, §14 `U4`/`I6`/`C6`):** Accurately identified missing refund workflow, missing dedicated financial role, missing M3 `PaymentRefundRequests` schema, missing refund webhook allowlist, and missing concurrency/provider validation.
- **Pre-Implementation Audit (`docs/PHASE_4_REFUND_FOUNDATION_PRE_IMPLEMENTATION_AUDIT.md`):** Confirmed `PAY-06` remains unimplemented after Phase 3 closure, identified that `ProviderTransactionReference` stores `pi_...` (not `ch_...`), identified `PAY-14` as out of scope, and documented the missing capabilities.
- **Key Reconciliation Note:** Both earlier documents referenced `PaymentRefundRequests` (M3) as a single table candidate. Upon deeper architectural analysis (Sections 4, 8, 9), **three** additive database components are required for complete financial safety and auditability:
  1. `PaymentRefundRequests` (with durable reservation semantics and immutable original-charge evidence snapshot),
  2. `PaymentRefundTransitions` (append-only immutable audit trail), and
  3. `ExternalProviderRefunds` (or an explicit `ProviderRefundRecords` reconciliation table) + additive nullable `PaymentTransaction.ProviderChargeReference` so external Stripe Dashboard refunds can be persisted, deduplicated, reconciled, and subtracted from `AvailableRefundMinor` without fabricating fake Gearix `RefundRequest` rows!

### 2.3 Inferred Risks & Unverified External Dependencies

- **[INFERRED RISK]** If an administrator initiates a refund in Gearix while another administrator simultaneously initiates a refund in the Stripe Dashboard, SQL Server locks only serialize Gearix requests; Stripe remains the final arbiter, and Gearix must run a pre-reservation provider refund listing (`RefundService.ListAutoPagingAsync`) and handle Stripe `charge_already_refunded` / insufficient-balance errors without losing local reservation tracking until reconciled.
- **[INFERRED RISK]** SQL Server default case-insensitive collations (`SQL_Latin1_General_CP1_CI_AS`) compare string references case-insensitively (`PaymentRepository.cs:131`). Exact ordinal comparison must be enforced in C# after loading candidates, and `ProviderRefundReference` / `ProviderChargeReference` uniqueness/matching must never rely solely on case-insensitive equality for correctness.
- **[UNVERIFIED EXTERNAL]** Deployed database schema (`__EFMigrationsHistory`), SQL Server collation, actual Stripe Test Mode account ID, restricted key permissions (`rak` / `rk_test_` scopes for `Charges:Read`, `PaymentIntents:Read`, `Refunds:Write/Read`), and whether Stripe Dashboard webhook endpoint is subscribed to `refund.created`, `refund.updated`, `refund.failed` are **not verified** in this planning session.

---

## 3. Target Architecture Diagram

### 3.1 System Context & Boundary Flow

```mermaid
flowchart TD
    Admin["Authenticated Refund Admin<br/>(Policy: FinancialRefund)"] -->|POST /api/admin/orders/:orderId/refunds<br/>Idempotency-Key + Reason| RC["RefundsController<br/>(Shopify.Api)"]
    RC --> RS["RefundService<br/>(Shopify.Application)"]

    subgraph OutsideSQL["Outside SQL Locks (Network I/O)"]
        RS -->|1. Resolve PI -> Charge + List Refunds| SG["StripeRefundGateway<br/>(Stripe.net 53.2.0)"]
        SG -->|GET PaymentIntent / List Charges / List Refunds| ST["Stripe Test Mode API"]
        RS -->|3. Create Refund with ProviderIdempotencyKey| SG
        RS -->|4. Retrieve & Verify Refund Object| SG
    end

    subgraph ShortSQL["Short Serializable SQL Transactions (Lock Order: Order -> Charge -> RefundRequests)"]
        RS -->|2. Lock, Check Capacity, Persist Reserved + Audit| RR["RefundRepository<br/>(Shopify.Infrastructure)"]
        RS -->|5. Lock, Compare RowVersion, Finalize Succeeded/Failed/NeedsReview| RR
        RR --> DB[("SQL Server<br/>Orders, PaymentTransactions,<br/>PaymentRefundRequests,<br/>PaymentRefundTransitions,<br/>ExternalProviderRefunds")]
    end

    ST -->|Signed Webhook: refund.created / refund.updated / refund.failed| WH["StripeWebhookController<br/>(Raw Body + HMAC + Test Mode Check)"]
    WH -->|Persist Event| Inbox[("PaymentWebhookEvents<br/>Durable Inbox")]
    Worker["PaymentWebhookRetryService<br/>(PHASE 2 LOCKED - UNMODIFIED)"] -->|Claim Lease| Inbox
    Worker -->|Call IPaymentService| PS["PaymentService.ProcessWebhookEventAsync"]
    PS -->|Route refund.* events| RWH["RefundService.ProcessRefundWebhookEventAsync"]
    RWH -->|Retrieve Current Refund from Stripe| SG
    RWH -->|Finalize Under Lock + Lease Fencing| RR
```

### 3.2 Reservation-Before-Network Sequence

```mermaid
sequenceDiagram
    autonumber
    actor Admin as Refund Admin (FinancialRefund)
    participant API as RefundsController
    participant App as RefundService
    participant Repo as RefundRepository (SQL Serializable)
    participant Stripe as StripeRefundGateway (HTTP)

    Admin->>API: POST /api/admin/orders/{orderId}/refunds (Idempotency-Key)
    API->>App: InitiateRefundAsync(actorId, orderId, command)
    App->>Repo: LoadChargeAndExistingStateReadOnlyAsync(orderId, originalTxId)
    Note over App,Stripe: Phase A: Provider Evidence & External Refund Discovery (NO SQL LOCKS)
    App->>Stripe: ResolveCapturedChargeAsync(piRef) + ListRefundsForChargeAsync(chargeId)
    Stripe-->>App: VerifiedChargeEvidence + ProviderRefunds[]

    Note over App,Repo: Phase B: Atomic Reservation Transaction (NO NETWORK I/O)
    App->>Repo: ReserveRefundAsync(orderId, originalTxId, evidence, externalRefunds, actor, keyHash, fingerprint)
    Repo->>Repo: LOCK Orders -> PaymentTransactions(Charge) -> PaymentRefundRequests/ExternalProviderRefunds
    Repo->>Repo: Upsert newly discovered ExternalProviderRefunds; Recompute AvailableRefundMinor
    Repo->>Repo: Check idempotency key/fingerprint; Insert Request(Status=Reserved) + Transition(Requested->Reserved)
    Repo-->>App: Reserved RefundRequest + RowVersion + ProviderIdempotencyKey

    Note over App,Stripe: Phase C: Transition to Dispatching & Call Provider
    App->>Repo: MarkDispatchingAsync(refundRequestId, expectedRowVersion)
    App->>Stripe: CreateRefundAsync(chargeId, amountMinor, currency, metadata, ProviderIdempotencyKey)
    alt Timeout / Ambiguous Network / 5xx
        App->>Repo: MarkUnknownAsync(refundRequestId, expectedRowVersion, safeCategory)
        App-->>API: 202 Accepted / 504 GatewayTimeout (Reservation RETAINED)
    else Provider Returned Refund Object
        App->>Stripe: GetRefundAsync(refund.Id) (Authoritative Re-Fetch)
        Stripe-->>App: VerifiedGatewayRefund
        App->>Repo: ApplyVerifiedRefundStateAsync(refundRequestId, expectedRowVersion, verifiedRefund)
        Repo-->>App: Updated RefundRequest (Pending / Succeeded / Failed / NeedsReview)
        App-->>API: 200 OK / 201 Created / 202 Accepted (Safe DTO)
    end
```

---

## 4. Complete Domain Model and Data Dictionary

### 4.1 Original Charge Identity & Provider Evidence Contract

#### Evaluation: Typed Column vs Separate Evidence Record vs Both

1. **[VERIFIED SOURCE]** Today, `PaymentTransaction.ProviderTransactionReference` for `Type = 'Charge'` stores the Stripe `PaymentIntent` ID (`pi_...`), enforced by `PaymentRepository.cs:344` and asserted by `PaymentSettlementService.cs:36-37` (`a.ProviderPaymentIntentReference == t.ProviderTransactionReference`).
2. **Prohibition:** Historical `PaymentTransaction.ProviderTransactionReference` values **must never be rewritten or reinterpreted** as Stripe Charge IDs.
3. **Evaluation of Options:**
   - *Option 1 (Separate typed nullable column on `PaymentTransaction` only):* Adding `ProviderChargeReference` (`nvarchar(128) NULL`) to `PaymentTransactions` is clean and queryable, but a single string column alone does not preserve the multi-field evidence snapshot (`CapturedAmountMinor`, `AmountReceivedMinor`, `ChargeStatus`, `PaymentIntentId`, `EnvironmentMode`, `DirectAccountValidated`, `EvidenceVerifiedAtUtc`) proved at the moment of refund eligibility evaluation.
   - *Option 2 (Immutable evidence snapshot on `PaymentRefundRequests` only):* Preserves the snapshot per refund request, but if two partial refunds occur against the same Charge, or if an external-refund sync runs, SQL cannot enforce a unique index on `ProviderChargeReference` on `PaymentTransactions` or query `PaymentTransactions` directly by `ch_...`.
   - **Recommended Design (Both, Additive & Backward Compatible):**
     1. Add nullable `PaymentTransaction.ProviderChargeReference` (`nvarchar(128) NULL`, filtered unique index on `(Provider, ProviderChargeReference) WHERE [ProviderChargeReference] IS NOT NULL`) to `PaymentTransactions`. Populated **only** when a Charge ID (`ch_...`) is resolved and validated from Stripe (either on future settlements or lazily/verified during first refund evidence resolution under lock, using compare-and-set so once set it is immutable and conflicts move to `NeedsReview`). Existing rows remain `NULL` with zero backfill required.
     2. Persist the full **Immutable Provider-Evidence Snapshot** directly on `PaymentRefundRequests` (`VerifiedPaymentIntentReference`, `VerifiedChargeReference`, `VerifiedCapturedAmountMinor`, `VerifiedChargeCurrencyCode`, `ProviderEvidenceVerifiedAtUtc`) at reservation time so every refund request carries self-contained forensic proof of the Charge evidence that authorized it.

#### Step-by-Step Original Charge Resolution & Validation Algorithm

Given a local `PaymentTransaction` (`originalTx`) and its parent `Order` and `PaymentAttempt`:

1. **Local Pre-Checks (Under Read, Re-Checked Under Lock):**
   - `originalTx.Type == "Charge"`, `originalTx.Status == "Succeeded"`.
   - `originalTx.Provider == "Stripe"`, `originalTx.OrderId == order.Id`, `originalTx.PaymentAttemptId == attempt.Id`.
   - `originalTx.CurrencyCode == "EGP"`, `originalTx.CurrencyCode == order.CurrencyCode`.
   - `originalTx.AmountMinor > 0 && originalTx.AmountMinor <= Money.MaximumEgpPaymentMinorUnits`.
   - `StripePaymentReferenceValidator.Reference(originalTx.ProviderTransactionReference, "pi_")` is `true` and matches `attempt.ProviderPaymentIntentReference`.
   - `order.PaymentStatus` is in `{ Paid, PartiallyRefunded, Refunded }` (if `RequiresReview`, fail closed).
2. **Retrieve PaymentIntent (`PaymentIntentService.GetAsync` with `Expand = ["latest_charge"]`):**
   - Validate `!pi.Livemode`.
   - Validate `pi.Id == originalTx.ProviderTransactionReference`.
   - Validate `pi.Status == "succeeded"`.
   - Validate `pi.Currency` (uppercased) == `originalTx.CurrencyCode` (`"EGP"`).
   - Validate `pi.Amount == originalTx.AmountMinor` and `pi.AmountReceived == originalTx.AmountMinor` and `pi.AmountCapturable == 0`.
   - Validate `pi.Metadata`: if `gearix_order_id` or `gearix_payment_attempt_id` is present, it **must** equal `order.Id` and `attempt.Id` (reject mismatch -> `NeedsReview`).
3. **List All Charges on the PaymentIntent (`ChargeService.ListAsync(new ChargeListOptions { PaymentIntent = pi.Id, Limit = 10 })`):**
   - **Why list instead of trusting `LatestChargeId` alone?** A PaymentIntent can have prior failed/uncaptured charges or, in anomalous cases, multiple succeeded charges. Listing charges proves uniqueness!
   - Require `charges.HasMore == false` and **exactly 1** charge with `Status == "succeeded"` (and zero other captured/paid charges). If >1 succeeded/captured charge exists or 0 succeeded charges exist -> **Fail Closed (`ChargeEvidenceAmbiguous` / `NeedsReview`)**.
   - If `pi.LatestChargeId` is populated, assert `pi.LatestChargeId == resolvedCharge.Id`.
4. **Validate Resolved `Charge` (`ch_...`):**
   - `StripePaymentReferenceValidator.Reference(charge.Id, "ch_")` (reject `py_...` or unexpected format unless explicitly allowed by future policy).
   - `!charge.Livemode` (Test Mode only).
   - `charge.PaymentIntentId == pi.Id`.
   - `charge.Paid == true` and `charge.Captured == true` and `charge.Status == "succeeded"`.
   - `charge.Disputed == false` (disputed/chargeback charges must fail closed into manual financial review — see `OD-04` / Section 14).
   - `charge.Currency.ToUpperInvariant() == originalTx.CurrencyCode`.
   - `charge.Amount == originalTx.AmountMinor` and `charge.AmountCaptured == originalTx.AmountMinor`.
   - `charge.AmountRefunded >= 0 && charge.AmountRefunded <= charge.AmountCaptured`.
   - If `originalTx.ProviderChargeReference != null`, it **must** equal `charge.Id` (ordinal). Any disagreement -> `NeedsReview` immediately without creating a refund reservation.
5. **Direct Account Context Validation:**
   - Verify the gateway operates with the direct-account Stripe client (`StripeClient` with no `StripeAccount` / Connect header).
   - Reject any `Event.Account` / `Event.Context` on webhooks (`StripePaymentGateway.cs:29`, `PaymentService.cs:87`).
   - Reject `charge.OnBehalfOfId != null` or `charge.TransferData != null` or `pi.OnBehalfOfId != null` or `pi.TransferData != null` (Connect/destination artifacts not permitted in Gearix direct-account model).
   - Require `Stripe:ExpectedAccountId` configuration validation at startup/preflight once `OD-07` is resolved (or fail closed before enabling `Refunds:Enabled = true`).
6. **Persist Verified Charge Reference (Idempotently Under Lock):**
   - When `originalTx.ProviderChargeReference` is `NULL`, persist `charge.Id` onto `PaymentTransaction.ProviderChargeReference` inside the `Serializable` reservation transaction under the Charge lock, after verifying no other `PaymentTransaction` owns that `charge.Id`.

### 4.2 Domain Entities & Value Objects

#### 1. `RefundRequest` (Table: `PaymentRefundRequests`)

Represents an authorized administrative intent and durable capacity reservation to refund a specific verified captured Charge.

| Property | CLR Type | Mutability | Responsibility / Invariant |
|---|---|---|---|
| `Id` | `Guid` | Immutable (PK) | Internal opaque refund request ID (also sent in Stripe `Metadata["gearix_refund_request_id"]`). |
| `OrderId` | `int` | Immutable (FK) | Order ID; must equal `OriginalTransaction.OrderId` (enforced by composite FK). |
| `PaymentAttemptId` | `Guid` | Immutable (FK) | Attempt ID; must equal `OriginalTransaction.PaymentAttemptId` (enforced by composite FK). |
| `OriginalTransactionId` | `Guid` | Immutable (FK) | Target successful Charge row in `PaymentTransactions`. |
| `Provider` | `string` | Immutable | `"Stripe"`; must equal `OriginalTransaction.Provider` (composite FK). |
| `AmountMinor` | `long` | Immutable | Checked positive minor units (`1..99_999_999`), `<= OriginalCapturedMinor`. |
| `CurrencyCode` | `string` | Immutable | `"EGP"`; must equal `OriginalTransaction.CurrencyCode` (composite FK). |
| `Status` | `string` | Controlled State Machine | One of: `Requested`, `Reserved`, `Dispatching`, `Pending`, `Unknown`, `Succeeded`, `Failed`, `Canceled`, `NeedsReview`. |
| `SafeDiagnosticCode` | `string?` | Controlled | Bounded low-cardinality diagnostic category (never raw provider error message or PII). |
| `RequestedByUserId` | `string` | Immutable (FK) | Authenticated admin `ApplicationUser.Id` from JWT `NameIdentifier` + DB check. |
| `ApprovedByUserId` | `string?` | Set-once on approval | Reserved for second-person approval if enabled by `OD-03`. Null when single-approver applies. |
| `ReasonCategory` | `string` | Immutable | Controlled normalized taxonomy code (e.g., `CustomerCancellation`, `DamagedOrDefective`, `OutOfStockFulfillment`, `DuplicateOrOvercharge`, `GoodwillOrOther`). |
| `ReasonDetail` | `string` | Immutable | Trimmed, whitespace-normalized non-empty administrative explanation (10–500 chars; PII-discouraged). |
| `ClientIdempotencyKeyHash` | `string` | Immutable | SHA-256 hex of `"{OriginalTransactionId}\n{NormalizedClientIdempotencyKey}"` (or scoped with requester — see Section 8/12). |
| `RequestFingerprint` | `string` | Immutable | SHA-256 hex of canonical `{OriginalTransactionId, OrderId, AmountMinor, CurrencyCode, ReasonCategory, NormalizedReasonDetail}`. |
| `ProviderIdempotencyKey` | `string` | Immutable | `"gearix-refund-" + Id.ToString("N")` — never regenerated on timeout or retry. |
| `DispatchDeadlineUtc` | `datetime2` / `DateTime` | Immutable | Hard dispatch cutoff (`CreatedAtUtc + DispatchWindow`, strictly `<< 24h`, e.g., `+15 minutes`). After this deadline, `Reserved -> Dispatching` is prohibited to protect against Stripe idempotency-key eviction. |
| `VerifiedPaymentIntentReference` | `string` | Immutable | `pi_...` verified from provider and `OriginalTransaction` at reservation time. |
| `VerifiedChargeReference` | `string` | Immutable | `ch_...` resolved and verified from provider at reservation time. |
| `VerifiedCapturedAmountMinor` | `long` | Immutable | `charge.AmountCaptured` verified at reservation time. |
| `ProviderRefundReference` | `string?` | Set-once (immutable once set) | `re_...` returned/verified from Stripe. Conflict if a different `re_...` is observed. |
| `ResultTransactionId` | `Guid?` | Set-once (FK, unique filtered) | Points to the single `PaymentTransactions` (`Type='Refund'`, `Status='Succeeded'`) row created atomically on `Succeeded`. |
| `CreatedAtUtc` | `DateTime` | Immutable | UTC timestamp when request was registered. |
| `UpdatedAtUtc` | `DateTime` | Controlled | UTC timestamp of last state mutation. |
| `LastCheckedAtUtc` | `DateTime?` | Controlled | UTC timestamp of last provider `RefundService.GetAsync` / `ListAsync` check. |
| `NextCheckAtUtc` | `DateTime?` | Controlled | Scheduled time for background reconciliation when in `Dispatching`/`Pending`/`Unknown`; `NULL` for terminal or `NeedsReview`. |
| `CheckAttempts` | `int` | Controlled | Monotonic reconciliation probe counter (never releases `Unknown` on limit — escalates to `NeedsReview` while retaining reservation!). |
| `ResolvedAtUtc` | `DateTime?` | Set-once | UTC timestamp when terminal state (`Succeeded`/`Failed`/`Canceled`) or manual resolution occurred. |
| `RowVersion` | `byte[]` | SQL-managed | Optimistic concurrency token (`rowversion`) checked on every non-idempotent update. |

#### 2. `RefundReservation` vs Unified `RefundRequest` Evaluation

**[PROPOSED ARCHITECTURE]** Should `RefundReservation` be a separate table from `PaymentRefundRequests`?

- **Analysis:** In Gearix, every `RefundRequest` targets **exactly one** `OriginalTransactionId` (Charge) for **exactly one** immutable `AmountMinor`. There is a strict 1:1 relationship between a Gearix-initiated refund request and its capacity reservation on that Charge. Splitting `PaymentRefundRequests` and `PaymentRefundReservations` into two 1:1 tables would introduce an unnecessary join and extra split-state invariants (`Request.Status` vs `Reservation.Status` getting out of sync) without supporting multi-charge split refunds.
- **Decision:** Keep the active Gearix reservation state **embedded and atomic inside `PaymentRefundRequests`** (where `Status IN ('Requested','Reserved','Dispatching','Pending','Unknown','NeedsReview')` holds capacity, `Status = 'Succeeded'` transitions capacity from reserved to `PaymentTransactions`, and `Status IN ('Failed','Canceled')` releases capacity), **AND** introduce two dedicated companion tables:
  1. `PaymentRefundTransitions` (append-only immutable audit trail of every state transition and manual review action), and
  2. `ExternalProviderRefunds` (durable immutable/reconcilable record of refunds discovered at Stripe that do **not** correspond to any Gearix `RefundRequest`—e.g. Stripe Dashboard refunds).
- To preserve clean domain separation in C#, `RefundReservation` is modeled as a **domain projection/value object** (`RefundReservationAllocation`) derived from `PaymentRefundRequests` (`Status` + `AmountMinor` + `OriginalTransactionId`), while `ChargeRefundCapacityCalculator` consumes `(OriginalCharge, LedgerRefunds, ActiveRequests, ExternalRefunds)` as separate immutable inputs.

#### 3. `RefundTransition` (Table: `PaymentRefundTransitions` — Append-Only Audit Ledger)

| Property | CLR Type | Mutability | Responsibility / Invariant |
|---|---|---|---|
| `Id` | `Guid` | Immutable (PK) | Unique transition ID. |
| `RefundRequestId` | `Guid` | Immutable (FK) | FK to `PaymentRefundRequests.Id` (`Restrict`). |
| `SequenceNumber` | `int` | Immutable | Monotonic per-request sequence (1, 2, 3...) enforced by unique `(RefundRequestId, SequenceNumber)`. |
| `FromStatus` | `string?` | Immutable | Prior status (`NULL` on initial creation). |
| `ToStatus` | `string` | Immutable | New status. |
| `ActorType` | `string` | Immutable | `AdminUser` \| `WebhookWorker` \| `ReconciliationWorker` \| `System`. |
| `ActorUserId` | `string?` | Immutable | Authenticated `ApplicationUser.Id` when `ActorType == 'AdminUser'`; `NULL` for system/worker processes. |
| `TriggerSource` | `string` | Immutable | `ApiCreate` \| `ProviderCreateResponse` \| `ProviderPoll` \| `WebhookEvent` \| `ManualResolution` \| `RecoveryTimeout`. |
| `SafeReasonCode` | `string` | Immutable | Bounded safe diagnostic/reason code (e.g., `ReservationCommitted`, `ProviderPending`, `VerifiedSuccess`, `ExternalConflict`). |
| `CorrelationId` | `string` | Immutable | `Activity.TraceId` / `HttpContext.TraceIdentifier` or `WebhookEventId` (no secrets/PII). |
| `ProviderRefundReference` | `string?` | Immutable | `re_...` observed at transition time, if known. |
| `CreatedAtUtc` | `DateTime` | Immutable | UTC timestamp of transition. |

*Invariant:* Application code only `INSERT`s into `PaymentRefundTransitions` (never `UPDATE` or `DELETE`), and always inside the same SQL transaction that mutates `PaymentRefundRequests.Status`.

#### 4. `ExternalProviderRefund` (Table: `ExternalProviderRefunds`)

Represents a refund observed on Stripe (`RefundService.ListAsync`) that does **not** match any Gearix `PaymentRefundRequests.ProviderRefundReference` or `ProviderIdempotencyKey` / `gearix_refund_request_id` metadata.

| Property | CLR Type | Responsibility / Invariant |
|---|---|---|
| `Id` | `Guid` | PK. |
| `OriginalTransactionId` | `Guid` | FK to `PaymentTransactions.Id` (the original Charge). |
| `OrderId` | `int` | Stable 5-column composite FK `(OriginalTransactionId, OrderId, PaymentAttemptId, Provider, CurrencyCode)`. |
| `PaymentAttemptId` | `Guid` | Stable 5-column composite FK. |
| `Provider` | `string` | `"Stripe"` (stable 5-column composite FK). |
| `ProviderChargeReference` | `string` | Verified `ch_...`. |
| `ProviderRefundReference` | `string` | Unique `re_...` (unique on `(Provider, ProviderRefundReference)`). |
| `AmountMinor` | `long` | Positive minor units (`1..99_999_999`). |
| `CurrencyCode` | `string` | `"EGP"`. |
| `ProviderStatus` | `string` | Observed Stripe refund status (`pending`, `requires_action`, `succeeded`, `failed`, `canceled`). |
| `CountsAgainstCapacity` | `bool` | `true` for `succeeded`, `pending`, `requires_action` (or any non-definitively-failed status); `false` only if definitively `failed`/`canceled`. |
| `ReconciliationStatus` | `string` | `NeedsReview` (default on discovery) \| `Acknowledged` \| `LedgerRecorded` \| `TerminalReleased`. |
| `LinkedTransactionId` | `Guid?` | Optional FK to `PaymentTransactions.Id` if owner policy (`OD-04`) allows recording an external-refund ledger entry after review. |
| `DiscoveredAtUtc` / `UpdatedAtUtc` | `DateTime` | UTC timestamps. |
| `RowVersion` | `byte[]` | SQL concurrency token. |

#### 5. `PaymentTransaction` (Successful Refund Ledger Entry)

- Uses existing `PaymentTransactions` table (`AppDbContext.cs:117-139`):
  - `Id`: new `Guid`.
  - `OrderId`: equals original Charge `OrderId`.
  - `PaymentAttemptId`: equals original Charge `PaymentAttemptId`.
  - `Provider`: `"Stripe"`.
  - `ProviderTransactionReference`: **Stripe Refund ID (`re_...`)** — unique across `(Provider, ProviderTransactionReference)`.
  - `ProviderChargeReference` (new nullable column): verified **`ch_...`** of the original Charge.
  - `Type`: `"Refund"`.
  - `Status`: `"Succeeded"`.
  - `AmountMinor`: verified Stripe `refund.Amount` (equals `RefundRequest.AmountMinor`).
  - `CurrencyCode`: `"EGP"` (equals original Charge `CurrencyCode`).
  - `ProviderTransactionAtUtc`: `refund.Created` (UTC).
  - `ProviderCreatedAtUtc`: `refund.Created` (UTC).
  - `ProviderCollectedAtUtc`: `NULL` (or verified settlement time only if Stripe provides explicit settlement timestamp; never fabricated — consistent with PAY-16).
  - `VerifiedAtUtc`: current UTC time of local verification.
  - `RelatedTransactionId`: **MUST equal `RefundRequest.OriginalTransactionId`** (non-null for all `Type = 'Refund'` rows).

**Ledger Purity Invariant:** `PaymentTransactions` **never** receives a row on `Requested`, `Reserved`, `Dispatching`, `Pending`, `Unknown`, or `NeedsReview`. A `Refund` ledger row is written **exclusively** when `RefundRequest` transitions to `Succeeded` with verified Stripe Refund evidence (`refund.Status == "succeeded"`).

---

## 5. Refund State Machine and Transition Matrix

### 5.1 Lifecycle Diagram

```mermaid
stateDiagram-v2
    [*] --> Requested: Admin submits validated command
    Requested --> Reserved: Serializable lock + capacity check + DB commit
    Reserved --> Dispatching: Compare-and-set before Stripe CreateAsync
    Dispatching --> Pending: Stripe returns status=pending / requires_action
    Dispatching --> Unknown: Timeout / 5xx / network error / ambiguous response
    Dispatching --> Succeeded: Stripe Create + GetAsync verify status=succeeded
    Dispatching --> Failed: Stripe Create returns definitive refusal OR GetAsync proves status=failed
    Dispatching --> Canceled: Stripe GetAsync proves status=canceled
    Dispatching --> NeedsReview: Evidence/reference/currency/account conflict

    Pending --> Succeeded: Retrieved Refund status=succeeded + all fields verified
    Pending --> Failed: Retrieved Refund status=failed (definitive)
    Pending --> Canceled: Retrieved Refund status=canceled (definitive)
    Pending --> NeedsReview: Conflict, unexpected status, or check-limit escalation

    Unknown --> Pending: Recovery GetAsync/ListAsync finds re_... with pending/requires_action
    Unknown --> Succeeded: Recovery GetAsync/ListAsync finds re_... with status=succeeded
    Unknown --> Failed: Recovery proves definitive failure OR no refund exists after safe proof
    Unknown --> Canceled: Recovery GetAsync/ListAsync finds re_... with status=canceled
    Unknown --> NeedsReview: Conflicting evidence, or max probe limit reached (RESERVATION RETAINED)

    NeedsReview --> Succeeded: Authorized human review + verified Stripe evidence
    NeedsReview --> Failed: Authorized human review + definitive Stripe failure/absence proof
    NeedsReview --> Canceled: Authorized human review + definitive Stripe cancellation proof
```

### 5.2 Complete Permitted Transition Matrix

| From | To | Trigger / Source | Required Evidence | Capacity Reservation |
|---|---|---|---|---|
| `(none)` | `Requested` | API `POST` validation (in-memory transient pre-commit step) | Authenticated `FinancialRefund` actor, non-empty reason, valid idempotency key & amount `> 0`. | N/A (atomic with `Reserved`) |
| `Requested` / `(none)` | `Reserved` | `RefundRepository.ReserveRefundAsync` inside `Serializable` tx | Valid Order + Charge lock, `VerifiedChargeEvidence`, `AvailableRefundMinor >= AmountMinor`, unique idempotency key. | **HELD** (`+AmountMinor`) |
| `Reserved` | `Dispatching` | `RefundRepository.MarkDispatchingAsync` (RowVersion CAS) | Request is in `Reserved`, `ProviderRefundReference == null`, **and `nowUtc <= DispatchDeadlineUtc`**. | **HELD** |
| `Reserved` | `NeedsReview` | `DispatchDeadlineUtc` elapsed before dispatch (`DispatchWindowExpired`) | Request remained in `Reserved` past `DispatchDeadlineUtc`; never blindly dispatched after idempotency retention horizon. | **HELD** |
| `Dispatching` | `Pending` | `CreateAsync` + `GetRefundAsync` | Verified Stripe `Refund` (`re_...`) with `status` in `("pending", "requires_action")`, matching `ChargeId`, `PaymentIntentId`, `AmountMinor`, `CurrencyCode`, `livemode=false`, metadata `gearix_refund_request_id`. | **HELD** |
| `Dispatching` | `Unknown` | HTTP timeout, `HttpRequestException`, 5xx `StripeException`, or missing/ambiguous response | Any non-definitive transport/provider error where Stripe may have created the refund. | **HELD** |
| `Dispatching` / `Pending` / `Unknown` | `Succeeded` | `GetRefundAsync` (direct or triggered by `refund.created`/`refund.updated` webhook or recovery worker) | Retrieved `Refund` has `status == "succeeded"`, exact `Id`, `ChargeId`, `PaymentIntentId`, `Amount == AmountMinor`, `Currency == CurrencyCode`, `!Livemode`, direct account, and (if set) matching `Metadata["gearix_refund_request_id"]`. Atomically inserts `PaymentTransaction` (`Refund`, `Succeeded`) and updates `Order.PaymentStatus`. | **CONVERTED TO LEDGER** (still counts in `SuccessfulRefundsMinor`, no longer in `Pending`/`Unknown`) |
| `Dispatching` | `Failed` | Synchronous Stripe 4xx definitive validation refusal (e.g., `charge_already_refunded` / `amount_too_large`) OR `GetRefundAsync` `status == "failed"` | **Precondition:** Must first execute `ListAutoPagingAsync` + `ChargeService.GetAsync`, atomically upsert any newly discovered `ExternalProviderRefunds` under lock, and prove **zero** Stripe refund exists with `Metadata["gearix_refund_request_id"]` or matching `ProviderIdempotencyKey`; OR retrieved `Refund` has `status == "failed"`. | **RELEASED** (while any discovered external refund remains subtracted in `ExternalProviderRefunds`) |
| `Pending` / `Unknown` | `Failed` | `GetRefundAsync` (poll or `refund.failed` webhook) | Retrieved `Refund` (`re_...`) has `status == "failed"`. | **RELEASED** |
| `Dispatching` / `Pending` / `Unknown` | `Canceled` | `GetRefundAsync` (poll or `refund.updated` webhook) | Retrieved `Refund` (`re_...`) has `status == "canceled"`. | **RELEASED** |
| `Reserved` / `Dispatching` / `Pending` / `Unknown` | `NeedsReview` | Mismatch detection, duplicate provider ref collision, negative capacity, or reconciliation probe limit reached | Safe diagnostic category (`ReferenceMismatch`, `CurrencyMismatch`, `AmountMismatch`, `AccountMismatch`, `ExternalRefundConflict`, `ProbeLimitReached`). | **HELD** |
| `NeedsReview` | `Succeeded` / `Failed` / `Canceled` | Authorized Admin Manual Resolution endpoint | Authenticated `FinancialRefund` actor (distinct reviewer if `OD-03` enabled), mandatory review note, AND live/verified Stripe `Refund` retrieval (or verified absence proof for `Failed`) matching target terminal state. | `Succeeded`: **CONVERTED TO LEDGER**; `Failed`/`Canceled`: **RELEASED** |

### 5.3 Explicitly Prohibited Transitions

The `RefundStateMachine` (pure static class in `Shopify.Application`) must return `false` and throw/reject on all of the following:

1. **`Succeeded -> *`:** A succeeded refund is financially immutable. Reversal or adjustment requires a separate accounting/dispute workflow, never mutating a `Succeeded` refund request or its `PaymentTransaction`.
2. **`Failed -> *` and `Canceled -> *`:** Terminal failure/cancellation is immutable. Retrying requires a **new** `RefundRequest` with a **new** `Idempotency-Key` (and new `ProviderIdempotencyKey`).
3. **`Unknown -> Failed` or `Unknown -> Canceled` on timeout / retry exhaustion / missing webhook:** Missing confirmation is **never** proof of failure. Retry exhaustion transitions `Unknown -> NeedsReview`, keeping the capacity reserved!
4. **`* -> Succeeded` from HTTP 2xx `CreateAsync` alone or raw webhook payload alone:** Must always execute `RefundService.GetAsync` and pass full reference/amount/currency/mode/account validation.
5. **`Pending -> Reserved` or `Dispatching -> Reserved`:** Never regress to pre-dispatch state once `ProviderIdempotencyKey` may have been transmitted.
6. **`NeedsReview -> Pending/Unknown/Dispatching/Reserved`:** Review must only resolve to a verified terminal state (`Succeeded`, `Failed`, `Canceled`) with documented actor and evidence.
7. **Stale Payment Observation Protection:** Preserves `PaymentStateMachine.AfterCollection` (`PaymentStateMachine.cs:26-31`) — a delayed `payment_intent.succeeded` or `checkout.session.completed` replay on an order whose `PaymentStatus` is `PartiallyRefunded`, `Refunded`, or `RequiresReview` **must never** overwrite `Order.PaymentStatus` back to `Paid` or alter any `RefundRequest`.

### 5.4 Crash, Duplicate, and Out-of-Order Event Behavior

- **Crash in `Reserved` or `Dispatching` (before provider response persisted):** Background `RefundReconciliationService` picks up records where `Status IN ('Dispatching','Pending','Unknown')` (or `Reserved` past `DispatchDeadlineUtc`) and `NextCheckAtUtc <= nowUtc`. **Consistent with `PAY-11` (`I8`), background workers MUST NEVER call `RefundService.CreateAsync`.** For stale `Reserved`, `Dispatching`, or `Unknown`, the worker queries Stripe `RefundService.ListAutoPagingAsync(new RefundListOptions { Charge = req.VerifiedChargeReference })` and `ChargeService.GetAsync` to discover any `Refund` matching `Metadata["gearix_refund_request_id"] == req.Id.ToString("D")` (and upserts any unrelated external refunds). If found, it binds `ProviderRefundReference` and verifies via `GetAsync`. If not found in `Dispatching`/`Unknown` or past `DispatchDeadlineUtc`, it escalates to `NeedsReview` (`ProbeLimitReached` or `DispatchWindowExpired`) while retaining the reservation—never blindly retrying `CreateAsync` past or near Stripe's unguaranteed idempotency retention window.
- **Duplicate or Out-of-Order Webhooks:** Whether `refund.updated` arrives before `refund.created`, or `refund.failed` arrives twice, the handler **ignores the event body's claimed status as final proof**, retrieves the current `Refund` from Stripe via `GetAsync(refundId)`, and passes it through `RefundStateMachine` under `Serializable` locks. If the request is already in the matching terminal state, the duplicate webhook is marked `Processed` (`StaleOrDuplicateRefundEvent`) with zero ledger mutation. If an older event conflicts with an already-`Succeeded` ledger entry (e.g., delayed `refund.created` with `pending` status when Stripe `GetAsync` confirms `succeeded`), `GetAsync` returns `succeeded`, confirming convergence.

---

## 6. Financial Capacity Formula and Invariants

### 6.1 Authoritative Per-Charge Formula

For a single verified captured original `Charge` (`originalTx`, verified Stripe `ch_...`), all arithmetic **must** use checked 64-bit signed integer minor units (`checked(long)`). Floating-point types (`float`, `double`) and `Math.Max(0, ...)` clamping are **strictly forbidden**.

$$\text{AvailableRefundMinor} = \text{OriginalCapturedMinor} - \text{SuccessfulRefundsMinor} - \text{PendingRefundsMinor} - \text{UnknownRefundsMinor} - \text{VerifiedExternalRefundsMinor}$$

Where:

- **`OriginalCapturedMinor`**: Verified captured amount of the single eligible `Charge` (`originalTx.AmountMinor`), proven equal to Stripe `charge.AmountCaptured` and `pi.AmountReceived`.
- **`SuccessfulRefundsMinor`**: Sum of `AmountMinor` across all `PaymentTransactions` rows where `Type == "Refund"`, `Status == "Succeeded"`, `RelatedTransactionId == originalTx.Id`, `OrderId == originalTx.OrderId`, `PaymentAttemptId == originalTx.PaymentAttemptId`, `Provider == originalTx.Provider`, and `CurrencyCode == originalTx.CurrencyCode`.
- **`PendingRefundsMinor`**: Sum of `AmountMinor` across all `PaymentRefundRequests` rows for `OriginalTransactionId == originalTx.Id` where `Status IN ('Requested', 'Reserved', 'Dispatching', 'Pending')` **and** `ResultTransactionId IS NULL`.
- **`UnknownRefundsMinor`**: Sum of `AmountMinor` across all `PaymentRefundRequests` rows for `OriginalTransactionId == originalTx.Id` where `Status IN ('Unknown', 'NeedsReview')` **and** `ResultTransactionId IS NULL`.
- **`VerifiedExternalRefundsMinor`**: Sum of `AmountMinor` across all `ExternalProviderRefunds` rows for `OriginalTransactionId == originalTx.Id` where `CountsAgainstCapacity == true` and `LinkedTransactionId IS NULL` (preventing double-counting if an external refund is ever promoted to `PaymentTransactions`).

### 6.2 Mandatory Financial Invariants

1. **Two-Tier Concurrency & Over-Refund Invariant (Gearix-Internal vs External):**
   $$\text{SuccessfulRefundsMinor} + \text{PendingRefundsMinor} + \text{UnknownRefundsMinor} + \text{VerifiedExternalRefundsMinor} \le \text{OriginalCapturedMinor}$$
   - **Gearix-Controlled Operations (SQL-Enforced Guarantee):** For any number of concurrent Gearix-initiated refund requests against a Charge, SQL `Serializable` locking (`Orders -> PaymentTransactions (Charge) -> PaymentRefundRequests -> ExternalProviderRefunds`) guarantees mathematically that Gearix reservations + succeeded refunds never exceed `OriginalCapturedMinor`.
   - **External Stripe Dashboard / Third-Party Refunds (Detection & Fail-Closed Reconciliation Boundary):** SQL Server locks **cannot** serialize actors operating outside Gearix (e.g., Stripe Dashboard). An external refund can race between Gearix's Step 1 provider listing and Step 4 `CreateAsync`, or arrive after Gearix holds an `Unknown`/`Pending` reservation. Stripe acts as the external settlement arbiter; if discovered external refunds plus local allocations exceed `OriginalCapturedMinor`, `AvailableRefundMinor` becomes **strictly negative (`< 0`)**. **Never clamp to 0.** Any negative `AvailableRefundMinor` immediately **fails closed** (`IsEligible = false`, `RequiresReview = true`), latches `Order.PaymentStatus = RequiresReview`, and blocks all new refunds on that Charge until reconciled.
2. **Exactly-Once Deduplication Across Request, Ledger, and External Tables:**
   - Every Stripe `Refund` (`re_...`) must be accounted for **at most once** across `PaymentTransactions` (`Type='Refund'`), active `PaymentRefundRequests`, and active `ExternalProviderRefunds` (`CountsAgainstCapacity = true, LinkedTransactionId IS NULL`).
   - A `RefundRequest` in `Status = 'Succeeded'` **must** have a non-null `ResultTransactionId` pointing to its `PaymentTransaction` (`Refund`, `Succeeded`). Capacity calculation counts `Succeeded` refunds exclusively from `PaymentTransactions` (excluding `ResultTransactionId != null` from `PendingRefundsMinor`/`UnknownRefundsMinor`), and asserts under lock that no `re_...` appears in both `PaymentTransactions` (or a `RefundRequest`) and an active unlinked `ExternalProviderRefunds` row. Any duplicate `re_...` collision or `LedgerRequestMismatch` fails closed into `RequiresReview`.
3. **No `charge.refunded` Double-Counting:**
   Stripe `charge.AmountRefunded` is used only as a **cross-check** against `SuccessfulRefundsMinor + VerifiedExternalRefundsMinor` (for settled refunds). Gearix never creates refund amounts from `charge.refunded` events; every refund amount is tracked by its unique Stripe `Refund.Id` (`re_...`). If `charge.AmountRefunded > (SuccessfulRefundsMinor + VerifiedExternalRefundsMinor_Succeeded)` even after listing `Refunds` on the Charge, fail closed -> `ProviderEvidenceMismatch` / `NeedsReview`.
4. **Currency & Account Isolation:**
   Every component (`originalTx`, `charge`, `RefundRequest`, `PaymentTransaction`, `ExternalProviderRefund`) must share the exact uppercase currency `"EGP"` (`CurrencyCode`) and direct-account `"Stripe"` context. Cross-currency or foreign-currency ledger entries cause immediate fail-closed `NeedsReview`.
5. **Fail-Closed Unknown Allocation Rule:**
   If Stripe charge retrieval or `RefundService.ListAsync` fails/times out during pre-reservation verification, or if `OriginalCapturedMinor` cannot be verified, or if any existing `RefundRequest` for that Charge is in `NeedsReview` (optional strict rule — see below), refund initiation **fails closed** (HTTP `409` / `503`) rather than assuming zero external refunds.
   - *Design rule on `NeedsReview` siblings:* While a `NeedsReview` request already reserves its own `AmountMinor` in `UnknownRefundsMinor`, if the `NeedsReview` reason is `NegativeCapacity`, `ExternalRefundConflict`, `ChargeEvidenceAmbiguous`, or `LedgerRequestMismatch`, **all** new refund requests on that Charge are blocked until review resolves. Even if the `NeedsReview` is isolated to one request's probe timeout, blocking further refunds on a `RequiresReview` order (where `Order.PaymentStatus == 'RequiresReview'`) is the safest default.

### 6.3 Narrowly Scoped Projection (`ChargeRefundCapacityCalculator`) vs `PAY-14`

| Dimension | `PAY-14` (`OrderPaymentBalanceCalculator`) | `PAY-06` (`ChargeRefundCapacityCalculator`) |
|---|---|---|
| **Scope** | Entire Order across all attempts, `OrderSummaryResponse`, `PaymentHistoryResponse`, `CanInitiatePayment`, `CanFulfill`. | Single verified captured `Charge` (`PaymentTransaction`) for refund command eligibility only. |
| **Inputs** | `FinancialSnapshot` (Order, all Attempts, all Entries). | `ChargeRefundSnapshot(OrderId, OrderStatus, OrderPaymentStatus, OrderCurrency, OriginalCharge, LinkedRefundTransactions, ChargeRefundRequests, ExternalRefunds, ProviderChargeEvidence, AsOfUtc)`. |
| **Outputs** | `OrderPaymentBalance` (NetSettled, Outstanding, CanInitiatePayment, CanFulfill, etc.). | `ChargeRefundCapacity(OriginalCapturedMinor, SuccessfulRefundsMinor, PendingRefundsMinor, UnknownRefundsMinor, VerifiedExternalRefundsMinor, AvailableRefundMinor, CanRefund, RequiresReview, BlockingReasons)`. |
| **Where Used** | Shadow-only via `PaymentBalanceShadow` (currently excluded from authoritative writes/reads). | Authoritative **only** inside `RefundService` / `RefundRepository` (under `Serializable` locks) and Admin Refund Capacity read endpoints. |
| **Existing Order Summary / History Impact** | Would change customer-facing `OrderSummaryResponse`, `PaymentHistoryResponse`, and `SettlementDecision`. | **Zero impact** on `OrderCheckoutRepository.ToResponse`, `PaymentBalanceShadow`, or customer checkout flow. |

---

## 7. Authorization and Administrative Accountability

### 7.1 Dedicated Policy: `FinancialRefund`

**[VERIFIED SOURCE]** `Program.cs:112-115` currently registers only `"CatalogAdmin"`, whose handler (`CatalogAdminAuthorizationHandler.cs:10-28`) checks `_userManager.IsInRoleAsync(user, "Admin")`. `AuthController.CreateGearixToken` (`AuthController.cs:199-228`) emits only `NameIdentifier`, `Name`, `Email`, and `Jti` claims into the JWT.

**[PROPOSED ARCHITECTURE]**

1. **New Authorization Policy:** Register `"FinancialRefund"` in `Program.cs`:
   - `policy.RequireAuthenticatedUser().AddRequirements(new FinancialRefundRequirement())`.
2. **Prohibition on Weak Roles:** `FinancialRefundAuthorizationHandler` **must NOT** be satisfied by:
   - `"CatalogAdmin"` policy,
   - The generic `"Admin"` Identity role, or
   - Ordinary customer authentication.
3. **Server-Side Verification (Matching Existing Architecture):**
   - `FinancialRefundAuthorizationHandler` extracts `ClaimTypes.NameIdentifier` from `context.User`, loads `ApplicationUser` via `UserManager<ApplicationUser>.FindByIdAsync(userId)`, verifies the user is not locked out (`!await _userManager.IsLockedOutAsync(user)`), and checks an explicit dedicated Identity role **`FinancialRefundAdmin`** (or an explicit Identity user/role claim `gearix:permission = financial:refund` — checking both dedicated role `FinancialRefundAdmin` and/or explicit claim via `UserManager` ensures no generic `Admin` role ever grants access).
   - **Why server-side `UserManager` lookup instead of trusting JWT claims?** Because `AuthController.CreateGearixToken` emits 3-hour JWTs without role claims, and server-side lookup ensures immediate revocation if an operator's financial privilege is removed.
4. **Separate Read & Review Scoping:**
   - All admin refund endpoints (`POST .../refunds`, `GET .../refunds`, `GET .../refund-capacity`, `POST .../refunds/{id}/resolve-review`) require `[Authorize(Policy = "FinancialRefund")]`.
   - Customer endpoints (`GET /api/orders/{id}/payments`) remain customer-owner-scoped (`UserId == order.UserId`) and return only safe summary/transaction history—never internal admin notes, `RequestedByUserId`, `ReasonDetail`, or provider keys.
   - **Order/Charge Isolation:** Even with `FinancialRefund`, every API call must explicitly validate `refundRequest.OrderId == orderId` and `refundRequest.OriginalTransactionId == originalTransactionId` (returning `404` when mismatched) so resources cannot be enumerated across orders.
5. **Provisioning & Assignment (`OD-02`):**
   - **Do NOT auto-seed or auto-assign `FinancialRefundAdmin` in `Program.cs` startup or migrations.**
   - Provisioning must occur via a separate, explicitly authorized administrative provisioning script/CLI command or Identity management process with audit logging.

### 7.2 Mandatory Normalized Reason & Taxonomy

Every refund initiation request must provide:
- **`ReasonCategory`** (required enum/string):
  - `CustomerCancellation`
  - `DamagedOrDefective`
  - `WrongItemDelivered`
  - `FulfillmentShortage`
  - `OverchargeOrDuplicate`
  - `GoodwillAdjustment`
  - *Note:* Exact business taxonomy requires owner sign-off (`OD-05`).
- **`ReasonDetail`** (required string):
  - Server normalizes by trimming and collapsing consecutive whitespace (matching `OrderCheckoutService.Normalize`).
  - Length after normalization: `10..500` characters. Reject blank, whitespace-only, or control characters with `400 Bad Request` (`refund_reason_invalid`).
- **Actor Attribution:** `RequestedByUserId` is always sourced from the authenticated `ClaimTypes.NameIdentifier` on the server—never accepted from the request body.

### 7.3 High-Value Second-Person Approval (`OD-03`)

- **[OWNER DECISION]** Do **not** hardcode an invented monetary threshold (e.g., 5,000 EGP).
- **[PROPOSED ARCHITECTURE]** Design `RefundOptions` to include `bool RequireSecondApproverAboveThreshold` (default `false` until owner sets policy, or `true` with `long? SecondApproverThresholdMinor` that **blocks startup validation** if enabled without a positive threshold). When enabled, requests above the threshold enter an `AwaitingApproval` / `Reserved` sub-gate (or require `ApprovedByUserId != RequestedByUserId` before `Dispatching`). Note: in the canonical state machine `Requested -> Reserved -> Dispatching`, if dual-control is adopted by the owner, `Reserved` holds capacity until a distinct `FinancialRefundApprover` approves the transition to `Dispatching`.

### 7.4 Audit Retention & Access

- `PaymentRefundTransitions` and `PaymentRefundRequests.ReasonCategory`/`ReasonDetail`/`RequestedByUserId` are append-only/immutable financial audit records.
- Minimum retention aligns with financial/tax recordkeeping (recommend **7 years** minimum; owner to confirm `OD-11`).
- Access restricted strictly to `FinancialRefund` (or a future `FinancialAuditReadOnly` policy). Never exposed in unauthenticated logs, metrics tags, or customer responses.

---

## 8. Database Architecture and Migrations

### 8.1 Schema Evaluation & Design

Reconciling M3 from `docs/PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md` (§11, lines 378–380) with the current EF Core model (`AppDbContext.cs:87-156`):

1. **Extend `PaymentTransactions` (Additive Nullable Column + Stable Identity Alternate Key):**
   - Add `ProviderChargeReference` (`nvarchar(128) NULL`) — stores verified Stripe `ch_...` once resolved; legacy rows remain `NULL`.
   - Add Alternate Key `AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode` on **immutable identity columns only**: `(Id, OrderId, PaymentAttemptId, Provider, CurrencyCode)`.
   - **Design Rule — Why Mutable `Status` (and `Type`) Are Excluded From the Composite FK:** `PaymentTransactions.Status` is a lifecycle attribute rather than a relational identity column. Coupling child FKs (`PaymentRefundRequests`, `ExternalProviderRefunds`) to a parent `Status` column via synthetic constant columns (`OriginalTransactionType`, `OriginalTransactionStatus`) couples foreign keys to mutable state, bloats composite indexes, and complicates EF Core change tracking. Instead:
     - The **5-column composite FK** `(OriginalTransactionId, OrderId, PaymentAttemptId, Provider, CurrencyCode) -> PaymentTransactions(Id, OrderId, PaymentAttemptId, Provider, CurrencyCode)` (`OnDelete(DeleteBehavior.Restrict)`) guarantees at the SQL engine level that a refund or external refund can **never** cross orders, payment attempts, providers, or currencies.
     - `OriginalTransaction.Type == 'Charge'` and `OriginalTransaction.Status == 'Succeeded'` are enforced deterministically under the `Serializable` `UPDLOCK, HOLDLOCK` Charge lock in `RefundRepository` **plus** the immutable `VerifiedChargeReference` (`ch_...`) + `VerifiedCapturedAmountMinor` evidence snapshot on `PaymentRefundRequests` (note: SQL `AFTER INSERT` triggers are intentionally avoided because EF Core's SQL Server `OUTPUT INSERTED` clause conflicts with table triggers unless `UseSqlOutputClause(false)` is globally forced).
     - `PaymentTransactions` immutability invariant: application writers never `UPDATE` `Id`, `OrderId`, `PaymentAttemptId`, `Provider`, `ProviderTransactionReference`, `Type`, `Status`, `AmountMinor`, `CurrencyCode`, or `RelatedTransactionId`; only `ProviderChargeReference` may transition `NULL -> ch_...` once.

2. **New Table: `PaymentRefundRequests`** (M3 Evolved)

| Column | SQL Type | Nullability / Default | Constraints / Purpose |
|---|---|---|---|
| `Id` | `uniqueidentifier` | `NOT NULL` | `PK_PaymentRefundRequests` |
| `OrderId` | `int` | `NOT NULL` | Part of 5-column composite FK to `PaymentTransactions` & FK to `Orders` |
| `PaymentAttemptId` | `uniqueidentifier` | `NOT NULL` | Part of 5-column composite FK to `PaymentTransactions` |
| `OriginalTransactionId` | `uniqueidentifier` | `NOT NULL` | Target original Charge row in `PaymentTransactions` |
| `Provider` | `nvarchar(24)` | `NOT NULL` | `CHECK ([Provider] = 'Stripe')`; part of 5-column composite FK |
| `AmountMinor` | `bigint` | `NOT NULL` | `CHECK ([AmountMinor] > 0 AND [AmountMinor] <= 99999999)` |
| `CurrencyCode` | `nvarchar(3)` | `NOT NULL` | `CHECK ([CurrencyCode] = UPPER([CurrencyCode]) AND LEN([CurrencyCode]) = 3 AND [CurrencyCode] NOT LIKE '%[^A-Z]%')`; part of 5-column composite FK |
| `Status` | `nvarchar(24)` | `NOT NULL` | `CHECK ([Status] IN ('Requested','Reserved','Dispatching','Pending','Unknown','Succeeded','Failed','Canceled','NeedsReview'))` |
| `SafeDiagnosticCode` | `nvarchar(64)` | `NULL` | Bounded low-cardinality diagnostic category |
| `RequestedByUserId` | `nvarchar(450)` | `NOT NULL` | FK to `AspNetUsers(Id)` (`Restrict`) |
| `ApprovedByUserId` | `nvarchar(450)` | `NULL` | Optional FK to `AspNetUsers(Id)` (`Restrict`) |
| `ReasonCategory` | `nvarchar(64)` | `NOT NULL` | Normalized non-empty category |
| `ReasonDetail` | `nvarchar(500)` | `NOT NULL` | Normalized non-empty admin reason (`CHECK (LEN(LTRIM(RTRIM([ReasonDetail]))) >= 10)`) |
| `ClientIdempotencyKeyHash` | `nvarchar(64)` | `NOT NULL` | SHA-256 hex |
| `RequestFingerprint` | `nvarchar(64)` | `NOT NULL` | SHA-256 hex of canonical request parameters |
| `ProviderIdempotencyKey` | `nvarchar(96)` | `NOT NULL` | Unique immutable Stripe idempotency key |
| `DispatchDeadlineUtc` | `datetime2(7)` | `NOT NULL` | Hard dispatch cutoff (`CreatedAtUtc + DispatchWindow`, strictly `<< 24h`) |
| `VerifiedPaymentIntentReference` | `nvarchar(128)` | `NOT NULL` | Verified `pi_...` |
| `VerifiedChargeReference` | `nvarchar(128)` | `NOT NULL` | Verified `ch_...` |
| `VerifiedCapturedAmountMinor` | `bigint` | `NOT NULL` | `CHECK ([VerifiedCapturedAmountMinor] > 0 AND [VerifiedCapturedAmountMinor] <= 99999999 AND [AmountMinor] <= [VerifiedCapturedAmountMinor])` |
| `ProviderRefundReference` | `nvarchar(128)` | `NULL` | Stripe `re_...` |
| `ResultTransactionId` | `uniqueidentifier` | `NULL` | FK to `PaymentTransactions(Id)` (`Restrict`) |
| `CreatedAtUtc` | `datetime2(7)` | `NOT NULL` | Creation timestamp |
| `UpdatedAtUtc` | `datetime2(7)` | `NOT NULL` | Last update timestamp |
| `LastCheckedAtUtc` | `datetime2(7)` | `NULL` | Last provider status probe timestamp |
| `NextCheckAtUtc` | `datetime2(7)` | `NULL` | Next scheduled probe timestamp |
| `CheckAttempts` | `int` | `NOT NULL` | `CHECK ([CheckAttempts] >= 0)` |
| `ResolvedAtUtc` | `datetime2(7)` | `NULL` | Terminal/review resolution timestamp |
| `RowVersion` | `rowversion` | `NOT NULL` | SQL Server auto-generated concurrency token |

**Cross-Column Consistency CHECK Constraints on `PaymentRefundRequests`:**
- `CK_PaymentRefundRequests_SucceededRequiresResult`: `([Status] <> 'Succeeded' AND [ResultTransactionId] IS NULL) OR ([Status] = 'Succeeded' AND [ResultTransactionId] IS NOT NULL AND [ProviderRefundReference] IS NOT NULL)`
- `CK_PaymentRefundRequests_TerminalReleaseClearsSchedule`: `([Status] NOT IN ('Succeeded','Failed','Canceled','NeedsReview')) OR ([NextCheckAtUtc] IS NULL)`

**Indexes on `PaymentRefundRequests`:**
- `UX_PaymentRefundRequests_OriginalTx_ClientKeyHash`: `UNIQUE (OriginalTransactionId, ClientIdempotencyKeyHash)`
- `UX_PaymentRefundRequests_ProviderIdempotencyKey`: `UNIQUE (ProviderIdempotencyKey)`
- `UX_PaymentRefundRequests_ProviderRefundRef`: `UNIQUE (Provider, ProviderRefundReference) WHERE [ProviderRefundReference] IS NOT NULL`
- `UX_PaymentRefundRequests_ResultTransactionId`: `UNIQUE (ResultTransactionId) WHERE [ResultTransactionId] IS NOT NULL`
- `IX_PaymentRefundRequests_OrderId_CreatedAtUtc`: `(OrderId, CreatedAtUtc)`
- `IX_PaymentRefundRequests_OriginalTransactionId_Status`: `(OriginalTransactionId, Status)` (supports fast capacity summation under lock)
- `IX_PaymentRefundRequests_Status_NextCheckAtUtc`: `(Status, NextCheckAtUtc) WHERE [NextCheckAtUtc] IS NOT NULL` (reconciliation worker batch scan)

3. **New Table: `PaymentRefundTransitions`** (Append-Only Audit Log)

| Column | SQL Type | Nullability | Constraints / Purpose |
|---|---|---|---|
| `Id` | `uniqueidentifier` | `NOT NULL` | `PK_PaymentRefundTransitions` |
| `RefundRequestId` | `uniqueidentifier` | `NOT NULL` | FK to `PaymentRefundRequests(Id)` (`Restrict`) |
| `SequenceNumber` | `int` | `NOT NULL` | `CHECK ([SequenceNumber] > 0)` |
| `FromStatus` | `nvarchar(24)` | `NULL` | Valid status or `NULL` |
| `ToStatus` | `nvarchar(24)` | `NOT NULL` | Valid status |
| `ActorType` | `nvarchar(32)` | `NOT NULL` | `CHECK ([ActorType] IN ('AdminUser','WebhookWorker','ReconciliationWorker','System'))` |
| `ActorUserId` | `nvarchar(450)` | `NULL` | FK to `AspNetUsers(Id)` (`Restrict`); `CHECK (([ActorType] = 'AdminUser' AND [ActorUserId] IS NOT NULL) OR ([ActorType] <> 'AdminUser' AND [ActorUserId] IS NULL))` |
| `TriggerSource` | `nvarchar(48)` | `NOT NULL` | Bounded trigger label |
| `SafeReasonCode` | `nvarchar(64)` | `NOT NULL` | Bounded diagnostic/reason code |
| `CorrelationId` | `nvarchar(64)` | `NOT NULL` | Trace/Event correlation ID |
| `ProviderRefundReference` | `nvarchar(128)` | `NULL` | `re_...` if present |
| `CreatedAtUtc` | `datetime2(7)` | `NOT NULL` | UTC timestamp |

**Indexes on `PaymentRefundTransitions`:**
- `UX_PaymentRefundTransitions_Request_Seq`: `UNIQUE (RefundRequestId, SequenceNumber)`
- `IX_PaymentRefundTransitions_CreatedAtUtc`: `(CreatedAtUtc)`

4. **New Table: `ExternalProviderRefunds`**

| Column | SQL Type | Nullability | Constraints / Purpose |
|---|---|---|---|
| `Id` | `uniqueidentifier` | `NOT NULL` | `PK_ExternalProviderRefunds` |
| `OriginalTransactionId` | `uniqueidentifier` | `NOT NULL` | Part of 5-column composite FK to `PaymentTransactions` |
| `OrderId` | `int` | `NOT NULL` | Part of 5-column composite FK |
| `PaymentAttemptId` | `uniqueidentifier` | `NOT NULL` | Part of 5-column composite FK |
| `Provider` | `nvarchar(24)` | `NOT NULL` | `CHECK ([Provider] = 'Stripe')`; part of 5-column composite FK |
| `ProviderChargeReference` | `nvarchar(128)` | `NOT NULL` | Verified `ch_...` |
| `ProviderRefundReference` | `nvarchar(128)` | `NOT NULL` | Unique `re_...` |
| `AmountMinor` | `bigint` | `NOT NULL` | `CHECK ([AmountMinor] > 0 AND [AmountMinor] <= 99999999)` |
| `CurrencyCode` | `nvarchar(3)` | `NOT NULL` | 3-letter uppercase CHECK; part of 5-column composite FK |
| `ProviderStatus` | `nvarchar(32)` | `NOT NULL` | Stripe refund status |
| `CountsAgainstCapacity` | `bit` | `NOT NULL` | `1` unless definitively failed/canceled |
| `ReconciliationStatus` | `nvarchar(24)` | `NOT NULL` | `CHECK ([ReconciliationStatus] IN ('NeedsReview','Acknowledged','LedgerRecorded','TerminalReleased'))` |
| `LinkedTransactionId` | `uniqueidentifier` | `NULL` | Filtered unique FK to `PaymentTransactions(Id)` (`Restrict`) |
| `DiscoveredAtUtc` | `datetime2(7)` | `NOT NULL` | UTC discovery timestamp |
| `UpdatedAtUtc` | `datetime2(7)` | `NOT NULL` | UTC update timestamp |
| `RowVersion` | `rowversion` | `NOT NULL` | SQL concurrency token |

**Indexes on `ExternalProviderRefunds`:**
- `UX_ExternalProviderRefunds_Provider_RefundRef`: `UNIQUE (Provider, ProviderRefundReference)`
- `UX_ExternalProviderRefunds_LinkedTransactionId`: `UNIQUE (LinkedTransactionId) WHERE [LinkedTransactionId] IS NOT NULL`
- `IX_ExternalProviderRefunds_OriginalTransactionId`: `(OriginalTransactionId, CountsAgainstCapacity)`

5. **Filtered Unique Index on `PaymentTransactions.ProviderChargeReference`:**
   - `UX_PaymentTransactions_Provider_ChargeRef`: `UNIQUE (Provider, ProviderChargeReference) WHERE [ProviderChargeReference] IS NOT NULL AND [Type] = 'Charge'` (Note: on `Refund` rows, `ProviderChargeReference` is either `NULL` or non-unique because multiple partial refunds share the same `ch_...`, so the `AND [Type] = 'Charge'` filter ensures only the single original Charge row owns the Charge ID uniquely while allowing optional reference storage on Refund rows!).

### 8.2 EF Core Configuration, Migration, Compatibility & Rollback

- **EF Core Model & Snapshot (`AppDbContext.cs` + `AppDbContextModelSnapshot.cs`):**
  - Add `DbSet<RefundRequest>`, `DbSet<RefundTransition>`, `DbSet<ExternalProviderRefund>` to `AppDbContext`.
  - Configure all `DeleteBehavior.Restrict` FKs, CHECK constraints, filtered unique indexes, and `IsRowVersion()`.
- **Migration Name:** `AddRefundFoundationM3` (additive only; zero data backfill).
- **Backward Compatibility & Legacy Records:**
  - All existing `Orders`, `PaymentAttempts`, `PaymentTransactions`, and `PaymentWebhookEvents` remain untouched and readable.
  - Legacy `PaymentTransactions` have `ProviderChargeReference = NULL`; it is populated lazily and idempotently only when resolved from Stripe during a refund workflow.
  - `PaymentRefundRequests`, `PaymentRefundTransitions`, and `ExternalProviderRefunds` start completely empty.
- **Migration `Down` Guard (Mirroring `20261204222301_AddSecurePaymentFoundation.cs:210`):**
  ```sql
  IF EXISTS (SELECT 1 FROM [PaymentRefundRequests])
     OR EXISTS (SELECT 1 FROM [PaymentRefundTransitions])
     OR EXISTS (SELECT 1 FROM [ExternalProviderRefunds])
      THROW 51002, 'Cannot roll back refund foundation while refund requests, audit transitions, or external refund records exist.', 1;
  ```
- **Isolated Migration Verification:** Apply `Up` (and test `Down` on empty DB + `Down` guard failure on non-empty DB) only in an isolated disposable database (`GearixCheckoutIntegrationTest` or ephemeral test DB) via `SqlServerMigrationVerificationTests`, never against production or shared databases during planning.

---

## 9. SQL Server Concurrency and Over-Refund Prevention

### 9.1 Consistent Lock Order & `Serializable` Pattern

**[VERIFIED SOURCE]** `PaymentRepository.cs:165-178` (`LockedAsync`) and `OrderCheckoutRepository.cs:246-248` (`LockOrderRowAsync`) establish the repository's locking pattern: `IsolationLevel.Serializable` combined with explicit `UPDLOCK, HOLDLOCK` SQL hints acquired in strict parent-to-child order.

**[PROPOSED ARCHITECTURE]** Every refund write path (`ReserveRefundAsync`, `MarkDispatchingAsync`, `ApplyVerifiedRefundStateAsync`, `MarkUnknownAsync`, `ResolveNeedsReviewAsync`) **must** acquire locks in this exact invariant order to eliminate deadlocks with checkout/settlement/expiration paths:

1. **Lock 1 — Order Row:**
   `SELECT [Id] FROM [dbo].[Orders] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = @orderId`
2. **Lock 2 — Original Successful Charge Transaction Row:**
   `SELECT [Id] FROM [dbo].[PaymentTransactions] WITH (UPDLOCK, HOLDLOCK) WHERE [Id] = @originalTransactionId AND [OrderId] = @orderId`
3. **Lock 3 — Refund Requests & External Refunds Range for That Charge:**
   `SELECT [Id] FROM [dbo].[PaymentRefundRequests] WITH (UPDLOCK, HOLDLOCK) WHERE [OriginalTransactionId] = @originalTransactionId`
   `SELECT [Id] FROM [dbo].[ExternalProviderRefunds] WITH (UPDLOCK, HOLDLOCK) WHERE [OriginalTransactionId] = @originalTransactionId`
   *(Plus `PaymentTransactions` `Refund` rows for `@originalTransactionId`: `SELECT [Id] FROM [dbo].[PaymentTransactions] WITH (UPDLOCK, HOLDLOCK) WHERE [RelatedTransactionId] = @originalTransactionId`)*
4. **Lock 4 (Webhook Finalization Only) — Webhook Event Row:**
   Read & validate `PaymentWebhookEvents` row with lease + `RowVersion` check (`expectedWebhookVersion`), matching `PaymentRepository.cs:279-288`.

*Why `Order` first?* Because `OrderCheckoutRepository.CancelOrderAsync`, `ExpireDueOrdersAsync`, and `PaymentRepository.ApplyVerifiedProviderStateAsync` all lock `Orders` first! Locking `Orders` first guarantees lock-order compatibility across the entire payment and order lifecycle, preventing circular waits (deadlocks).

### 9.2 Step-by-Step Reservation & Finalization Algorithm

**Step 1 (Outside SQL):**
- Retrieve `PaymentIntent`, list/validate `Charge` (`ObservedChargeAmountRefundedMinor = charge.AmountRefunded`), and list all Stripe `Refunds` for `charge.Id` (`RefundService.ListAutoPagingAsync`).
- Never hold a SQL connection or transaction open during any Stripe HTTP call.

**Step 2 (Short SQL `Serializable` Transaction — Reservation):**
1. Acquire Locks 1 -> 2 -> 3 (`Order` -> `OriginalCharge` -> `RefundRequests/ExternalRefunds/LinkedRefundTxs`).
2. Reload `Order`, `PaymentAttempt`, `OriginalCharge`, all `PaymentRefundRequests` for `OriginalTransactionId`, all `ExternalProviderRefunds` for `OriginalTransactionId`, and all `PaymentTransactions` (`Type = 'Refund'`, `RelatedTransactionId = OriginalTransactionId`).
3. **Idempotency Check First (Under Lock):**
   - Look up `PaymentRefundRequests` by `(OriginalTransactionId, ClientIdempotencyKeyHash)`.
   - If found:
     - Verify `existing.RequestedByUserId == actorUserId`, `existing.OrderId == orderId`, `existing.RequestFingerprint == requestFingerprint`. If any differ -> rollback and throw `409 Conflict` (`refund_idempotency_conflict`).
     - If identical -> commit read tx and return existing `RefundRequest` (no second Stripe call if already dispatched/terminal; if `Reserved` from a crashed caller, dispatch is only permitted if `nowUtc <= existing.DispatchDeadlineUtc` and `ListAutoPagingAsync` shows no matching refund; otherwise escalate to `NeedsReview`).
4. **Charge & Order Eligibility Re-Validation (Under Lock):**
   - Verify `OriginalCharge` belongs to `OrderId`, `Provider == "Stripe"`, `Type == "Charge"`, `Status == "Succeeded"`, `CurrencyCode == "EGP"`.
   - Verify `OriginalCharge.ProviderChargeReference` is either `NULL` (in which case set it to `verifiedCharge.Id` now) or equals `verifiedCharge.Id`.
   - Verify `Order.PaymentStatus` is `Paid` or `PartiallyRefunded` (if `RequiresReview`, fail closed).
5. **Cross-Table Deduplication & External Refund Upsert (Under Lock):**
   - For each Stripe `Refund` returned in Step 1 (`Ordinal` comparison):
     - Check if it already matches a `PaymentTransaction` (`ProviderTransactionReference == refund.Id`) or a `PaymentRefundRequests` row (`ProviderRefundReference == refund.Id` or `Id == metadataRefundRequestId`). If matched, **never** insert into `ExternalProviderRefunds` (correlate/update only if safe).
     - Otherwise, upsert into `ExternalProviderRefunds` (`ReconciliationStatus = NeedsReview`, `CountsAgainstCapacity = true` unless definitively failed/canceled).
   - Cross-check `ObservedChargeAmountRefundedMinor` against local settled refunds + settled external refunds; any unexplained deficit fails closed (`NeedsReview`).
6. **Capacity Calculation (Under Lock):**
   - Invoke `ChargeRefundCapacityCalculator.Calculate(snapshot)`.
   - Assert `!capacity.RequiresReview`, `capacity.AvailableRefundMinor >= requestedAmountMinor`, and `requestedAmountMinor > 0`.
   - If violated (or if any new `ExternalProviderRefunds` were discovered) -> persist any newly discovered `ExternalProviderRefunds` + `Order.PaymentStatus = RequiresReview` atomically in a dedicated review commit, and return `409` (`refund_insufficient_balance` / `refund_requires_review`).
7. **Insert Reservation & Audit:**
   - Insert `PaymentRefundRequests` with `Status = "Reserved"`, `ProviderIdempotencyKey = "gearix-refund-" + id.ToString("N")`, `DispatchDeadlineUtc = nowUtc.AddMinutes(options.DispatchWindowMinutes)`, immutable evidence columns, `NextCheckAtUtc = nowUtc.AddSeconds(30)`.
   - Insert `PaymentRefundTransitions` (`SequenceNumber = 1`, `FromStatus = null`, `ToStatus = "Reserved"`).
   - `SaveChangesAsync` + `CommitAsync`.

**Step 3 (Short SQL CAS — Mark Dispatching):**
- Before calling Stripe `RefundService.CreateAsync`, update `Reserved -> Dispatching` checking `RowVersion` **and `nowUtc <= DispatchDeadlineUtc`** + insert `PaymentRefundTransitions` (`SequenceNumber = 2`). If `nowUtc > DispatchDeadlineUtc`, transition `Reserved -> NeedsReview` (`DispatchWindowExpired`) instead and abort dispatch.

**Step 4 (Outside SQL — Provider Call):**
- Call `StripeRefundGateway.CreateRefundAsync` with `ProviderIdempotencyKey` and `Metadata["gearix_refund_request_id"] = request.Id.ToString("D")`.
- If `CreateAsync` returns a `Refund` (`re_...`), **immediately** call `GetRefundAsync(re_...)` to verify the authoritative resource state.
- If `CreateAsync` fails with a synchronous 4xx balance/already-refunded refusal (`charge_already_refunded`, `amount_too_large`), do **not** immediately release: execute `ListAutoPagingAsync` + `ChargeService.GetAsync` to discover any external Stripe Dashboard refund, then atomically upsert discovered `ExternalProviderRefunds` (latching `RequiresReview` if external refund found) before transitioning `Dispatching -> Failed` (only if zero matching `gearix_refund_request_id` refund exists).
- If `CreateAsync` or `GetRefundAsync` times out or fails ambiguously (5xx / transport error), catch and transition `Dispatching -> Unknown` in a short SQL transaction (checking `RowVersion`).

**Step 5 (Short SQL `Serializable` Transaction — Finalization):**
1. Acquire Locks 1 -> 2 -> 3 (+ Lock 4 if webhook-driven).
2. Reload `Order`, `OriginalCharge`, `RefundRequest`, any `ExternalProviderRefunds` matching `verifiedRefund.Id`, and `PaymentRefundTransitions` max sequence.
3. Verify `RefundRequest.RowVersion` matches `expectedRowVersion` (or state is still non-terminal/valid under `RefundStateMachine.Allows`). A stale worker cannot overwrite a terminal state!
4. Validate `RefundRequest.ProviderRefundReference` is `NULL` or equals `verifiedRefund.Id` (`StringComparison.Ordinal`).
5. **Cross-Table Exclusivity Check:** Check if `ExternalProviderRefunds` already contains `verifiedRefund.Id`. If present and proven to be an early discovery of this exact `RefundRequest` (`gearix_refund_request_id == req.Id`, matching amount/charge), atomically link and retire it (`LinkedTransactionId = refundTx.Id`, `CountsAgainstCapacity = false`, `ReconciliationStatus = LedgerRecorded`) when `Succeeded`; if conflicting, route to `NeedsReview`.
6. Apply state transition (`Pending` / `Succeeded` / `Failed` / `Canceled` / `NeedsReview`).
7. If `Succeeded`:
   - Check no `PaymentTransaction` already exists for `(Provider, verifiedRefund.Id)`.
   - Create one `PaymentTransaction` (`Type = "Refund"`, `Status = "Succeeded"`, `ProviderTransactionReference = verifiedRefund.Id`, `ProviderChargeReference = verifiedCharge.Id`, `RelatedTransactionId = OriginalCharge.Id`, `AmountMinor = RefundRequest.AmountMinor`, `CurrencyCode = RefundRequest.CurrencyCode`).
   - Set `RefundRequest.ResultTransactionId = refundTx.Id`, `ResolvedAtUtc = nowUtc`, `NextCheckAtUtc = null`.
   - Recompute total succeeded refunds on `OrderId` under lock: update `Order.PaymentStatus` to `Refunded` (if net settled == 0 and no active/unknown/external exposure remains) or `PartiallyRefunded` (if net settled > 0), unless `Order.PaymentStatus == RequiresReview`.
8. Append `PaymentRefundTransitions` row (`SequenceNumber = max + 1`).
9. `SaveChangesAsync` + `CommitAsync`. Unique constraints (`UX_PaymentTransactions_Provider_ProviderTransactionReference`, `UX_PaymentRefundRequests_ProviderRefundRef`, `UX_PaymentRefundRequests_ResultTransactionId`) act as the final database barrier (catching SQL `2601`/`2627` -> rollback -> reload clean state).

### 9.3 Crash Recovery Matrix (All 7 Boundaries)

| Crash Boundary | Durable DB State | Stripe State | Recovery Mechanism |
|---|---|---|---|
| **1. Before Reservation Commit** | No `PaymentRefundRequests` row exists. | Not called. | Client retries with same `Idempotency-Key`; clean reservation occurs. |
| **2. After Reservation (`Reserved`), Before Provider Call** | `Reserved` row holds capacity; `DispatchDeadlineUtc` & `NextCheckAtUtc` set. | Not called. | Client retry with same `Idempotency-Key` returns existing `Reserved` request (`409` in-progress); only if `nowUtc <= DispatchDeadlineUtc` and `ListAutoPagingAsync` shows zero matching refunds may the original request path proceed; past `DispatchDeadlineUtc`, `RefundReconciliationService` transitions `Reserved -> NeedsReview` (`DispatchWindowExpired`)—**never** issues `CreateAsync` from a background worker. |
| **3. During Provider `CreateAsync` Request** | `Dispatching` row holds capacity. | Unknown (may or may not have created `re_...`). | Caller/worker transitions to `Unknown` (if alive) or `RefundReconciliationService` picks up stale `Dispatching` row (`NextCheckAtUtc <= nowUtc`). Worker queries Stripe `RefundService.ListAutoPagingAsync(Charge)` matching `gearix_refund_request_id` metadata + `GetAsync(re_...)` if found; **never** calls `CreateAsync` and never invents a replacement idempotency key; escalates to `NeedsReview` after probe budget. |
| **4. After Provider Acceptance (`re_...` created), Before Local Persistence** | `Dispatching` or `Unknown` row holds capacity; `ProviderRefundReference` is still `NULL`. | `Refund` exists on Stripe with `Metadata["gearix_refund_request_id"]`. | `RefundReconciliationService` lists Refunds for `VerifiedChargeReference`, matches `Metadata["gearix_refund_request_id"]`, fetches `GetAsync(re_...)`, and finalizes atomically; OR incoming `refund.created`/`refund.updated` webhook carries metadata `gearix_refund_request_id`, verifies via `GetAsync(re_...)`, and finalizes! |
| **5. After Provider Completion, Before Webhook Receipt** | `Pending` or `Unknown` row holds capacity. | Stripe `Refund` is `succeeded` or `failed`. | Either `RefundReconciliationService` polls `GetAsync(ProviderRefundReference)` and finalizes, or webhook arrives later and finalizes. Whichever commits first under SQL lock wins; the second observes terminal state and exits idempotently. |
| **6. During Webhook Processing (Worker Crash)** | `PaymentWebhookEvents` row is in `Processing` with lease `NextAttemptAtUtc`. | Stripe `Refund` is terminal or pending. | Unmodified Phase 2 `PaymentWebhookRetryService` waits for lease expiration, re-claims the event with incremented `ProcessingAttempts` + new `RowVersion`, and re-invokes `ProcessRefundWebhookEventAsync`. |
| **7. During Final SQL Transaction** | Transaction rolls back completely (`RefundRequest`, `PaymentTransaction`, `Order.PaymentStatus`, `PaymentRefundTransitions` all unchanged). | Stripe `Refund` unchanged. | Reservation remains held in `Pending`/`Unknown`/`Dispatching`; next reconciliation cycle or webhook retry re-executes the finalization transaction cleanly. |

---

## 10. Stripe Integration — Installed SDK (`Stripe.net 53.2.0`)

### 10.1 Verified SDK Surface (`Stripe.net 53.2.0`)

Inspected directly in `Shopify.Infrastructure.csproj:26` and `Stripe.net.xml`:

- **`PaymentIntentService.GetAsync(string id, PaymentIntentGetOptions, RequestOptions, CancellationToken)`** and **`PaymentIntent.LatestChargeId`** / **`PaymentIntent.LatestCharge`**.
- **`ChargeService.ListAsync(ChargeListOptions { PaymentIntent = ... })`** and **`ChargeService.GetAsync(string id, ...)`** returning `Stripe.Charge` (`Id`, `Amount`, `AmountCaptured`, `AmountRefunded`, `Captured`, `Paid`, `Refunded`, `Currency`, `Livemode`, `PaymentIntentId`, `Status`, `Disputed`, `OnBehalfOfId`, `TransferData`, `Created`, `Metadata`).
- **`RefundService.CreateAsync(RefundCreateOptions, RequestOptions, CancellationToken)`**:
  - `RefundCreateOptions`: `Charge` (`ch_...` — **preferred explicit target**), `Amount` (`long?`), `Currency` (note: Stripe derives currency from Charge/PI, and `RefundCreateOptions.Currency` is validated/supported in SDK), `Metadata` (`Dictionary<string, string>`), `Reason` (`"duplicate"` | `"fraudulent"` | `"requested_by_customer"` when mapped from Gearix reason category).
  - `RequestOptions`: `IdempotencyKey = request.ProviderIdempotencyKey`.
- **`RefundService.GetAsync(string id, RefundGetOptions, RequestOptions, CancellationToken)`** returning `Stripe.Refund` (`Id`, `Amount`, `ChargeId`, `PaymentIntentId`, `Currency`, `Status`, `Reason`, `FailureReason`, `PendingReason`, `Created`, `Metadata`).
- **`RefundService.ListAsync` / `ListAutoPagingAsync(RefundListOptions { Charge = ... })`** for external refund discovery and ambiguous-create recovery.

### 10.2 Provider Adapter Design (`IStripeRefundGateway` / `IRefundGateway`)

- **Testability:** Constructed using the exact same `IHttpClientFactory` (`"StripeGateway"`) and `SystemNetHttpClient(..., maxNetworkRetries: 0)` pattern as `StripePaymentGateway` (`StripePaymentGateway.cs:8-11`), allowing deterministic unit and contract testing via fake `HttpMessageHandler` (`StripePaymentTimestampTests.cs:27-51`).
- **Max Network Retries = 0:** Automatic SDK retries inside `SystemNetHttpClient` remain disabled (`maxNetworkRetries: 0`) so timeout budgets are bounded and deterministic, and retry/recovery is governed explicitly by the state machine with the persisted `ProviderIdempotencyKey`.
- **Mandatory Response Validation:**
  - `Refund.Id` matches `re_` prefix (`StripePaymentReferenceValidator.Reference(..., "re_")`).
  - `Refund.ChargeId == expectedChargeReference`.
  - `Refund.PaymentIntentId == expectedPaymentIntentReference`.
  - `Refund.Amount == expectedAmountMinor`.
  - `Refund.Currency.ToUpperInvariant() == expectedCurrencyCode` (`"EGP"`).
  - `Refund.Metadata`: if `gearix_refund_request_id` is present, it must equal `request.Id.ToString("D")` (and for Gearix-initiated refunds, `gearix_refund_request_id`, `gearix_order_id`, and `gearix_original_transaction_id` are always attached on create and checked on retrieval).
  - **Test Mode Enforcement:** Any `Charge`, `PaymentIntent`, or `Refund` with `Livemode == true` is immediately rejected and flagged as `LiveModeMismatch` / `NeedsReview`.
  - **HTTP 2xx Is Never Settlement:** `CreateRefundAsync` returns a `GatewayRefundObservation`; `RefundService` **must** execute `GetRefundAsync(observation.RefundReference)` before marking `Succeeded` (and even if `CreateAsync` returned `status = "succeeded"`, re-fetching via `GetAsync` verifies persisted provider state and guards against truncated/proxy artifacts).

### 10.3 Provider Idempotency Retention & Ambiguous Result Recovery Rules

- **Stripe Idempotency Retention Limitation:** Stripe does not guarantee indefinite retention of idempotency keys (keys are documented as eligible for removal after at least 24 hours; `[HISTORICAL EVIDENCE]` `PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md §6.4`). Replaying `CreateAsync` with an evicted key would create a **duplicate refund**.
- **Strict Prohibition on Blind Retries & Worker Creation:**
  - Every `PaymentRefundRequests` row persists an immutable `DispatchDeadlineUtc` (`CreatedAtUtc + DispatchWindow`, strictly `<< 24h`, recommended default `15 minutes`, configurable via `Refunds:DispatchWindowMinutes`).
  - `CreateRefundAsync` may only be called once on the interactive request transition `Reserved -> Dispatching` while `nowUtc <= DispatchDeadlineUtc`.
  - Background workers (`RefundReconciliationService` and `PaymentWebhookRetryService`) **MUST NEVER** call `CreateRefundAsync`.
  - Any subsequent refund attempt after a `Reserved`/`Dispatching`/`Unknown` failure requires **first** completing provider reconciliation (`ListAutoPagingAsync` + `ChargeService.GetAsync` + `GetRefundAsync` if `re_...` exists), resolving the prior request cleanly (`NeedsReview -> Failed` via `ConfirmExternalAbsence` only after cooling-off and balance verification), and then submitting a **new** `RefundRequest` with a new `Idempotency-Key` and new `ProviderIdempotencyKey`.
- **On `OperationCanceledException` (timeout), `HttpRequestException`, or 5xx `StripeException`:**
  - **NEVER** release the reservation.
  - **NEVER** generate a new `ProviderIdempotencyKey` or send a replacement refund request.
  - Persist `Status = Unknown` and schedule reconciliation.
  - Recovery uses `RefundService.ListAutoPagingAsync(new RefundListOptions { Charge = req.VerifiedChargeReference })` to search for `Metadata["gearix_refund_request_id"] == req.Id.ToString("D")` (and discovers any external refunds on the Charge). If found, bind `ProviderRefundReference` and retrieve via `GetAsync`. If not found within `MaxAutoProbeAttempts` / recovery ceiling, escalate to `NeedsReview` (`ProbeLimitReached`) with the reservation retained.

---

## 11. Refund Webhooks and Event Processing

### 11.1 Preserving the Phase 2 Closure Boundary

**[VERIFIED SOURCE]**
- `Shopify.Api/Services/PaymentWebhookRetryService.cs` (Phase 2 worker) claims rows from `PaymentWebhookEvents` and calls `IPaymentService.ProcessWebhookEventAsync(claim, stoppingToken)` (`PaymentWebhookRetryService.cs:54-55`). It contains **no** event-type branching.
- Event-type filtering (`PaymentService.cs:89-90`) and event-type routing (`PaymentService.cs:115-184`) live inside `Shopify.Application/Services/PaymentService.cs`, while raw-body reading lives in `StripeWebhookController.cs`.

**[PROPOSED ARCHITECTURE]**
- **`PaymentWebhookRetryService.cs`, `IPaymentWebhookInboxRepository` lease/claim SQL (`PaymentRepository.cs:401-480`), `PaymentWebhookRetryPolicy.cs`, and `StripeWebhookController.cs` remain 100% UNMODIFIED.**
- Extension points (strictly scoped to `PAY-06`):
  1. `StripePaymentGateway.VerifyWebhook(string rawBody, string signature)` adds a `Refund` pattern arm for `ev.Data?.Object is Stripe.Refund refund` (checking `!refund.Livemode`, extracting `refund.Id`, `refund.ChargeId`, `refund.PaymentIntentId`, `refund.Amount`, `refund.Currency`, `refund.Status`, and `refund.Metadata["gearix_refund_request_id"]`), while keeping existing `ev.Context` and `ev.Account` direct-account checks intact.
  2. `PaymentService.ProcessWebhookAsync` extends its allowlist to accept `"refund.created"`, `"refund.updated"`, `"refund.failed"` (only when refund feature/schema is enabled; if disabled, either persist as `Received` for later or treat per `Refunds:Enabled` gate — recommended: persist only when `Refunds:SchemaReady == true`, otherwise unsupported metric).
  3. `PaymentService.ProcessWebhookEventAsync` delegates `claim.EventType.StartsWith("refund.", StringComparison.Ordinal)` to `IRefundWebhookHandler.ProcessRefundWebhookEventAsync(claim, cancellationToken)`.

### 11.2 Event Correlation & Convergence

1. **Event Registration (`PaymentWebhookEvents`):**
   - `ProviderEventId` uniqueness (`UX_PaymentWebhookEvents_Provider_ProviderEventId`) deduplicates identical Stripe event deliveries.
   - `ProviderObjectReference` stores `refund.Id` (`re_...`).
   - `VerifiedOrderId` and `VerifiedIntentReference` store metadata `gearix_order_id` and `refund.PaymentIntentId` as unverified correlation hints (validated later against retrieved Stripe resources, never trusted alone).
2. **Webhook Processing (`ProcessRefundWebhookEventAsync`):**
   - Verify lease ownership via `inbox.IsClaimCurrentAsync(claim, now, cancellationToken)` (throw `PaymentWebhookLeaseLostException` if expired).
   - Retrieve authoritative `Refund` from Stripe via `GetRefundAsync(claim.ProviderObjectReference)`.
   - Retrieve `PaymentIntent` / `Charge` (or verify against `PaymentRefundRequests.VerifiedChargeReference`).
   - Correlate to local `RefundRequest` (acquired under `Orders -> OriginalCharge -> RefundRequests -> ExternalProviderRefunds` lock with `StringComparison.Ordinal` checks):
     - Match by `ProviderRefundReference == refund.Id` OR by `Metadata["gearix_refund_request_id"]`, AND check whether `PaymentTransactions` already owns `ProviderTransactionReference == refund.Id` or `ExternalProviderRefunds` already owns `ProviderRefundReference == refund.Id`.
     - If **both** `ProviderRefundReference` and `Metadata["gearix_refund_request_id"]` exist and disagree -> throw `PaymentWebhookReviewException("RefundCorrelationMismatch")` (moves event to `NeedsReview` via worker).
     - If **no** local `RefundRequest` (and no `PaymentTransaction`) matches (e.g., an external Stripe Dashboard refund!):
       - Locate original `PaymentTransaction` (`Charge`) by `ProviderChargeReference == refund.ChargeId` (or via `PaymentIntentId`).
       - If found, upsert `ExternalProviderRefunds` under `Order -> OriginalCharge -> ExternalRefunds` lock (never inserting if a `PaymentTransaction` or `RefundRequest` already owns `refund.Id`), recompute capacity, mark `Order.PaymentStatus = RequiresReview`, and complete the webhook event as `Processed` (with `SafeDiagnosticCode = "ExternalRefundRecordedForReview"`).
       - If no original Charge exists in Gearix -> mark webhook event `NeedsReview` (`UnknownChargeForRefundEvent`).
   - If matched to a local `RefundRequest`:
     - Validate `refund.Livemode == false`, `refund.ChargeId == req.VerifiedChargeReference`, `refund.PaymentIntentId == req.VerifiedPaymentIntentReference`, `refund.Amount == req.AmountMinor`, `refund.Currency == req.CurrencyCode`.
     - Any mismatch moves **both** the `RefundRequest` and the `PaymentWebhookEvent` to `NeedsReview`.
     - Otherwise, acquire locks (`Order -> OriginalCharge -> RefundRequests -> PaymentWebhookEvents`), verify lease (`RowVersion` + `NextAttemptAtUtc > nowUtc`), apply `RefundStateMachine` transition based on the **retrieved** `Refund.Status` (`succeeded`/`failed`/`canceled`/`pending`), write `PaymentTransaction` if `succeeded`, append `PaymentRefundTransitions`, and mark `PaymentWebhookEvent` as `Processed`.
3. **Handling `charge.refunded`:**
   - Do **not** add `charge.refunded` as an independent refund-creation trigger in `PaymentService.ProcessWebhookAsync`. Because `charge.refunded` carries cumulative `amount_refunded` rather than an individual atomic refund delta, processing both `charge.refunded` and `refund.created`/`refund.updated` would risk double-counting. All Gearix and external refunds are tracked individually by `re_...` (`Stripe.Refund`).

---

## 12. API Contracts and Error Handling

### 12.1 Endpoints

Dedicated controller: `AdminRefundsController` (in `Shopify.Api/Controllers/`), decorated with `[ApiController]` and `[Authorize(Policy = "FinancialRefund")]`.

| Method & Route | Purpose | Request / Headers | Response Statuses |
|---|---|---|---|
| `GET /api/admin/orders/{orderId:int:min(1)}/refund-capacity` | Inspect original captured Charge(s) & authoritative per-charge refundable balance (triggers outside-lock Stripe Charge/Refund check). | Auth JWT (`FinancialRefund`) | `200 OK`, `401`, `403`, `404`, `502`, `503` |
| `POST /api/admin/orders/{orderId:int:min(1)}/refunds` | Initiate a full or partial refund against a specific original Charge transaction. | Header: `Idempotency-Key` (1–128 chars)<br/>Body: `CreateRefundRequestDto` | `201 Created` (terminal/succeeded), `202 Accepted` (`Pending`/`Unknown`), `200 OK` (idempotent replay), `400`, `401`, `403`, `404`, `409`, `422`, `502`, `503`, `504` |
| `GET /api/admin/orders/{orderId:int:min(1)}/refunds` | Paginated refund request history for an order (`page`, `pageSize` 1–50) + external refunds summary. | Query: `page=1`, `pageSize=20` | `200 OK`, `400`, `401`, `403`, `404` |
| `GET /api/admin/orders/{orderId:int:min(1)}/refunds/{refundRequestId:guid}` | Detailed status + append-only transition timeline for a refund request. | Auth JWT (`FinancialRefund`) | `200 OK`, `401`, `403`, `404` |
| `POST /api/admin/orders/{orderId:int:min(1)}/refunds/{refundRequestId:guid}/reconcile` | Manual provider refresh for `Pending`/`Unknown`/`Dispatching` refund request (`EnableRateLimiting("payment-reconcile")`). | Empty body (`RequestSizeLimit(1024)`) | `200 OK`, `401`, `403`, `404`, `409`, `502`, `503`, `504` |
| `POST /api/admin/orders/{orderId:int:min(1)}/refunds/{refundRequestId:guid}/resolve-review` | Authorized manual resolution of a `NeedsReview` refund request after evidence verification. | Body: `ResolveRefundReviewRequestDto` | `200 OK`, `400`, `401`, `403`, `404`, `409`, `502`, `503` |

### 12.2 DTO Contracts (C# / camelCase JSON)

```csharp
public sealed record CreateRefundRequestDto(
    Guid OriginalTransactionId,
    long AmountMinor,
    string Currency,          // Must equal "EGP"
    string ReasonCategory,    // Controlled taxonomy
    string ReasonDetail);     // Normalized 10..500 chars

public sealed record RefundRequestResponseDto(
    Guid RefundRequestId,
    int OrderId,
    Guid OriginalTransactionId,
    long AmountMinor,
    string Currency,
    string Status,            // Reserved | Dispatching | Pending | Unknown | Succeeded | Failed | Canceled | NeedsReview
    string ReasonCategory,
    string? SafeDiagnosticCode,
    string? ProviderRefundReference,   // Safe opaque ID (re_...) only when known
    Guid? ResultTransactionId,
    DateTime CreatedAtUtc,
    DateTime UpdatedAtUtc,
    DateTime? ResolvedAtUtc);

public sealed record ChargeRefundCapacityResponseDto(
    int OrderId,
    Guid OriginalTransactionId,
    string Currency,
    long OriginalCapturedMinor,
    long SuccessfulRefundsMinor,
    long PendingRefundsMinor,
    long UnknownRefundsMinor,
    long VerifiedExternalRefundsMinor,
    long AvailableRefundMinor,
    bool IsEligibleForRefund,
    bool RequiresReview,
    IReadOnlyList<string> BlockingReasons,
    DateTime VerifiedAtUtc);

public sealed record ResolveRefundReviewRequestDto(
    string ResolutionAction,  // "VerifyProviderOutcome" | "ConfirmExternalAbsence"
    string ReviewNote);       // Normalized 10..500 chars
```

### 12.3 Machine-Readable Error Codes (`ProblemDetails.Extensions["code"]`)

Consistent with Phase 3 (`PaymentsController.ToProblem`, `PaymentsController.cs:59-64`):

| Scenario | HTTP Status | `code` |
|---|---|---|
| Missing/malformed input, invalid amount/currency/reason, missing `Idempotency-Key` | `400 Bad Request` | `refund_invalid_request` / `refund_reason_invalid` |
| Missing/invalid JWT | `401 Unauthorized` | `unauthorized` |
| Authenticated user lacks `FinancialRefund` policy (customer, `CatalogAdmin`, generic `Admin`) | `403 Forbidden` | `forbidden` |
| Order, Original Charge, or RefundRequest not found (or order/charge ID mismatch) | `404 Not Found` | `refund_target_not_found` |
| `RequestedAmountMinor > AvailableRefundMinor` | `409 Conflict` | `refund_insufficient_balance` |
| Exact duplicate request (`SameKey + SameFingerprint`) | `200 OK` (or `202 Accepted` if in-flight) | *(Returns existing `RefundRequestResponseDto`, no new mutation)* |
| Same `Idempotency-Key` reused with changed Charge, Amount, Currency, or Reason | `409 Conflict` | `refund_idempotency_conflict` |
| Original Charge uncaptured, failed, disputed, currency/account mismatch, or `Order.PaymentStatus == RequiresReview` | `409 Conflict` | `refund_charge_ineligible` |
| Stripe network unreachable / 5xx before request dispatch | `502 Bad Gateway` / `503 Service Unavailable` | `refund_provider_unavailable` |
| Timeout / ambiguous result after `Dispatching` (reservation retained in `Unknown`) | `202 Accepted` or `504 Gateway Timeout` (with `refundRequestId` + `status=Unknown`) | `refund_outcome_unknown` |
| Conflict/negative balance/mismatched evidence moved request to `NeedsReview` | `409 Conflict` | `refund_requires_review` |
| Attempt to mutate or re-resolve an already `Succeeded`/`Failed`/`Canceled` refund | `409 Conflict` | `refund_already_terminal` |
| `Refunds:Enabled == false` or `Refunds:SchemaReady == false` | `503 Service Unavailable` | `refunds_unavailable` |

### 12.4 Redaction & Diagnostic Safety

- **Never return or log:** Stripe Secret Keys (`sk_test_...`, `rk_test_...`), Webhook Signing Secrets (`whsec_...`), raw Stripe JSON payloads, Checkout Session URLs, customer card details/last4/fingerprints, or customer street/phone snapshots.
- **Logs & Metrics (`PaymentLifecycleMetrics`):** Log only `RefundRequestId`, `OrderId`, `OriginalTransactionId`, `Status`, bounded `SafeDiagnosticCode`, `ActorUserId` (in secure audit logs only, never as a Prometheus/Meter tag!), and `HttpContext.TraceIdentifier`.

---

## 13. Flutter and Administrative Experience

### 13.1 Current Flutter Assessment

**[VERIFIED SOURCE]**
- `lib/app.dart` defines routes strictly for customer shopping, cart, checkout, and order tracking (`AppRoutes.orders`, `AppRoutes.orderDetails`). There are **no** admin routes, **no** role claims parsed from `AuthSession`, and **no** refund UI.
- `lib/models/order_summary.dart:20-30` already includes `OrderPayment.partiallyRefunded` and `OrderPayment.refunded`, and `lib/screens/orders/order_presentation.dart:29-37` maps them to localized labels (`l.ordersPartialRefund`, `l.ordersRefunded`).
- However, `lib/models/order_summary.dart:42-45` rejects negative numbers (`value >= 0`), and `lib/models/settlement_decision.dart:72-84` rejects `PartiallyRefunded` and `Refunded` if `PaymentSettlementService` were ever to emit them!

### 13.2 Separation of Customer Experience vs Administrative Capability

1. **Customer-Facing Flutter App (No Refund Initiation):**
   - Customers **must never** see or trigger refund-initiation controls, admin reasons, or internal audit trails.
   - Customer `OrderDetailsScreen` and `OrdersScreen` remain read-only for refund state: they display `PartiallyRefunded` / `Refunded` badges (`OrderDisplay.paymentLabel`) and (when Payment History is fetched) a customer-safe list of verified `Refund` transactions (`amount`, `currency`, `verifiedAtUtc`, `status = Succeeded`).
   - Update `SettlementDecision.validateConsistency()` (`settlement_decision.dart`) only when/if `OD-01` authorizes returning `PartiallyRefunded`/`Refunded` settlement statuses, and ensure `OrderSummary` handles `null` `confirmedPaidAmount`/`remainingAmount` safely (which `_optionalMoney` already supports!).
2. **Administrative Refund Experience (Separate Admin Surface or Explicitly Policy-Gated Admin Console):**
   - Because Gearix's Flutter app is currently a pure customer storefront, **Owner Decision `OD-10`** must choose between:
     - *(Recommended)* **Dedicated Admin Web/Internal Console** (or isolated admin route module in Flutter Web guarded by server-verified capability probe `GET /api/admin/auth/capabilities`), never bundled into customer mobile builds if possible, and **always** enforced server-side by `[Authorize(Policy = "FinancialRefund")]`.
   - **Required Admin Workflow States (if implemented in Flutter Web Admin Console):**
     1. **Order & Charge Inspection View:** Displays Order ID, `Order.Status`, `Order.PaymentStatus`, verified original Charge (`OriginalCapturedMinor`), `SuccessfulRefundsMinor`, `PendingRefundsMinor`, `UnknownRefundsMinor`, `VerifiedExternalRefundsMinor`, and `AvailableRefundMinor`. If `RequiresReview` or `AvailableRefundMinor <= 0`, the Initiate button is disabled with clear blocking reasons.
     2. **Partial vs Full Refund Selector:** Radio toggle (`Full Remaining Balance` vs `Custom Partial Amount`), enforcing `1 <= minor <= AvailableRefundMinor` client-side (re-validated authoritatively on server).
     3. **Mandatory Reason Form:** Dropdown for `ReasonCategory` + text input (`10..500` chars) for `ReasonDetail`.
     4. **Explicit Confirmation Dialog:** Displays exact Charge ID, Order ID, Refund Amount in EGP, remaining balance after refund, and explicit warning: *"Refunding does NOT automatically restock inventory or cancel fulfillment."*
     5. **In-Flight / `Pending` / `Unknown` Presentation:** Clear non-terminal banner ("Provider verification in progress — capacity remains reserved. Do NOT submit a duplicate refund.") + safe **Reconcile Status** button (calls `POST .../reconcile` using the same `refundRequestId`, never `POST .../refunds` with a new key!).
     6. **`NeedsReview` Presentation:** Highlighted warning card showing `SafeDiagnosticCode`, transition timeline, and (for authorized reviewers) the `Resolve Review` action requiring provider verification.
     7. **Refund History Timeline:** Shows every `RefundRequest` and append-only `PaymentRefundTransitions` entry with actor ID, timestamps (UTC converted to local display with UTC tooltip), reason category, and terminal transaction link.

---

## 14. Business and Commerce Rules

1. **Order `PaymentStatus` Transitions:**
   - Verified partial refund (`SuccessfulRefundsMinor > 0` and `SuccessfulRefundsMinor < OriginalCapturedMinor`) -> `Order.PaymentStatus = PaymentStatuses.PartiallyRefunded` (unless already `RequiresReview`).
   - Verified full refund (`SuccessfulRefundsMinor == OriginalCapturedMinor` and zero active/unknown exposure) -> `Order.PaymentStatus = PaymentStatuses.Refunded` (unless already `RequiresReview`).
   - Any negative refundable balance, conflicting reference, or unlinked external refund -> `Order.PaymentStatus = PaymentStatuses.RequiresReview`.
2. **Order `Status` (Fulfillment) Preservation:**
   - A successful refund **must NOT** mutate `Order.Status` (`Confirmed`, `Processing`, `Shipped`, `Delivered`) automatically, except to **block unshipped fulfillment dispatch**! Specifically, `PaymentSettlementService.Decide` (`PaymentSettlementService.cs:24-25`) already sets `CanFulfill = false` whenever `Reversed(order.PaymentStatus)` or any `Refund` transaction exists, preventing `Confirmed` orders from being shipped after a refund.
3. **Inventory Non-Restoration Invariant:**
   - **Inventory restoration MUST NOT happen automatically when a refund succeeds or when a refund webhook arrives.**
   - *Rationale:* A refund may be a goodwill partial adjustment, a damaged-item refund (unsellable goods), or issued after shipment. Automatically incrementing `Product.StockQuantity` on refund would corrupt physical warehouse stock!
   - Restocking (`ProductController.Restock` / `AdjustStock` or a future Phase 4+ RMA/Cancellation workflow) requires a separate, explicit commerce policy and warehouse/admin action (`OD-09`).
4. **Disputed / Chargeback Charges:**
   - If Stripe `charge.Disputed == true`, refund initiation must fail closed (`refund_charge_disputed` / `RequiresReview`) so Gearix does not issue a voluntary refund on top of an active card network chargeback.
5. **Payment History & Customer Notifications:**
   - `PaymentRepository.GetHistoryAsync` includes verified `Succeeded` `Refund` rows in `Transactions` (already ordered by `VerifiedAtUtc`, `PaymentRepository.cs:132-141`). Pending/Unknown/Failed `RefundRequest` rows are **never** shown as completed financial transactions in customer history.
   - Customer refund confirmation email/notification (not yet present in codebase) should fire **only** after `RefundRequest.Status == Succeeded` is committed, never on `Reserved` or `Pending` (`OD-09`).

---

## 15. Failure Recovery and Operations

| Condition | Auto-Recoverable? | Escalation Criteria & Reservation Rule | Procedure & Invariant |
|---|---|---|---|
| **`Reserved` Past `DispatchDeadlineUtc`** | **No (Auto-Escalates)** | Escalates immediately when `nowUtc > DispatchDeadlineUtc` (`DispatchWindowExpired`); **reservation HELD**. | `RefundReconciliationService` checks `ListAutoPagingAsync` once for safety, transitions `Reserved -> NeedsReview` (never calls `CreateAsync`). |
| **`Pending` (`requires_action` / `pending`)** | **Yes (Bounded)** | Escalates to `NeedsReview` (`PendingTimeoutReached`) if still non-terminal after `MaxPendingDuration` (e.g. `72h`) or conflicting evidence; **reservation HELD**. | `RefundReconciliationService` polls `GetAsync(ProviderRefundReference)` on exponential backoff (`30s -> 1800s`) and/or `refund.updated`/`refund.failed` webhook arrives. |
| **`Unknown` (timeout / 5xx / crash during `Dispatching`)** | **Read-Only Discovery Only (Bounded)** | Escalates to `NeedsReview` (`ProbeLimitReached`) after `MaxAutoProbeAttempts` (`12`) or `MaxUnknownDuration` (`30m`); **reservation NEVER auto-released**. | Worker executes `ListAutoPagingAsync(Charge)` matching `Metadata["gearix_refund_request_id"]` (plus `GetAsync` if found). **Zero `CreateAsync` calls from worker.** |
| **Provider Timeout on `CreateAsync`** | **Read-Only Discovery / Review** | Same as `Unknown`; **reservation HELD**. | Caller receives `202`/`504` with `RefundRequestId` and `Status=Unknown`. Client/admin polls `GET .../refunds/{id}` or calls `POST .../reconcile` — **never** generates a new `Idempotency-Key`. |
| **Missing Webhook** | **Yes** | Bounded by `Pending`/`Unknown` escalation ceilings above. | `RefundReconciliationService` converges `Pending`/`Unknown` via `RefundService.GetAsync` + `ListAutoPagingAsync` even if Stripe webhook delivery fails. |
| **Duplicate / Out-of-Order Webhooks** | **Yes** | Escalates to `NeedsReview` only on identifier/amount/currency conflict. | `PaymentWebhookEvents` unique `(Provider, ProviderEventId)` deduplicates identical events; distinct out-of-order events retrieve current `Refund` via `GetAsync` and apply `RefundStateMachine` idempotently under lock (`ExternalProviderRefunds` retired/linked atomically if present). |
| **External Stripe Dashboard Refund** | **No (Blocks Capacity; Escalates)** | Immediate `Order.PaymentStatus = RequiresReview`; **capacity subtracted permanently until terminal failure/resolution**. | Discovered during pre-reservation `ListAutoPagingAsync` or `refund.*` webhook with no matching `PaymentRefundRequests`/`PaymentTransactions`. Persisted in `ExternalProviderRefunds` (`CountsAgainstCapacity = true`). Blocks new refunds if `AvailableRefundMinor < requested` or `NegativeCapacity`. |
| **Provider / Ledger / Cross-Table Discrepancy** | **No** | Immediate escalation (`ReferenceMismatch`, `AmountMismatch`, `NegativeCapacity`, `DuplicateProviderRefundDetected`); **reservation HELD**. | Moves `RefundRequest` and `Order.PaymentStatus` to `NeedsReview`. Blocks all new refunds on that Charge. |
| **`NeedsReview` Manual Resolution** | **No (Authorized Human `FinancialRefund` Required)** | Reservation remains **HELD** indefinitely until resolution completes. | Authorized admin (distinct reviewer if dual-control `OD-03`/`OD-13` applies) invokes `POST .../resolve-review` with mandatory normalized `ReviewNote` (`10..500` chars):<br/>• **`VerifyProviderOutcome`:** Executes live `GetRefundAsync` (or `ListAutoPagingAsync` -> `GetRefundAsync`), deriving `Succeeded`/`Failed`/`Canceled` strictly from retrieved Stripe evidence.<br/>• **`ConfirmExternalAbsence`:** Permitted **only** when `ProviderRefundReference == NULL`, `nowUtc >= req.CreatedAtUtc + MinAbsenceCoolingPeriod` (e.g., `30 minutes`, strictly `> DispatchDeadlineUtc`), AND live `ListAutoPagingAsync` + `ChargeService.GetAsync` prove zero matching Stripe refund and `charge.AmountRefunded == localSettledTotal` before transitioning `NeedsReview -> Failed` (releasing reservation). |
| **Audit Investigation** | **Read-Only** | N/A | Query `PaymentRefundRequests` joined with `PaymentRefundTransitions` ordered by `SequenceNumber`, `ExternalProviderRefunds`, and `PaymentWebhookEvents` by `ProviderObjectReference = re_...`. |

---

## 16. Complete Test and Verification Strategy

All tests below are **future verification specifications** (none implemented or executed in this blueprint).

### 16.1 Unit Tests (Pure Domain/Application + Fake Gateway)

| Test Name | Scenario & Assertion |
|---|---|
| `U4_RefundCapacity_ReservesSuccessfulPendingAndUnknownAmounts` | Original 10000 minor (`100.00 EGP`); Succeeded 3000, Pending 2000, Unknown 0 -> `AvailableRefundMinor == 5000`; allow 5000, reject 5001. |
| `U4_RefundCapacity_IncludesVerifiedExternalRefunds` | Original 10000; Succeeded 3000, External 4000 -> `AvailableRefundMinor == 3000`. |
| `U4_RefundCapacity_NegativeBalanceAndUnknownMismatchFailClosed` | External 6000 + Local 5000 = `-1000` -> never clamped to 0, `RequiresReview == true`, `CanRefund == false`. |
| `U4_RefundCapacity_CrossTableDuplicateProviderRefundFailsClosed` | Same `re_...` present in both `PaymentTransactions` and active unlinked `ExternalProviderRefunds` -> flags `DuplicateProviderRefundDetected`, `RequiresReview == true`, `CanRefund == false`. |
| `U4_RefundCapacity_CheckedArithmeticPreventsOverflow` | Near-`long.MaxValue` synthetic corrupt inputs throw/fail closed cleanly without silent wrap-around. |
| `RefundChargeValidation_RejectsFailedUncapturedDisputedOrPiOnlyCharge` | Rejects `Charge` with `Status != succeeded`, `Paid == false`, `Captured == false`, `Disputed == true`, or missing `ch_...` ID. |
| `RefundChargeValidation_RejectsPiToChargeMismatchAndMultipleCharges` | Rejects when `Charge.PaymentIntentId != pi.Id`, `LatestChargeId != charge.Id`, or >1 succeeded charge exists on PI. |
| `RefundChargeValidation_RejectsCurrencyAmountAndOrderAttemptMismatch` | Rejects foreign currency, `AmountCaptured != originalTx.AmountMinor`, or metadata `gearix_order_id`/`gearix_payment_attempt_id` mismatch. |
| `RefundChargeValidation_RejectsLiveModeAndConnectAccountContext` | Rejects `livemode == true`, `charge.OnBehalfOfId != null`, `charge.TransferData != null`, or webhook `Account != null` / `Context != null`. |
| `RefundStateMachine_PermitsAndForbidsExpectedTransitions` | Exhaustive matrix over all 9 states: `Succeeded`/`Failed`/`Canceled` immutable; `Unknown` timeout goes to `NeedsReview` (never `Failed`); `Reserved` past `DispatchDeadlineUtc` goes to `NeedsReview`; `Dispatching -> Succeeded` requires retrieved evidence. |
| `RefundIdempotency_SameKeySameFingerprintReusesAndChangedConflicts` | Same `(OriginalTx, KeyHash, Fingerprint, Actor)` returns existing request; changed amount, currency, charge, or reason throws `409` (`refund_idempotency_conflict`). |
| `RefundIdempotencyWindow_RejectsDispatchPastDeadlineAndWorkerNeverCallsCreate` | Proves `MarkDispatchingAsync` rejects `nowUtc > DispatchDeadlineUtc` into `NeedsReview` (`DispatchWindowExpired`), and `RefundReconciliationService` issues zero `CreateAsync` calls across `Reserved`, `Dispatching`, and `Unknown`. |
| `RefundProviderValidator_RequiresExactIdChargeIntentAmountCurrencyMode` | Matrix verifying `GetRefundAsync` rejects mismatched `Id`, `ChargeId`, `PaymentIntentId`, `Amount`, `Currency`, `Livemode`, or `Metadata["gearix_refund_request_id"]`. |
| `RefundProviderValidator_Http2xxCreateAloneNeverWritesSucceededLedger` | Fake HTTP handler returns `200 OK` on `POST /v1/refunds` with `status: "pending"` or followed by `GetAsync` `404`/`500` -> zero `PaymentTransaction` written. |
| `RefundTransitionAudit_IsAppendOnlyAndRedactsSecretsAndPii` | Verifies every transition appends sequential `PaymentRefundTransitions` row; logs/metrics contain zero `sk_test_`, `whsec_`, card data, or raw webhook JSON. |

### 16.2 SQL Server Integration Tests (Isolated Disposable DB Only)

Executed exclusively against verified local isolated DB (`GearixCheckoutIntegrationTest` via `SqlTestDatabase.OpenAsync()` pattern, run-scoped prefix cleanup in `finally`):

| Test Name | Scenario & Assertion |
|---|---|
| `I6_SqlServerRefundLifecycle_FullFlowWritesSingleLinkedTransaction` | `Reserved -> Dispatching -> Pending -> Succeeded` creates exactly 1 `PaymentTransaction` (`Type=Refund`, `RelatedTransactionId=OriginalCharge.Id`), updates `Order.PaymentStatus`, appends 4 `PaymentRefundTransitions`. |
| `I6_SqlServerRefund_PendingThenFailedReleasesCapacityForRetry` | `Pending` holds capacity (`Available == 0`); `refund.failed` + `GetAsync(failed)` transitions to `Failed` and restores capacity; subsequent new request succeeds. |
| `C6_SqlServerRefundConcurrency_ParallelRequestsCannotExceedOriginalCharge` | Two independent `DbContext` connections with explicit barrier before lock simultaneously request `7000` against `10000` captured charge -> exactly **1** reserves (`Reserved`), **1** fails (`409` `refund_insufficient_balance`), total reserved + succeeded <= `10000`. |
| `C6_SqlServerRefundConcurrency_ConcurrentPartialAndFullRefundRace` | Concurrent `3000` partial and `10000` full requests against `10000` charge -> either `3000` wins (leaving `7000`, `10000` rejected) or `10000` wins (`3000` rejected); zero over-refund. |
| `SqlServerRefundConcurrency_TwoRequestsCompetingForRemainingBalance` | Charge `10000`, prior succeeded `6000`, two concurrent `4000` requests -> exactly 1 wins. |
| `SqlServerRefundUnknownResult_RetainsReservationAcrossWorkerRestart` | Simulated crash/timeout sets `Unknown`; simulated new worker instance reloads DB and verifies `AvailableRefundMinor` still subtracts `Unknown` amount. |
| `SqlServerRefundFailure_RollsBackRequestLedgerOrderAndAuditAtomically` | Fault injected mid-commit rolls back `PaymentTransaction`, `PaymentRefundRequests`, `Order.PaymentStatus`, and `PaymentRefundTransitions` together. |
| `SqlServerRefundUniqueConstraints_RejectDuplicateProviderRefAndResultTx` | Attempting to insert a second `PaymentTransaction` for same `(Provider, re_...)` or second `RefundRequest` claiming same `ResultTransactionId` fails with SQL `2601`/`2627`. |
| `SqlServerRefundWebhook_DuplicateAndOutOfOrderEventsConvergeToOneTransaction` | Duplicate `refund.updated` and out-of-order `refund.created` after `refund.updated` (`succeeded`) produce exactly 1 `PaymentTransaction` and `Processed` webhook events. |
| `SqlServerRefundConstraints_RejectCrossOrderAttemptProviderAndCurrency` | Direct SQL/EF attempt to insert `PaymentRefundRequests` or `ExternalProviderRefunds` with mismatched `OrderId`, `PaymentAttemptId`, `Provider`, or `CurrencyCode` is rejected by the stable 5-column composite FK; `RefundRepository` rejects `OriginalTransaction.Type != 'Charge'` or `Status != 'Succeeded'` under lock! |
| `SqlServerRefundDeduplication_CrossTableExclusivityPreventsDoubleCounting` | Simultaneous webhook (`refund.updated`), poll (`GetAsync`), and early `ExternalProviderRefunds` discovery for the same `re_...` converge to exactly 1 `PaymentTransaction` (`Type='Refund'`), retire/link the external row (`CountsAgainstCapacity=false`), and never double-subtract capacity. |
| `SqlServerExternalConcurrency_ProviderRefusalPersistsExternalRefundAndLatchesReview` | Simulates external Stripe Dashboard refund racing between Step 1 and Step 4 (`charge_already_refunded`): verifies `ExternalProviderRefunds` is persisted, `Order.PaymentStatus` latches to `RequiresReview`, and negative capacity fails closed before/without leaving stale capacity. |
| `SqlServerRefundRecovery_ManualAbsenceRequiresCoolingAndVerifiedZeroBalance` | Verifies `ConfirmExternalAbsence` fails before `MinAbsenceCoolingPeriod` or when `charge.AmountRefunded` disagrees, and succeeds only after cooling-off + live `ListAutoPagingAsync` + `ChargeService.GetAsync` proof, writing append-only `ManualResolution` audit. |
| `SqlServerRefundIdempotency_RejectsKeyReuseWithChangedParameters` | Same `Idempotency-Key` with different `AmountMinor` or `ReasonDetail` throws `409` without mutating original request. |
| `SqlServerRefundLockOrder_NoDeadlocksUnderCompetingCheckoutAndSettlement` | Stress test interleaving `ReserveRefundAsync` / `ApplyVerifiedRefundStateAsync` with `PaymentRepository` reads/updates confirms `Orders -> PaymentTransactions -> PaymentRefundRequests` order produces zero deadlocks. |

### 16.3 Security & Contract Tests (`ApiFactory` / HTTP)

| Test Name | Scenario & Assertion |
|---|---|
| `RefundSecurity_RejectsAnonymousCustomerCatalogAdminAndGenericAdmin` | Anonymous (`401`), ordinary customer (`403`), `Admin` role / `CatalogAdmin` (`403`) all rejected on every `/api/admin/orders/*/refund*` route; only `FinancialRefundAdmin` (`200`/`201`/`202`/`409`). |
| `RefundSecurity_ActorCannotBeSpoofedAndReasonIsValidated` | Request body without/with spoofed user fields always records JWT-authenticated `RequestedByUserId`; empty/short reason returns `400 refund_reason_invalid`. |
| `RefundSecurity_EnforcesOrderAndChargeIsolation` | `RefundRequest` belonging to Order 1 requested via `/api/admin/orders/2/refunds/{id}` returns `404`. |
| `RefundSecurity_RejectsUnsignedOrTamperedRefundWebhook` | Invalid `Stripe-Signature`, expired timestamp, `livemode=true`, or `Account != null` returns `400` with zero `PaymentWebhookEvents` rows; valid event receipt alone does not settle without worker retrieval. |
| `RefundSecurity_ResponsesAndLogsRedactSecretsAndPii` | Inspects HTTP JSON and captured `ILogger` entries to prove zero `sk_test_`, `whsec_`, raw Stripe bodies, Checkout URLs, or card/address PII. |

### 16.4 Provider HTTP-Fake Tests

- All `StripeRefundGateway` tests inject a fake `HttpMessageHandler` via `IHttpClientFactory` (matching `StripePaymentTimestampTests.cs`), verifying exact Stripe REST paths (`/v1/payment_intents/{id}`, `/v1/charges`, `/v1/refunds`, `/v1/refunds/{id}`), `Idempotency-Key` HTTP header transmission, `maxNetworkRetries: 0`, and deterministic timeout/5xx/4xx handling **with zero real Stripe API calls**.

---

## 17. Traceable PAY-06 Acceptance Criteria

| Requirement / Plan Ref | Design Component | Implementation Work Item | Named Verification Test(s) | Measurable Acceptance Condition | Required Evidence |
|---|---|---|---|---|---|
| **PAY-06 / U4** Per-charge refundable capacity | `ChargeRefundCapacityCalculator` | Stage 1 | `U4_RefundCapacity_*` | `Available = Captured - Succeeded - Pending - Unknown - External`; negative/mismatch fails closed. | Passing unit test log (`0` failed/skipped) |
| **PAY-06** Dedicated financial authorization | `FinancialRefundAuthorizationHandler` | Stage 2 | `RefundSecurity_RejectsAnonymousCustomerCatalogAdminAndGenericAdmin` | Customer, `CatalogAdmin`, and generic `Admin` all receive `403`; actor ID from server identity only. | Passing `ApiSecurityTests` HTTP output |
| **PAY-06** Verified Charge ID without rewriting PI | `StripeRefundGateway.ResolveCapturedChargeAsync` + `PaymentTransaction.ProviderChargeReference` | Stage 3 | `RefundChargeValidation_*` | `pi_...` retained in `ProviderTransactionReference`; verified `ch_...` persisted separately. | Passing unit + SQL persistence test |
| **PAY-06 / M3** Durable request, audit & stable referential integrity | `PaymentRefundRequests`, `PaymentRefundTransitions`, `ExternalProviderRefunds` + stable 5-column identity composite FKs | Stage 4 | `SqlServerRefundConstraints_*`, `SqlServerMigrationVerificationTests` | Schema enforces positive bounds, EGP shape, immutable-identity composite FK (no mutable `Status` in FK), `DispatchDeadlineUtc`, and append-only audit. | Isolated DB migration + constraint test pass |
| **PAY-06** State machine, idempotency & retention guard | `RefundStateMachine`, `DispatchDeadlineUtc` | Stage 5 | `RefundStateMachine_*`, `RefundIdempotency_*`, `RefundIdempotencyWindow_*` | Terminal states immutable; `Unknown` never releases on timeout; worker never calls `CreateAsync`; dispatch blocked past deadline. | Passing unit test suite |
| **PAY-06 / C6** Zero over-refund under Gearix concurrency & external fail-closed | `RefundRepository` (`Serializable`, `Orders -> Charge -> RefundRequests -> ExternalProviderRefunds` `UPDLOCK, HOLDLOCK`) | Stage 6 | `C6_SqlServerRefundConcurrency_*`, `SqlServerRefundLockOrder_*`, `SqlServerExternalConcurrency_*` | Under concurrent Gearix requests, `Succeeded + Reserved + Unknown + External <= OriginalCapturedMinor` in 100% of runs; external race persists `ExternalProviderRefunds` and latches `RequiresReview`. | Passing isolated SQL concurrency test output |
| **PAY-06** Fake-testable Stripe refund adapter | `StripeRefundGateway` (`Stripe.net 53.2.0`) | Stage 7 | `RefundProviderValidator_*` | Create uses persistent `ProviderIdempotencyKey` only within `DispatchDeadlineUtc`; `GetAsync` required before `Succeeded`; Test Mode only. | Passing fake-HTTP unit tests |
| **PAY-06** Refund deduplication & webhook ingestion (Phase 2 worker untouched) | `PaymentService` allowlist + `RefundWebhookHandler` + cross-table exclusivity | Stage 8 | `I6_SqlServerRefundLifecycle_*`, `SqlServerRefundWebhook_*`, `SqlServerRefundDeduplication_*`, `RefundSecurity_RejectsUnsignedOrTamperedRefundWebhook` | `refund.created/updated/failed` converge to 1 `PaymentTransaction` with zero cross-table double counting; `git diff` on `PaymentWebhookRetryService.cs` is empty. | Passing SQL webhook/dedup tests + clean diff on Phase 2 worker |
| **PAY-06 / I6** Atomic finalization, recovery & payment history | `RefundRepository.ApplyVerifiedRefundStateAsync`, `RefundReconciliationService`, manual review endpoint | Stage 9 | `I6_SqlServerRefundLifecycle_*`, `I6_SqlServerRefund_PendingThenFailed*`, `SqlServerRefundRecovery_*` | Failed releases capacity; Succeeded writes 1 `PaymentTransaction` + updates `Order.PaymentStatus`; manual absence requires cooling-off + live proof; inventory unchanged. | Passing SQL lifecycle + recovery + inventory-unchanged assertions |
| **PAY-06** Admin API & UI | `AdminRefundsController` + Admin UI | Stage 10 | `RefundSecurity_*`, Admin UI widget/repository tests | Safe DTOs, stable error codes, redaction verified, customer cannot initiate refunds. | Passing API & Flutter test/analyze output |
| **PAY-06** Isolated SQL full verification | Full test suite on `GearixCheckoutIntegrationTest` | Stage 11 | All Unit + SQL + Security tests | 100% pass rate on isolated DB with before/after row-count & stock invariants verified. | Full test run report |
| **PAY-06** Stripe Test Mode E2E (Separate Approval) | Test-Mode Sandbox runbook | Stage 12 | `S_Refund_TestMode_PartialAndFull_E2E` | Real `cs_test_` -> `pi_...` -> `ch_...` -> `re_...` partial + full refund in Stripe Test Mode with real signed `refund.*` webhooks. | Separately approved Test Mode reconciliation report |

---

## 18. Phased Implementation Roadmap

*(For future authorized execution only. Each stage must pass its acceptance gate before starting the next.)*

| Stage | Scope & Exact Source Areas | Proposed Files / Components | Dependencies | DB / API / UI Changes | Tests & Acceptance Criteria | Rollback & Stop Conditions |
|---|---|---|---|---|---|---|
| **1. Financial Safety & Per-Charge Capacity Contract** | Pure per-charge capacity math, cross-table `re_...` deduplication check, & external fail-closed invariants.<br/>*Areas:* `Shopify.Application/Services/` | `ChargeRefundCapacityCalculator.cs`, `ChargeRefundContracts.cs` | Approval of `OD-01` (PAY-14 separation) | None | **Unit:** `U4_RefundCapacity_*`. **Accept:** Exact checked arithmetic, negative balance & duplicate `re_...` fail closed. | Delete new pure files. **Stop:** If any change touches `OrderPaymentBalanceCalculator` or `PaymentBalanceShadow`. |
| **2. Authorization & Audit Model** | `FinancialRefund` policy & normalized reason rules.<br/>*Areas:* `Shopify.Api/Auth/`, `Shopify.Api/Program.cs`, `Shopify.Application/` | `FinancialRefundAuthorization.cs`, `RefundReasonValidator.cs` | Approval of `OD-02`, `OD-03`, `OD-05`, `OD-13` | None (zero auto-granted permissions) | **Security/Unit:** `RefundSecurity_Rejects*`, reason validation. **Accept:** `CatalogAdmin` & `Admin` get `403`. | Revert policy registration. **Stop:** If generic `Admin` satisfies policy. |
| **3. Verified Charge Identity** | PI -> Charge resolution & direct-account checks.<br/>*Areas:* `Shopify.Application/`, `Shopify.Infrastructure/Services/` | `OriginalChargeEvidence.cs`, `StripeChargeResolutionValidator.cs`, `StripeRefundGateway` (read-only PI/Charge methods) | Approval of `OD-06`, `OD-07` | Prep for `PaymentTransaction.ProviderChargeReference` | **Unit/HTTP-Fake:** `RefundChargeValidation_*`. **Accept:** Rejects PI-only, multi-charge, live mode, Connect context. | Revert validator/gateway read methods. **Stop:** If historical `ProviderTransactionReference` values are mutated. |
| **4. Database Request, Reservation & Audit Schema** | Additive M3 tables, stable 5-column identity composite FKs (no mutable `Status`), `DispatchDeadlineUtc`, `ProviderChargeReference`.<br/>*Areas:* `Shopify.Domain/Entities/`, `Shopify.Infrastructure/Persistence/`, `Migrations/` | `RefundRequest.cs`, `RefundTransition.cs`, `ExternalProviderRefund.cs`, `AppDbContext.cs`, migration `AddRefundFoundationM3` | Stages 1–3; `OD-06` | **DB:** Additive tables/columns & indexes. No `Refunds:Enabled` yet. | **SQL:** `SqlServerMigrationVerificationTests`, `SqlServerRefundConstraints_*`. **Accept:** Stable identity composite FKs block cross-order/attempt/provider/currency without coupling to `Status`. | Run `Down` only on empty tables; otherwise stop writes and keep schema. **Stop:** If migration puts mutable `Status` in FKs, touches Phase 2 tables, or drops columns. |
| **5. Domain State Machine & Idempotency** | Pure lifecycle transitions, `DispatchDeadlineUtc` cutoff, & request fingerprinting.<br/>*Areas:* `Shopify.Application/Services/` | `RefundStateMachine.cs`, `RefundIdempotencyFingerprint.cs` | Stages 1, 2, 4; `OD-12` | None | **Unit:** `RefundStateMachine_*`, `RefundIdempotency_*`, `RefundIdempotencyWindow_*`. **Accept:** 100% transition coverage; `Unknown` & expired `Reserved` never auto-release or blindly dispatch. | Revert pure domain files. **Stop:** If any timeout transitions to `Failed` or permits post-deadline `CreateAsync`. |
| **6. SQL Concurrency & Atomic Reservation** | `Serializable` `Orders -> Charge -> RefundRequests -> ExternalProviderRefunds` locking, cross-table exclusivity, & atomic audit.<br/>*Areas:* `Shopify.Infrastructure/Services/` | `IRefundRepository.cs`, `RefundRepository.cs` | Stages 4, 5 | None | **SQL:** `C6_SqlServerRefundConcurrency_*`, `SqlServerRefundLockOrder_*`, `SqlServerRefundUnknownResult_*`, `SqlServerExternalConcurrency_*`. **Accept:** Zero over-refund under Gearix concurrency; external race latches `RequiresReview`; 0 deadlocks. | Disable `Refunds:Enabled`. **Stop:** If any lock order deviates from `Orders -> Charge -> RefundRequests`. |
| **7. Fake-Testable Stripe Refund Gateway** | `RefundService.CreateAsync/GetAsync/ListAutoPagingAsync` via `IHttpClientFactory` with zero SDK auto-retries.<br/>*Areas:* `Shopify.Infrastructure/Services/` | `IRefundGateway.cs`, `StripeRefundGateway.cs`, `DisabledRefundGateway.cs` | Stages 3, 5 | Config options `Refunds` (disabled by default) | **Provider HTTP-Fake:** `RefundProviderValidator_*`. **Accept:** `maxNetworkRetries=0`; `Create` alone never finalizes; `ListAutoPagingAsync` discovers external refunds. | Keep `DisabledRefundGateway` bound. **Stop:** If live keys or live responses accepted. |
| **8. Refund Webhook Correlation & Read-Only Worker** | Extend `PaymentService` allowlist + `RefundWebhookHandler` + `RefundReconciliationService` (read-only Stripe probes only, zero `CreateAsync`).<br/>*Areas:* `Shopify.Application/Services/`, `Shopify.Api/Services/` | `RefundWebhookHandler.cs`, `RefundReconciliationService.cs`, `PaymentService.cs` (dispatch only) | Stages 6, 7; `OD-12` | Inbox accepts `refund.created/updated/failed` | **SQL/Security:** `SqlServerRefundWebhook_*`, `SqlServerRefundDeduplication_*`, `RefundSecurity_RejectsUnsigned*`, `RefundIdempotencyWindow_*`. **Accept:** Zero `CreateAsync` from worker; Phase 2 `PaymentWebhookRetryService.cs` diff = 0 lines. | Revert allowlist/handler. **Stop:** If Phase 2 worker/lease/retry files are modified or worker calls `CreateAsync`. |
| **9. Verified Finalization, Recovery & Payment History** | Atomic `PaymentTransaction` (`Refund`) creation, cross-table `ExternalProviderRefunds` retirement, manual `NeedsReview` resolution, `Order.PaymentStatus`, & history.<br/>*Areas:* `RefundRepository.cs`, `PaymentRepository.cs` | `RefundService.cs`, history DTO updates (per `OD-01`) | Stages 6, 8; `OD-01`, `OD-04`, `OD-09`, `OD-12`, `OD-13` | Optional `PaymentHistoryResponse` refund summary per `OD-01` | **SQL:** `I6_SqlServerRefundLifecycle_*`, `SqlServerRefundRecovery_*`. **Accept:** Inventory untouched; `ConfirmExternalAbsence` enforces cooling-off + live proof; `PartiallyRefunded`/`Refunded` preserved. | Revert finalization/read projections. **Stop:** If `OrderPaymentBalanceCalculator` Shadow Mode is activated without PAY-14 approval. |
| **10. Administrative API & UI** | `AdminRefundsController` (including `resolve-review`), safe DTOs, Admin UI (and customer read-only display updates).<br/>*Areas:* `Shopify.Api/Controllers/`, `lib/` (per `OD-10`) | `AdminRefundsController.cs`, Admin UI screens/repos | Stages 2, 9; `OD-10` | **API:** `/api/admin/orders/{id}/refund*`; **UI:** Admin refund panel | **Security/Flutter:** `RefundSecurity_*`, Flutter widget/repo tests + `flutter analyze`. **Accept:** Zero secrets/PII leaked; customers cannot initiate. | Remove/disable controller route via `Refunds:Enabled=false`. **Stop:** If refund buttons appear in customer flows. |
| **11. Isolated SQL Verification** | Full regression + concurrency + dedup + recovery + migration + security verification on `GearixCheckoutIntegrationTest`. | Test execution only | Stages 1–10 | Isolated test DB only | Full Unit + SQL + Security + Flutter test runs pass with zero skipped assertions on new tests. | Halt promotion; fix defects before Stage 12. **Stop:** If any test targets non-isolated DB. |
| **12. Stripe Test Mode E2E (Separate Explicit Approval)** | Controlled Test-Mode Sandbox verification (1 full payment -> partial refund -> remaining full refund -> webhook verification -> external refund check). | Operational verification only | Stage 11 + **Explicit Owner Sandbox Approval** + `OD-07` | `Refunds:Enabled=true` in isolated Test Mode only | Real `ch_test_` -> `re_test_` partial & full refund lifecycle verified in SQL + Stripe Test Dashboard + signed webhooks. | Immediately set `Refunds:Enabled=false`, preserve all `Unknown`/`Pending` records for manual reconciliation. **Stop:** On any live key, ambiguous external state, or negative balance. |

---

## 19. Owner Decisions Register and Blockers

| ID | Decision / Question | Why It Matters | Available Options | Recommended Secure Default | Consequence of Not Deciding | Blocker Type |
|---|---|---|---|---|---|---|
| **`OD-01`** | **PAY-14 Separation vs Read Consistency:** How should `OrderSummaryResponse` and `PaymentSettlementService.Decide` behave for refunded orders while PAY-14 remains out of scope? | Currently `PaymentSettlementService.Decide` routes any `Refund` / `Reversed` order to `RequiresReview`, and `OrderCheckoutRepository` returns `null` for `ConfirmedPaidAmount`/`RemainingAmount`. | **A:** Keep existing customer `OrderSummaryResponse`/`PaymentSettlementService` untouched (PAY-14 completely isolated) and serve authoritative refund state from new Admin Refund endpoints + `PaymentHistoryResponse.Transactions`.<br/>**B:** Narrowly update `PaymentSettlementService.Decide` for verified refunded orders.<br/>**C:** Authorize PAY-14 separately first. | **Option A** (strictest PAY-14 boundary; zero risk of silently activating PAY-14). | Ambiguity in Stage 9 (`GetHistoryAsync`/`SettlementDecision` expectations on refunded orders). | **Blocks Stage 9 & Activation** `[BLOCKER]` |
| **`OD-02`** | **Refund Authorization Provisioning:** Who receives `FinancialRefundAdmin` and how is it assigned? | Generic `Admin` / `CatalogAdmin` must never authorize money movement. | **A:** Dedicated Identity Role `FinancialRefundAdmin` provisioned via offline secure admin CLI/script.<br/>**B:** Explicit Identity Claim `gearix:permission=financial:refund`. | **Option A** (`FinancialRefundAdmin` role via out-of-band bootstrap script, never auto-seeded in `Program.cs`). | No authorized actor can test or execute refunds; risk of insecure fallback to `Admin`. | **Blocks Stage 2 & Activation** `[BLOCKER]` |
| **`OD-03`** | **Second-Person Approval:** Do refunds (all, or above a specific EGP amount) require a second distinct approver (`ApprovedByUserId != RequestedByUserId`)? | Dual-control mitigates compromised single-admin credentials and human typo errors. | **A:** Single authorized `FinancialRefundAdmin` for all amounts.<br/>**B:** Dual-control above owner-defined threshold (e.g., X EGP).<br/>**C:** Dual-control for all refunds. | **Option B** with owner-supplied threshold (or **A** for initial Test Mode if single-operator team, configurable via `Refunds:SecondApproverThresholdMinor`). | Cannot finalize `Reserved -> Dispatching` workflow or schema usage of `ApprovedByUserId`. | **Blocks Stage 2/10 Policy Finalization** |
| **`OD-04`** | **External Stripe Dashboard Refunds:** If a refund is initiated outside Gearix in Stripe Dashboard, should Gearix block further refunds and require review (`NeedsReview`), or auto-record an `External` `PaymentTransaction`? | External refunds reduce Stripe's refundable balance independently of Gearix locks. | **A:** Persist in `ExternalProviderRefunds`, subtract from `AvailableRefundMinor`, mark Order `RequiresReview`, and require manual admin review.<br/>**B:** Auto-insert `PaymentTransaction` (`Refund`) on webhook discovery. | **Option A** (fail closed into `RequiresReview`; never silently synthesize local ledger entries without review). | Risk of silent ledger/order status divergence or over-refund attempts. | **Blocks Stage 9 & Activation** `[BLOCKER]` |
| **`OD-05`** | **Refund Reason Taxonomy:** What exact `ReasonCategory` enum values and Stripe `Reason` mappings (`duplicate`, `fraudulent`, `requested_by_customer`) are required by finance/support? | Mandatory normalized reasons are required for audit reporting and dispute defense. | Business-defined categories mapped safely to Stripe's 3 optional `RefundCreateOptions.Reason` values. | Use the 6 categories in §7.2 (`CustomerCancellation`, `DamagedOrDefective`, `WrongItemDelivered`, `FulfillmentShortage`, `OverchargeOrDuplicate`, `GoodwillAdjustment`). | Ad-hoc inconsistent reason strings across admin actions. | **Blocks Stage 2/5** |
| **`OD-06`** | **Original Charge Reference Persistence:** Approve adding nullable `PaymentTransaction.ProviderChargeReference` alongside `PaymentRefundRequests.VerifiedChargeReference`? | Legacy `ProviderTransactionReference` holds `pi_...` and cannot be rewritten; `ch_...` is needed for unique indexing and Stripe `RefundListOptions.Charge`. | **A:** Both additive `PaymentTransaction.ProviderChargeReference` + `PaymentRefundRequests` snapshot.<br/>**B:** `PaymentRefundRequests` snapshot only. | **Option A** (zero backfill, enforces unique `(Provider, ProviderChargeReference)` on Charges). | Schema design in Stage 4 cannot be frozen. | **Blocks Stage 4** `[BLOCKER]` |
| **`OD-07`** | **Direct Stripe Account Identity:** What is the exact Stripe Test Mode Account ID (`acct_...`), and are restricted-key (`rk_test_`) permissions verified for `Charges:Read`, `PaymentIntents:Read`, `Refunds:Read/Write`? | Source code cannot verify which Stripe account a secret key belongs to (`PHASE_4_REFUND_FOUNDATION_PRE_IMPLEMENTATION_AUDIT.md §4.9`). | **A:** Require `Stripe:ExpectedAccountId` validated via `AccountService` / preflight check before `Refunds:Enabled=true`.<br/>**B:** Secret-redacted manual preflight checklist only. | **Option A** (config-bound `acct_...` check in Test Mode preflight). | Cannot verify Test Mode requests target the intended Gearix Stripe account. | **Blocks Stage 12 / Activation** `[BLOCKER]` |
| **`OD-08`** | **Partial vs Full Refund Policy:** Are multiple partial refunds permitted per Charge, or only one full/partial refund? Are shipping fees refundable? | Determines whether `Order.PaymentStatus` supports `PartiallyRefunded` -> multiple requests -> `Refunded`. | **A:** Multiple partial refunds allowed up to `AvailableRefundMinor` (including shipping/tax at admin discretion).<br/>**B:** Full refund only.<br/>**C:** Partial allowed, excluding shipping. | **Option A** (architecture already supports multiple partial refunds safely via per-charge capacity locking). | Potential mismatch between technical flexibility and finance policy. | **Blocks Stage 10 UX** |
| **`OD-09`** | **Fulfillment, Cancellation & Inventory Consequences:** What manual operational workflow handles order cancellation or restocking after a refund? | Refunds must **not** auto-restore inventory; unshipped `Confirmed` orders become unfulfillable (`CanFulfill=false`). | **A:** Separate manual Admin Cancel & Restock workflow outside PAY-06.<br/>**B:** Future Phase 4B RMA/Restock feature. | **Option A** (explicitly decouple refund from inventory; document manual ops runbook). | Unshipped refunded orders may sit in `Confirmed` with reserved stock indefinitely without ops triage. | **Blocks Operational Activation** |
| **`OD-10`** | **Admin UI Surface:** Where will the Administrative Refund UI live? | Flutter app (`lib/`) is currently customer-only with zero admin screens. | **A:** Role-gated Admin section in Flutter Web.<br/>**B:** Separate internal Admin web app / Swagger+API initially while customer Flutter stays customer-only. | **Option B** for initial PAY-06 API verification, followed by **Option A** (Flutter Web-only admin route) if approved. | Unscoped Flutter changes or accidental exposure of admin UI in customer mobile builds. | **Blocks Stage 10 UI** |
| **`OD-11`** | **Audit Retention & Access Policy:** How long must `PaymentRefundRequests` and `PaymentRefundTransitions` be retained, and who may query audit logs? | Financial records and admin reason text are compliance-sensitive. | **A:** 7-year immutable retention, accessible only to `FinancialRefundAdmin` / `FinancialAudit`.<br/>**B:** Custom corporate retention schedule. | **Option A** (7 years, append-only, soft-redacted of customer PII). | Unclear data lifecycle/GDPR/compliance boundaries. | **Blocks Production Readiness** |
| **`OD-12`** | **Dispatch Window & External-Absence Cooling Period (`Challenge Review`):** What exact durations govern `DispatchWindowMinutes` (`Reserved -> Dispatching` cutoff), `MaxUnknownDurationMinutes`, `MaxPendingHours`, and `MinAbsenceCoolingMinutes` before manual `ConfirmExternalAbsence`? | Prevents premature release of in-flight Stripe refunds and prevents blind retries near Stripe's unguaranteed idempotency key retention limit. | **A:** `DispatchWindow = 15 min`, `MaxUnknown = 30 min` / `12` probes, `MaxPending = 72 hours`, `MinAbsenceCooling = 30 min` (strictly `> DispatchWindow`).<br/>**B:** Owner-tuned durations strictly `<< 24h` for dispatch. | **Option A** (conservative, strictly bounded well inside 24h retention). | Ambiguity in Stage 5/8/9 timeout constants and premature manual release risk. | **Blocks Stage 5 & Activation** |
| **`OD-13`** | **Distinct Reviewer Enforcement on `NeedsReview` Resolution (`Challenge Review`):** Must `POST .../resolve-review` (especially `ConfirmExternalAbsence`) require a second distinct `FinancialRefundAdmin` (`ResolverUserId != RequestedByUserId`) even if `OD-03` allows single-approver initiation? | Releasing an `Unknown` reservation via `ConfirmExternalAbsence` carries double-refund risk if misapplied. | **A:** Always require a distinct second `FinancialRefundAdmin` for `ConfirmExternalAbsence` (dual-control on exception release).<br/>**B:** Single `FinancialRefundAdmin` permitted if `OD-03` is single-operator, with mandatory live Stripe absence proof + cooling-off. | **Option A** for production; **Option B** only if owner confirms single-operator team in Test Mode. | Insufficient governance over manual `NeedsReview -> Failed` reservation releases. | **Blocks Stage 2/9 Policy & Activation** |

---

## 20. Deployment, Rollback, and Operational Readiness Gates

### 20.1 Pre-Deployment & Schema Verification Gates

1. **Isolated Migration Proof:** `AddRefundFoundationM3` applied cleanly to `GearixCheckoutIntegrationTest`, `AppDbContextModelSnapshot` matches, and `SqlServerMigrationVerificationTests` passes `Up` and non-empty `Down` guard (`THROW 51002`).
2. **Phase 2 & Phase 3 Non-Regression:**
   - `PaymentWebhookRetryService.cs` and `PaymentWebhookRetryPolicy.cs` have **zero** modifications.
   - All existing Phase 1–3 unit, SQL lifecycle, and Flutter tests continue passing.
3. **Configuration Isolation (`Refunds` Separate from `Payments`):**
   - Introduce independent configuration flags:
     - `Refunds:Enabled` (default `false`)
     - `Refunds:SchemaReady` (default `false`)
     - `Refunds:DispatchWindowMinutes` (default `15`, validated `1..60`, strictly `<< 24h`)
     - `Refunds:MinAbsenceCoolingMinutes` (default `30`, validated `>= DispatchWindowMinutes`)
     - `Refunds:MaxAutoProbeAttempts` (default `12`)
     - `Refunds:MaxPendingHours` (default `72`)
     - `Refunds:SecondApproverThresholdMinor` (optional, per `OD-03`)
   - **Startup Fail-Closed Validation (`Program.cs`):** If `Refunds:Enabled == true`, require `Payments:Enabled == true`, `Payments:SchemaReady == true`, `Refunds:SchemaReady == true`, valid Test Mode Stripe key (`sk_test_` or verified `rk_test_`), verified `Stripe:ExpectedAccountId`, and compatible webhook API version. **Any `sk_live_` / `rk_live_` key throws `InvalidOperationException` at startup.**

### 20.2 Observability & Alerting Extensions (`PaymentLifecycleMetrics`)

Add low-cardinality counters/gauges (zero user/order/card IDs in metric tags):
- `gearix.refunds.requests` (`result`: `reserved`, `idempotent_replay`, `insufficient_balance`, `ineligible`, `conflict`)
- `gearix.refunds.outcomes` (`status`: `succeeded`, `pending`, `unknown`, `failed`, `canceled`, `needs_review`)
- `gearix.refunds.external_discovered` (counter)
- `gearix.refunds.backlog.needs_review` (observable gauge)
- `gearix.refunds.backlog.unknown_age_seconds` (observable gauge)

**Immediate Alerts:** Any `NegativeRefundCapacity`, `ExternalRefundConflict`, `ReferenceMismatch`, or `NeedsReview` count > 0 triggers immediate operator alert.

### 20.3 Rollback Strategy (Safe Financial Deactivation)

1. **Kill Switch (`Refunds:Enabled = false`):** Immediately rejects new `POST .../refunds` requests with `503 Service Unavailable` (`refunds_unavailable`), **while preserving read endpoints (`GET`) and background reconciliation of already-committed `Pending`/`Unknown` refund requests** (when `Refunds:SchemaReady == true`) so in-flight money never becomes orphaned!
2. **Schema Preservation:** Never run `Migration.Down` if any row exists in `PaymentRefundRequests`, `PaymentRefundTransitions`, or `ExternalProviderRefunds` (enforced by SQL `THROW 51002`). Never delete or alter `PaymentTransactions` rows.
3. **Resumption Gate:** Re-enabling `Refunds:Enabled = true` after an incident requires zero unresolved `NegativeRefundCapacity` alerts, full reconciliation of any `Unknown` rows, and explicit operator sign-off.

---

## FINAL ARCHITECTURE CHALLENGE REVIEW

This section documents the adversarial architecture review performed on the `PAY-06` Refund Foundation blueprint. All findings have been reconciled back into Sections 4–20 above; **no source code, tests, migrations, databases, or Stripe settings were modified.**

### Issue 1: External Financial Concurrency vs. SQL Lock Boundaries

- **Existing Design:** Sections 6.2 and 9.1–9.2 stated a single overarching invariant (`Successful + Pending + Unknown + External <= OriginalCapturedMinor`) alongside SQL `Serializable` `UPDLOCK, HOLDLOCK` locking and a pre-reservation `ListAutoPagingAsync`, without explicitly separating what SQL Server can guarantee from what can race externally in the Stripe Dashboard or third-party Stripe API clients.
- **Identified Risk (`[INFERRED RISK]`):** SQL Server locks only serialize Gearix-controlled requests. Between Gearix's outside-SQL `ListAutoPagingAsync` (Step 1) and `RefundService.CreateAsync` (Step 4), an external Stripe Dashboard user can issue a refund that consumes part or all of the Charge's remaining capacity. If Stripe rejects `CreateAsync` with `charge_already_refunded` / `amount_too_large` and Gearix releases `Dispatching -> Failed` without first discovering and persisting the new external refund, Gearix's local capacity projection becomes stale (overstating `AvailableRefundMinor`). Worse, if an external refund executes concurrently with an ambiguous `Unknown` Gearix request, total exposure can exceed `OriginalCapturedMinor`, producing a negative balance.
- **Required Correction:**
  1. Explicitly partition concurrency guarantees into **(a) Gearix-Internal Concurrency (SQL-Enforced Zero Over-Refund)** and **(b) External Concurrency (Stripe Arbitrated + Detection & Fail-Closed Reconciliation)**.
  2. Capture `ObservedChargeAmountRefundedMinor` in Step 1 (`ChargeService.GetAsync`) and cross-check it inside Step 2 (`ReserveRefundAsync`) under lock against settled internal + external refunds.
  3. On any synchronous 4xx balance/already-refunded refusal from `CreateAsync`, require `ListAutoPagingAsync` + `ChargeService.GetAsync` and atomic upsert of discovered `ExternalProviderRefunds` (latching `Order.PaymentStatus = RequiresReview`) **before** transitioning `Dispatching -> Failed`.
  4. Enforce a strict **Negative Capacity Fail-Closed Latch** (`AvailableRefundMinor < 0` -> never clamped, `RequiresReview = true`, `CanRefund = false`).
- **Exact Implementation Requirement:** Implement the Step 1/2/4 `ObservedChargeAmountRefundedMinor` cross-check and atomic external-refund upsert inside `RefundService` + `RefundRepository`, and enforce `AvailableRefundMinor < 0` fail-closed rejection inside `ChargeRefundCapacityCalculator`.
- **Acceptance Test:** `SqlServerExternalConcurrency_ProviderRefusalPersistsExternalRefundAndLatchesReview` and `U4_RefundCapacity_NegativeBalanceAndUnknownMismatchFailClosed`.
- **Blocker Classification:** **Blocks Implementation (Stages 6 & 9)** and **Blocks Activation (Stage 12)**.

### Issue 2: Stripe Idempotency Key Retention Limitation & Blind Retry Hazard

- **Existing Design:** Sections 5.4, 9.3, and 10.3 permitted `RefundReconciliationService` to replay `CreateAsync` with the same `ProviderIdempotencyKey` for `Reserved`/`Dispatching`/`Unknown` requests "within Stripe's 24h key window."
- **Identified Risk (`[INFERRED RISK]` / `[UNVERIFIED EXTERNAL]`):** Stripe does not guarantee exact or indefinite idempotency-key retention (`PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md §6.4`: keys may be removed after at least 24 hours). Replaying `CreateAsync` from a background worker when an outcome was ambiguous (`Dispatching`/`Unknown`), or after key eviction, violates `PAY-11` (`I8`: zero `Create` calls from background workers) and risks creating a **duplicate refund** if the original request actually executed at Stripe.
- **Required Correction:**
  1. Persist an immutable `DispatchDeadlineUtc` (`CreatedAtUtc + DispatchWindowMinutes`, default `15 minutes`, strictly `<< 24h`) on `PaymentRefundRequests`.
  2. Reject `Reserved -> Dispatching` whenever `nowUtc > DispatchDeadlineUtc`, escalating to `NeedsReview` (`DispatchWindowExpired`).
  3. **Strictly prohibit** `RefundReconciliationService` (or any background worker) from ever calling `RefundService.CreateAsync` on `Reserved`, `Dispatching`, or `Unknown` records. Workers perform read-only discovery (`ListAutoPagingAsync` + `GetAsync`) only.
  4. Require full reconciliation (`ListAutoPagingAsync` + `ChargeService.GetAsync` + `ConfirmExternalAbsence` after cooling-off) before any subsequent new `RefundRequest` (with a new `Idempotency-Key`) may be created.
- **Exact Implementation Requirement:** Add `DispatchDeadlineUtc` (`datetime2(7) NOT NULL`) to `PaymentRefundRequests`, enforce `nowUtc <= DispatchDeadlineUtc` in `RefundRepository.MarkDispatchingAsync`, and restrict `RefundReconciliationService` strictly to `IGatewayRefundReader` (no `CreateAsync` dependency injected into the worker).
- **Acceptance Test:** `RefundIdempotencyWindow_RejectsDispatchPastDeadlineAndWorkerNeverCallsCreate`.
- **Blocker Classification:** **Blocks Implementation (Stages 4, 5, 8)** and **Blocks Activation (Stage 12)**. Requires `OD-12` owner sign-off on exact window minutes.

### Issue 3: Database Referential Integrity & Mutable `Status` in Composite Foreign Keys

- **Existing Design:** Section 8.1 proposed a 7-column Alternate Key `(Id, OrderId, PaymentAttemptId, Provider, CurrencyCode, Type, Status)` on `PaymentTransactions` and synthetic constant columns (`OriginalTransactionType`, `OriginalTransactionStatus`) on `PaymentRefundRequests` and `ExternalProviderRefunds`.
- **Identified Risk (`[INFERRED RISK]`):** Including `PaymentTransactions.Status` (a lifecycle/state attribute rather than an immutable identity key) in a composite Foreign Key violates relational normalization by coupling child table FKs to a non-identifying status column, needlessly inflates index key width across `PaymentTransactions`, `PaymentRefundRequests`, and `ExternalProviderRefunds`, and couples EF Core change-tracking/migration behavior to synthetic constant columns.
- **Required Correction:**
  1. Narrow the Alternate Key on `PaymentTransactions` to **strictly immutable identity columns**: `AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode` on `(Id, OrderId, PaymentAttemptId, Provider, CurrencyCode)`.
  2. Use a clean **5-column composite Foreign Key** on `PaymentRefundRequests` and `ExternalProviderRefunds` referencing that stable Alternate Key (`OnDelete(DeleteBehavior.Restrict)`), removing `OriginalTransactionType` and `OriginalTransactionStatus` columns.
  3. Enforce `OriginalTransaction.Type == "Charge"` and `OriginalTransaction.Status == "Succeeded"` deterministically under the `Serializable` `UPDLOCK, HOLDLOCK` Charge lock in `RefundRepository`, reinforced by the immutable `VerifiedChargeReference` (`ch_...`) + `VerifiedCapturedAmountMinor` snapshot and explicit `PaymentTransactions` write-immutability invariants (avoiding SQL `AFTER INSERT` triggers that conflict with EF Core `OUTPUT INSERTED`).
- **Exact Implementation Requirement:** Configure `HasAlternateKey(x => new { x.Id, x.OrderId, x.PaymentAttemptId, x.Provider, x.CurrencyCode })` on `PaymentTransaction` in `AppDbContext.cs` and bind the 5-column composite FKs in `AddRefundFoundationM3`; validate `Type == "Charge" && Status == "Succeeded"` inside `RefundRepository` under Charge lock.
- **Acceptance Test:** `SqlServerRefundConstraints_RejectCrossOrderAttemptProviderAndCurrency` (verifying both SQL FK rejection on mismatched order/attempt/provider/currency and repository lock rejection on non-Charge/non-Succeeded transactions).
- **Blocker Classification:** **Blocks Implementation (Stage 4 Schema)** and **Blocks Activation**.

### Issue 4: Cross-Table Refund Deduplication (Exactly-Once Accounting per Stripe Refund ID)

- **Existing Design:** Section 8.1 enforced unique indexes per table (`UX_PaymentTransactions_Provider_ProviderTransactionReference`, `UX_PaymentRefundRequests_ProviderRefundRef`, `UX_ExternalProviderRefunds_Provider_RefundRef`), but lacked an explicit cross-table exclusivity rule preventing the same `re_...` from being counted simultaneously in `ExternalProviderRefunds` and `PaymentTransactions`/`PaymentRefundRequests`.
- **Identified Risk (`[INFERRED RISK]`):** If an `Unknown` Gearix refund's `re_...` is first observed by an unrelated `ListAutoPagingAsync` or webhook without `gearix_refund_request_id` correlation (inserting it into `ExternalProviderRefunds`), and is later correlated to the Gearix `RefundRequest` and written to `PaymentTransactions`, capacity would be subtracted **twice** for the same Stripe Refund ID (`re_...`). Additionally, SQL Server case-insensitive collations require explicit `StringComparison.Ordinal` verification in C#.
- **Required Correction:**
  1. Under `Orders -> Charge -> RefundRequests -> ExternalProviderRefunds` locks, **never** insert `re_...` into `ExternalProviderRefunds` if `PaymentTransactions` or `PaymentRefundRequests` already owns `re_...`.
  2. During `ApplyVerifiedRefundStateAsync`, check `ExternalProviderRefunds` for `re_...`: if an early-discovery record exists for the same `RefundRequest` (`gearix_refund_request_id` / Charge / amount match), atomically link and retire it (`LinkedTransactionId = refundTx.Id`, `CountsAgainstCapacity = false`, `ReconciliationStatus = LedgerRecorded`) in the same transaction; otherwise fail closed to `NeedsReview`.
  3. Add a cross-table uniqueness assertion inside `ChargeRefundCapacityCalculator`: if the same `ProviderRefundReference` (`re_...`, compared with `StringComparison.Ordinal`) is active in more than one capacity bucket, immediately flag `DuplicateProviderRefundDetected` and fail closed (`RequiresReview = true`, `CanRefund = false`).
  4. Route API finalization, webhook processing, and reconciliation polling through the single locked `ApplyVerifiedRefundStateAsync` writer with `UX_PaymentTransactions_Provider_ProviderTransactionReference` (`2601`/`2627`) as the final DB guard.
- **Exact Implementation Requirement:** Implement cross-table exclusivity checks + atomic external-record retirement in `RefundRepository`, and duplicate `re_...` detection in `ChargeRefundCapacityCalculator`.
- **Acceptance Test:** `SqlServerRefundDeduplication_CrossTableExclusivityPreventsDoubleCounting` and `U4_RefundCapacity_CrossTableDuplicateProviderRefundFailsClosed`.
- **Blocker Classification:** **Blocks Implementation (Stages 1, 6, 8, 9)** and **Blocks Activation**.

### Issue 5: Automatic Recovery vs. Manual Financial Review & Resolution Safety

- **Existing Design:** Sections 5.2 and 15 defined `NeedsReview` escalation on `MaxAutoProbeAttempts = 12` and listed `VerifyProviderOutcome` / `ConfirmExternalAbsence` resolution actions, but lacked time-based ceilings (`PendingTimeoutReached`, `DispatchWindowExpired`), premature-absence-confirmation protections, and dual-control clarity on manual reservation release.
- **Identified Risk (`[INFERRED RISK]`):** Allowing an operator to invoke `ConfirmExternalAbsence` seconds after a network timeout could release a capacity reservation while Stripe is still asynchronously creating or propagating the refund—leading to a second refund request and an over-refund. Leaving `Pending` without a time ceiling can also leave funds silently stalled without alerting human ops.
- **Required Correction:**
  1. Define explicit escalation thresholds: `Reserved` past `DispatchDeadlineUtc` (`15m`), `Unknown` past `MaxAutoProbeAttempts` (`12`) or `MaxUnknownDuration` (`30m`), and `Pending` past `MaxPendingHours` (`72h`) all escalate to `NeedsReview` while **retaining the capacity reservation indefinitely**.
  2. Enforce strict preconditions on `ConfirmExternalAbsence`: `ProviderRefundReference == NULL`, `nowUtc >= req.CreatedAtUtc + MinAbsenceCoolingMinutes` (default `30m`, strictly `> DispatchWindowMinutes`), AND live `ListAutoPagingAsync` + `ChargeService.GetAsync` proving zero matching Stripe refund and `charge.AmountRefunded == localSettledTotal`.
  3. Enforce that `VerifyProviderOutcome` derives `Succeeded`/`Failed`/`Canceled` solely from live retrieved Stripe `Refund` evidence (never from operator-supplied status), requires a mandatory normalized `ReviewNote` (`10..500` chars), records an append-only `ManualResolution` `PaymentRefundTransitions` row, and enforces distinct-reviewer dual control if configured (`OD-13`).
- **Exact Implementation Requirement:** Enforce `MinAbsenceCoolingMinutes`, live `ListAutoPagingAsync` + `ChargeService.GetAsync` proof, and `ReviewNote` validation inside `RefundService.ResolveReviewAsync` and `RefundRepository.ResolveNeedsReviewAsync`.
- **Acceptance Test:** `SqlServerRefundRecovery_ManualAbsenceRequiresCoolingAndVerifiedZeroBalance`.
- **Blocker Classification:** **Blocks Implementation (Stages 8 & 9)** and **Blocks Activation (Stage 12)**. Requires `OD-12` and `OD-13` owner decisions.

### Stage Consistency & Owner Decision Preservation Confirmation

- **All 12 Implementation Stages Verified:** Stages 1–12 in Section 18 have been updated and verified consistent with the revised architecture: Stage 1 includes cross-table `re_...` deduplication; Stage 4 uses the stable 5-column identity composite FK + `DispatchDeadlineUtc`; Stage 5/8 enforce `DispatchDeadlineUtc` and zero worker `CreateAsync` calls; Stage 6/9 enforce external-concurrency fail-closed checks, cross-table exclusivity, and cooling-off/live-proof manual resolution; Stage 11/12 verify all revised invariants prior to any Test Mode execution.
- **Owner Decisions Preserved:** `OD-01` through `OD-11` remain completely unresolved and intact for explicit owner review. Two new decisions surfaced by this challenge review—`OD-12` (dispatch/cooling window durations) and `OD-13` (distinct reviewer enforcement on `NeedsReview` release)—have been added to Section 19.
- **Boundaries Confirmed:** Phase 2 remains **CLOSED — LOCKED — OUT OF SCOPE**; Phase 3 remains **COMPLETE — VERIFIED — CLOSED**; `PAY-14` remains **OUT OF SCOPE**; no implementation authorization is granted.

## Project Owner Approval Addendum — 2026-12-15

The project owner subsequently approved OD-01 through OD-13 and authorized PAY-06 implementation. This addendum records that later decision without altering the historical audit or challenge-review findings above. All thirteen decisions are **APPROVED BY PROJECT OWNER**; none remain pending.

| Decision | Approved decision | Implementation outcome |
|---|---|---|
| OD-01 | A — Keep customer order summaries and `PaymentSettlementService` unchanged; expose refund state only through dedicated refund admin endpoints. | Followed; PAY-14 remains out of scope. |
| OD-02 | A — Use the dedicated `FinancialRefundAdmin` role, never auto-seeded. | Followed; authorization requires that exact role. |
| OD-03 | Conservative default — require a distinct second approver for every refund because no safe monetary threshold was supplied. | Followed in reservation/dispatch policy. |
| OD-04 | A — Record externally initiated Stripe refunds as external evidence, latch review, and do not silently create a Gearix ledger entry. | Followed in external refund discovery. |
| OD-05 | Approved reason set: `CustomerCancellation`, `DamagedOrDefective`, `WrongItemDelivered`, `FulfillmentShortage`, `OverchargeOrDuplicate`, `GoodwillAdjustment`. | Enforced by reason validation and schema check constraint. |
| OD-06 | A — Add nullable provider Charge reference and verified snapshot; do not backfill historical references. | Followed; `ProviderChargeReference` is nullable and populated only after provider verification. |
| OD-07 | A — Require configured Stripe Test Mode and verify the expected account before refund operations. | Implemented fail-closed; no Live key accepted. No live Stripe request was made during implementation. |
| OD-08 | A — Permit multiple partial refunds up to the verified per-charge available capacity. | Implemented in the per-charge capacity reservation model. |
| OD-09 | A — Refund processing does not restore inventory; cancellation/restock remains a separate manual workflow. | Followed; refund code does not write inventory. |
| OD-10 | B — Begin with internal administrative API/Swagger; no customer Flutter refund UI. | Followed; no Flutter files changed. |
| OD-11 | A — Preserve an append-only transition history with a seven-year retention target and financial-admin access. | Transition history is append-only through application operations; retention enforcement remains an operational policy, not an automated deletion job. |
| OD-12 | A — 15-minute dispatch window, 30-minute minimum absence cooling period, at most 12 probes, 30-minute unknown ceiling, and 72-hour pending ceiling. | Implemented with validated options and persisted deadlines/probe state. |
| OD-13 | A — A distinct `FinancialRefundAdmin` must resolve external-absence review; requester cannot resolve their own request. | Implemented in the manual review service. |

The owner authorization is for implementation and fake/isolated testing. It does not record that Stripe Test Mode end-to-end operations, migration application, or SQL Server integration tests were executed; those are reported separately in the implementation progress and final report.
