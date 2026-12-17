# Gearix Order Lifecycle Integrity & Fulfillment Authorization Audit

**Audit type:** Read-only source and architecture review
**Date:** 2026-12-17
**Scope:** Current backend source, EF Core model/migrations, API routes, registered hosted services, and relevant test sources in the current workspace.

## A. Executive summary

### Verdict

**NO-GO for production fulfillment authorization assurance.** The current backend contains strong payment settlement validation and computes a fail-closed `CanFulfill` decision. The inspected backend has no fulfillment/shipping command, shipment model, fulfillment API, courier/Shopify fulfillment integration, or background fulfillment dispatcher where that decision is enforced. Therefore the code establishes payment eligibility as data, but the audit cannot establish that every operational fulfillment path consumes it.

No unpaid or partially paid order is confirmed to have been fulfilled. No order or database was queried during this audit. The conclusion is that fulfillment safety is **not demonstrably enforced end-to-end**, rather than that an actual unauthorized fulfillment occurred.

### Principal findings

1. **High — No enforceable fulfillment boundary was found.** `CanFulfill` is calculated in payment-history and shadow-observation paths. No fulfillment operation calls it or an equivalent centralized authorization service.
2. **High — Production fulfillment infrastructure is absent or outside the inspected backend.** No backend shipment/fulfillment records or service mappings, external fulfillment adapter, queue consumer, or fulfillment route were found. Deployment and external warehouse systems were not accessible in this read-only source audit.
3. **High — Database-level order state does not enforce payment eligibility.** The EF mapping bounds the length and restricts `PaymentMode`, but does not constrain `Order.Status` or `PaymentStatus` to a financially consistent pair. A privileged direct database writer or external system can bypass application validation. Actual SQL permissions were not inspected.
4. **Medium — Refund and fulfillment concurrency cannot be certified.** Payment and refund updates use serializable transactions and order locks, but no fulfillment operation exists to share a lock protocol or perform a final atomic eligibility check before dispatch.
5. **Business rule evidenced in source:** Single payment requires full verified settlement. Split and SNPL remain non-fulfillable until all installments are paid, net settlement equals the plan total, the plan is Completed, and webhook evidence permits the settlement decision. SNPL first payment extends reservation only. No partial-fulfillment policy is implemented.

### Audit limitations

This is a source-code audit. It did not access the live database, inspect database principals, call APIs, run tests, or inspect deployment infrastructure. “Not found” means not found in the inspected repository source. It does not prove that an external system does not exist.

## B. Architecture map

### Backend structure

- **API:** `Shopify-Backend-API/Shopify.Api`, ASP.NET Core controllers, auth policies, webhook endpoint, and hosted workers.
- **Application:** `Shopify.Application`, checkout/payment/refund contracts, payment state and financial eligibility calculations.
- **Domain:** `Shopify.Domain`, `Order`, payment attempt, immutable transaction, payment plan/installment, webhook, refund entities.
- **Infrastructure:** `Shopify.Infrastructure`, EF Core `AppDbContext`, SQL Server migrations, Stripe gateways and repositories.
- **Tests:** `Shopify.Auth.Tests`, unit tests plus SQL Server integration tests guarded by `SqlTestDatabase`.

### Main order and payment flow

1. Authenticated `POST /api/orders/quote` or `/api/orders/snpl-preview` validates quote inputs in `OrdersController` and `OrderCheckoutService`.
2. Authenticated `POST /api/orders` creates the order and reserves inventory in `OrderCheckoutRepository.CreateOrderAsync`. It sets `Status=PendingPayment` and `PaymentStatus=Unpaid`. Plan orders additionally create an Active plan and unpaid installments.
3. Authenticated `POST /api/orders/{orderId}/payment-attempts` or `/installments/{installmentId}/payment-attempts` calls `PaymentService`, which validates the request and uses the configured payment gateway. `StripePaymentGateway` creates/retrieves Checkout Sessions and PaymentIntents.
4. Authenticated `GET /api/orders/{orderId}/payments` and `GET /api/orders/{orderId}/payment-plan` return payment/plan read models.
5. Anonymous `POST /api/webhooks/stripe` accepts a signed Stripe event. `PaymentService` verifies it, records it in the webhook inbox, and resolves provider references. `PaymentWebhookRetryService` retries durable inbox events. `PaymentReconciliationService` retrieves provider state for due attempts.
6. `PaymentRepository.ApplyVerifiedProviderStateAsync` locks and reloads the order and relevant payment objects, validates provider evidence and amount/currency/ownership, writes an immutable transaction, and updates payment/plan/installment/order states atomically.
7. Refund APIs use financial refund authorization. Refund provider settlement is applied in `RefundRepository`, which updates financial `PaymentStatus` from verified ledger entries.
8. `OrderReservationExpirationService` expires eligible unpaid reservations. No fulfillment or shipping worker was found.

