# Gearix — Stripe Return Flow Diagnostic Findings (Order 4375)

**Diagnostic Date:** 2026-12-17  
**Mode:** Read-Only Forensic Investigation (Zero source, test, config, User Secrets, SQL, or runtime changes performed)  
**Final Verdict:** **`ROOT CAUSE CONFIRMED`**

---

## 1. Executive Summary & Confirmed Root Cause

After Order `4375` successfully completed its first Split installment (`500,000` minor EGP, `PaymentMode = Split`, `PaymentStatus = PartiallyPaid`, `PaymentPlan = Active`, both Stripe webhooks `Processed`), returning to `/#/checkout/success?session_id=cs_test_...` or pressing **"Refresh payment status"** executes `GET /api/orders/4375/payments` (HTTP `200`), and then **deterministically rejects the valid backend `SettlementDecision` payload inside Flutter** at [SettlementDecision.validateConsistency()](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L71-L109):

1. `SettlementDecision.validateConsistency()` throws `FormatException('Unknown settlement status.')` because **`'PartiallyPaid'` is missing from the allowed `statuses` set** ([settlement_decision.dart:72-87](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L72-L87)).
2. It also rejects `verificationSource = 'Provider'` returned by [PaymentSettlementService.DecidePlan](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs#L116) (only allowing `'None'`, `'ProviderReconciliation'`, `'ProviderAndWebhook'`, [settlement_decision.dart:88-95](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L88-L95)).
3. It also rejects `canInitiatePayment == true` whenever `providerPaymentVerified == true` ([settlement_decision.dart:103-106](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L103-L106)), which is always true for a `PartiallyPaid` multi-payment order (Leg 1 verified, Leg 2 payable).

`CheckoutRepository.status()` catches `FormatException` ([checkout_repository.dart:450-452](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L450-L452)) and converts it into `ApiContractException` (`invalid`), which `_PaymentStatusState._read()` catches with a blanket `catch (_)` ([stripe_return_screen.dart:238-245](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L238-L245)) and renders as `l.checkoutUnavailable`: **`"Checkout is unavailable. Check your sign-in and connection."`** ([app_en.arb:1436](file:///c:/Users/yamim/Gearix/lib/l10n/app_en.arb#L1436)).

---

## 2. Database & Backend Verification (Order 4375)

Read-only SQL queries against `GearixCheckoutIntegrationTest` on `.` confirmed every state reported in context:

| Table | Verified Record(s) for Order `4375` |
|---|---|
| `dbo.Orders` | `Id = 4375`, `Status = PendingPayment`, `PaymentStatus = PartiallyPaid`, `TotalAmount = 13500.00`, `CurrencyCode = EGP`, `PaymentMode = Split`, `ActivePaymentPlanId = f335751b-a676-4e99-a694-51aa6d5ae377` |
| `dbo.PaymentPlans` | `Id = f335751b-a676-4e99-a694-51aa6d5ae377`, `PlanType = SplitTwoCard`, `Status = Active`, `TotalAmountMinor = 1350000`, `InstallmentCount = 2` |
| `dbo.PaymentPlanInstallments` | Seq `1` (`0c8b417f-...`): `SplitLeg`, `PlannedAmountMinor = 500000`, `Status = Paid`, `SettledTransactionId = b6ce1f5d-...`<br>Seq `2` (`1172e973-...`): `SplitLeg`, `PlannedAmountMinor = 850000`, `Status = Unpaid` |
| `dbo.PaymentAttempts` | `Id = 6876a02b-89a4-49be-8401-3b8c54d17a4e`, `AmountMinor = 500000`, `Status = Succeeded`, `PaymentPlanInstallmentId = 0c8b417f-...`, `ProviderCheckoutSessionReference = cs_test_a0HLIwwNr5PBfSvJ92gDNSO5UB31YSFFIw3AHXjLwAxc3P2w38CwV0Sjdl` |
| `dbo.PaymentTransactions` | `Id = b6ce1f5d-954a-4937-9f36-2f151bbec16a`, `PaymentAttemptId = 6876a02b-...`, `Type = Charge`, `Status = Succeeded`, `AmountMinor = 500000`, `ProviderTransactionReference = pi_3UnaTtKF3Vpirb9i1KNI6lDA` |
| `dbo.PaymentWebhookEvents` | `evt_1UnaTuKF3Vpirb9iFiJgTK2u` (`checkout.session.completed`, `Processed`) & `evt_3UnaTtKF3Vpirb9i1xVGqrKR` (`payment_intent.succeeded`, `Processed`) |

Backend handler [PaymentRepository.GetHistoryAsync](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L203-L255) calls [PaymentSettlementService.DecidePlan](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs#L55-L120), which produces (`PaymentSettlementService.cs:111-119`):
- `settlementStatus = "PartiallyPaid"`
- `verificationSource = "Provider"` *(note: single-payment `Decide` returns `"ProviderAndWebhook"` / `"ProviderReconciliation"`, whereas `DecidePlan` returns hardcoded `"Provider"` when `charges.Length > 0`)*
- `providerPaymentVerified = true`
- `successWebhookProcessed = true`
- `requiresReview = false`
- `canInitiatePayment = true`
- `canFulfill = false`
- `paymentAttemptId = 6876a02b-89a4-49be-8401-3b8c54d17a4e`
- `checkoutSessionId = cs_test_a0HLIwwNr5PBfSvJ92gDNSO5UB31YSFFIw3AHXjLwAxc3P2w38CwV0Sjdl`

---

## 3. Full Execution Flow (Stripe Return to Flutter UI)

1. **Browser Return Route (`app_routes.dart` & `app.dart`):**
   - Stripe redirects to `http://localhost:5300/#/checkout/success?session_id=cs_test_a0HLIww...`.
   - [AppRoutes.normalizeBrowserRoute](file:///c:/Users/yamim/Gearix/lib/navigation/app_routes.dart#L33-L58) normalizes it to `/checkout/success?session_id=cs_test_...`.
   - [GearixApp._generateRoute](file:///c:/Users/yamim/Gearix/lib/app.dart#L82-L85) instantiates `StripeReturnScreen.success(routeName, store: _store)`.
2. **Return Screen Validation (`stripe_return_screen.dart`):**
   - [StripeReturnScreen.success](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L19-L33) validates single `cs_test_...` query param and builds `_PaymentStatus` ([lines 109-137](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L109-L137)) after checking `store.isAuthenticated && owner != null`.
3. **Initial Load & `"Refresh payment status"` Tap Callback:**
   - On `initState` ([line 193](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L193)) or when tapping `TextButton(onPressed: _read, child: Text(l.checkoutRefresh))` ([line 289](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L289) — explaining Chrome DevTools initiator stack `handleTap` / `animation_controller.dart` -> `browser_client.dart:150`), `_PaymentStatusState._read()` ([lines 202-251](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L202-L251)) executes:
     - Checks `widget.isCurrentSession()` (`store.isAuthenticated && store.authenticatedEmail == owner`).
     - Calls `widget.repo.status(widget.owner, session: widget.session, cancel: widget.cancel)` ([line 221](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L221)).
4. **Repository Verification (`checkout_repository.dart`):**
   - [CheckoutRepository.status](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L425-L520):
     - Reads `s` from browser `sessionStorage` ([checkout_tab_web.dart:3](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_tab_web.dart#L3)), verifying `s['attempt'] != null` and `session == s['session']`.
     - Executes **one** HTTP GET: `await api.getJson('/api/orders/$id/payments', authenticated: true)` ([lines 437-440](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L437-L440)), returning HTTP `200` for Order `4375`.
     - Validates `orderId == 4375`, `currency == 'EGP'`, and `_load(owner)?['attempt'] == s['attempt']` ([lines 441-446](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L441-L446)).
     - Calls **`SettlementDecision.parse(h['settlement'])`** ([line 449](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L449)).
5. **Failure & Error Masking (`settlement_decision.dart` -> `checkout_repository.dart` -> `stripe_return_screen.dart`):**
   - **`SettlementDecision.validateConsistency()` throws `FormatException`** on `PartiallyPaid` + `"Provider"` + `(canInitiatePayment && providerPaymentVerified)`!
   - Line 450-452 catches `FormatException` and executes `throw invalid` (`ApiContractException('Checkout response could not be verified.')`).
   - `_PaymentStatusState._read()` lines 238-245 catch `_` (`failed = true; settlement = null;`), and line 260-261 displays `l.checkoutUnavailable`: **`"Checkout is unavailable. Check your sign-in and connection."`**!

---

## 4. Every Condition That Can Display `"Checkout is unavailable..."`

`l.checkoutUnavailable` renders whenever `_PaymentStatusState.failed == true` ([stripe_return_screen.dart:260-261](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L260-L261)), which happens under these distinct conditions:

| Condition | Exact Code Location | Status for Order `4375` |
|---|---|---|
| `widget.isCurrentSession()` false at start of `_read()` | [stripe_return_screen.dart:210-220](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L210-L220) | **NOT A CAUSE** (`GET /api/orders/4375/payments` ran) |
| HTTP/Network/Timeout/`401` inside `ApiClient.getJson` | [api_client.dart:40-63](file:///c:/Users/yamim/Gearix/lib/core/network/api_client.dart#L40-L63) | **NOT A CAUSE** (Chrome observed `HTTP 200`) |
| `h` outer contract mismatch (`orderId`, `currency != 'EGP'`, mid-flight `sessionStorage` `attempt` change) | [checkout_repository.dart:441-446](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L441-L446) | **NOT A CAUSE** (`orderId=4375`, `EGP`, same tab) |
| **`SettlementDecision.parse(h['settlement'])` -> `validateConsistency()` throws `FormatException`** | [settlement_decision.dart:71-109](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L71-L109) -> [checkout_repository.dart:448-452](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L448-L452) | **CONFIRMED PRIMARY ROOT CAUSE** (`3` separate failing checks!) |
| Plan correlation guard fails after parsing (`s['planId']` not `String`, or `matchingTransaction == false`) -> hits `else if (decision.providerPaymentVerified)` | [checkout_repository.dart:453-493](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L453-L493) | **SECONDARY LATENT RISK** *(unreachable while `parse()` throws first; check `s['planId']` & case-sensitive `==` at line 458 once `parse()` is fixed)* |

---

## 5. Confirmed Causes vs. Hypotheses (Answers to Scope Items 4–7)

### Confirmed Causes
1. **CONFIRMED ROOT CAUSE — `SettlementDecision.validateConsistency()` rejects multi-payment `PartiallyPaid` decisions ([settlement_decision.dart:71-109](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L71-L109)):**
   - Missing `'PartiallyPaid'` (and refund statuses if ever surfaced) from `statuses` (lines 72–84).
   - Rejects `verificationSource == 'Provider'` emitted by [PaymentSettlementService.DecidePlan](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs#L116) (lines 88–95).
   - Treats `canInitiatePayment == true && providerPaymentVerified == true` as contradictory (lines 103–106), even though Split/SNPL partial settlement **requires** both flags to be true simultaneously!
2. **CONFIRMED UX & ERROR-DIAGNOSTIC DEFECTS:**
   - **Blanket `catch (_)` masks contract bugs as sign-in/network outages (`stripe_return_screen.dart:238, 260-261`).**
   - **Incomplete `CheckoutState.partial` UX (`stripe_return_screen.dart:264-290`):** Even once `SettlementDecision.parse()` succeeds and reaches `CheckoutState.partial` (`checkout_repository.dart:470-476`), `_PaymentStatusState.build()` only displays a plain sentence (`"This installment is confirmed. Continue the remaining plan from order details."`) and a generic `"Return to store"` button — it **does not show confirmed paid amount (`5,000.00 EGP`), remaining amount (`8,500.00 EGP`), or a button navigating to Order Details / paying the remaining installment**, and does **not** expose `orderId`, `confirmedPaidMinor`, `remainingMinor`, or `currency` on `CheckoutStatus` (`checkout_repository.dart:545-553`).
   - **Secondary sessionStorage coupling on Leg 2 (`checkout_repository.dart:207-235` vs `475`):**
     - `CheckoutRepository.status()` sets `s['partial'] = true` (`line 475`), leaving `s['finished']` unset (`repo.pending(owner)` stays active for `/checkout`).
     - In `OrderDetailsScreen` -> `CheckoutRepository.payPlanInstallment` (`lines 215-219`), paying Leg 2 throws `invalid` if `sessionStorage` in the current tab lacks `state['orderId'] == orderId && state['planId'] is String` (e.g., if opened in a new tab or after session reset).

### Confirmed Non-Causes (Ruled Out by Evidence)
- **Authentication / `isCurrentSession()` / `ApiAuthRepository` (`auth_repository.dart`):** JWT bearer session was valid and authenticated `GET /api/orders/4375/payments` returned `200 OK`.
- **Timeout / Network / Backend `PaymentSettlementService` math:** SQL state, webhook processing (`evt_1Una...` & `evt_3Una...`), `confirmedPaidMinor = 500000`, `remainingMinor = 850000`, and `canInitiatePayment = true` are all accurate.
- **Does `CheckoutRepository.status` require `PaymentAttempt.Status == 'Succeeded'` before accepting `PartiallyPaid`?** No — it requires a matching `Succeeded` `Charge` row inside `h['transactions']` (`checkout_repository.dart:454-463`) alongside `settlementStatus == 'PartiallyPaid'`, `providerPaymentVerified == true`, and `h['paymentStatus'] == 'PartiallyPaid'` (`lines 470-476`). Order `4375` satisfies all of those (`b6ce1f5d-...`, `Charge`, `Succeeded`), failing **only** earlier on line 449 (`SettlementDecision.parse`).

### Why `"Refresh payment status"` Sends Only `GET /api/orders/4375/payments`
- **Intentional:** `_PaymentStatusState._read()` invokes `CheckoutRepository.status()`, which intentionally makes a single read-only call to `GET /api/orders/{id}/payments` (`checkout_repository.dart:437`). Because `SettlementDecision.parse()` throws on line 449 inside that call, execution immediately aborts to `catch (_)` and never triggers any follow-up call or transitions out of `failed = true`.

---

## 6. Recommended Minimal Remediation (Not Yet Implemented)

1. **Fix `SettlementDecision` Contract Alignment ([settlement_decision.dart:71-109](file:///c:/Users/yamim/Gearix/lib/models/settlement_decision.dart#L71-L109)):**
   - Add `'PartiallyPaid'` (and optionally `'PartiallyRefunded'`, `'Refunded'` as appropriate) to `statuses`.
   - Align `verificationSource` consistency checks with `PaymentSettlementService.DecidePlan` (`'Provider'` when `providerPaymentVerified` is true for plan settlements, or update backend `DecidePlan` consistently — updating `settlement_decision.dart` for `'Provider'` is smallest and additive if backend stays untouched; alternatively accept `'Provider'` -> `providerPaymentVerified` and require `'PartiallyPaid'` to allow `providerPaymentVerified && canInitiatePayment`).
   - Permit `canInitiatePayment == true && providerPaymentVerified == true` specifically when `settlementStatus == 'PartiallyPaid' && !requiresReview`.
2. **Enrich `CheckoutStatus` & `StripeReturnScreen` for Partial Installments ([checkout_repository.dart:470-477, 545-553](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L470-L477), [stripe_return_screen.dart:264-290](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart#L264-L290)):**
   - Include `orderId`, `confirmedPaidMinor`, `remainingMinor`, `currency` on `CheckoutStatus`.
   - When `state == CheckoutState.partial`: render confirmed paid amount (`5,000.00 EGP`), remaining amount (`8,500.00 EGP`), and a primary action button (`Continue to Order / Pay Remaining` -> navigates to `AppRoutes.orderDetails` with `OrderSelection` or `AppRoutes.orders`), keeping `"Refresh payment status"` secondary.
   - Make `tx['paymentAttemptId']` comparison at `checkout_repository.dart:458` case-insensitive via `_sameAttempt(...)`, and clarify `checkoutUnavailable` vs contract-error logging if desired without breaking existing tests.
   - Also review `CheckoutRepository.payPlanInstallment` (`lines 215-219`) so paying Leg 2 from `OrderDetailsScreen` works cleanly even without pre-seeded `sessionStorage` from Leg 1's checkout tab.

---

## 7. Required Regression Tests

1. **`test/settlement_decision_test.dart`:** Parse actual `DecidePlan` JSON payload (`settlementStatus: 'PartiallyPaid'`, `verificationSource: 'Provider'`, `providerPaymentVerified: true`, `successWebhookProcessed: true`, `canInitiatePayment: true`, `canFulfill: false`) -> must succeed without `FormatException`, while still rejecting `'Paid'` with `canInitiatePayment: true`.
2. **`test/checkout_repository_test.dart` / `test/multi_payment_checkout_test.dart`:** `CheckoutRepository.status()` with HTTP `200` `GET /api/orders/4375/payments` returning `PartiallyPaid` + matching `Succeeded` `Charge` transaction returns `CheckoutState.partial` with accurate `confirmedPaidMinor` (`500000`) and `remainingMinor` (`850000`).
3. **`test/stripe_return_test.dart`:** Widget test landing on `/#/checkout/success?session_id=cs_test_...` for a `PartiallyPaid` Split order verifies:
   - Does **not** show `"Checkout is unavailable. Check your sign-in and connection."`
   - Displays paid (`5,000.00 EGP`) and remaining (`8,500.00 EGP`) amounts.
   - Renders the action to continue with the remaining installment in Order Details.
   - Clicking `"Refresh payment status"` re-queries `GET /api/orders/{id}/payments` cleanly and stays in confirmed partial state.
