# Gearix Hybrid Fulfillment Architecture — Phase 1 Discovery Audit

**Audit mode:** Read-only source and architecture discovery
**Audit date:** 2026-12-17
**Overall recommendation:** **NO-GO for fulfillment dispatch in the current backend. GO to phased design/implementation preparation after the unresolved operating policies in Section 13 are confirmed.**

## 1. Executive summary

Gearix has a mature payment and refund subsystem, order checkout with inventory reservation/expiry, order/payment status read models, and a signed Stripe webhook inbox with retry and reconciliation workers. The current backend does not contain a fulfillment aggregate, shipment/label/tracking persistence, a fulfillment API, a warehouse operation, a courier or Shopify Admin API adapter, a fulfillment dispatcher, or a general outbound outbox.

`Order.Status` includes values that look like fulfillment states (`Confirmed`, `Processing`, `Shipped`, `Delivered`), and Flutter presents them as fulfillment progress. In the inspected backend, application writes found for this field are limited to creating `PendingPayment`, confirming on fully verified settlement, and cancelling/expiring eligible unpaid or safely cancelled reservations. No backend writer to `Processing`, `Shipped`, or `Delivered` was found. The UI is therefore a status display, not proof of a shipment integration.

The backend calculates payment eligibility in `PaymentSettlementService` and `OrderPaymentBalanceCalculator`. `PaymentSettlementService` returns `CanFulfill` only when payment requirements and webhook evidence are satisfied. The balance calculator is explicitly invoked in a shadow/diagnostic path and has no authorization return path to callers. Neither calculation is consumed by a fulfillment command because no such command was found. Payment safety is consequently **not yet an end-to-end fulfillment authorization boundary**.

### Verified conclusions

- Single, Split, and SNPL settlement evidence is held in the existing order, attempt, transaction, plan, installment, and webhook tables. The existing payment engine can be reused as the sole financial authority.
- Order creation and reservation are transactional. Payment attempt registration, provider settlement, cancellation, plan cancellation, reservation expiration, and refund operations use SQL transactions and order-first locking in the relevant writers.
- Payment settlement and refund completion write financial state in the same transaction as their ledger/event updates, subject to their existing contracts.
- Existing authorization policies distinguish `CatalogAdmin`, `FinancialRefund`, and `FinancialRefundRead`. No fulfillment permission/policy is present in the inspected API.
- EF Core configuration and migrations show no fulfillment/shipment tables. No live database schema or production data was queried.
- The current workspace already contained many modified and untracked files before this task. They were preserved.

### Unavailable evidence

This audit did not connect to SQL Server, inspect production database permissions, inspect deployed services, call APIs, run tests, or contact Stripe/Shopify/courier providers. A separate warehouse or integration service outside the repository cannot be ruled out. The findings below describe the complete code-search scope, not systems to which the workspace had no access.

## 2. Verified current architecture

### 2.1 Solution structure

- `Shopify-Backend-API/Shopify.Api` is the ASP.NET Core API and composition root. `Program.cs` registers controllers, authorization policies, repositories, payment/refund services, and four hosted services.
- `Shopify-Backend-API/Shopify.Application` holds checkout, payment, settlement, refund contracts and domain/application logic.
- `Shopify-Backend-API/Shopify.Domain` holds orders, items, attempts, transactions, plans, installments, webhook events, refund records, product, and inventory entities.
- `Shopify-Backend-API/Shopify.Infrastructure` holds SQL Server EF configuration/migrations, repositories, Stripe gateways, and inventory reservation policy.
- `Shopify-Backend-API/Shopify.Auth.Tests` contains unit, API, and SQL Server integration tests.
- Flutter under `lib/` displays order, payment, plan, and admin read-model information. Source search found no Flutter request that changes order fulfillment status or dispatches a shipment.
- `Shopify-Backend-API/recommendation-service` is also part of the solution. The source search found product recommendation/catalog use, not a fulfillment adapter.

The project targets .NET 9 and uses EF Core with SQL Server according to the API and project configuration. No database connection was made to validate a running schema.

### 2.2 Current lifecycle components

| Concern | Current component | Responsibility |
|---|---|---|
| Checkout validation | `OrderCheckoutService` | Quote/token/payment-plan validation, order creation delegation |
| Order persistence | `OrderCheckoutRepository` | Atomic order/plan creation, stock decrement, cancellation, plan cancellation, reservation expiry/restoration |
| Payment orchestration | `PaymentService` | Payment attempt creation, Checkout Session flow, signed webhook verification, provider retrieval/reconciliation |
| Payment persistence | `PaymentRepository` | Idempotent attempts, provider observation locking, financial transaction creation, plan/installment/order payment-state changes, webhook inbox operations |
| Stripe integration | `StripePaymentGateway` | Checkout, retrieval, webhook verification, provider evidence mapping |
| Payment eligibility read decision | `PaymentSettlementService` | Settlement status and read-model `CanFulfill` decision |
| Shadow balance calculation | `OrderPaymentBalanceCalculator` / `PaymentBalanceShadow` | Financial consistency comparison and diagnostics; shadow output is not an authorization result to the caller |
| Reservation safety | `InventoryReservationPolicy`, `OrderReservationExpirationService` | Determine when unpaid reservations may safely expire and restore stock |
| Refunds | `RefundService`, `RefundRepository`, refund gateway/reconciliation | Per-charge authorization, reservation, provider state, refund ledger and audit transitions |
| Fulfillment | None found in inspected backend | No command, aggregate, persistence, or dispatch implementation located |

### 2.3 Background workers

`Program.cs` registers:

- `OrderReservationExpirationService` (`Program.cs:217-220`) to expire safe unpaid reservations.
- `RefundReconciliationService` (`Program.cs:294-298`) to reconcile refund requests.
- `PaymentWebhookRetryService` (`Program.cs:299-301`) to process the durable inbound payment webhook inbox.
- `PaymentReconciliationService` (`Program.cs:301-302`) to retrieve/reconcile provider state for payment attempts.

