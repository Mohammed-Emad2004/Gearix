# Gearix SNPL Order 4377 — Read-Only Verification Report

**Verification date:** 2026-12-17
**Overall status:** **PARTIALLY VERIFIED — DATABASE AND API EVIDENCE BLOCKED**

## Executive summary

The requested SQL Server verification could not be performed. No `GEARIX_CHECKOUT_TEST_CONNECTION` or standard application database connection variable was configured in the current process, no local API process was found on the inspected ports, and no authenticated read-only API session was available. No connection was guessed, recovered from secrets, or bypassed. Consequently, Order 4377, its payment plan, payment attempts, ledger, webhook rows, fulfillment records, and persisted schedule have **not** been independently read from SQL Server.

The transaction values in the task description are treated as supplied context only. They are not database findings. Source inspection confirms the current model names and relevant payment-plan eligibility rules, including that SNPL installments can be payable before their due date while the plan is active. The database state and API response remain unverified.

## Verification boundary and database discovery

Connection/environment checks found no current-process `GEARIX_CHECKOUT_TEST_CONNECTION`, `ConnectionStrings__DefaultConnection`, or `ConnectionStrings__ShopifyDb` value. `ASPNETCORE_ENVIRONMENT` was unset. No local API listener was found on ports 5221, 7079, 5000, or 5001, and no `dotnet` API process was observed. No SQL connection was opened and no SQL statement was executed.

Source-level EF Core mappings identify these relevant entity/table names:

| Purpose | EF entity/table indicated by source | Database discovery result |
|---|---|---|
| Orders | `Order` / `Orders` | Not queried |
| Plans | `PaymentPlan` / `PaymentPlans` | Not queried |
| Installments | `PaymentPlanInstallment` / `PaymentPlanInstallments` | Not queried |
| Attempts | `PaymentAttempt` / `PaymentAttempts` | Not queried |
| Ledger | `PaymentTransaction` / `PaymentTransactions` | Not queried |
| Webhook inbox | `PaymentWebhookEvent` / `PaymentWebhookEvents` | Not queried |
| Fulfillment, shipments, delivery | No matching EF table mapping or API fulfillment operation found in the inspected source search | Actual database schema and records not queried |

These are source mappings, not proof that the target SQL Server has those tables or that its schema matches the current model. Foreign keys and database catalog metadata were not inspected.

### SQL queries

**Executed SQL queries: none.** Database access was unavailable, so no catalog or order query was run. In particular, no `SELECT` against Order 4377 was attempted. The schema-discovery and verification queries below are a proposed read-only query set for a future authorized session, not queries executed in this verification. Confirm table and column names against `INFORMATION_SCHEMA` before using the order queries.

```sql
-- Proposed catalog discovery only. NOT EXECUTED.
SELECT TABLE_SCHEMA, TABLE_NAME, COLUMN_NAME, DATA_TYPE, IS_NULLABLE
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = N'dbo'
  AND TABLE_NAME IN (N'Orders', N'PaymentPlans', N'PaymentPlanInstallments',
                     N'PaymentAttempts', N'PaymentTransactions', N'PaymentWebhookEvents')
ORDER BY TABLE_NAME, ORDINAL_POSITION;

SELECT fk.name AS ForeignKeyName,
       OBJECT_SCHEMA_NAME(fk.parent_object_id) AS ParentSchema,
       OBJECT_NAME(fk.parent_object_id) AS ParentTable,
       OBJECT_NAME(fk.referenced_object_id) AS ReferencedTable
FROM sys.foreign_keys AS fk
WHERE fk.parent_object_id IN
      (OBJECT_ID(N'dbo.Orders'), OBJECT_ID(N'dbo.PaymentPlans'),
       OBJECT_ID(N'dbo.PaymentPlanInstallments'), OBJECT_ID(N'dbo.PaymentAttempts'),
       OBJECT_ID(N'dbo.PaymentTransactions'), OBJECT_ID(N'dbo.PaymentWebhookEvents'))
   OR fk.referenced_object_id IN
      (OBJECT_ID(N'dbo.Orders'), OBJECT_ID(N'dbo.PaymentPlans'),
       OBJECT_ID(N'dbo.PaymentPlanInstallments'), OBJECT_ID(N'dbo.PaymentAttempts'),
       OBJECT_ID(N'dbo.PaymentTransactions'), OBJECT_ID(N'dbo.PaymentWebhookEvents'));

-- Proposed order and plan checks only. NOT EXECUTED.
SELECT * FROM dbo.Orders WHERE Id = 4377;
SELECT * FROM dbo.PaymentPlans
WHERE Id = '9d8fd9ca-afc7-4626-978e-c4ff4110a8b5' AND OrderId = 4377;
SELECT * FROM dbo.PaymentPlanInstallments
WHERE PaymentPlanId = '9d8fd9ca-afc7-4626-978e-c4ff4110a8b5'
ORDER BY SequenceNumber;
```

