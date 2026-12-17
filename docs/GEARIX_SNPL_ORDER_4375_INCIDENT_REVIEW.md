# Gearix SNPL Order 4375 Incident Review

**Review date:** 2026-12-17
**Mode:** Read-only forensic review
**Database:** `GearixCheckoutIntegrationTest` on SQL Server `AmirMohamed`
**Recommendation:** NO-GO for further SNPL runtime testing against this database until the expiration behavior and test-data isolation are addressed.

## Executive summary

Read-only SQL Server queries confirm Order 4375 retains a successful Stripe Test Mode charge of 500,000 EGP minor units (EGP 5,000). There is no refund or reversal record. The order total is 1,350,000 minor units, leaving 850,000 minor units outstanding. The first Split installment remains Paid and linked to the successful Charge transaction.

The order is now `Expired` with `PaymentStatus=PartiallyPaid`. Its Split plan is `Defaulted` with cancellation reason `PlanExpired`. Installment 2, for 850,000 minor units, is `Canceled`. The expiration code restores the order-item quantities to product stock in the same SQL transaction as these state changes. The product's current stock is 18. No inventory movement/audit table was found, so the previous stock value and exact stock delta cannot be verified.

The most likely cause is the startup run of `OrderReservationExpirationService`. Its first logged cycle returned one successful record. The plan's `UpdatedAtUtc` and installment's `CanceledAtUtc` equal that cycle's start time, and the resulting state matches the expiration code path. The cycle log does not contain an order ID, so the record-to-order link is strongly supported by timestamps and state, but not directly identified by the log.

The current worker permits an expired partially paid plan to default, cancel its unpaid installments, expire the order, and restore inventory after checking existing captures and attempts. It preserves the captured transaction, but it does not preserve a path for the customer to collect the remaining plan installment. Late provider success is routed to review by the settlement repository. This lifecycle leaves a captured partial payment, no active installment collection path, and released inventory. The architecture is unsafe for another runtime experiment against a database with due active plans.

## 1. Exact current state

### Order and plan

| Field | Read-only database result |
|---|---|
| Order ID | 4375 |
| Order status | `Expired` |
| Payment status | `PartiallyPaid` |
| Payment mode | `Split` |
| Total | 13,500.00 EGP / 1,350,000 minor units |
| Active payment plan ID | `f335751b-a676-4e99-a694-51aa6d5ae377` |
| Plan type/status | `SplitTwoCard` / `Defaulted` |
| Plan total/installment count | 1,350,000 minor units / 2 |
| Plan expiry | 2026-12-17 09:38:47 (stored as `ExpiresAtUtc`) |
| Plan updated | 2026-12-17 13:55:45 |
| Plan cancellation reason | `PlanExpired` |
| Order inventory reservation expiry | 2026-12-17 09:23:47 |

No separate payment-plan transition-history table exists in the inspected schema. Current state, timestamps, and cancellation reason are persisted, but a complete prior-to-current transition record is unavailable.

### Installments

| Sequence | Kind | Amount | Current status | Settlement evidence |
|---:|---|---:|---|---|
| 1 | SplitLeg | 500,000 minor units | Paid | `SettledTransactionId=b6ce1f5d-954a-4937-9f36-2f151bbec16a`; `PaidAtUtc=2026-12-17 08:56:14` |
| 2 | SplitLeg | 850,000 minor units | Canceled | No settlement transaction; `CanceledAtUtc=2026-12-17 13:55:45` |

The installment sum is 1,350,000 minor units. Sequence 2 has no payment attempt or settlement transaction in the current data.

### Attempts, charges, and provider references

There is one payment attempt for the order:

- Attempt ID `6876a02b-89a4-49be-8401-3b8c54d17a4e`, linked to installment 1.
- Status `Succeeded`, amount 500,000 minor units, currency EGP, provider Stripe.
- Checkout Session `cs_test_a0HLIwwNr5PBfSvJ92gDNSO5UB31YSFFIw3AHXjLwAxc3P2w38CwV0Sjdl`.
- PaymentIntent `pi_3UnaTtKF3Vpirb9i1KNI6lDA`.
- One successful Charge ledger row, transaction ID `b6ce1f5d-954a-4937-9f36-2f151bbec16a`.
- Ledger amount 500,000 minor units, currency EGP, `VerifiedAtUtc=2026-12-17 08:56:14`.
- `ProviderTransactionReference` matches the PaymentIntent reference. `ProviderChargeReference` is NULL.
- `ProviderCreatedAtUtc=2026-12-17 08:56:09`; `ProviderCollectedAtUtc` is NULL.

The successful local ledger and verified webhook associations establish that the backend accepted and recorded the first capture. No current provider API lookup was made for this review, so present-day Stripe-side status beyond the persisted verification evidence is UNKNOWN.

### Webhooks, refunds, and notifications

Two webhook inbox records are associated with the attempt and order. `checkout.session.completed` and `payment_intent.succeeded` both have `ProcessingStatus=Processed`, one processing attempt each, and the same verified PaymentIntent, order, and payment-attempt association. They correspond to one successful ledger Charge, not two charges.

Read-only counts found:

- Successful Charge transactions: 1, totaling 500,000 minor units.
- Successful Refund transactions: 0.
- `PaymentRefundRequests`: 0.
- `PaymentRefundTransitions` for the order: 0.
- `ExternalProviderRefunds`: 0.
- `PaymentNotifications` for the order: 0.

No refund or reversal may be inferred. The captured amount remains recorded as successful.

### Inventory evidence

Order item evidence shows Product 7, quantity 1. Its current `Products.StockQuantity` is 18. The schema discovery found no inventory reservation, stock movement, or inventory restoration audit table. The expiration method increments each ordered product's stock by its order-item quantity and commits that change atomically with order/plan/installment state. The API log's one successful expiration record and matching plan/installment update timestamps support that restoration occurred. The previous stock quantity and exact delta are UNKNOWN because no pre-restart snapshot or stock audit record exists.

## 2. Financial reconciliation

| Measure | Amount |
|---|---:|
| Order total | 1,350,000 minor units |
| Successful captured Charges | 500,000 minor units |
| Successful refunds | 0 minor units |
| Net settled | 500,000 minor units |
| Outstanding against order total | 850,000 minor units |
| Canceled unpaid installment | 850,000 minor units |

The paid installment remains backed by one successful attempt, one succeeded Charge, one settlement link, and two processed success webhook event types. The unpaid balance is no longer represented by a payable installment because the plan is `Defaulted` and installment 2 is `Canceled`. The database has no recorded refund, reversal, or collection for that balance.

## 3. Proven facts and inferences

### Verified from SQL Server

- The current order, plan, installment, attempt, transaction, webhook, refund, notification, order-item, and product values listed above.
- The successful 500,000-minor-unit Charge remains in the ledger and linked to installment 1.
- No refund request, refund transition, external-provider refund, second successful Charge, second installment attempt, or notification row is present for this order.
- The order is expired and partially paid. The plan is defaulted and the second installment canceled.
- Plan update and installment cancellation timestamps are both `2026-12-17 13:55:45`.
- Current Product 7 stock quantity is 18.

### Supported inference

The startup expiration cycle most likely processed Order 4375. The API log shows its first reservation-expiration cycle started at `13:55:45` and completed at `13:55:47` with `RecordsSucceeded=1`. The plan and installment were updated at `13:55:45`, and the resulting state matches the expiration method. The log is count-only, so it does not prove the order ID directly.

### Unknown

- Order, plan, and installment statuses immediately before the API restart, because no baseline snapshot was captured.
- Product 7 stock immediately before the expiration transaction and the exact before/after inventory delta.
- Current Stripe-side status, because this review made no Stripe request.
- Whether a separate actor changed these rows at the same timestamp. No such evidence was observed, but the database contains no transition audit to rule it out conclusively.
- Whether the business policy intends forfeiture, later manual recovery, or another treatment for a partial Split capture when the remaining leg expires.