No fulfillment, warehouse, courier, shipping-label, tracking-polling, or outbound dispatch worker was found.

## 3. Complete order lifecycle transition matrix

The following matrix covers application-side state writes found in backend C# source, excluding generated migrations and test fixture mutations.

| Field | From | To | Writer and trigger | Conditions and payment guard | Fulfillment implication |
|---|---|---|---|---|---|
| `Order.Status` | Not created | `PendingPayment` | `OrderCheckoutRepository.CreateOrderAsync` (`:212-245`), called by authenticated `POST /api/orders` | Checkout quote and request validation; inventory decremented and order/items inserted in transaction. `PaymentStatus` starts Unpaid. | Not eligible. |
| `Order.PaymentStatus` | Not created | `Unpaid` | `OrderCheckoutRepository.CreateOrderAsync` (`:212-225`) | Initial payment state. | Not eligible. |
| `Order.Status` | `PendingPayment` | `Confirmed` | `PaymentRepository.ApplyVerifiedProviderStateAsync` (`:513-519`) | Single payment requires validated provider evidence and exact full collection. A late/conflicting payment does not follow normal confirmation and is routed to review. | This is a status transition only. No dispatch occurs. |
| `Order.PaymentStatus` | `Unpaid` | `Paid` | `PaymentRepository.ApplyVerifiedProviderStateAsync` (`:488-519`) | Verified successful provider intent, correct order/attempt/references/amount/currency, unique transaction, full net settlement. | Read-model eligibility may become true when webhook evidence is also present. |
| `Order.PaymentStatus` | `Unpaid`/`PartiallyPaid` | `PartiallyPaid` | `PaymentRepository.ApplyVerifiedProviderStateAsync` (`:529-561`) | A valid plan installment is captured, but plan net settlement is below total. | Not eligible for fulfillment. |
| `Order.PaymentStatus` | `PartiallyPaid` | `Paid` | `PaymentRepository.ApplyVerifiedProviderStateAsync` (`:533-558`) | All installments Paid, net captured less refunds equals plan total. Plan becomes Completed and order Confirmed in the same SQL transaction. | Read-model eligibility still requires success webhook evidence for every charge. No dispatch occurs. |
| `Order.PaymentStatus` | Existing financial states | `RequiresReview` | `PaymentRepository.ApplyVerifiedProviderStateAsync` (`:420-437`, `:477-485`, `:520-545`) or `RefundRepository` on mismatch (`:433-442`, `:659-660`) | Conflicting identity, amount, currency, plan, late-success, or financial evidence. | Must deny fulfillment. |
| `Order.Status` | `PendingPayment`/`Unpaid` | `Cancelled` | Customer `POST /api/orders/{id}/cancel`; `OrderCheckoutRepository.CancelOrderAsync` (`:313-335`) | Order-first lock, serializable transaction, schema-ready protection, no successful payment and only provider-confirmed terminal attempt outcomes. Stock restore is transactional. | Cancellation only. |
| `Order.Status` | `PendingPayment`/`Unpaid or PartiallyPaid` | `Cancelled` | Admin `POST /api/admin/orders/{id}/payment-plan/cancel`; `CancelPaymentPlanAsync` (`:83-153`) | Financial authorization; active plan; all attempts resolved and all provider sessions terminal; unpaid installments cancelled. Inventory is restored transactionally. A prior captured partial payment remains on ledger. | Cancellation only. Refund remains a separate workflow. |
| `Order.Status` | `PendingPayment`/`Unpaid` | `Expired` | `OrderReservationExpirationService` → `ExpireDueOrdersAsync` (`:341-358`) → `TryReleaseAsync` (`:361-379`) | Due reservation plus `InventoryReservationPolicy.ReleasableOrders`; payment schema ready, no successful transaction, no unresolved/unproven attempt; locked eligibility recheck; stock restoration in same transaction. | Expiration only. |
| `Order.Status` | Any | `Processing` | No backend application write found | Status constant exists in `Order.cs:49-58`; no API/job/repository writer found. | Not verified outside this repository. |
| `Order.Status` | Any | `Shipped` | No backend application write found | Status constant exists; no shipment/dispatch writer found. | Not verified outside this repository. |
| `Order.Status` | Any | `Delivered` | No backend application write found | Status constant exists; no delivery callback/update found. | Not verified outside this repository. |
| `Order.Status` | Any | `Failed` | No Order Failed state exists in `OrderStatuses` | Provider failures affect `PaymentAttempt`, not order status. | No direct fulfillment effect. |
| `Order.PaymentStatus` | `Paid` | `PartiallyRefunded`/`Refunded` | `RefundRepository.ApplyProviderStateAsync` (`:405-443`) | Successful refund evidence validated; refund transaction recorded; totals recomputed from successful charge/refund ledger. Contradictions set RequiresReview. | No corresponding shipment stop/recall/return transition exists. |
| `OrderItem` | Not inserted | Inserted with order | `OrderCheckoutRepository.CreateOrderAsync` (`:237-245`) | Checkout calculation snapshot and stock reservation; part of order transaction. | No later order-item edit/fulfillment allocation path found. |
| `OrderItem` | Existing | Modified/deleted | No order-item mutation endpoint/service found | Product metadata APIs do not mutate order snapshots. | No partial allocation records exist. |

`OrderStatuses` and `PaymentStatuses` are string constants in `Shopify-Backend-API/Shopify.Domain/Entities/Order.cs:49-68`. This matrix reflects source-level writers, not observed production history.

## 4. Fulfillment and shipping entry-point inventory

### 4.1 Dispatch-capable entry points found

| Entry point | Source / trigger | Payment authorization | Bypass possibility | Finding |
|---|---|---|---|---|
| None in backend source | Full scan of backend API/Application/Infrastructure/Domain and solution source for fulfillment, shipment, courier, tracking, Shopify Admin, dispatch, and warehouse terms | Not applicable | Unknown for external/deployed systems | No app-owned dispatch implementation was found. |

### 4.2 Related order/admin/inventory routes found