### Relevant model and payment records

`Order` includes `Status`, `PaymentStatus`, nullable legacy `PaymentMode`, `ActivePaymentPlanId`, reservation expiry, and `RowVersion` in `Shopify-Backend-API/Shopify.Domain/Entities/Order.cs` lines 9–42. `PaymentAttempt` is associated with an order and optionally an installment. `PaymentTransaction` links to an order and attempt. `PaymentPlan` owns installments. EF model configuration in `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs` configures composite ownership relationships for plan/installment/order.

The audited code uses captured `Charge` transactions with `Status=Succeeded` as financial collection evidence. It does not treat merely-created Checkout Sessions or payment attempts as successful collection.

## C. Order status transition matrix

The matrix covers application-side writes found by searching the current backend C# source outside generated migrations and tests.

| Entity field | Previous state | New state | Trigger and implementation | Conditions / payment check | Bypass assessment |
|---|---|---|---|---|---|
| `Order.Status` | New order | `PendingPayment` | `OrderCheckoutRepository.CreateOrderAsync`, lines 212–225 | Order is created after checkout validation and stock reservation. `PaymentStatus` initialized Unpaid. | No payment bypass. This is not a fulfillment state. |
| `Order.Status` | `PendingPayment` | `Confirmed` | `PaymentRepository.ApplyVerifiedProviderStateAsync`, lines 513–519 | Single payment must have verified provider success, matching order/attempt/reference/amount/currency and exact full settlement. Late or contradictory success is reviewed rather than normally confirmed. | Payment protections present in this path. No fulfillment action follows in this repository. |
| `Order.Status` | `PendingPayment` | `Confirmed` | `PaymentRepository.ApplyVerifiedProviderStateAsync`, lines 529–558 | Plan installment verified and persisted. Confirmation occurs only when every installment is Paid, net collection equals plan total, and no refund changes that outcome. Plan is marked Completed. | Payment protections present in settlement path. No fulfillment dispatch is implemented here. |
| `Order.Status` | `PendingPayment` | `Cancelled` | `OrderCheckoutRepository.CancelOrderAsync`, lines 313–335 | Only Unpaid pending orders. Releasable-order predicate must prove safe provider terminal evidence and no successful payment transaction. Serializable transaction, order lock, and atomic stock restoration. | Fail-closed release check is present. |
| `Order.Status` | `PendingPayment` | `Cancelled` | `OrderCheckoutRepository.CancelPaymentPlanAsync`, lines 83–153 | Active plan; all attempts must be conclusively terminal; order may be Unpaid or PartiallyPaid; unresolved/unknown evidence is rejected. Cancels unpaid installments and restores stock within the transaction. | Conservative against unresolved collection. A captured partial payment remains recorded and requires separate refund handling. |
| `Order.Status` | `PendingPayment` | `Expired` | `OrderCheckoutRepository.ExpireDueOrdersAsync` and `TryReleaseAsync`, lines 341–379 | Due reservation plus `InventoryReservationPolicy.ReleasableOrders`; unpaid only, no successful transaction, payment schema ready, and provider terminal evidence. Order lock and transactional stock restoration. | Fail-closed for the implemented reservation path. |
| `Order.Status` | Any | `Processing` | No application write found | Status constant exists. | Not implemented in inspected backend. External writer unknown. |
| `Order.Status` | Any | `Shipped` | No application write found | Status constant exists. | Not implemented in inspected backend. External writer unknown. |
| `Order.Status` | Any | `Delivered` | No application write found | Status constant exists. | Not implemented in inspected backend. External writer unknown. |
| `Order.Status` | Any | `Failed` | No such order status constant or write found | Provider failures update attempt/payment-plan behavior, not an order Failed status. | Not applicable to current order state machine. |
| `Order.PaymentStatus` | New order | `Unpaid` | `OrderCheckoutRepository.CreateOrderAsync`, lines 212–225 | Initial financial state. | Safe initialization. |
| `Order.PaymentStatus` | Unpaid | `Paid` | `PaymentRepository.ApplyVerifiedProviderStateAsync`, lines 488–519 | Validated successful provider intent and exact full single-order collection. | Payment verification and transaction occur in same serializable transaction. |
| `Order.PaymentStatus` | Unpaid/PartiallyPaid | `PartiallyPaid` | Same method, lines 529–561 | Verified installment capture exists, but net settlement remains below plan total. | Does not change order fulfillment status. |
| `Order.PaymentStatus` | PartiallyPaid | `Paid` | Same method, lines 533–558 | All installments Paid, plan Completed, captured minus refunded equals total. Order is confirmed in the same transaction. | Complete settlement required. |
| `Order.PaymentStatus` | Paid | `PartiallyRefunded` or `Refunded` | `RefundRepository` verified refund finalization, lines 405–443 | Verified provider refund is written to ledger; totals are recomputed from successful captured charges and refunds. Mismatch becomes RequiresReview. | Financial status changes, but order fulfillment/shipping status is not reversed by this path. Existing shipment recall is outside current backend. |
| `Order.PaymentStatus` | Eligible states | `RequiresReview` | Payment/refund repositories on contradictory or mismatched evidence | Provider reference, amount, currency, ownership, duplicate ledger, refund-capacity, late success, or schema inconsistencies. | Fail-closed for payment eligibility calculations. |