## 4. Most likely execution path and root cause

`OrderReservationExpirationService.ExecuteAsync` runs its first cycle immediately after host startup, then waits on a 30-second `PeriodicTimer` (`Shopify.Api/Services/OrderReservationExpirationService.cs:12-27,45-48`). `Program.cs` registers it unconditionally (`Shopify.Api/Program.cs:220`). It calls `IOrderCheckoutRepository.ExpireDueOrdersAsync`.

`OrderCheckoutRepository.ExpireDueOrdersAsync` first expires eligible non-plan orders, then calls `ExpireDuePaymentPlansAsync` (`Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:349-367`). Plan candidates include active plans whose `ExpiresAtUtc` has passed, regardless of whether a successful Charge exists (`:376-383`). Under a Serializable transaction, the method locks the order, plan, installments, and attempts, validates captured Charges against paid installments, and skips refund or contradictory evidence (`:388-449`).

For Order 4375, the plan expiry had passed. The locked logic accepted a consistent partially paid state: one succeeded attempt matched the paid first installment and Charge, the captured amount equaled paid installment amounts, there were no refunds, and order PaymentStatus was `PartiallyPaid`. It then canceled unpaid installments, set the plan to `Defaulted` with `PlanExpired`, set the order to `Expired`, incremented product stock quantities, saved, and committed the transaction (`:452-475`).

The worker verifies evidence consistency before expiration, which prevents it from expiring an order with unknown attempts or contradictory ledger links. However, it does not preserve a continuation route or explicitly resolve the unpaid financial balance after a partial capture. Thus it treats a fully expired plan as sufficient to release inventory even though the order has a durable positive captured balance and an outstanding unpaid amount.

## 5. Payment-plan and reservation coupling

These operations are coupled in `ExpireDuePaymentPlansAsync` within one database transaction:

1. An active plan passes its expiry predicate.
2. The order and related rows are locked and checked.
3. Unpaid installments are canceled.
4. The plan becomes `Defaulted`.
5. The order becomes `Expired`.
6. Product stock is incremented using the order-item quantity.
7. Changes commit together.

This atomicity prevents a partial state update or duplicate release through this method's order lock and terminal order state. It does not mean that captured funds are reversed. Here the financial ledger remains partially settled after stock is restored.

The installment initiation path requires an active, unexpired plan and an unpaid installment (`Shopify.Infrastructure/Services/PaymentRepository.cs:85-118`). Therefore the canceled second leg cannot be paid through the normal installment endpoint in the current state. The settlement repository also recognizes a late result after the order is expired or plan is no longer active and routes it to `NeedsReview` / `RequiresReview` (`PaymentRepository.cs:484-527`). This is a protective late-payment path, not a customer recovery path.

## 6. Settlement and fulfillment cross-check

`OrderPaymentBalanceCalculator.Calculate` computes net as eligible successful charges minus eligible successful refunds and derives outstanding from order total (`Shopify.Application/Services/OrderPaymentBalanceCalculator.cs:174-195`). It only grants fulfillment when the order is `Confirmed`, PaymentStatus is `Paid`, and net equals total (`:193-195`). Order 4375 is `Expired` and `PartiallyPaid`, so it does not satisfy this calculator's fulfillment condition.

`PaymentSettlementService.DecidePlan` checks plan, installment, attempt, and charge relationships, and only reports paid fulfillment eligibility after all installments are paid, the plan is `Completed`, net equals plan total, and order state is in a fulfillment-capable state (`Shopify.Application/Services/PaymentSettlementService.cs:64-97`). For non-paid plans, the service only permits collection when order is `PendingPayment` and plan `Active` (`:99-117`). The current defaulted/expired order is not eligible for continuation or fulfillment by this path.

No fulfillment, shipment, or delivery record was queried or created as part of this incident review. Fulfillment was not executed. Based on these source predicates, financial fulfillment eligibility is denied for the current state.

