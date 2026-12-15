# Gearix Phase 1C Finalization — Flutter Settlement Contract & Fulfillment Safety

**Date:** 14 December 2026 (Africa/Cairo)  
**Scope:** Flutter settlement contract, strict `canFulfill` handling, isolated tests  
**Decision:** **PARTIALLY COMPLETE**

## 1. Executive summary

Flutter now parses the Backend's nested `settlement` response into an immutable `SettlementDecision`, validates every required field (including `canFulfill`) and correlates the decision to the locally saved payment attempt and Checkout Session. A verified payment remains a payment success when fulfillment is blocked; the return screen preserves and displays that distinction. Delayed webhook evidence remains a separate `received` state and does not clear the saved checkout draft. Focused tests, the full Flutter suite, and analysis passed. The live Flutter process was deliberately not restarted, so these source changes have not been demonstrated in the running browser and Phase 1C finalization is not marked complete.

## 2. Source and reference review

Reviewed the four required Phase 1C reports, the current Backend `PaymentHistoryResponse` / `SettlementDecision` contract, and the Flutter checkout repository, return screen, checkout models, and related tests. Backend contract fields are serialized under the nested `settlement` object: `settlementStatus`, `verificationSource`, `providerPaymentVerified`, `successWebhookProcessed`, `requiresReview`, `canInitiatePayment`, `canFulfill`, `paymentAttemptId`, and `checkoutSessionId`.

Relevant Backend source reviewed:

- `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs` — `PaymentHistoryResponse` contains `SettlementDecision? Settlement`.
- `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs` — decision rules distinguish provider proof, processed webhook, and fulfillment eligibility.

The previously supplied authenticated runtime fixture for order 3 was used as contract test data; no new API request was made.

## 3. Files created and modified

- **Created** `lib/models/settlement_decision.dart` — immutable typed decision, strict parsing, and consistency checks.
- **Modified** `lib/data/repositories/checkout_repository.dart` — returns typed `CheckoutStatus`, requires a well-formed settlement and matching attempt/session identifiers, and retains `canFulfill` for every accepted state.
- **Modified** `lib/screens/checkout/stripe_return_screen.dart` — consumes typed status/decision; displays the existing fulfillment-pending message when payment is confirmed but `canFulfill` is false. No fulfillment action is provided by this screen.
- **Modified** `test/checkout_repository_test.dart` — covers delayed webhook, paid-but-fulfillment-blocked, missing/malformed fulfillment values, review state, and attempt/session correlation failures.
- **Modified** `test/hosted_checkout_widget_test.dart` — isolated mock HTTP and nonpersistent store coverage for delayed webhook and processed webhook with fulfillment still blocked.
- **Created** `test/settlement_decision_test.dart` — parser and contradictory-decision cases.
- **Created** this report.

The working tree already contained Phase 1A/1B/1C modifications before this task. They were preserved. No Backend source was changed in this task.

## 4. Typed settlement and fulfillment behavior

`SettlementDecision.parse` requires exact string and boolean types. In particular, missing or non-boolean `canFulfill` throws a contract format error. It also rejects unknown statuses, unsupported verification sources, source/evidence contradictions, review/status contradictions, a `canFulfill=true` decision without verified payment plus a processed webhook, and payment initiation eligibility that conflicts with paid/verified/review state.

The repository checks the typed `paymentAttemptId` against the locally saved attempt (UUID comparison is case-insensitive) and checks `checkoutSessionId` exactly against the saved Session. A missing or mismatched identity fails closed. A verified `Paid` decision must also agree with top-level `paymentStatus == Paid` and prohibit another payment attempt.

For a paid response with an unprocessed success webhook, Flutter requires `canFulfill == false`, records only the existing local “received” observation, and retains checkout state pending verified completion. For a paid response with a processed webhook, Flutter retains the Backend's `canFulfill` value, including `false`; it does not infer fulfillment eligibility from payment or webhook status. Payment confirmation is not downgraded to unpaid merely because fulfillment is blocked.

