# Gearix — Stale Expired SNPL Payment Attempt Key Fix Report

**Date:** 2026-12-18  
**Git Baseline:** `c24c267` (`fix installement link`)  
**Scope:** Minimal client-side fix in `lib/data/repositories/checkout_repository.dart` + focused regression tests in `test/multi_payment_checkout_test.dart`  
**Live Payments / DB / Config Changes:** None

---

## 1. Confirmed Runtime Cause

- Affected order: `Order 5279`, installment `c1d77f45-0d70-4674-9f5d-ef5ed7afa676`.
- The browser's persisted Checkout Draft contained:
  - `orderKey` matching `Order 5279` (`DB94C1770B851CBF23F87F3DE02045223C6B1689AB8C48827250A15DF60B6A10`).
  - `attemptKey` matching older `PaymentAttempt` `30b35115-b590-45f3-86f9-55d2bda3b443` (`Expired` / `VerifiedUnpaidExpiry`), not the newer attempt `0c5bf952-563a-44a7-b355-9a6f1545aaa8`.
- `CheckoutRepository.submit()` reused `state['attemptKey']` without checking whether `state['attempt']` had reached a terminal retryable status. `PaymentService.CreateInstallmentPaymentAttemptAsync` returns `hostedCheckoutUrl = null` for closed `Expired` attempts, which failed URL validation in `payInstallment()` and displayed `Checkout response could not be verified.`.

---

## 2. Modified Files

1. [`lib/data/repositories/checkout_repository.dart`](lib/data/repositories/checkout_repository.dart) (`+89 / -7` lines)
2. [`test/multi_payment_checkout_test.dart`](test/multi_payment_checkout_test.dart) (`+588` lines)

*(Pre-existing untracked report `GEARIX_CHECKOUT_RESPONSE_FAILURE_AUDIT.md` was preserved untouched. No backend, database, `appsettings`, Stripe, or browser-storage wipe changes were made.)*

---

## 3. Summary of Changes

### Shared Key-Resolution Logic (`CheckoutRepository`)
- Added `_retryableClosedAttemptStatuses = {'Expired', 'Failed', 'Canceled'}` (aligned with `PaymentStateMachine.Closed`, excluding `'Succeeded'`).
- Extracted `_resolveInstallmentKey({String? existingKey, required bool rotate})` and reused it in both `payPlanInstallment()` (preserving its existing `gearix.installment.v1.*` rotation behavior) and `submit()` via `_prepareSubmitInstallmentKey(...)`.
- Added `_readAttemptStatus(int orderId, String attemptId)` calling the existing read-only backend endpoint `GET /api/orders/{orderId}/payment-attempts/{attemptId}` and validating `orderId`, `paymentAttemptId`, and `status`.

### `submit()` Behavior for `Split` and `Snpl`
- **`orderKey` preservation:** `state['orderKey']` is never modified or rotated.
- **Backend authority first:** `GET /api/orders/{id}/payment-plan` must still confirm `sequenceNumber == 1`, `status == 'Unpaid'`, and `canPay == true` before `_prepareSubmitInstallmentKey(...)` runs. If `canPay == false`, `submit()` throws `CheckoutRepository.invalid` without rotating `attemptKey` or posting a new attempt.
- **Conditional rotation:** When `state['attempt']` is present for the same installment:
  - `Expired` / `Failed` / `Canceled` -> generates a new `attemptKey`, removes stale `attempt` and `session`, updates `planId`, `planMode`, and `installmentId`, and persists `state` via `_save(owner, state)` **before** calling `payInstallment(...)`.
  - `Succeeded` / `NeedsReview` -> throws `CheckoutRepository.invalid` without rotating or posting.
  - Active / pending / reusable (`Created`, `RequiresCustomerAction`, `Processing`, `Unknown`, etc.) -> keeps the exact same `attemptKey` and `attempt`.
- **Network timeout / error safety:** If `GET /payment-attempts/{id}` fails or times out, `state` and `attemptKey` remain untouched. If the retry `POST` times out after rotating, the **new** `attemptKey` is already persisted (with stale `attempt`/`session` removed), so subsequent retries reuse the new key idempotently and create at most one new attempt.
- **Single-payment & `payPlanInstallment()` paths:** Single-payment checkout (`else` branch) and `payPlanInstallment()` behavior remain unchanged.

---

## 4. Verification Results

| Check | Command | Result |
| --- | --- | --- |
| Checkout repository tests | `flutter test test/checkout_repository_test.dart --reporter expanded` | **35 passed, 0 failed** |
| Multi-payment checkout tests | `flutter test test/multi_payment_checkout_test.dart --reporter expanded` | **13 passed, 0 failed** |
| Static analysis | `flutter analyze` | **No issues found! (ran in 70.9s)** |
| Diff formatting | `git diff --check` | **Exit code 0 (clean)** |

### New / Updated Regression Coverage in `test/multi_payment_checkout_test.dart`
- Updated `M4b` mock with `GET /api/orders/51/payment-attempts/$attempt` (`RequiresCustomerAction`) — verifies reusable active attempts keep the same `orderKey` and `attemptKey`.
- Added `SNPL submit rotates attemptKey for Expired attempt, preserves orderKey, and persists before retry` (also verifies a simulated timeout on the retry POST leaves the rotated key persisted and reused on the next retry, creating at most 1 new attempt).
- Added `SNPL submit rotates attemptKey for Failed attempt, preserves orderKey, and persists before retry`.
- Added `SNPL submit does not rotate attemptKey on pending attempt or attempt-status timeout`.
- Added `SNPL submit does not rotate or retry Failed attempt when backend disallows retry (canPay=false)`.
- Added `Split submit rotates attemptKey when leg 1 attempt is Expired and preserves orderKey`.

---

## 5. Boundaries Observed

- No live payment attempt, Stripe Checkout Session, or database modification was performed.
- No backend files, configuration, or `sessionStorage` contents were altered.
- Ready for operator-controlled rebuild/restart and live verification when approved.