| Route or action | Source | Effect | Payment/fulfillment relevance |
|---|---|---|---|
| `POST /api/orders/quote`, `POST /api/orders/snpl-preview`, `POST /api/orders` | `OrdersController.cs:16-39` | Validates quote/plan and creates order | Order creation/reservation only. Does not dispatch. |
| `GET /api/orders`, `GET /api/orders/{id}`, `GET /api/orders/{id}/payment-plan` | `OrdersController.cs:42-68` | Owner-scoped read models | No mutation. |
| `POST /api/orders/{id}/cancel` | `OrdersController.cs:70-75` | Safe customer cancellation/release | Release only, no shipping. |
| `POST /api/orders/{id}/payment-attempts` and installment variant | `PaymentsController.cs:10-28` | Creates payment attempt and checkout flow | Payment only. |
| `POST /api/webhooks/stripe` | `PaymentsController.cs:74-117` | Signed inbound payment webhook | Settlement only. Does not call a fulfillment service. |
| `GET /api/orders/{id}/payments` | `PaymentsController.cs:38-44` | Returns payment history and settlement decision | `CanFulfill` is informational to caller; no dispatch. |
| `GET /api/admin/orders`, `GET /api/admin/orders/{id}` and dashboard routes | `AdminRefundsController.cs:18-71`, `AdminDashboardController.cs:8-39` | Read/filter dashboard data | No status mutation or fulfillment action. |
| `POST /api/admin/orders/{id}/payment-plan/cancel` | `AdminPaymentPlansController.cs:17-20` | Cancels eligible plan and restores inventory | FinancialRefund authorization; no shipment. |
| `POST /api/admin/orders/{id}/refunds...` | `AdminRefundsController.cs:74-140` | Creates, approves, reconciles, or reviews refunds | Financial refund actions, not fulfillment. |
| `POST /api/Product/{id}/restock`, `/stock-adjustments` | `ProductController.cs:58-72` | CatalogAdmin modifies available product quantity | Inventory mutation, not order dispatch. CatalogAdmin is not a financial or fulfillment authorization. |

### 4.3 UI and external integrations

Flutter model `lib/models/order_summary.dart` parses order status into a `Fulfillment` enum. Order list/details and admin dashboard present labels and filters for Confirmed, Processing, Shipped, and Delivered. The status strings are display data. Stripe return UI explicitly describes fulfillment as backend-controlled and does not expose fulfillment mutations. No client-side shipping integration or status-writing HTTP call was found in the scanned Flutter source.

The complete source scan included `Shopify-Backend-API`, `lib`, `test`, `scripts`, `tools`, `web`, `android`, and `ios`, with source/config extensions `.cs`, `.dart`, `.py`, `.json`, `.sql`, `.ps1`, `.xml`, `.gradle`, `.kt`, and `.swift`. Generated build, migration, dependency, and package directories were excluded where appropriate. Matches in Flutter localization are presentation copy, not provider integrations. No Shopify Admin API, courier, label, tracking API, or warehouse API client was located.

This does not establish that no external service or manually operated process exists. Such systems were outside runtime inspection.

## 5. Existing payment authorization integration map

### 5.1 Source of truth and relationships

The existing persistence model in `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs` contains:

- `Orders` and `OrderItems` (`DbSet`s at lines 25-26). Orders are tied to a user; items are tied to products. Order checkout snapshots item name/price/quantity.
- `PaymentAttempts` (line 27), bound to order/user/provider/amount/currency, optional plan installment, provider session/intent references, idempotency keys, `RowVersion`, and reconciliation evidence.
- `PaymentTransactions` (line 28), immutable financial ledger rows tied to an order and payment attempt. Unique provider transaction reference and charge-reference indexes prevent duplicate provider financial references (`AppDbContext.cs:284-302`).
- `PaymentWebhookEvents` (line 29), uniquely keyed by provider/event ID, with processing status, rowversion, attempt association, and safe diagnostics (`:401-415`). This is an inbound webhook inbox, not an outbound event bus.
- `PaymentPlans`/`PaymentPlanInstallments` (`:201-273`) with composite ownership keys, unique sequence, unique settled-transaction link, active-plan index, and rowversions.
- Refund request, transition, external-refund records and their constrained ledger relationships (`:306-396`).
- No fulfillment order, item allocation, intent, shipment, provider directory, fulfillment event, or generic `OutboxMessage` set/table is present in the inspected EF model.

### 5.2 Single payment

`PaymentRepository.ApplyVerifiedProviderStateAsync` (`Shopify.Infrastructure/Services/PaymentRepository.cs:398-590`) starts a serializable transaction, locks/reloads the order and payment attempt, verifies checkout/intent references and event correlation, checks the exact amount/currency and collision/duplicate ledger state, then writes one successful Charge transaction. It updates the order to Paid/Confirmed only if the exact full amount is collected and the state-machine permits it. Pending/unknown/failed observations do not prove payment.

`PaymentSettlementService.Decide` (`Shopify.Application/Services/PaymentSettlementService.cs:11-53`) independently validates the one-full-payment case. It returns `CanFulfill=true` only for a valid full successful charge, Paid order, allowed order lifecycle state, and processed success webhook, with `Order.Status=Confirmed` (`:28-46`). Provider reconciliation without webhook evidence may establish payment status but does not set fulfillment eligibility.

### 5.3 Split and SNPL

`PaymentPlan` and `PaymentPlanInstallment` use composite order ownership. `PaymentRepository.RegisterInstallmentPaymentAttemptAsync` (`:85-164`) uses a serializable transaction and locks order → plan → installment. It verifies owner, active plan, order/payment status, expiry/reservation, installment amount/currency/status and prevents a second Split leg before leg one is Paid. Unique filtered active-attempt indexes provide a second database guard.

Settlement (`PaymentRepository.cs:463-562`) verifies the installment belongs to the active plan and order, exact plan total and amount, and Split sequencing. It marks a plan installment Paid only after provider evidence. The plan/order become Completed/Paid/Confirmed only when every installment is paid and net captured funds equal the plan total. A late success or discrepancy becomes NeedsReview/RequiresReview.