The `SELECT *` examples are deliberately marked as templates. A future operator should select only required non-sensitive fields after confirming the actual schema and avoid returning personal customer data.

## Test results

| Test | Objective | Tables / source inspected | Expected result | Actual result | Status |
|---|---|---|---|---|---|
| 1 — Plan integrity | Verify plan ID, SNPL type, Active status, total, count, and order relationship | Source mapping for `PaymentPlans`; no DB rows | Plan matches supplied context | No database connection, no row read | **BLOCKED** |
| 2 — Installment integrity | Verify three sequences, amounts, statuses, `PaidAtUtc`, no remaining settlement transaction, sum, and duplicate sequences | Source mapping for `PaymentPlanInstallments`; schedule calculator source | 405000, 472500, 472500; total 1350000; only first Paid | Persisted installments and timestamps unavailable | **BLOCKED** |
| 3 — Attempt integrity | Verify first successful attempt, amount, installment link, duplicates, and future installment attempts | Source mapping for `PaymentAttempts`; no DB rows | One successful first-installment attempt and no future successful attempts | Attempts unavailable | **BLOCKED** |
| 4 — Transaction integrity | Verify successful Charge, amount, attempt link, provider references, and duplicate charges | Source mapping for `PaymentTransactions`; no DB rows | One successful 405000 charge for installment 1 | Transactions unavailable | **BLOCKED** |
| 5 — Webhook integrity | Verify `payment_intent.succeeded`, processed state, association, pending success events, and duplicate effects | Source mapping for `PaymentWebhookEvents`; no DB rows | Success event processed once financially | Event counts and outcomes unavailable | **BLOCKED** |
| 6 — Order payment state | Verify payment mode/status, order status, confirmed and outstanding amounts | Source mapping for `Orders`; previously supplied API values only | SNPL, PartiallyPaid, 405000 confirmed, 945000 remaining | User-supplied prior response is not independently corroborated; database and current API unavailable | **BLOCKED** |
| 7 — Fulfillment safety | Inspect fulfillment/shipment/delivery records and ensure no premature fulfillment | Source search only; no matching EF fulfillment mapping/operation found | No fulfillment caused by partial payment | Database schema and fulfillment records unavailable | **BLOCKED** |
| 8 — Schedule and due dates | Verify persisted due/grace dates and UTC semantics | `PaymentScheduleCalculator` and EF mappings | Due dates Dec 17, 24, 31; grace dates Dec 26 and Jan 2 | Calculator behavior inspected; persisted timestamps and SQL values unavailable | **BLOCKED** for database result; **PASS — SOURCE REVIEW** for calculation semantics described below |
| 9 — `CanPay` semantics | Determine whether future unpaid SNPL installments are payable and whether initiation agrees | `OrderCheckoutRepository.GetPaymentPlanAsync`; `PaymentRepository.RegisterInstallmentPaymentAttemptAsync` | Early payment permitted by approved SNPL policy; both paths agree | Source implements early payment for active SNPL plans | **PASS — SOURCE REVIEW ONLY** |
| 10 — API cross-check | Read payment history and plan endpoints | `OrdersController.GetPaymentPlan` route; no API process/session | API agrees with SQL | No running API/authenticated read-only session | **BLOCKED** |

No SQL Server integration tests or external-provider tests were run. No test result is being represented as a database pass.

## Financial reconciliation

| Measure | Supplied expected value | Independently verified value |
|---|---:|---|
| Order total | 1,350,000 minor units | Not verified |
| Installment total | 1,350,000 minor units | Not verified in database |
| Confirmed paid amount | 405,000 minor units | Not verified in database; supplied prior API context only |
| Outstanding amount | 945,000 minor units | Not verified in database; supplied prior API context only |
| Successful charge count | Expected 1 | Not verified |
| Duplicate successful charge count | Expected 0 | Not verified |

The supplied amounts reconcile arithmetically: 405000 + 472500 + 472500 = 1350000, and 1350000 - 405000 = 945000. This is arithmetic over the provided values, not confirmation of persisted financial evidence.

## Webhook integrity

The task context states that the first payment's success webhook was processed. The database event rows were not available, so the following remain unknown: total relevant events, processed count, failed or pending success events, duplicate deliveries, their event identifiers, and whether distinct event IDs were deduplicated to one financial transaction. The source model has a unique provider/event identity index, and settlement logic is designed to associate processed events with attempts, but source inspection cannot establish the history for Order 4377.

No webhook was replayed.

## Fulfillment verification

No fulfillment, shipment, or delivery records could be queried. A source search found payment-balance eligibility logic but no fulfillment endpoint or EF mapping for fulfillment/shipment/delivery tables in the inspected backend project. This does not prove that no such tables or records exist in the actual database or in another service.

