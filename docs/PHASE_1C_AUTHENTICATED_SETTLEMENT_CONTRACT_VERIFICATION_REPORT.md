# Phase 1C Authenticated Settlement Contract Verification

**Date:** 14 December 2026 (UTC)  
**Overall status:** **BLOCKED — authenticated settlement response was not captured**  
**Scope:** Read-only local runtime and source verification

## A. Environment

- **Backend:** PID `20196`, `Shopify.Api.exe` from `Shopify-Backend-API/Shopify.Api/bin/Phase1C/Release/net9.0/Shopify.Api.exe`; listener `127.0.0.1:5221`. `GET /swagger/index.html` returned 200.
- **Flutter:** PID `22184` (`dartvm`), listener on port `5300`; its launch command includes `--dart-define=API_BASE_URL=http://127.0.0.1:5221`. `GET http://localhost:5300/` returned 200.
- **ngrok:** PID `21748`; its process command is `ngrok.exe http 5221`, and its management API reported the established tunnel URL forwarding to `http://localhost:5221`. No restart or configuration change was made.
- **Database:** Windows Integrated Authentication, SQL Server `AmirMohamed`, database `GearixCheckoutIntegrationTest`, state `ONLINE`.

No service was restarted or rebuilt during this verification.

## B. Authentication and endpoint result

The existing Chrome Gearix page was still open on Order Details for order `#3`; the page displayed `Confirmed` and `Paid`. That proves the UI session can display its existing order view, but it does **not** prove that a new authenticated request to `GET /api/orders/3/payments` succeeded during this task.

**Endpoint status: NOT TESTED.** No request to `/api/orders/3/payments` was sent, so there is no HTTP status or response body to report. The ordinary Order Details screen has no Payment History control. Source search found the only Flutter call to the payments-history endpoint in `CheckoutRepository.status()` at `lib/data/repositories/checkout_repository.dart:199-249`, invoked by the Stripe return screen’s `_read()` at `lib/screens/checkout/stripe_return_screen.dart:191`.

That return flow is not a safe read-only probe for this task: after a `Paid` result, `CheckoutRepository.status()` clears the persisted checkout draft and marks it finished, and `StripeReturnScreen` may consume the paid cart and clear it. Triggering it would violate the instruction not to change browser storage/cart state. No token, Authorization header, or credential was read or exposed. The authenticated endpoint was therefore left uncalled rather than bypassing the app’s authentication or risking browser-state changes.

## C. Settlement contract from source

The endpoint is `GET /api/orders/{orderId}/payments`, protected by `[Authorize]`, in `Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs:11,31-37`. It obtains the authenticated user ID and delegates through `PaymentService.GetHistoryAsync` to `PaymentRepository.GetHistoryAsync`.

The response DTO in `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs:68-88` has this shape (ASP.NET Core web JSON naming):

```json
{
  "orderId": "integer",
  "orderTotalMinor": "integer",
  "confirmedPaidMinor": "integer",
  "remainingMinor": "integer",
  "currency": "string",
  "paymentStatus": "string",
  "transactions": [
    {
      "transactionId": "guid",
      "type": "string",
      "status": "string",
      "amountMinor": "integer",
      "currency": "string",
      "providerTransactionAtUtc": "UTC timestamp",
      "verifiedAtUtc": "UTC timestamp",
      "paymentAttemptId": "guid or null",
      "checkoutSessionId": "string or null",
      "successWebhookProcessed": "boolean"
    }
  ],
  "settlement": {
    "settlementStatus": "string",
    "verificationSource": "string",
    "providerPaymentVerified": "boolean",
    "successWebhookProcessed": "boolean",
    "requiresReview": "boolean",
    "canInitiatePayment": "boolean",
    "canFulfill": "boolean",
    "paymentAttemptId": "guid or null",
    "checkoutSessionId": "string or null"
  }
}
```

This is the source-defined contract, **not a captured runtime JSON response**. The exact values of the settlement fields in the running API are **NOT VERIFIED**.

`PaymentRepository.GetHistoryAsync()` at `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs:112-148` loads the owner-scoped order, attempts, succeeded ledger entries, and processed success events. A webhook counts for a transaction only when its provider, attempt, event type, and provider object reference match the corresponding transaction or session. `PaymentSettlementService.Decide()` at `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs:11-50` independently evaluates payment proof and event delivery; it sets `CanFulfill` only when the success event is processed and the order is `Confirmed`.

## D. SQL evidence and expected decision

Read-only SQL snapshots before and after the browser/source inspection were taken at `2026-12-14 08:25:58.3640701 UTC` and `2026-12-14 08:28:14.9071629 UTC`. Both confirmed the same server/database identity and online state.

| Table / value | Before | After |
|---|---:|---:|
| Orders | 3 | 3 |
| PaymentAttempts | 3 | 3 |
| PaymentTransactions | 1 | 1 |
| PaymentWebhookEvents | 6 | 6 |
| Products | 50 | 50 |
| Order #3 status / payment status | Confirmed / Paid | Confirmed / Paid |
| Order #3 total | 250.00 EGP | 250.00 EGP |
| Its PaymentAttempt | Succeeded | Succeeded |
| Successful Charge | 25,000 minor units, EGP | 25,000 minor units, EGP |
| Product 38 stock | 29 | 29 |