`PaymentSettlementService.DecidePlan` (`PaymentSettlementService.cs:55-120`) validates plan/order/user identity, active plan reference, plan total/currency, installment counts/sums/ownership, attempt and transaction associations, captured/refunded totals, and completed plan state (`:64-97`). For a Paid plan it sets `CanFulfill` only when every installment is Paid, plan is Completed, net settlement equals total, webhook evidence exists for every charge, and order status is Confirmed (`:87-97`). A partial, pending, expired, or review state returns `CanFulfill=false`.

### 5.4 Refund interaction

`RefundRepository.ReserveAsync` (`Shopify.Infrastructure/Services/RefundRepository.cs:134-180`) uses serializable isolation and locks Order before original charge and refund evidence. Plan refunds are blocked until plan collection exposure is canceled/resolved (`:320-340`). `ApplyProviderStateAsync` locks order → charge → request, maps provider refund states, validates identity, and records a refund ledger transaction only on verified success (`:342-460`). It recalculates `Order.PaymentStatus` from successful captured charges and successful refunds (`:405-443`).

There is no fulfillment intent/dispatch state for refund code to inspect, and no mutual exclusion rule between a future dispatch and a refund reservation. That coordination must be added at implementation time.

### 5.5 Balance calculator and shadow mode

`OrderPaymentBalanceCalculator.Calculate` computes net captured less successful refunds, checks evidence consistency and active exposure, and returns `CanFulfill` for a Confirmed/Paid order with exact net total and no unresolved balance (`Shopify.Application/Services/OrderPaymentBalanceCalculator.cs:174-196`). However, `PaymentBalanceShadow` explicitly says its result is observation-only and unavailable to the caller for authorization (`Shopify.Infrastructure/Services/PaymentBalanceShadow.cs:12-20`). `PaymentBalanceShadow.Compare` calls the calculator only for comparison/logging (`:76-118`). Do not promote the shadow result into an independent financial engine or use it as the sole fulfillment permission. Reuse the live settlement contracts and ledger evidence behind a transactional command.

### 5.6 Webhook and reconciliation

The Stripe controller is anonymous only at the transport layer and requires a signature before calling `PaymentService` (`PaymentsController.cs:74-117`). Payment webhook events are persisted uniquely and claimed with leases/rowversion. `PaymentWebhookRetryService` is inbound processing. `PaymentReconciliationService` retrieves provider state for existing attempts. Neither is an outbound fulfillment event consumer.

## 6. Database/entity relationship findings

The findings here describe the current EF model and migration source, not a live SQL Server schema check.

| Relationship / integrity control | Current EF evidence | Fulfillment consequence |
|---|---|---|
| Order → OrderItem | `OrderItem.ProductId` FK, restrictive delete (`AppDbContext.cs:153-161`); order creation persists items with order transaction (`OrderCheckoutRepository.cs:237-245`). | No immutable allocation of ordered quantities to fulfillment batches exists. |
| Order → PaymentAttempt | Attempt FK to Order, plus composite `(Id,OrderId)` alternate key; order-scoped idempotency unique (`AppDbContext.cs:179-192`). | Good basis for authoritative payment evidence. |
| Order → PaymentPlan | `Orders(ActivePaymentPlanId,Id)` composite FK to plan `(Id,OrderId)` (`AppDbContext.cs:147-150`, plan AK at `:224`). | Prevents cross-order active plan pointer. |
| Plan → Installment | Composite `(PaymentPlanId,OrderId)` FK to plan `(Id,OrderId)` and unique `(PlanId,SequenceNumber)` (`AppDbContext.cs:255-273`). | Existing plan ownership can safely inform fulfillment eligibility. |
| Installment → PaymentAttempt | Composite FK includes installment ID and order ID; filtered unique active attempt index (`AppDbContext.cs:187-192`). | Prevents cross-order installment attempt and parallel active collection. |
| Order/Attempt → PaymentTransaction | Transaction FK to order and composite attempt/order FK; unique provider transaction reference; unique Charge provider reference where present (`AppDbContext.cs:284-295`). | Ledger remains financial authority, not a shipment record. |
| PaymentWebhookEvent → PaymentAttempt | Restrictive optional attempt FK and unique `(Provider,ProviderEventId)` (`AppDbContext.cs:401-415`). | Inbound proof is available for decision; event itself must not dispatch fulfillment automatically. |
| Refund records → Order/Attempt/Charge/Result | Composite FKs and unique refund/ledger identities (`AppDbContext.cs:306-396`). | Strong refund provenance; no shared fulfillment exclusion yet. |
| Order status constraints | Bounded strings, rowversion, payment-mode check, order index, active-plan composite FK (`AppDbContext.cs:119-150`). No status/payment-state database check or fulfillment FK exists. | Out-of-band writers can create state combinations the application does not emit. Actual DB grants were not checked. |
| Reservation representation | `Order.InventoryReservationExpiresAt` plus decremented `Product.StockQuantity`; no reservation entity/table found. | Fulfillment allocation must not infer available stock from order status alone. Needs a defined conversion from reserved quantity to committed fulfillment quantity. |

## 7. Recommended Hybrid architecture

### 7.1 Boundaries

Keep `Order` as the commerce/order aggregate and the existing payment system as the only authority for financial settlement. Add a separate fulfillment aggregate and application command boundary. Do not make Stripe, a courier, Shopify, or the Flutter client authoritatively set financial or Gearix order state.

Recommended flow:

1. Authenticated, policy-authorized admin/warehouse command requests fulfillment for an order or item allocation.
2. A transactional application service acquires the order serialization lock, reloads payment/plan/refund/attempt evidence, calls the existing settlement rules, checks inventory and order state, and persists a durable fulfillment intent and its item allocation.
3. Transaction commits before network I/O or warehouse activity.
4. A dispatcher claims the durable intent and calls either an internal warehouse handler or a registered external provider adapter with a stable idempotency key.
5. Provider result/event updates shipment/fulfillment state idempotently. Timeouts become Unknown and retain the intent for same-reference retrieval/reconciliation.
6. `Order.Status` remains a compatibility summary derived from fulfillment plus payment lifecycle transitions. It must not become a second source of financial truth.

