# Gearix Split Payment Negative Testing and Fulfillment Safety Report

**Overall assessment: PARTIALLY VERIFIED**

Source inspection and isolated unit/mocked tests support the main financial safety decisions. SQL Server integration tests and actual record/API verification were not run because `GEARIX_CHECKOUT_TEST_CONNECTION` is absent. The supplied Order 4376 evidence was used read-only as input and the order was not queried or modified.

## 1. Order 4376 fulfillment eligibility

**Source-level result: PASS, conditional on the supplied evidence matching each charge. Persisted runtime/API result: NOT VERIFIED.**

The supplied amounts reconcile exactly. `500,000 + 850,000 = 1,350,000` minor units, equal to 13,500 EGP. The supplied order is `Paid` and `Confirmed`, its plan is `Completed`, both installments are `Paid`, and two successful charges and attempts are reported.

The authoritative decision is `PaymentSettlementService.DecidePlan` in `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs`. For a paid plan it requires all installments Paid, plan Completed, net captured funds equal the plan total, and an order status of Confirmed, Processing, Shipped, or Delivered. `CanFulfill` is true only when these conditions hold, all successful charges have matching processed success-webhook evidence, and the order is Confirmed. `PaymentRepository.GetHistoryAsync` in `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs` derives per-charge webhook evidence from processed event rows correlated to the payment intent or checkout session.

The owner-provided count of four processed events does not independently prove their per-charge correlation. No `GET /api/orders/4376/payments` request or database query was made. The currently supplied evidence supports eligibility if the four events include matching successful evidence for each charge.

No fulfillment execution endpoint was found in `Shopify.Api/Controllers`. The authenticated `GET /api/orders/{orderId}/payments` route returns the `SettlementDecision`, including `canFulfill`. It reports eligibility but does not itself execute fulfillment. An independent fulfillment authorization boundary cannot be verified from the current controller set.

## 2. Second-installment failure

**Unit decision coverage: PASS. Provider and SQL lifecycle coverage: NOT VERIFIED.**

Added a unit case proving that a Failed second attempt does not change the first Paid installment or its successful charge, leaves the second Unpaid, keeps the payment status PartiallyPaid, permits collection only when the service decision allows it, and never permits fulfillment.

`PaymentRepository.ApplyVerifiedProviderStateAsync` routes unsuccessful provider observations through `InventoryReservationPolicy.ScheduleUnsettled`. A normal open Checkout Session with an unpaid state and a `requires_payment_method` intent remains `RequiresCustomerAction`, allowing the customer to continue with the same session. Ambiguous or otherwise unresolved states remain Unknown/Processing and retain the active-attempt guard. A new installment attempt is blocked while such an attempt remains active. A new attempt can be considered after a verified terminal failure/expiry makes the prior attempt closed and the plan still permits collection.

Synchronous decline and asynchronous `payment_intent.payment_failed` handling were not executed through a SQL-backed provider/webhook fixture. No claim is made that a new Checkout Session can be created immediately after every decline response.

## 3. Duplicate webhook protection

**Source inspection: PASS. Split-specific SQL execution: NOT VERIFIED.**

- `AppDbContext` configures a unique `(Provider, ProviderEventId)` index on webhook events.
- `RegisterWebhookEventAsync` returns an existing event for a duplicate ID and handles SQL unique-key races.
- `ApplyVerifiedProviderStateAsync` serializes settlement under the existing order/plan/installment/attempt lock path, looks up an existing transaction by provider and PaymentIntent reference, and only inserts a charge when none exists.
- `PaymentTransactions` has a unique `(Provider, ProviderTransactionReference)` index. Distinct event IDs resolving to the same PaymentIntent therefore converge on one logical charge or a conflict/review path.
- Existing SQL tests include `FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery`, `ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction`, and `WebhookRacesReconciliationAndDeliveryIsIdempotent`. These exercise existing single-payment lifecycle coverage. They were not executed here and do not alone prove concurrent Split-specific webhook processing.

Duplicate success events of both event types, concurrent events, and different event IDs for one Split PaymentIntent remain NOT VERIFIED against SQL Server in this run.

## 4. Duplicate first-installment attempts

**Source inspection: PASS. SQL Server concurrency execution: NOT VERIFIED.**

`PaymentRepository.RegisterInstallmentPaymentAttemptAsync` uses a Serializable transaction and locks the order, plan, and installment. It checks owner, active plan, installment/order relationship, status, amount/currency, and settled status before creating an attempt. A Split second leg is rejected until leg one is Paid. The same idempotency key resolves to its prior matching attempt while the installment remains payable. The filtered unique index `UX_PaymentAttempts_ActivePerInstallment` blocks a second active attempt. Once settled, the Paid installment is rejected before a new attempt is registered, regardless of a changed idempotency key.

These protections are established by source and model/migration inspection. Same-key replay, new-key replay, and concurrent SQL requests against a settled first leg were not executed in this run.

## 5. Expiration findings

Expiration is based on `PaymentPlan.ExpiresAtUtc`. `OrderCheckoutRepository.GetPaymentPlanAsync` derives `canPay` from the plan being Active, the installment being Unpaid, no active attempt existing, and the plan expiry being in the future. For Split plans it displays the second installment as Scheduled before leg one is Paid and as Expired once the plan window has elapsed. Split does not use SNPL grace-period due/overdue logic.