Source code in `OrderPaymentBalanceCalculator` calculates `CanFulfill` only when the financial evidence is clear, there are no active attempts or refunds, the order status is `Confirmed`, payment status is `Paid`, net settled equals the order total, and outstanding is zero. This is a source-level eligibility rule. It is not evidence that Order 4377 has no fulfillment record or that an operation was prevented at runtime.

The user-provided earlier API response says `CanFulfill = false`; it was not retrieved during this verification.

## Schedule verification

`PaymentScheduleCalculator.CalculateSnpl` in `Shopify-Backend-API/Shopify.Application/Services/PaymentScheduleCalculator.cs`:

- Creates installment 1 as `DownPayment` due at `createdAtUtc`, with no grace timestamp.
- Creates later installments at `createdAtUtc + intervalDays * sequence offset`.
- Sets each later grace end to due time plus 48 hours.
- Requires UTC `DateTime` input and a repayment window within 14 days.
- Allocates integer minor units and checks that installment amounts sum exactly to the order total.

For a seven-day interval, the two later installments are seven and fourteen days after the plan creation timestamp, with grace ends two days after each due timestamp. The source alone cannot establish that the plan's actual creation timestamp was December 10, 2026, or that persisted due dates equal December 17, 24, and 31. EF maps due/grace columns as SQL Server `datetime2`, which stores no timezone offset. The application uses UTC-named fields and requires UTC input at schedule calculation, but stored values and actual timestamp convention for this plan were not read.

Persisted due/grace dates and post-payment mutation checks are **NOT VERIFIED**.

## `CanPay` investigation

### Source behavior

In `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`, `GetPaymentPlanAsync` (lines 21–65):

- Retrieves the plan only when order, user, and `Order.ActivePaymentPlanId` match.
- Sets `canPay` when the plan is Active, the installment is Unpaid, no active/uncertain/succeeded/review attempt exists for it, the plan has not expired, and the plan type permits that installment.
- For `ScheduledSnpl`, plan type itself permits any unpaid installment. It does not require `DueAtUtc <= now`.
- Computes the visible SNPL state separately. A future-dated installment is displayed as `Scheduled` even while `canPay` may be true.

In `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`, `RegisterInstallmentPaymentAttemptAsync` (lines 85–153):

- Uses a serializable transaction and locks the order, plan, and installment in that order.
- Checks owner, active plan, order/payment state, reservation, plan status and expiry, installment ownership/status, amount, and currency.
- Requires installment 1 to be Paid before a Split leg 2 attempt.
- For SNPL, checks that a due date is not beyond plan expiry, but does not reject payment merely because its due date is in the future.
- Checks idempotency and active attempts before creating a new installment attempt.

### Finding

The approved architecture explicitly permits early payment of unpaid SNPL installments while the plan is Active. Within that policy, `CanPay` means **payment may be initiated now**, not **the installment is due now**. The display status remains `Scheduled` until its due date. The API calculation and payment-attempt initiation rule are consistent with this early-payment policy. This is not a source-level business-rule defect. Whether Order 4377's actual `CanPay` values correspond to its persisted installment states and active attempts remains **NOT VERIFIED** without the database/API response.

## Source-level fulfillment and API references

- `Shopify-Backend-API/Shopify.Application/Services/OrderPaymentBalanceCalculator.cs`, lines 190–196: fulfillment eligibility calculation.
- `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`, lines 21–65: owner-scoped payment-plan response and `CanPay`/display-state calculation.
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`, lines 85–153: locked installment-attempt initiation and early-payment checks.
- `Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs`, lines 62–68: authenticated `GET /api/orders/{orderId}/payment-plan` action.
- `Shopify-Backend-API/Shopify.Application/Services/PaymentScheduleCalculator.cs`, lines 16–54: SNPL schedule calculation and UTC input requirement.
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`, lines 203–270: plan/installment mappings, checks, relationships, indexes, and `datetime2` date columns.

The payment history endpoint requested by the task was not invoked. No authenticated API session was available.

## Remaining risks and limitations

- All Order 4377 database assertions remain blocked until a valid, authorized connection to the intended isolated database is available and its server/database identity is confirmed.
- Current API values, including payment status, installment `CanPay`, and `CanFulfill`, are not independently retrieved.
- Actual webhook/event counts, provider references, duplicate financial effects, fulfillment records, and schedule timestamps are unknown.
- Source search did not identify fulfillment/shipment/delivery mappings in the inspected project, so database-level coverage of those records is unknown.
- No provider-side Stripe state was queried. No Stripe behavior is claimed as verified.

## Final safety confirmation

- No database records were modified.
- No application code or configuration was modified.
- No Stripe operation was initiated.
- No webhook was replayed.
- No fulfillment, shipment, or delivery operation was triggered.
- No authenticated API request was made.
- No credentials, connection strings, tokens, or personal customer information were exposed.
- Existing working-tree changes were preserved. This task created only this report.