`OrderStatuses` are declared in `Shopify-Backend-API/Shopify.Domain/Entities/Order.cs` lines 49–58. Payment statuses are declared at lines 60–68. The EF mapping gives `Status` and `PaymentStatus` bounded string lengths and constrains `PaymentMode`, but has no database check constraint for order/payment status pairing (`AppDbContext.cs` lines 119–150).

### Attempt and plan lifecycle notes

Payment attempts can be Created, RequiresCustomerAction, Processing, Succeeded, Failed, Canceled, Expired, Unknown, or NeedsReview. `InventoryReservationPolicy.ScheduleUnsettled` updates non-success attempts based on provider evidence. Unknown attempts retain reconciliation eligibility and block safe reservation release. Attempt failures do not mark the order fulfilled or paid.

Payment plans can be Active, Completed, Defaulted, Canceled, or NeedsReview. Installments can be Unpaid, Paid, Canceled, or NeedsReview. These states do not themselves constitute a fulfillment command.

## D. Fulfillment and shipping entry point inventory

| Entry point | Source / trigger | Payment validation | Location | Bypass possibility | Risk |
|---|---|---|---|---|---|
| `CanFulfill` calculation | `OrderPaymentBalanceCalculator.Calculate`; used by shadow evaluation and financial read models | Present as a calculation. Requires clear evidence, no active exposure/refund, Confirmed + Paid, net equals total and zero outstanding (`OrderPaymentBalanceCalculator.cs` lines 179–196). | Calculation only. No fulfillment caller found. | Yes, if a consumer ignores the read-model field or performs fulfillment elsewhere. | High |
| Payment-history settlement decision | `GET /api/orders/{orderId}/payments` | Partial. `PaymentSettlementService.Decide` validates settlement and returns `CanFulfill`; it does not execute fulfillment. | `PaymentRepository.GetHistoryAsync`, line 250; decision in `PaymentSettlementService.cs`. | Yes, if a downstream consumer relies only on order status. | High |
| Admin order management | `GET /api/admin/orders/{orderId}` and dashboard endpoints | Read-only. No confirm/fulfill/shipping route found in inspected controllers. | `AdminDashboardController.cs` lines 8–39. | No application route found. External admin tooling remains unknown. | Medium, unresolved |
| Admin payment-plan cancellation | `POST /api/admin/orders/{orderId}/payment-plan/cancel` | Not a fulfillment operation. FinancialRefund policy, safe terminal-attempt checks, cancellation and inventory release. | `AdminPaymentPlansController.cs` lines 8–20; repository lines 83–153. | No fulfillment bypass through this route identified. | Low for fulfillment; payment/refund handling remains separate |
| Customer order cancellation | `POST /api/orders/{orderId}/cancel` | Not a fulfillment operation. Restricts to PendingPayment/Unpaid and safe reservation release. | `OrdersController.cs` lines 70–75; `OrderCheckoutRepository.cs` lines 313–379. | No fulfillment call. | Low |
| Stripe webhook | `POST /api/webhooks/stripe` | Strong signed-event verification and verified settlement. It can confirm an order only after verified full payment, but does not dispatch fulfillment. | `PaymentsController.cs` lines 74–117; `PaymentRepository.cs` lines 398–590. | No direct fulfillment call found. | Medium if external systems consume status without a guarded integration |
| Background workers | Payment webhook retry, payment reconciliation, refund reconciliation, order reservation expiration | Payment/retry/release protections exist. No fulfillment worker found. | Registered in `Program.cs` lines 217–220 and 290–302. | External job/worker unknown. | High uncertainty |
| Shopify fulfillment / shipment / label / courier / warehouse | No backend implementation found in searched C# source/routes/entities | Missing / not verifiable | Repository search found no fulfillment entity, shipment API, shipping-label client, courier adapter, or Shopify fulfillment mutation. | External system may act on order status or separate integration. | Critical unresolved production boundary |
| Direct database state change | SQL Server out-of-band write | No application validation can run for an independent privileged SQL writer. No order/payment status check constraint exists in model configuration. SQL permissions were not inspected. | DB account grants unavailable. | Yes if write privileges are granted externally. | High |