The authenticated return flow still clears its draft and handles the cart after the backend confirms payment and processes the success webhook. This is payment completion cleanup, not fulfillment authorization. No fulfillment action is available on this screen. The live flow was not invoked.

## 5. Test scenarios and results

**Focused command:**

```powershell
flutter test --no-pub --reporter expanded test/settlement_decision_test.dart test/checkout_repository_test.dart test/hosted_checkout_widget_test.dart test/stripe_return_test.dart
```

**Result:** PASS — 38 passed, 0 failed, 0 skipped.

Coverage includes:

- Fully verified and webhook-processed payment with `canFulfill=true`.
- Provider-verified payment while success webhook is delayed and `canFulfill=false`; state stays `received` and saved draft remains available.
- Processed webhook with `canFulfill=false`; payment remains paid and fulfillment remains blocked.
- Missing or malformed `canFulfill`.
- Review-required response.
- Contradictory evidence/source/status/eligibility combinations.
- Order (top-level), PaymentAttempt, and Checkout Session mismatch rejection.
- Mocked hosted checkout return path and cart-state behavior in an isolated nonpersistent store.

**Full Flutter suite:**

```powershell
flutter test --no-pub --reporter expanded
```

Result: PASS — 404 passed, 0 failed, 1 platform-specific skip (`~1` in test-runner output).

**Static analysis:**

```powershell
flutter analyze --no-pub
```

Result: PASS — “No issues found.”

**Formatting and diff check:** targeted `dart format` completed; `git diff --check` completed without whitespace errors. Git emitted the existing Windows LF-to-CRLF advisory for `test/hosted_checkout_widget_test.dart`.

No Backend tests were run because Backend code and its contract were unchanged. No SQL integration tests were run.

## 6. Runtime and compatibility status

The Backend contract matches the typed Flutter parser and the user-provided HTTP 200 fixture. The existing live processes remained available at final inspection:

| Service | PID | Executable | Listener |
|---|---:|---|---|
| Backend | 20196 | `Shopify.Api.exe` from `bin/Phase1C/Release/net9.0` | `127.0.0.1:5221` |
| Flutter Web | 22184 | `dartvm.exe` | `::1:5300` |
| ngrok | 21748 | `ngrok.exe` | Existing process present |

TCP probes to ports 5221 and 5300 succeeded. These are process-preservation checks only; no authenticated API request or browser interaction was performed. None of the processes was stopped, restarted, or reconfigured.

The current Flutter PID began before these source edits and was intentionally left alone. Whether its existing browser instance hot-reloaded the new source is **NOT VERIFIED**. No live return route was opened because the Paid path can change checkout/cart state. The widget test is isolated and is not evidence of live browser consumption.

## 7. Database and payment safety

No database connection or query was made. No database, order, attempt, transaction, webhook, or inventory record was written or modified. No Stripe API was called; no checkout, payment, refund, or webhook was initiated. Browser storage, cookies, and the user's live cart were not read or changed. Secrets and authentication tokens were not accessed or exposed.

## 8. Limitations and remaining work

- Live Flutter runtime consumption is not verified; existing services were explicitly not to be restarted or modified.
- The return screen was not exercised in the user's browser because its confirmed-paid path has application state side effects.
- SQL/database integrity was not re-snapshotted because the task's contract and behavior were covered with isolated fixtures and the task prohibited database writes.
- The test suite has one platform-specific skip; all other tests passed.

## 9. Final Phase 1C closure decision

**PARTIALLY COMPLETE.** Typed Flutter settlement parsing, `canFulfill` validation/retention, and isolated behavior are implemented and verified. Backend compatibility is supported by source inspection and the provided authenticated response fixture. Live deployment and browser consumption remain unverified. A separately authorized Flutter hot reload/restart or deployment plus a safe read-only runtime verification path is required before claiming the running application consumes this change. No Phase 1D work was started.
