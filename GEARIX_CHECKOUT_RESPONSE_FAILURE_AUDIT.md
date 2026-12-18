# Gearix — Checkout Response Verification Failure Audit

**Audit Date:** 2026-12-18  
**Git Baseline:** `c24c267` (`fix installement link`, clean working tree)  
**Scope:** Strictly READ-ONLY forensic investigation (no source, config, database, or Stripe mutations performed)

---

## Executive Verdict

The displayed message **`Checkout response could not be verified.`** originates exclusively from `CheckoutRepository.invalid` in [`lib/data/repositories/checkout_repository.dart`](lib/data/repositories/checkout_repository.dart#L81-L83), surfaced by `_CheckoutScreenState._checkout()` in [`lib/screens/checkout/checkout_screen.dart`](lib/screens/checkout/checkout_screen.dart#L374-L381).

Forensic inspection of SQL Server (`GearixCheckoutIntegrationTest`) and Stripe Test Mode proves that **zero new orders (`MaxOrderId = 5279`), zero new `PaymentPlans`, zero new `PaymentAttempts` (`AttemptsCount = 24`), and zero new Stripe Checkout Sessions** were created after `2026-12-18 11:10:45 UTC`. Because any HTTP 4xx/5xx failure from `POST /api/orders` raises `ApiHttpException` with the backend's `ProblemDetails` message (never `Checkout response could not be verified.`), and because a clean-slate Scheduled SNPL flow passes all 43 Flutter checkout tests and matches all backend DTO contracts at `c24c267`, a contract mismatch on a newly created order is ruled out.

Instead, the codebase contains **confirmed `sessionStorage` draft/idempotency lifecycle defects in `CheckoutRepository`** that produce `CheckoutRepository.invalid` on the final Review step **without creating any new order or Stripe session**:
1. **Unclosed Plan Checkout State (`checkout_repository.dart:665-666`, `437-439`, `478-492`):** After a `Split`/`Snpl` initial payment reaches `PartiallyPaid`, `CheckoutRepository.status()` saves `'partial': true` and returns `CheckoutState.partial` **without** clearing the saved draft (`saveDraft(_slot(owner), null)`) or setting `'finished': true`. Likewise, an abandoned/expired `Snpl` initial checkout (`Order 5279`, whose attempts both expired) leaves `finished != true` and an unrotated `attemptKey` in `sessionStorage`.
2. **Stale `attemptKey` Reuse on Expired Initial Installment (`checkout_repository.dart:376, 478-482` vs `243-262`):** Unlike `payPlanInstallment()` (which rotates `attemptKey` when `knownAttempt != null`), `submit()` reuses `state['attemptKey']` indefinitely. On an idempotent `Order 5279` replay where `PaymentAttempt` is closed (`Expired`) and `canPay == true`, `PaymentService.CreateInstallmentPaymentAttemptAsync` returns `hostedCheckoutUrl = null` (`PaymentService.cs:84-85`), causing `payInstallment()` (`checkout_repository.dart:188-199`) to throw `CheckoutRepository.invalid`.
3. **Orphaned Pre-Order `sessionStorage` Lockout (`checkout_repository.dart:363-369`, `44`):** If `sessionStorage` retains `received == true && finished != true` (set at `line 678`) while the `.draft` entry in `FlutterSecureStorage` is absent, `pending()` returns `null` so Step 1 advances normally to Step 2 Review, and `submit()` immediately throws `CheckoutRepository.invalid` at `line 368` before sending `POST /api/orders`.

*(Observability boundary: browser DevTools HAR/console logs and `window.sessionStorage` from the exact failing tab were not captured, so which of those triggers fired in the specific interactive run cannot be directly observed.)*

---

## 1. Exact Error Origin

- **Definition:** [`lib/data/repositories/checkout_repository.dart`](lib/data/repositories/checkout_repository.dart#L81-L83)
  ```dart
  static const invalid = ApiContractException(
    'Checkout response could not be verified.',
  );
  ```
- **UI Handling:** [`lib/screens/checkout/checkout_screen.dart`](lib/screens/checkout/checkout_screen.dart#L189-L192), [`L374-L381`](lib/screens/checkout/checkout_screen.dart#L374-L381), [`L824-L842`](lib/screens/checkout/checkout_screen.dart#L824-L842)
  - Pressing `Continue to Stripe` on Step 2 (Review) invokes `_checkout(submit: true)` -> `repo.submit(owner, sameOwner, _request!, _quote!)`.
  - `_checkout()` catches `e`: because `ApiContractException` extends `ApiException`, `e is ApiException ? e.message : context.l10n.checkoutUnavailable` assigns `'Checkout response could not be verified.'` to `_error`, rendered directly above the `Continue to Stripe` button.
- **Uniqueness Check:** Searching all `.dart`, `.arb`, and `.cs` sources confirms `CheckoutRepository.invalid` is the **only** source of `'Checkout response could not be verified.'`. HTTP errors from `ApiClient` throw `ApiHttpException` (`message` from JSON `message`/`title`/`detail`), network errors throw `ApiNetworkException`, and non-web Android builds (`checkout_tab_stub.dart`) throw `UnsupportedError` on Step 1 (`pending()`), which renders `context.l10n.checkoutUnavailable` (`"Checkout is unavailable. Check your sign-in and connection."`) rather than `'Checkout response could not be verified.'`.

---

## 2. Root Cause Analysis

### Confirmed Code Defects Producing `CheckoutRepository.invalid` With Zero New DB Orders

1. **Defect 1 — `submit()` Does Not Rotate `attemptKey` When Prior Attempt Is Closed (`checkout_repository.dart:376, 478-482`):**
   - `submit()` creates `attemptKey` once at `line 376` (`'attemptKey': _key()`) and never clears or rotates it even if the attempt later expires.
   - `Order 5279` (the latest SNPL order in SQL) has `Order.Status = PendingPayment`, `Order.PaymentStatus = Unpaid`, `PaymentPlan.Status = Active`, and **two `Expired` attempts** (`30b35115...`, `0c5bf952...`).
   - When `submit()` replays an unresolved draft or reuses `orderKey`, `POST /api/orders` hits `FindIdempotentOrderAsync` (`OrderCheckoutRepository.cs:160-171`) and returns the existing order (`5279`) without creating any new DB row. `GET /api/orders/5279/payment-plan` returns `canPay = true` (`OrderCheckoutRepository.cs:47-50`). `submit()` then calls `payInstallment(5279, installmentId, state['attemptKey'])`.
   - `PaymentRepository.RegisterInstallmentPaymentAttemptAsync` (`PaymentRepository.cs:126-134`) matches the existing closed attempt (`Expired`), and `PaymentService.CreateInstallmentPaymentAttemptAsync` (`PaymentService.cs:84-85`) executes:
     ```csharp
     if (PaymentStateMachine.Closed(attempt.Status) || attempt.Status == "NeedsReview")
         return ToResponse(attempt, null);
     ```
     returning `hostedCheckoutUrl = null` (with no new `PaymentAttempt` or Stripe Checkout Session).
   - `payInstallment()` (`checkout_repository.dart:188-199`) calls `Uri.tryParse(value['hostedCheckoutUrl'] as String? ?? '')` and throws `CheckoutRepository.invalid` (`scheme != 'https'`).
   - Contrast with `payPlanInstallment()` (`checkout_repository.dart:243-262`), which explicitly stores `{'key': key, 'attemptId': ...}` and rotates `if (knownAttempt != null) key = _key();`.

2. **Defect 2 — `status()` Never Finalizes `Split`/`Snpl` Initial Draft State (`checkout_repository.dart:665-666` vs `691-696`):**
   - On `CheckoutState.partial` (`PartiallyPaid`), `status()` saves `{'partial': true}` and returns early at `line 666`, bypassing `saveDraft(_slot(owner), null)` and `'finished': true` at `lines 693-695`.
   - Consequently, an already-settled or partially paid `Split`/`Snpl` draft stays active in `sessionStorage`/`FlutterSecureStorage` in the same browser session. If resumed into Step 2 Review, `submit()` gets back the existing order with `paymentStatus == 'Paid'` (`Order 5278`) or `'PartiallyPaid'`/`'RequiresReview'` and throws `invalid` at `line 437-439` (or hits Defect 1 if `Unpaid` and `Expired`).

3. **Defect 3 — `received == true` Check Fires Before `POST /api/orders` Even When `.draft` Is Missing (`checkout_repository.dart:44, 367-369`):**
   - `pending(owner)` returns `null` if `loadDraft(_slot(owner))` is `null` (`line 44`), even when `_load(owner)` in `sessionStorage` still holds `{'received': true}` without `'finished': true` (written by `line 678`).
   - Step 1 (`_checkout(submit: false)`) therefore succeeds through `previewSnpl()` + `quote()` and advances to Step 2 Review, displaying the installment schedule and total.
   - Pressing `Continue to Stripe` calls `submit()`, which hits `line 367`:
     ```dart
     if (state?['received'] == true && state?['finished'] != true) {
       throw invalid;
     }
     ```
     and throws `CheckoutRepository.invalid` immediately with **zero** backend requests.

4. **Non-Failure Verified on Clean-Slate Backend Contracts:**
   - Every DTO field returned by `POST /api/orders/snpl-preview`, `POST /api/orders/quote`, `POST /api/orders`, `GET /api/orders/{id}/payment-plan`, and `POST /api/orders/{id}/installments/{installmentId}/payment-attempts` was cross-checked against `CheckoutRepository` validators (`lines 101-205, 425-492`) and passes all 43 tests in `test/multi_payment_checkout_test.dart` and `test/checkout_repository_test.dart`.

---

## 3. Expected vs. Actual Response Flow

| Step | Endpoint / Stage | Expected (Clean SNPL Checkout) | Failure Condition Observed / Proven |
| --- | --- | --- | --- |
| 1 | `POST /api/orders/snpl-preview` | `200 OK`: `{ orderTotalMinor, currency: "EGP", installments: [...] }` | **Succeeded** (schedule displayed on Review step) |
| 2 | `POST /api/orders/quote` | `200 OK`: `{ quoteToken, total, currency: "EGP", items: [...] }` | **Succeeded** (total displayed on Review step) |
| 3 | Pre-order check (`submit()` `L358-393`) | `state == null` or `state['finished'] == true`; fresh `orderKey` & `attemptKey` | If `state['received'] == true && state['finished'] != true` (`L367`), throws `invalid` locally before `POST /api/orders` |
| 4 | `POST /api/orders` | `201 Created`: `{ orderId > 5279, total, currency: "EGP", paymentStatus: "Unpaid", paymentMode: "Snpl" }` | **No row > 5279 in DB.** Either never called (`L367`), or stale `orderKey` idempotently returned an existing order (`<= 5279`; if `Paid`/`RequiresReview`, throws `invalid` at `L437`) |
| 5 | `GET /api/orders/{id}/payment-plan` | `200 OK`: `{ paymentPlanId, orderId, mode: "Snpl", status: "Active", totalAmountMinor, currency: "EGP", installments: [seq 1 Unpaid canPay=true, ...] }` | On replayed `Order 5279`, returns `Active` plan with installment 1 `canPay = true` |
| 6 | `POST /api/orders/{id}/installments/{instId}/payment-attempts` | `200 OK`: `{ orderId, paymentAttemptId, checkoutSessionId: "cs_test_...", hostedCheckoutUrl: "https://checkout.stripe.com/c/pay/cs_test_..." }` | On replayed `Order 5279` with unrotated `attemptKey`, `PaymentService` (`L84`) returns closed `Expired` attempt with `hostedCheckoutUrl: null`, failing `L188-198` (`throw invalid`) |

---

## 4. Relevant Source Files and Methods

- **Flutter Client:**
  - `lib/data/repositories/checkout_repository.dart`:
    - `CheckoutRepository.invalid` (`L81-83`)
    - `CheckoutRepository.pending()` (`L33-57`)
    - `CheckoutRepository.payInstallment()` (`L169-205`)
    - `CheckoutRepository.payPlanInstallment()` (`L207-290` — rotates `attemptKey` at `L261`)
    - `CheckoutRepository.submit()` (`L352-539`)
    - `CheckoutRepository.status()` (`L541-710` — early return for `PartiallyPaid` at `L665-666`)
  - `lib/data/repositories/checkout_tab_web.dart`: `read`, `write`, `open` (`window.sessionStorage`)
  - `lib/data/repositories/checkout_tab_stub.dart`: throws `UnsupportedError('Hosted checkout requires Flutter Web.')` on non-web targets
  - `lib/screens/checkout/checkout_screen.dart`: `_CheckoutScreenState._checkout()` (`L172-385`), `_hostedStep()` (`L793-846`), `_paymentPlanReview()` (`L848-937`)
  - `lib/core/network/api_client.dart`: `postJson()` (`L75-122`), `_errorMessage()` (`L140-177`)
- **Backend API & Services:**
  - `Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs`: `SnplPreview`, `Quote`, `Create`, `GetPaymentPlan`
  - `Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs`: `CreateInstallmentAttempt` (`L15-20`)
  - `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs`: `CreateQuoteAsync`, `PreviewSnplAsync`, `CreateOrderAsync`
  - `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`: `FindIdempotentOrderAsync` (`L160-171`), `CreateOrderAtomicallyAsync` (`L173-281`), `GetPaymentPlanAsync` (`L21-66`)
  - `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`: `CreateInstallmentPaymentAttemptAsync` (`L59-118`), `ValidatedResponseAsync` (`L408-430`)
  - `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`: `RegisterInstallmentPaymentAttemptAsync` (`L85-175`)
  - `Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs`: `CreateCheckoutSessionAsync` (`L82-126`)
  - `Shopify-Backend-API/Shopify.Application/Services/StripePaymentReferenceValidator.cs`: `Session()` (`L9-31`)

---

## 5. Database & Runtime Verification Results (Read-Only)

- **Running Processes & Configuration (`GearixCheckoutIntegrationTest` on `.`):**
  - `PID 17388` (`dotnet.exe run --project .\Shopify.Api\Shopify.Api.csproj --no-launch-profile`, started `2026-12-18 18:07:43`) -> child `PID 35340` (`Shopify.Api.exe`, listening on `127.0.0.1:5221`).
  - `GET http://127.0.0.1:5221/swagger/index.html` returned `200` (confirming `Development` environment); `GET http://127.0.0.1:5221/api/payments/egyptian-banks` returned `200`.
  - User Secrets (`24c7709e-d506-48b8-9bdc-6586b8a9db91`) verified: `Payments:Enabled=true`, `Payments:SchemaReady=true`, `Payments:Provider=Stripe`, `MultiPayment:Enabled=true`, `MultiPayment:SnplEnabled=true`, `MultiPayment:SplitEnabled=true`, `MultiPayment:BankDirectoryEnabled=true`, `MultiPayment:NotificationsEnabled=true`, `PaymentNotifications:EmailProvider=SendGrid`, `Cors:AllowedOrigins:0=http://localhost:5300`, `Stripe:ExpectedAccountId=acct_1UijIFKF3Vpirb9i` (all secret keys/tokens redacted).
  - Running Chrome instance `PID 21728` (`Gearix - Google Chrome`) has been active since `2026-12-17 19:31:15`. Port `5300` was not listening at inspection time; `PID 1684` (`flutter run` on Android emulator `sdk gphone64 x86 64`, started `2026-12-18 18:14:06`) was active with `adb reverse` on ports `5300` and `5221`.
- **SQL Server State (`GearixCheckoutIntegrationTest`):**
  - `OrdersCount = 17`, `MaxOrderId = 5279`, `OrdersIdent = 5294` (prior `[SqlServerFact]` integration tests ran at `11:50:40` and deleted their synthetic orders).
  - `AttemptsCount = 24`; `Product 7` stock = `14`.
  - **Latest Order (`5279`):** Created `2026-12-18 01:13:01 UTC`, `Status = PendingPayment`, `PaymentStatus = Unpaid`, `PaymentMode = Snpl`, `TotalAmount = 13500.00 EGP`, `ActivePaymentPlanId = 082c5969-93ce-49fe-8c76-1ecfdaa88f39` (`Active`, 3 installments: `405000`, `472500`, `472500` minor units).
  - **Latest `PaymentAttempts` (both on `Order 5279`, installment 1):**
    - `30b35115-b590-45f3-86f9-55d2bda3b443`: Created `2026-12-18 01:13:01 UTC`, `Expired`, `VerifiedUnpaidExpiry`.
    - `0c5bf952-563a-44a7-b355-9a6f1545aaa8`: Created `2026-12-18 11:10:45 UTC`, `Expired`, `VerifiedUnpaidExpiry`.
  - **Latest `PaymentWebhookEvents`:** `evt_1UnzXhKF3Vpirb9iBWo86x5h` (`checkout.session.expired` for `cs_test_a0SB...`, `Processed` at `2026-12-18 11:41:48 UTC`).
  - **Zero** orders, plans, installments, attempts, transactions, notifications, or webhook events exist after `2026-12-18 11:41:48 UTC`.

---

## 6. Stripe Session Verification Results (Read-Only)

Read-only retrieval via `GET /v1/checkout/sessions?limit=5` (Test Mode key) confirms:
- **Latest session on account:** `cs_test_a0SBgDq7XBAd7jUfqOcIrDlwMVuoIC052vhJ5Ys5tVxYv8WWkGLoGLsEj6` (created `2026-12-18 11:10:45Z`, `Order 5279`, `amount_total = 405000`, `currency = egp`, `livemode = false`, `status = expired`, `payment_status = unpaid`, `url = null` because expired).
- **Preceding session on `Order 5279`:** `cs_test_a0SYG1w7L4N05GQxzJyLHAVzASYAZYRUBKMNuxpb5DEMqXcSEMPGi1lRoU` (created `2026-12-18 01:13:01Z`, `expired`, `unpaid`).
- **No new Stripe Checkout Session was created during the failed checkout test.**

---

## 7. Comparison With Previous Successful Checkout (`Order 5278` & `Order 5276`)

- **`Order 5278` (`2026-12-17 21:59:00 UTC`):** `Snpl`, `TotalAmount = 13500.00 EGP`, `Confirmed / Paid`. Created two Stripe Checkout Sessions (`cs_test_a0sGys...` for 337,500 minor units at `21:59:01Z`; `cs_test_a0yXpZ...` for 1,012,500 minor units at `21:59:59Z`). Both webhooks (`checkout.session.completed`, `payment_intent.succeeded`) processed cleanly.
- **`Order 5279` (`2026-12-18 01:13:01 UTC`):** `Snpl`, `TotalAmount = 13500.00 EGP`, `PendingPayment / Unpaid`, initial session `cs_test_a0SYG1...` created and never paid, then a second session `cs_test_a0SBgD...` created at `11:10:45Z` and expired at `11:41:48Z`.
- **Key Difference:** Successful checkouts started with clean `sessionStorage` state (no prior `partial`, `received`, or expired `attemptKey`) and therefore persisted new orders, new attempts, and open `https://checkout.stripe.com/c/pay/cs_test_...` URLs. Existing Flutter unit tests (`flutter test --no-pub test/multi_payment_checkout_test.dart test/checkout_repository_test.dart`, 43/43 passed) only mock clean-slate `submit()` runs and never exercise resuming/retrying `submit()` after `CheckoutState.partial` or after an `Expired` installment attempt.

---

## 8. Recommended Minimal Fix

1. **Finalize Initial Draft on Confirmed `CheckoutState.partial` (`checkout_repository.dart:665-666`):**
   When `status()` verifies `PartiallyPaid` and `matchedCharge.single['successWebhookProcessed'] == true`, clear the initial checkout draft (`await saveDraft(_slot(owner), null);`) and mark the initial checkout flow finished (`'finished': true, 'partial': true`), matching lines `692-695`. Subsequent installments are already handled independently per installment by `payPlanInstallment()` on Order Details / Return Screen.
2. **Rotate `attemptKey` in `submit()` When Prior Installment Attempt Is Closed (`checkout_repository.dart:376, 478-492`):**
   If `POST /api/orders/{id}/payment-plan` confirms the first installment is still `Unpaid` and `canPay == true`, rotate `attemptKey` before calling `payInstallment()` whenever `state['attempt'] != null` (mirroring `payPlanInstallment()` at `line 261`, or reusing the same `attemptKey` slot logic), so an expired initial Stripe session does not return `hostedCheckoutUrl == null`.
3. **Keep `state` and `.draft` Consistent / Surface Clear Recovery Message (`checkout_repository.dart:363-369`):**
   Clear orphaned `sessionStorage` state if `loadDraft()` returns `null` only when `orderRequestState == 'prepared'` and `orderId == null`, or surface an explicit `ApiContractException` explaining that an earlier checkout is awaiting confirmation rather than throwing the generic `'Checkout response could not be verified.'` on Step 2 Review.
4. **Platform Guard (Defense in Depth):** On non-web targets (`checkout_tab_stub.dart`), fail with a clear user-facing unsupported message rather than an opaque `UnsupportedError` -> generic `checkoutUnavailable`.

---

## 9. Regression Tests Needed

1. **`CheckoutRepository.submit()` after `CheckoutState.partial`:** Verify that after installment 1 settles (`PartiallyPaid` + `successWebhookProcessed == true`), `pending(owner)` returns `null` and a subsequent fresh SNPL `submit()` creates a new order with fresh `orderKey` and `attemptKey` instead of resuming the prior order or throwing `invalid`.
2. **`CheckoutRepository.submit()` retry after an `Expired` first-installment attempt:** Simulate `POST /api/orders` returning the idempotent `Unpaid` SNPL order, `GET /payment-plan` reporting installment 1 `canPay == true`, and the old `attemptKey` returning a closed `Expired` attempt (`hostedCheckoutUrl: null`) — assert `submit()` rotates `attemptKey` (or fails cleanly before leaving an unrecoverable draft) and obtains the new `hostedCheckoutUrl`.
3. **Orphaned `received: true` `sessionStorage` state with missing `.draft`:** Verify Step 1/Step 2 does not advance to Review only to fail silently with `Checkout response could not be verified.` on `Continue to Stripe`.
4. **End-to-End SNPL Regression in `Shopify.Api` + Flutter Web:** Verify `Review Order` -> `Continue to Stripe` -> `POST /api/orders` (`201`) -> `GET /payment-plan` (`200`) -> `POST /installments/{id}/payment-attempts` (`200`) redirects to `https://checkout.stripe.com/c/pay/cs_test_...` for a real `Development` SNPL cart on `GearixCheckoutIntegrationTest`.