**Centralization finding:** Payment eligibility calculation is centralized in two calculation paths, but fulfillment authorization is not centralized because no fulfillment operation invokes either calculation. No route, service, event consumer, or background job in the inspected backend can be documented as the authoritative fulfillment boundary.

## E. Security findings

### F-01 — No verified enforcement point for fulfillment

- **Severity:** High, potentially Critical if an external fulfillment system consumes orders.
- **Evidence:** `CanFulfill` is returned/calculated by payment services but no fulfillment/shipping method calls it. `rg` source scan found no shipment, fulfillment, shipping-label, courier, or Shopify fulfillment implementation in backend source.
- **Scenario:** A separate operational system treats `Order.Status=Confirmed` or a dashboard field as permission to pick/ship without rechecking all payment evidence, or an integration is added later without a guard.
- **Impact:** Unpaid, partially paid, refunded, review-required, or ambiguous orders could be shipped if downstream controls are absent.
- **Recommendation:** Before enabling any fulfillment integration, add one transactional authorization command at the integration boundary. Require it to re-read and lock the order and payment evidence, enforce the approved policy, persist an idempotent fulfillment intent, and reject on missing or contradictory evidence.

### F-02 — `CanFulfill` is informational, not an authorization capability

- **Severity:** High.
- **Evidence:** `OrderPaymentBalanceCalculator.Calculate` at lines 190–196 returns a boolean. Its observed call sites are `PaymentBalanceShadow` and payment history. `PaymentSettlementService.Decide` returns another boolean to payment history. No fulfillment action consumes either return value.
- **Scenario:** A caller treats `Order.Status=Confirmed` as sufficient, or a future UI hides a button but an internal caller dispatches fulfillment.
- **Impact:** Financial validation can be bypassed by a different execution path.
- **Recommendation:** Make the actual fulfillment command require a structured authorization result generated inside the same locked transaction that records the fulfillment intent. Do not expose a UI-only decision as authority.

### F-03 — No database constraint guards order/payment state consistency