| Scenario | Source-level outcome | Result |
|---|---|---|
| Plan expires before payment | Plan row remains Active, installments remain Unpaid, display becomes Expired, `canPay=false`. Reservation expiration is separate and uses the existing order expiration policy. | PASS by source inspection, NOT run against SQL |
| Plan expires after first leg is Paid | Order remains PartiallyPaid, first charge remains recorded, second leg `canPay=false`. No automatic refund or plan-expiry recovery transition is found. | PASS for preservation and blocking. Policy/design issue for completion recovery |
| Second-leg attempt exists at expiry | The attempt remains reconcilable. If the verified provider success arrives after plan expiry, repository finalization records the provider charge, marks the installment/plan for review, and changes order payment status to RequiresReview. It does not fulfill the order. | PASS by source inspection, SQL behavior NOT VERIFIED |
| Provider success after expiry | The late-success path retains verified financial evidence and routes the conflict to NeedsReview. | PASS by source inspection, SQL behavior NOT VERIFIED |

**Policy/design issue:** After a first Split leg has settled, expiry disables payment of the second leg but the order is PartiallyPaid and remains protected from ordinary unpaid-order expiration. No automatic recovery/extension or customer recovery path after this deadline was found. This preserves the captured funds and avoids an unsafe second charge, but can leave the customer with an incomplete plan requiring administrative handling. No expiration behavior was changed.

## 6. Fulfillment protection

**Service-level coverage: PASS for tested conditions. Actual fulfillment endpoint: NOT APPLICABLE / NOT FOUND.**

`PaymentSettlementService.DecidePlan` returns `CanFulfill=false` for partial, pending, review, inconsistent, or incomplete-plan states. It returns true only for exact net settlement, all installments Paid, plan Completed, an allowed order status, and webhook evidence for every charge. The unit tests cover partial collection, failed/pending second legs, review inconsistencies, completed settlement, missing webhook evidence, and plan expiry. No route that performs or authorizes a fulfillment state mutation was found, so API-level enforcement of this decision cannot be exercised.

## 7. Tests and verification

### Added backend unit tests

Changed `Shopify-Backend-API/Shopify.Auth.Tests/PaymentPlanSettlementTests.cs` with four cases:

- Failed second leg preserves first settlement and allows only remaining collection when permitted.
- Pending second leg blocks another attempt and fulfillment.
- Expired plan after first capture preserves the partial settlement and blocks collection.
- Full settlement without webhook evidence remains Paid but is not fulfillable.

`dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release --filter "FullyQualifiedName~PaymentPlanSettlementTests" --logger "console;verbosity=normal"` — **PASS**, 7 passed, 0 failed, 0 skipped.

`dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` — **PASS**, 0 warnings, 0 errors.

### Flutter tests

| Command | Result |
|---|---:|
| `flutter test --no-pub test/settlement_decision_test.dart` | PASS, 12 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/checkout_repository_test.dart` | PASS, 32 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/multi_payment_checkout_test.dart` | PASS, 8 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/split_checkout_draft_widget_test.dart` | PASS, 4 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/stripe_return_test.dart` | PASS, 11 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/hosted_checkout_widget_test.dart` | PASS, 2 passed, 0 failed, 0 skipped |
| `flutter analyze --no-pub` | PASS, no issues found |

### SQL Server tests

**NOT RUN.** `GEARIX_CHECKOUT_TEST_CONNECTION` is not configured in the current process. The test infrastructure requires a local SQL Server connection to the named integration database and enforces a unique `RunPrefix`, but the target could not be verified for this execution. Because the database contains the protected Order 4376 evidence and may also be used by local runtime services, no SQL write tests were run. Existing SQL test names listed above are source-inspected evidence only, not tests executed in this task.

## 8. Safety and data integrity

- Order 4376 was not queried or modified. Its supplied facts were used only for the source-level calculation above.
- No database connection was opened and no test fixtures were written.
- No production code, migration, configuration, or User Secrets changed.
- No Stripe API request, payment, refund, webhook delivery, reconciliation, cancellation, or fulfillment operation was performed.
- The only code edit was test coverage in the unit test file listed above.
- Existing workspace modifications and untracked files were preserved.

## 9. Remaining blockers and minimal next steps

1. Run the existing and new SQL Server negative tests only after an isolated local test connection is configured and its database identity is verified. Cover Split-specific duplicate webhook processing, concurrent attempt registration, and second-leg failure handling.
2. Add or identify a fulfillment execution boundary that consumes the backend settlement authorization before fulfillment can be triggered. No such API route was found during this inspection.
3. Define a safe owner-approved operational policy for a Split plan that expires after its first installment has been paid. Current behavior preserves the paid leg and blocks further collection, but offers no automatic completion recovery.
4. Independently verify Order 4376's per-charge webhook correlation through read-only payment history when a safe local read-only API/database context is available. The supplied event count alone does not prove the per-charge `CanFulfill` result.

No production fix was made because this task prohibited implementing changes before reporting the findings.