### 7.2 Authorization service shape

Suggested application interfaces:

```csharp
public interface IFulfillmentAuthorizationService
{
    Task<FulfillmentAuthorizationDecision> EvaluateLockedAsync(
        int orderId, CancellationToken cancellationToken);
}

public interface IFulfillmentCommandService
{
    Task<FulfillmentIntentResult> RequestAsync(
        FulfillmentRequest request, string actorId, string idempotencyKey,
        CancellationToken cancellationToken);
}

public interface IFulfillmentProvider
{
    string ProviderCode { get; }
    Task<DispatchResult> DispatchAsync(FulfillmentDispatchRequest request,
        CancellationToken cancellationToken);
    Task<DispatchResult> RetrieveAsync(string providerReference,
        CancellationToken cancellationToken);
}
```

Names are illustrative. The authorization decision must be evaluated inside the command transaction and cannot be reused later as an unlocked bearer token.

### 7.3 Fail-closed eligibility

The new command should deny unless all conditions are established from current persisted evidence:

- Order exists, is not canceled/expired, and has valid owner/order items.
- Payment mode is null/Single, Split, or SNPL and satisfies the existing mode-specific settlement rule.
- `NetSettledMinor = successful captured Charges - successful Refunds` equals the amount required by the order before fulfillment.
- Single has a fully verified full amount. Split has every installment Paid and the plan Completed. SNPL has every scheduled installment Paid and the plan Completed.
- Provider/attempt/order/plan/installment/transaction references and currency/amount match.
- Required successful webhook evidence is present under the current `PaymentSettlementService` contract.
- No pending, active, Unknown, NeedsReview, contradictory or uncorrelated payment evidence exists.
- No refund reservation/dispatch/pending/unknown/review conflict exists.
- Inventory is available and the requested quantities do not exceed ordered/unfulfilled quantities.
- No prior active/completed fulfillment intent conflicts with the idempotency key or allocation.

Database outage, provider evidence unavailability, unrecognized state, or inconsistent rows must return a structured denial or manual-review outcome. Do not downgrade to checking `Order.Status == Confirmed`.

## 8. Proposed entities and constraints

The following are architectural recommendations only. No entity or migration was created.

| Entity | Recommendation / purpose | Relationship and integrity | Necessity |
|---|---|---|---|
| `FulfillmentOrders` | Recommended aggregate per dispatch/allocation batch, with `OrderId`, state, execution mode (`Internal`/`External`), provider code, created/updated timestamps, and `RowVersion`. | FK to Order; rowversion; check-constrained states; idempotency key unique. For MVP, enforce one active fulfillment allocation per order unless partial fulfillment is explicitly approved. | Core persistence needed for Gearix-owned lifecycle. |
| `FulfillmentItems` | Required if item-level picking, partial quantities, multiple packages, or multiple providers are supported. Stores OrderItem reference, allocated quantity, fulfilled quantity, and state. | FK to fulfillment and OrderItem; positive quantity; unique `(FulfillmentOrderId,OrderItemId)`; transactional sum cannot exceed ordered quantity. | Required for accurate inventory and partial shipment tracking. May be deferred only if whole-order dispatch is a deliberate MVP constraint. |
| `FulfillmentIntents` | Durable idempotent command/outbox record created atomically with authorization. Stores command/request key, provider target, status, attempt lease, provider reference, safe diagnostic, and timestamps. | FK to FulfillmentOrder; unique client idempotency key and provider dispatch key; rowversion; status check. | Required to survive crash/timeout between authorization and external dispatch. |
| `FulfillmentShipments` | One or more parcels/shipments, tracking number/reference, carrier, service, status, timestamps and delivery evidence. | FK to FulfillmentOrder; unique `(ProviderCode,ProviderShipmentReference)`; tracking uniqueness only if provider guarantees it; rowversion. | Needed for unified tracking and multi-package provider execution. |
| `FulfillmentProviders` | Avoid a mutable provider registry table initially. Use typed adapters and stable provider codes from configuration. Never store secrets in provider rows. | If later dynamically administered, provider code must be unique, enabled state audited, credentials remain in secret storage. | Not needed for a small fixed provider set. |
| `FulfillmentEvents` | Append-only normalized event history for internal transitions and external callbacks. Persist provider event ID, provider code, entity reference, event type, occurrence/receipt time, correlation, and safe payload fields. | Unique `(ProviderCode,ProviderEventId)`; FK to shipment/fulfillment; immutable rows; signature verification before correlation. Avoid raw PII payload retention unless required. | Recommended for auditable transitions and idempotent webhook/tracking updates. |
| General `OutboxMessages` | No general application outbox was found. For initial fulfillment, use `FulfillmentIntents` as the narrowly scoped dispatch outbox. | If other bounded contexts later need generic events, add a generic outbox separately with aggregate/version/idempotency constraints. | Do not duplicate intent and outbox tables without a demonstrated multi-consumer need. |

### Migration ordering and compatibility

Additive migration only. Do not backfill inferred financial or fulfillment history. Add new nullable references/summary fields first if needed, create fulfillment root tables, dependent item/intent/shipment/event tables in dependency order, then FKs/indexes/check constraints. Preserve historical Orders and existing API status values. Keep legacy records without fulfillment rows as `Unclassified/NotStarted` at the new read layer, not as implicitly shipped or eligible.

## 9. Security and transaction design

### 9.1 Authorization

- Define dedicated fulfillment read and operate policies. Do not reuse `CatalogAdmin`, `FinancialRefund`, or general Admin as fulfillment permission.
- Require authenticated actor identity for manual warehouse/admin commands and audit every decision/transition.
- Keep customer routes read-only for tracking. Never let a customer authorize fulfillment or set shipment state.
- External callbacks must validate provider signatures/account context, provider event identity, shipment reference, and correlation before state changes.
- Avoid storing credentials, PAN/card data, raw provider secrets, or unnecessary customer payloads in fulfillment events/logs.