- **Severity:** High for privileged/out-of-band writes; application-path severity is lower.
- **Evidence:** `AppDbContext.cs` lines 119–150 configures status lengths, rowversion, indexes, payment-mode check, and plan ownership FK. No `CK_Orders_Status` or financial-state constraint is configured. The status fields are strings.
- **Scenario:** Admin SQL tool, maintenance script, or external service sets `Confirmed`/`Paid` without a matching verified transaction.
- **Impact:** Downstream status-based fulfillment may accept a false state. Database writers bypass service locks and payment validation.
- **Recommendation:** Restrict write access to the application principal and audited service paths. Consider a constrained fulfillment intent table and/or a state integrity constraint where safely compatible. A status check alone cannot prove provider capture, so keep transaction-level authorization mandatory.

### F-04 — Refunds can change financial status after order confirmation without a fulfillment/shipment reversal path

- **Severity:** Medium; depends on when the refund occurs relative to dispatch.
- **Evidence:** `RefundRepository` creates a verified refund ledger row and changes `Order.PaymentStatus` to PartiallyRefunded/Refunded at lines 405–443. No shipment cancellation, fulfillment hold, or carrier recall path was found.
- **Scenario:** A refund succeeds after a fulfillment intent or shipment is created. A later consumer may still see `Order.Status=Confirmed`, `Shipped`, or `Delivered` because refund settlement does not roll back operational status.
- **Impact:** Financial and operational records may diverge. A shipment already handed to a carrier may require a separate return/recall process.
- **Recommendation:** Require the fulfillment command to re-evaluate successful refunds under the order lock. Define a separate post-dispatch refund/return policy. Never silently roll back shipped/delivered status.

### F-05 — Refund-versus-fulfillment race is not verifiable

- **Severity:** High until a fulfillment path exists and shares a lock/intent protocol.
- **Evidence:** Payment settlement and refund repository use serializable SQL transactions and order locks. No fulfillment transaction or idempotent external dispatch record was found.
- **Scenario:** Refund settles between an eligibility read and a fulfillment API call, or fulfillment dispatch starts while a refund is being finalized.
- **Impact:** A just-refunded order may be shipped, or duplicate fulfillment calls may be sent.
- **Recommendation:** Serialize fulfillment authorization and refund-finalization decisions on the order row, atomically persist the fulfillment intent, then dispatch outside the SQL transaction using an idempotency key. Recheck and route conflicting later evidence to review/return handling.

### F-06 — Legacy and external state cannot be classified from source alone

- **Severity:** Medium.
- **Evidence:** Legacy `PaymentMode` and `PaymentStatus` are nullable for compatibility; SQL data and grants were not available.
- **Scenario:** Existing paid/fulfilled orders lack modern transaction references or use an earlier status convention.
- **Impact:** Naively trusting `Paid` risks unauthorized fulfillment. Naively rejecting all legacy orders may block legitimate fulfillment.
- **Recommendation:** Build a read-only evidence classification before rollout and route ambiguous records to manual review.

## F. Payment eligibility policy matrix

### Rules confirmed in current source

| Payment case | Current source behavior | Fulfillment eligibility indicated by source | Status |
|---|---|---|---|
| Single / legacy `PaymentMode=NULL` | Full amount validated against verified provider evidence and successful ledger transaction. | Only exact full settlement, clear financial evidence, order Confirmed, no active exposure/refund/review. Settlement decision also requires success webhook evidence for `CanFulfill`. | Confirmed source rule |
| Split | Each installment is independently verified; second leg blocked until first is Paid. Plan completes only when all installments are Paid and net collection equals total. | No fulfillment for first-leg partial state. All installments Paid and Completed plan required. | Confirmed source rule |
| SNPL | Down payment and future installments are separate attempts/transactions. Early installment payment is permitted while plan remains Active. First verified down payment extends inventory reservation. | No fulfillment on down payment alone. Plan completion requires all installments and full net settlement. | Confirmed source rule |
| Pending / requires customer action / processing | Attempt remains unresolved and can reserve collection exposure. | Deny. | Confirmed source rule |
| Failed attempt | Does not count as collection; retry may be possible if policy permits. | Deny unless full amount independently verified through another valid transaction. | Confirmed source rule |
| Unknown / NeedsReview / contradictory evidence | Retains reconciliation or review state; payment/order moves to review on conflict. | Deny. | Confirmed source rule |
| Partial successful refund | Financial status becomes PartiallyRefunded; balance calculator sets `clear=false` when refund evidence exists. | Deny for new fulfillment authorization. Treatment of already-dispatched goods requires operational policy. | Confirmed source rule plus policy gap after dispatch |
| Full refund | Financial status becomes Refunded. | Deny for new fulfillment. | Confirmed source rule |
| Authorization without capture | Current Stripe settlement path requires successful PaymentIntent and amount received. No separate authorize-only fulfillment policy was found. | Deny absent a separately approved policy. | Current source requires verified collection |