## 7. Background worker risk matrix

| Hosted service | Startup and gating | Data it may change | Transaction / concurrency | Safety assessment for existing dev data |
|---|---|---|---|---|
| `OrderReservationExpirationService` | Registered unconditionally in `Program.cs:220`; runs immediately, then every 30 seconds. Requires payment schema readiness through reservation policy and plan-expiry path. | Orders, plans, installments, product stock. | Serializable transaction; order `UPDLOCK,HOLDLOCK`; plan/installment/attempt locks; stock restoration and state changes commit together. Log reports success count, not order IDs. | **Unsafe to start without a due-record preflight.** It caused the incident against Order 4375. It can default a partially paid expired Split/SNPL plan and restore stock. |
| `PaymentWebhookRetryService` | Registered at `Program.cs:323`; `ExecuteAsync` returns unless Payments enabled and schema ready (`Shopify.Api/Services/PaymentWebhookRetryService.cs:13-16`). Runs immediately, then bounded poll interval. | Webhook event state, attempts, installment and plan settlement state, order payment/status, immutable transactions. May read provider session/intent evidence. | Claims leased inbox items through repository; lease fencing and settlement transaction/locking in payment repository. | **Not safe to start blindly with received/retry/expired-lease events.** Preflight inbox counts and verify provider mode/account first. Can settle or quarantine persisted events. |
| `PaymentReconciliationService` | Registered at `Program.cs:324`; runs only when `Payments:Enabled` (`Shopify.Api/Services/PaymentReconciliationService.cs:14-18`). Runs immediately then configured interval. | Attempts and, through PaymentService, verified transaction/order/plan settlement state. | Payment repository controls transaction and locking; failures are retried next cycle. | **Conditional.** Can resolve unknown/incomplete attempts on startup and make financial state transitions. Review pending attempts and provider access first. |
| `RefundReconciliationService` | Registered at `Program.cs:320`; exits only when `Refunds:SchemaReady` is false (`Shopify.Api/Services/RefundReconciliationService.cs:14-20`). Runs immediately and every 30 seconds. | Refund request/transition state, external-provider refund evidence, and order review state. It has a read-only refund gateway interface, no refund creation dependency. | Repository operations persist provider observations and review decisions. | **Conditional.** Schema readiness can activate it even when refund creation is disabled. Check due recovery candidates and Test Mode configuration before startup. |
| `PaymentNotificationWorker` | Registered only when MultiPayment master, SNPL, notifications, payments, and schema-ready gates are true (`Shopify.Api/Program.cs:278-299`). It then runs immediately and polls. | Notification outbox status, attempts, leases, sent/canceled/dead-letter state, and local `.eml` previews in Development. | SQL leasing uses `UPDLOCK, READPAST, ROWLOCK`; rowversion-fenced completion (`Shopify.Infrastructure/Services/PaymentNotificationRepository.cs:57-68,114-145`). Checks content applicability before sending. | **Conditional and capable of sending messages.** Development sender writes local preview files; enable only after confirming client origin, stale-message suppression, and no real sender registration. |

No hosted fulfillment or shipment worker was identified in `Shopify.Api/Program.cs` registrations. This is limited to hosted services in the inspected API project, not proof that external systems or manual operations cannot fulfill orders.

## 8. Recommended controls before more SNPL runtime testing

1. Treat Order 4375 as an incident record. Do not manually change it or stock quantities as part of this review.
2. Do not restart the API against a shared database until a read-only preflight enumerates every due order and every active plan whose expiry has elapsed, including partially paid plans and associated reservations.
3. Prefer a dedicated isolated runtime database with only newly created test records. Do not use Order 4375 as a fixture.
4. Add an explicit startup safety mode or worker activation gate for expiration, with a dry-run/eligible-record report and an operator-controlled activation step for test environments. A payment feature flag alone is not sufficient because expiration is registered independently.
5. Define and implement the approved business outcome for partially paid plan expiry. Preserve the captured ledger entry and require an explicit, auditable policy for outstanding installments, customer recovery, inventory release, and any refund decision. Do not infer a refund.
6. Make expiration logs identify affected order/plan IDs and quantities using redacted operational identifiers, so a committed worker action can be reconciled from logs.
7. Add SQL Server integration tests for partially paid Split and SNPL plan expiration, including simultaneous settlement, active/unknown attempts, inventory exactly-once behavior, and post-expiration customer/API eligibility.
8. Add a test proving a canceled/defaulted unpaid installment cannot silently become unpayable while leaving an unresolved balance without an explicit terminal business outcome.
9. Verify notification outbox suppression after default/cancel and late payment review behavior in isolated tests.