Additional SELECT-only checks found exactly one attempt and one successful ledger row for order #3. SQL predicates confirmed the attempt/order ownership and provider consistency, the charge amount/currency/transaction reference, and the expected Stripe test-reference prefixes without returning provider identifiers. Two processed success events correlated to the successful charge: one `checkout.session.completed` and one `payment_intent.succeeded`.

Given these database facts and the current source rules, the **expected decision is INFERRED**, not observed from the API:

| Field | Expected value (inferred) | Basis |
|---|---|---|
| `settlementStatus` | `Paid` | One successful, consistent charge; order is Paid and Confirmed |
| `verificationSource` | `ProviderAndWebhook` | Source chooses this when the correlated success event is processed |
| `providerPaymentVerified` | `true` | Consistent successful attempt/charge evidence in SQL |
| `successWebhookProcessed` | `true` | Both processed event types correlated by reference and attempt |
| `requiresReview` | `false` | Observed records meet the one-charge decision predicates |
| `canInitiatePayment` | `false` | Successful payment is already recorded |
| `canFulfill` | `true` | Source rule requires processed success evidence and Confirmed order state |

These inferred values do not substitute for the required HTTP 200 response capture. The response’s session identifier is intentionally not reproduced.

## E. Backend-to-Flutter comparison

**Source verified:** `CheckoutRepository.status()` reads the nested `settlement` map, validates types and matching order/attempt/session state, and separates `providerPaymentVerified` from `successWebhookProcessed` (`lib/data/repositories/checkout_repository.dart:199-249`). For a verified payment with webhook pending, it requires `canFulfill == false` and returns the distinct `received` state; it does not treat that result as fulfillment. The return screen invokes that check and shows its corresponding localized state (`lib/screens/checkout/stripe_return_screen.dart:191-248`).

**Runtime consumption NOT VERIFIED:** The current UI is the standard order-detail view, which displays order status and payment status but not settlement fields or payment history. The settlement polling flow was not invoked because it can mutate the saved checkout draft/cart. No authenticated endpoint response was available to compare with Flutter’s interpretation.

The existing SQL records represent both success webhook types as processed. Therefore a delayed-webhook or provider-paid/webhook-pending result is **NOT TESTED** against the running application. An unresolved-attempt runtime result is also **NOT TESTED**.

## F. Shadow diagnostics

The existing sanitized process log contains four prior Summary comparisons: two `Agreement` observations for order 3 and two `UnprovenAttemptOutcome` observations for orders 1 and 2. No History or Settlement comparison is present in the captured log. Those are existing observation-period counts, not events generated by this contract verification.

The capture mechanism does not retain all skipped-comparison records, so `SnapshotChanged`, `SnapshotUnavailable`, `CalculatorFailure`, and other unrecorded categories are **NOT AVAILABLE** rather than proven absent. Performance timings remain **NOT MEASURED**.

## G. Final status

| Check | Status | Result |
|---|---|---|
| Phase 1C Backend process and Release path | **PASS** | PID 20196, Release path, local Swagger 200 |
| Flutter process and existing order view | **PASS** | PID 22184; existing Order #3 detail page visible |
| ngrok continuity | **PASS** | PID 21748, same public URL/upstream; no changes made |
| Authenticated `GET /api/orders/3/payments` | **NOT VERIFIED** | Not called; no safe in-app read-only history control, and return flow can mutate checkout/cart storage |
| Runtime `SettlementDecision` values | **NOT VERIFIED** | Source contract inspected; actual response unavailable |
| Provider payment evidence | **VERIFIED in SQL; runtime field NOT VERIFIED** | Charge/attempt consistency checks passed |
| Success webhook processing | **VERIFIED in SQL; runtime field NOT VERIFIED** | Two processed events correlated to the charge |
| Fulfillment authorization | **INFERRED** | Source rule plus current SQL imply `canFulfill=true`; field not captured from API |
| Flutter settlement consumption | **NOT VERIFIED** | Source behavior inspected; runtime settlement flow intentionally not triggered |
| Payment History screen | **NOT TESTED / not exposed in current order-detail UI** | Only current Flutter caller is the return poller |
| Before/after database integrity | **PASS** | Counts, order, attempt, ledger, event correlation, and stock match |
| Shadow diagnostics | **PARTIAL** | Four prior Summary comparisons; other categories cannot be established from sanitized capture |

**Final verdict: BLOCKED for authenticated settlement-contract verification.** The local records support an expected paid/provider-and-webhook decision, and the database remained unchanged. The acceptance requirement for a captured authenticated HTTP 200 response and corresponding Flutter runtime interpretation was not met. No source, configuration, database, browser storage, payment, or Stripe state was modified.

A safe follow-up requires an approved way to issue this authenticated GET through the existing in-memory API client without invoking the Stripe return flow or changing checkout/cart storage. Do not use the public ngrok URL or expose a token to obtain that response.