### 9.2 Locks and state fencing

Existing writers use an order-first serialization point:

- Payment settlement locks Order, then plan, installment and attempt (`PaymentRepository.LockedAsync`, `:274-300`).
- Refund reservation/settlement locks Order before charge and refund data (`RefundRepository.cs:134-150`, `:348-351`).
- Order cancel/expire locks Order and repeats eligibility in the update (`OrderCheckoutRepository.cs:313-379`).

Use the same order-first lock at fulfillment authorization. While holding it, re-read current plan/installment, attempt, charge/refund ledger, active refund request, order rowversion, and inventory. Use a serializable transaction or the existing locking pattern with rowversion/unique constraints. Persist the authorized intent and item allocation atomically. Do not hold locks while making a network call or waiting for a warehouse user.

### 9.3 Durable dispatch and unknown outcome

- Claim a ready intent in a short transaction using rowversion/lease fencing.
- Call provider after commit with the same stable idempotency key for a retry.
- If provider confirms an operation, persist provider reference and state idempotently.
- If the call times out, record Unknown. Retrieve/query by merchant reference or provider idempotency key. Do not create a replacement shipment until the original outcome is resolved.
- If a provider offers no idempotency or discovery mechanism, keep the intent blocked for operator reconciliation rather than blindly retrying.
- Persist callback event identity before applying state. Duplicate/out-of-order events must be idempotent and monotonic or routed to review.

## 10. Refund and fulfillment concurrency strategy

Both refund and fulfillment decisions need a shared order-level serialization protocol:

1. **Refund reservation wins first:** fulfillment command sees any reserved, dispatching, pending, unknown, or NeedsReview refund exposure and denies or requires review according to existing refund state. Current `RefundRepository` already locks the Order and original charge and counts reservation exposure for refund capacity, but it has no fulfillment rows to inspect.
2. **Fulfillment intent wins first:** refund request must see a ReadyToDispatch/Dispatching/Unknown/Submitted fulfillment intent under the same Order lock. It must not assume that a provider-side shipment can be canceled. It should reject or route to a separate post-dispatch return/refund policy.
3. **No network call inside either transaction.** Commit one durable intent/reservation, release locks, then perform provider I/O.
4. **Unknown dispatch/refund:** retain both evidence and capacity/operational reservation until retrieval/reconciliation resolves the state. Do not silently release or create duplicates.
5. **After shipment acceptance:** a later successful refund, chargeback, or dispute cannot revert a physical dispatch. Record an operational/financial conflict and route it to return/recall/manual review. Do not regress immutable history.
6. **Duplicate fulfillment commands:** unique idempotency key plus unique order/allocation constraints and one durable intent must converge to the same result.

Business policy is still needed for whether a refund is blocked after authorization but before provider acceptance, how accepted-but-not-picked shipments are canceled, and how disputes/returns work after dispatch. The safe default until approved is fail closed and manual review.

## 11. Legacy compatibility strategy

No production database data was queried. Do not classify actual historical orders based on the current source alone.

| Classification | Evidence requirement | Handling |
|---|---|---|
| Verifiably eligible | Exact order total/currency matched by successful captured transaction(s), correlated attempts/provider references, no refunds/reversals, no unresolved attempts, and no contradictory status. | Preserve existing order. Create new fulfillment intent only after current verification under lock. |
| Verifiably ineligible | No successful collection, net below required total, successful refund, unresolved pending/unknown attempt, cancelled/expired order, or review status. | Deny dispatch. Keep available for payment/review/cancellation policy. |
| Insufficient evidence / manual review | Legacy `PaymentMode=NULL`, missing provider transaction reference, missing webhook/provider proof, inconsistent payment status, absent ledger, or uncorrelated payment. | Hold and review. Do not infer collection from `Order.Status=Confirmed` or `PaymentStatus=Paid` alone. |
| Already fulfilled | Verified record from actual warehouse/carrier/Shopify system with matching order/provider identifier and event history. | Preserve history. Do not create a second dispatch. Import only through a controlled, auditable reconciliation. |
| Financial/operational inconsistency | Duplicate provider references, amount/currency mismatch, shipment exists while order payment is incomplete, refund after shipment, or unknown provider dispatch outcome. | Quarantine/NeedsReview and require manual reconciliation. No automatic rewrite/backfill. |

Recommended rollout is prospective. First perform a read-only legacy survey and identify operational truth sources. Keep ambiguous historical records out of automatic dispatch until reviewed. No blanket rejection of all legacy orders, and no blanket trust of legacy statuses.

## 12. Test coverage matrix

Existing tests were inspected but not run. SQL integration tests were not executed because they can write fixtures and this task forbids database operations.