These are recommendations only. No policy or code was changed in this read-only review.

## 9. Regression tests required

- Expired unpaid plan with no captures safely defaults and restores inventory once.
- Partially paid plan at expiry follows an explicitly approved financial policy and cannot silently strand the remainder.
- Any unresolved, processing, unknown, or review-required attempt prevents unsafe release.
- A late verified payment after plan expiry is quarantined for review without duplicate ledger entries or automatic fulfillment.
- Concurrent expiration workers cannot restore quantity twice.
- Settlement racing expiry either completes the plan and prevents release or enters a consistent review state.
- Refund and expiry races preserve captured/refunded totals and do not create a false `Refunded` state.
- OrderPaymentBalanceCalculator and PaymentSettlementService both deny fulfillment for expired/partial/defaulted state.
- No due or overdue notification is sent after plan default or installment cancellation.
- Expiration worker emits enough redacted identifiers to match each committed update to its database rows.

Existing SQL Server lifecycle tests are present in `Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs` and `Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs`. Their existence does not prove these exact production-database facts or that all listed edge cases are covered. No tests were run in this read-only investigation.

## 10. Queries and methods inspected

Read-only SQL Server inspection used `INFORMATION_SCHEMA` and `sys` catalog queries to discover schema, then `SELECT` statements against:

- `Orders`, `OrderItems`, `Products`
- `PaymentPlans`, `PaymentPlanInstallments`
- `PaymentAttempts`, `PaymentTransactions`, `PaymentWebhookEvents`
- `PaymentRefundRequests`, `PaymentRefundTransitions`, `ExternalProviderRefunds`
- `PaymentNotifications`

The initial notification query referenced a nonexistent `LastErrorCode` column and failed as a SELECT. The schema was then discovered and the correct read-only query returned zero notification rows. No data-changing SQL was issued.

## 11. Final decision

**NO-GO for further SNPL runtime testing against `GearixCheckoutIntegrationTest` in its current shared state.** The expiration worker runs on API startup and can mutate overdue active payment plans. In this incident it appears to have released Order 4375's inventory while preserving a partial capture and canceling the remaining installment. Use a fresh, isolated runtime database and resolve the partially paid plan-expiry policy and worker startup controls before resuming.

### Final status categories

- **Financial facts — VERIFIED:** One successful 500,000-minor-unit Charge remains; no refund/reversal record exists; 850,000 minor units remain outstanding.
- **Lifecycle facts — VERIFIED:** Order 4375 is Expired/PartiallyPaid; its plan is Defaulted; installment 1 is Paid and installment 2 Canceled.
- **Inventory state — PARTIALLY VERIFIED:** Current stock is 18 for Product 7, and expiration code increments stock atomically. Prior stock and exact delta are UNKNOWN.
- **Worker attribution — STRONGLY INFERRED:** Startup expiration log count and matching database timestamps/status support Order 4375 as the processed record. The log lacks an order identifier, so direct attribution is UNKNOWN.
- **External provider current state — UNKNOWN:** No Stripe request was made.
- **Fulfillment — NOT EXECUTED:** Source settlement guards deny fulfillment for this order's current expired/partial state. No fulfillment action was attempted.
- **Changes — NONE by this review:** No database record, source file, configuration, flag, process, provider, email, payment, refund, or fulfillment operation was changed or initiated.