### Business decisions still needed for an actual fulfillment system

The source code currently resolves the essential pre-dispatch policy conservatively: full net settlement and every required installment paid. Before implementation of external fulfillment, the owner should confirm operational details not represented in the backend, including when the fulfillment intent is considered irreversible, handling refunds after dispatch, chargebacks/disputes after shipment, and whether provider webhook evidence is mandatory in addition to provider reconciliation. Current settlement decisions make webhook proof an explicit part of `CanFulfill`, which should be preserved unless the owner changes that policy.

## G. Centralized guard architecture proposal

### Recommendation

Add a dedicated application service such as `IFulfillmentAuthorizationService` and invoke it only from a fulfillment command boundary. This fits the existing Application + Infrastructure repository split and is smaller than moving payment settlement into a new engine. The conceptual method can remain internal to the application layer.

### Responsibility and inputs

The service should load authoritative order, plan/installments, attempts, successful charge/refund ledger rows, provider references and verified webhook/reconciliation evidence. It should validate:

- Order exists and is not canceled/expired/already dispatched.
- `PaymentMode` is supported, including legacy null as Single only when actual evidence supports it.
- Currency and exact order total match ledger totals.
- All successful charges are associated with the correct order/attempt/plan installment.
- `NetSettledMinor = successful captured charges - successful refunds` equals the amount required before dispatch.
- Every Split/SNPL installment is verified Paid and plan Completed.
- No active, Unknown, NeedsReview, contradictory, pending, or unmatched collection attempt exists.
- No refund, dispute, or other blocking financial state exists under the approved policy.
- Required inventory/order lifecycle checks are satisfied.

### Atomicity and concurrency

1. Begin a SQL transaction with the established isolation and acquire locks in the existing order hierarchy, starting with `Orders` before plan/installments/attempts/transactions.
2. Reload current rows after locking. Do not make the authorization decision from a stale read model.
3. Persist a unique fulfillment-intent record or equivalent idempotent command marker in the same transaction as authorization. Unique `OrderId` or a stable fulfillment key should prevent duplicate dispatch intents.
4. Commit before network calls. Never hold SQL locks while calling Shopify, a courier, or a warehouse API.
5. Dispatch using the persisted idempotency key. Record provider result. On timeout, retain an Unknown dispatch outcome and reconcile/query the same provider object. Do not create a replacement shipment blindly.
6. Refund finalization must acquire the same order-level serialization point and reject or review conflicts after fulfillment intent/dispatch.

No such fulfillment schema exists in inspected source. A durable intent/outbox table may be necessary when an external fulfillment provider is added, but should be designed against the actual integration and idempotency contract rather than added speculatively now.

### Errors and audit

Return a stable conflict/locked response for a known ineligible order, a service-unavailable response when payment evidence cannot be loaded, and a review outcome for contradictory evidence. Log only structured safe codes and correlation identifiers. Record actor, order, decision version, and dispatch correlation in an audit trail without logging customer or payment secrets.

## H. Legacy compatibility strategy

No historical order data was queried, so the requested legacy classifications cannot be assigned to real records. Classify records only after a read-only migration/data assessment:

1. **Verifiably eligible:** consistent amount/currency, successful captured transaction or authoritative historical provider evidence, no unresolved attempts, refund, dispute, or contradiction. Preserve eligibility.
2. **Verifiably ineligible:** no collection, partial collection below required amount, successful refund, unresolved payment, or canceled/expired state. Deny fulfillment.
3. **Insufficient history:** legacy `PaymentMode=NULL`, missing `PaymentStatus`, missing provider references, or no trustworthy transaction evidence. Hold for manual review rather than infer payment from `Order.Status`.
4. **Already fulfilled:** identify from actual fulfillment provider records before changing policy. Do not retroactively alter shipping/order history.
5. **Requires manual review:** mismatched totals, currencies, references, timestamps, duplicated transaction identities, or unexplained paid/confirmed status.