| Scenario | Existing coverage found | Required future test and expected result |
|---|---|---|
| Fully paid Single | `OrderPaymentBalanceCalculatorTests`, `PaymentLifecycleTests`, `PaymentSettlementService` tests | API/service command allows only exact captured full settlement with valid references and required webhook proof. |
| Partial Split/SNPL | `PaymentPlanSettlementTests.FirstSplitCaptureIsPartialAndOnlySecondLegBecomesEligible`; SQL multi-payment workflow tests | No intent, no item allocation/dispatch, denial reason remains stable. |
| Fully completed Split/SNPL | `PaymentPlanSettlementTests.CompletedSplitRequiresBothVerifiedLegsAndExactNetSettlement` | Allow one idempotent fulfillment intent only after all installments, plan completion, net total and webhook evidence. |
| Failed/pending/unknown payment | payment state, balance, and plan settlement unit tests | Deny and preserve active exposure. Fault-inject provider unavailable. |
| Missing/duplicate webhook evidence | payment settlement and SQL webhook inbox/lifecycle tests | Missing proof denies; duplicate events create one settlement and one fulfillment intent. |
| Refund before authorization | refund capacity/recovery tests | Refund reservation/status under Order lock blocks fulfillment. |
| Concurrent refund + fulfillment request | No fulfillment race test found | Independent DbContexts/connections and barriers prove only one legal intent/reservation wins; loser sees committed state. |
| Duplicate fulfillment command | No existing test | Same idempotency key returns existing intent; different conflicting key cannot create duplicate active dispatch. |
| Provider timeout after dispatch | No provider fulfillment adapter tests | Unknown state, same key/reference retrieval, no replacement shipment. |
| Worker restart/outbox retry | Payment worker tests exist, no fulfillment worker | Restart between commit and dispatch resumes one durable intent; leases fence stale workers. |
| Legacy orders | Payment legacy compatibility tests exist; no fulfillment-history tests | Valid legacy evidence remains eligible; missing evidence denies/manual review. |
| DB/provider unavailable | Payment/controller failure tests; no fulfillment command | Fail closed, no intent if evidence cannot be read; once intent committed, ambiguous provider result remains Unknown. |
| Every entry point | No fulfillment entry point found | Contract test/route inventory ensures every manual, API, worker and callback path invokes the same application command/guard. |
| Item allocation and inventory | checkout reservation/expiration SQL tests; no fulfillment allocation test | Transactional quantity bounds, duplicate pick/ship prevention, ordered ProductId locks, no double decrement/restock. |
| External callbacks | Stripe webhook tests only | Provider-specific signature, event-ID uniqueness, correlation, ordering, replay and unknown account tests. |

### Test layers

- **Unit:** decision matrix, state machine, idempotency conflict, transition monotonicity, structured denial reasons.
- **API/security:** authentication and dedicated fulfillment authorization, owner/admin boundaries, direct route bypass attempts.
- **SQL Server integration:** FK/index/check constraints, atomic intent creation, payment/refund shared lock behavior, rowversion fencing and rollback.
- **Concurrency:** independent connections/DbContexts, synchronization barriers, races between refund reservation, settlement, duplicate fulfillment, cancellation, and worker claim.
- **Provider contract:** fake adapters for internal warehouse/courier and contract tests for idempotency, lookup, timeout, event signatures and duplicate callbacks. No live provider in routine tests.
- **Recovery:** worker restart, expired lease claim, same-key retry, unknown provider outcome, manual review and audit consistency.

## 13. Risks and unresolved questions

These are evidence gaps or business choices, not claims that an integration exists:

1. Which actual warehouse/courier/Shopify systems, if any, currently operate outside this repository? Who owns their credentials, webhook endpoints, and operational records?
2. Can one order be split across multiple warehouses/providers or shipments? Can quantities be partially shipped? This determines whether multiple `FulfillmentOrders` per Order are required in the MVP.
3. What event means physical fulfillment is authorized: pick/pack start, label purchase, provider acceptance, or handoff? The recommended policy checks full verified payment before creating any dispatch intent, but the operational point must be explicit.
4. After a refund is requested/reserved, what operations are blocked? After dispatch acceptance, are refunds allowed only with return/recall processing? Chargeback/dispute handling is not represented in current entities.
5. Are provider idempotency keys and lookup-by-merchant-reference supported by each intended provider? Unknown outcomes cannot be retried safely without this contract.
6. What role should operate internal warehouse actions? Current `CatalogAdmin` and refund roles are insufficiently specific for a fulfillment permission.
7. How should legacy already-confirmed orders be reconciled when provider/webhook evidence is incomplete? No production data was queried.
8. The current inventory model decrements `Product.StockQuantity` at checkout and restores it for safe cancellation/expiry. Does that value mean on-hand, available, or unreserved stock once picking begins? Fulfillment must establish a consistent stock ledger/ownership model before implementing pick/ship.
9. Which external delivery event is authoritative for `Shipped` and `Delivered`, and what evidence/timestamp is retained? Current SQL `Order.Status` is only a bounded string in the inspected model, not a provider event history.
10. Database roles/permissions and other deployed services were not inspected. Application-layer safeguards cannot prevent a privileged direct SQL writer or an external writer that bypasses the API.

## 14. Phased implementation roadmap

| Phase | Work | Complexity | Dependencies / exit criteria |
|---|---|---|---|
| 0 — Operational inventory | Confirm internal warehouse process and any external provider systems, their APIs/events/idempotency, current manual work, and order status consumers. Read-only deployment/data inventory. | Medium | Resolves questions 1–3, 8–9. No dispatch until complete. |
| 1 — Domain and persistence foundation | Add fulfillment aggregate/items/intents/events/shipments only as confirmed by operating model. Add constraints, rowversions, additive SQL migration, rollback guard, snapshot verification. | High | Approved item/parcel model; no historical backfill. SQL Server tests isolated. |
| 2 — Authorization command and refund exclusion | Build transactional order-first authorization command using existing settlement/ledger evidence. Add refund/fulfillment interlock and dedicated policies. | High | Financial rules fixed; all deny paths and lock order reviewed. |
| 3 — Internal warehouse MVP | Add authenticated pick/pack/dispatch state changes using the same intent and audit path. Ensure idempotent commands and quantity accounting. | Medium/High | Operations role, inventory semantics and manual process confirmed. |
| 4 — External adapter and dispatcher | Add provider adapter(s), durable intent claim/leases, stable idempotency, retrieval after timeout, normalized shipment event ingestion. No SQL transaction during network calls. | High | Provider contracts and sandbox/test environment available. |
| 5 — Unified status and tracking API/UI | Add read endpoints and Flutter tracking from Gearix fulfillment/shipment data. Keep existing order/payment APIs compatible; Order.Status becomes derived summary, not provider financial authority. | Medium | State mapping and customer data minimization approved. |
| 6 — Legacy, observability, and controlled release | Read-only classify legacy/fulfilled orders, manual-review queue, audit/metrics, concurrency/regression tests, staged feature flag and operations runbook. | Medium/High | No unresolved critical test failures; explicit rollback plan and provider recovery procedure. |

## 15. GO / NO-GO recommendation

### Current runtime