Do not bulk backfill payment evidence or rewrite historical transactions. Apply the authorization boundary prospectively and maintain a documented exception review process for existing records.

## I. Test coverage matrix

The tests below were inspected by name/content search. They were **not executed** in this audit. SQL Server tests can write isolated fixtures and therefore were not run as part of a read-only source review.

| Scenario | Existing coverage found | Expected secure behavior | Current assessment / gap |
|---|---|---|---|
| Fully paid single with verified capture | `OrderPaymentBalanceCalculatorTests.FullPaymentExcludesSettledAttemptFromAllocation`; SQL payment lifecycle settlement tests | Allow only at full verified net settlement | Calculation tested; no fulfillment command exists to exercise enforcement |
| Unpaid / no payment | `OrderPaymentBalanceCalculatorTests.UnpaidIsCollectibleOnlyDuringReservation`, `PaidDisplayAloneCannotFulfill` | Deny | Calculator tested; dispatch boundary absent |
| Pending / processing / customer action | Calculator unresolved exposure cases; `PaymentPlanSettlementTests.PendingSecondLegBlocksAnotherAttemptAndFulfillment` | Deny | Decision tested; no actual fulfillment operation |
| Failed payment | `PaymentPlanSettlementTests.FailedSecondLegKeepsFirstCaptureAndAllowsOnlyTheRemainingPayment` | Preserve first capture, deny fulfillment | Settlement tested; no dispatch integration |
| Missing payment record/reference | `OrderPaymentBalanceCalculatorTests.InconsistentEvidenceNeverCounts`, `UnknownAmountIsNotZero`; `PaymentPlanSettlementTests.CrossPlanInstallmentEvidenceRequiresReview` | Deny/review | Unit evidence tests found; no API-level fulfillment test |
| Partial payment below threshold | `PaymentPlanSettlementTests.FirstSplitCaptureIsPartialAndOnlySecondLegBecomesEligible` | Deny | Settlement decision tested |
| Fully settled Split | `PaymentPlanSettlementTests.CompletedSplitRequiresBothVerifiedLegsAndExactNetSettlement` | Allow eligibility after both verified installments and complete plan | Calculation tested; no actual fulfillment endpoint |
| SNPL initial down payment only | Multi-payment settlement tests and SQL workflow tests found | Deny fulfillment; retain reservation | Partial plan decision tests exist; no dispatch test |
| Refunded order | `OrderPaymentBalanceCalculatorTests.LinkedRefundsAreOrderIndependentAndDoNotReopenCollection`, refund SQL tests | Deny new fulfillment; reconcile already dispatched state separately | Payment calculation tested; race with dispatch untested |
| Unknown payment status / contradictory evidence | `OrderPaymentBalanceCalculatorTests.InconsistentEvidenceNeverCounts`, `PaidDisplayAloneCannotFulfill` | Deny/review | Calculation covered |
| Duplicate webhook | `SqlServerWebhookInboxTests`, `SqlServerWebhookRecoveryTests`, payment lifecycle idempotency tests | One financial effect | Payment processing tests exist; no end-to-end fulfillment idempotency |
| Delayed/out-of-order webhook | Payment lifecycle tests and `PaymentStateMachineTests` | No premature authorization; stale observations rejected | Payment state covered; fulfillment boundary absent |
| Direct admin fulfillment request | No fulfillment endpoint found | Deny unless guard succeeds | Not implemented / not testable |
| Internal API fulfillment request | No fulfillment endpoint found | Same guard as admin/customer entry point | Not implemented / not testable |
| Background fulfillment job | No such job found | Guard on every dispatch attempt | Not implemented / not testable |
| Provider/database unavailable | `OrderCheckoutRepository.CancelOrderAsync` and inventory schema guard tests; payment API returns safe errors | Deny fulfillment | Read paths fail/return errors, but no fulfillment command to verify |
| Concurrent refund and fulfillment | Refund SQL tests exercise refund locking; no fulfillment service | Exactly one serialized financial/dispatch outcome | Missing integration/race test |
| Legacy order with evidence | Legacy-compatible financial calculator tests exist | Preserve only if verifiable | No actual legacy data classification; no fulfillment endpoint |
| Direct database order status write | No database security principal evidence; no financial status constraint | App service principal should be only writer; downstream must not trust status alone | DB permissions unavailable; status strings not constrained by EF checks |