**NO-GO for production fulfillment dispatch from this backend.** There is no fulfillment command boundary or integrated provider/warehouse action whose calls can be proven to enforce payment eligibility. Current payment settlement is strong enough to serve as the financial source of truth, but its eligibility outputs are read-model decisions and are not connected to an execution path.

### Architecture preparation

**GO for phased implementation planning.** Preserve the existing order/payment/refund architecture and add a fulfillment-specific aggregate, a transactional fail-closed authorization command, durable idempotent intent, and provider/internal execution adapters. Resolve the operational questions in Section 13 before choosing single versus multiple fulfillment batches or post-dispatch refund behavior.

## 16. Audit scope, files, commands, and execution record

### Individually opened or line-inspected source files

- `Shopify-Backend-API/Shopify.Domain/Entities/Order.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/OrderPaymentBalanceCalculator.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentBalanceShadow.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/InventoryReservationPolicy.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- `Shopify-Backend-API/Shopify.Api/Program.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/AdminDashboardController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/AdminPaymentPlansController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/AdminRefundsController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/ProductController.cs`
- `Shopify-Backend-API/Shopify.Api/Services/OrderReservationExpirationService.cs`
- `Shopify-Backend-API/Shopify.Api/Services/PaymentReconciliationService.cs`
- `Shopify-Backend-API/Shopify.Api/Services/PaymentWebhookRetryService.cs`
- `Shopify-Backend-API/Shopify.Api/Services/RefundReconciliationService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentStateMachine.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripeRefundGateway.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentAttempt.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentTransaction.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentPlan.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentPlanInstallment.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentWebhookEvent.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentRefundRequest.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/OrderPaymentBalanceCalculatorTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentPlanSettlementTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookInboxTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerWebhookRecoveryTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerRefundFoundationTests.cs`
- `lib/models/order_summary.dart`
- `lib/models/settlement_decision.dart`
- `lib/data/repositories/checkout_repository.dart`
- `lib/data/repositories/admin_dashboard_repository.dart`
- `lib/data/repositories/refunds_repository.dart`
- `lib/navigation/app_routes.dart`
- `lib/screens/orders/orders_screen.dart`
- `lib/screens/orders/order_details_screen.dart`
- `lib/screens/checkout/stripe_return_screen.dart`
- `lib/screens/admin/admin_dashboard_screen.dart`
- `lib/screens/admin/admin_order_detail_screen.dart`

Relevant migrations and model snapshot were search-scanned for table and status/schema changes; no live database or migration was run.

### Commands executed

Read-only discovery commands included:

```text
git status --short --untracked-files=normal
Get-ChildItem -Force
Get-ChildItem -Recurse -Filter AGENTS.md
Get-ChildItem Shopify-Backend-API/Shopify.Domain/Entities -Filter *.cs
Get-ChildItem Shopify-Backend-API/Shopify.Api/Controllers -Filter *Controller.cs
rg -n -i --hidden 'shopify|fulfillment|shipment|shipping.?label|tracking.?number|courier|warehouse|dispatch|delivery|order.?status|payment.?status|inventoryreservation|outbox' . --glob '!**/.git/**' --glob '!**/bin/**' --glob '!**/obj/**' --glob '!**/build/**' --glob '!**/.dart_tool/**' --glob '!**/node_modules/**' --glob '!**/pubspec.lock'
rg -n -i 'shopify|fulfillment|shipment|shipping.?label|tracking.?number|courier|warehouse|dispatch|delivery|outbox|inventoryreservation|order.status|payment.status' Shopify-Backend-API lib test scripts tools web android ios --glob '*.{cs,dart,py,json,sql,ps1,xml,gradle,kt,swift}' --glob '!**/Migrations/**' --glob '!**/obj/**' --glob '!**/bin/**' --glob '!**/build/**' --glob '!**/.dart_tool/**' --glob '!**/node_modules/**'
rg -n 'BackgroundService|IHostedService|AddHostedService|PeriodicTimer|Task.Delay|Channel<' Shopify-Backend-API --glob '*.cs' --glob '!**/Migrations/**' --glob '!**/obj/**' --glob '!**/bin/**'
rg -n -i 'fulfillment|shipment|shipping.?label|tracking.?number|courier|warehouse|dispatch|shopifyadmin|outbox' Shopify-Backend-API lib test scripts tools web android ios --glob '*.{cs,dart,py,json,sql,ps1,xml,gradle,kt,swift}' --glob '!**/Migrations/**' --glob '!**/obj/**' --glob '!**/bin/**' --glob '!**/build/**' --glob '!**/.dart_tool/**' --glob '!**/node_modules/**'
rg -n 'CreateOrderAsync|CancelPaymentPlanAsync|CancelOrderAsync|ExpireDueOrdersAsync|TryReleaseAsync|RegisterFullPaymentAttemptAsync|RegisterInstallmentPaymentAttemptAsync|ApplyVerifiedProviderStateAsync|CanFulfill|AddHostedService' Shopify-Backend-API --glob '*.cs' --glob '!**/Migrations/**' --glob '!**/obj/**' --glob '!**/bin/**'
```

The full token search was scoped to the listed repository directories and source/config extensions, with generated build/dependency directories excluded. Commands that enumerated file names were also used to inspect the domain entity and controller inventories.

### Tests and external operations

- Tests executed: **None**. Existing tests were inspected by source/name only. SQL tests were not run because they may write database fixtures and this task was discovery-only.
- SQL queries/API calls: **None**.
- Stripe, Shopify, courier, warehouse calls: **None**.
- Fulfillment, shipping, payment, refund, reconciliation, or webhook operations: **None**.
- Migration or configuration operations: **None**.

### Working-tree preservation

`git status --short --untracked-files=normal` was captured before the audit. The workspace contained pre-existing modifications and untracked reports/source files. No existing file was changed by this task. Only `GEARIX_HYBRID_FULFILLMENT_DISCOVERY.md` was created.

## Final safety confirmation

No source code, database schema/data, configuration, secrets, or running services were modified. No database records were created. No payment, refund, fulfillment, shipment, provider, webhook, or reconciliation operation was executed. Existing uncommitted workspace changes were preserved.