### Relevant test sources

- `Shopify-Backend-API/Shopify.Auth.Tests/OrderPaymentBalanceCalculatorTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentPlanSettlementTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentStateMachineTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookInboxTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookRecoveryTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerRefundFoundationTests.cs`

## J. Prioritized implementation roadmap

| Priority | Work | Complexity | Dependencies | Affected modules |
|---|---|---|---|---|
| 1 — Critical | Identify the actual operational fulfillment/shipping system and every dispatch entry point. Do not enable dispatch until this inventory is complete. | Medium | Deployment/operations owner; external provider details | API, Admin/warehouse, external integration |
| 2 — Critical | Implement a dedicated transactional fulfillment authorization and intent command. Reuse existing financial calculations and order-first lock order. Fail closed on unavailable or inconsistent evidence. | High | Step 1, confirmed business policy, idempotency contract | Application, Infrastructure, Domain, SQL Server |
| 3 — Critical | Integrate the guard at every fulfillment, label, shipment, warehouse, and automatic forwarding path. Dispatch outside SQL transaction with durable idempotency and recovery. | High | Step 2, provider capabilities | API, worker/outbox, integrations |
| 4 — High | Define post-dispatch refund, chargeback, cancellation, and return handling. Prevent new fulfillment after successful refund and route conflicts to review. | Medium | Operational policy; existing RefundService | Refund, fulfillment integration, audit |
| 5 — High | Classify existing legacy and already-fulfilled orders from read-only authoritative evidence. Apply targeted manual-review exceptions rather than trusting status. | Medium/High | Read-only production-safe evidence extraction and data owner | Reporting, admin review, payment ledger |
| 6 — High | Add unit, API, SQL Server locking/concurrency, duplicate command, webhook race, refund race, and worker retry tests. | High | Steps 2–4; isolated test DB/provider fakes | Auth tests, API tests, SQL integration tests |
| 7 — Medium | Add safe decision/dispatch metrics and audit events. Alert on rejected, unknown, stale, and conflicting fulfillment outcomes. | Medium | Guard implementation | Metrics, logs, admin audit |

## K. Go / No-Go assessment

**NO-GO for production fulfillment authorization assurance.**

The payment system has substantial fail-closed settlement controls. The code requires exact verified collection for Single orders and full installment settlement for Split/SNPL before the calculated eligibility becomes true. Reservation cancellation/expiration also uses conservative payment checks and transactional inventory restoration.

However, the audited backend contains no fulfillment execution path and no centralized authorization boundary that every shipping action must call. The `CanFulfill` flag is a decision result, not a protected command. The audit also cannot inspect external systems, production database permissions, or existing fulfilled-order history. Until the actual fulfillment entry points are identified and wired to an atomic fail-closed guard, a production-safe claim is unsupported.

### Evidence status

- **Verified from current source:** order/payment transitions listed above; full-settlement and review checks; Split/SNPL installment settlement requirements; lack of fulfillment/shipping code in inspected backend; absence of order/payment status-pair check constraints in current EF configuration; unit/integration test source coverage identified.
- **Not verified:** live SQL schema and permissions; any production/warehouse/Shopify/courier integration outside this repository; existing fulfilled/shipped orders; runtime API behavior; tests executed in this audit; operational refund/dispatch race behavior.
- **No implementation was performed.**

## Read-only safety statement

No source files, database schemas, database records, application configuration, or running services were modified. No migrations, payment operations, refunds, webhook calls, reconciliation, fulfillment, or shipment operations were executed. Existing working-tree changes were preserved. This audit created only this report.
