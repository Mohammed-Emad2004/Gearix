# Gearix Split Payment Flutter Fail-Closed Hardening

**Date:** 2026-12-17
**Status:** IMPLEMENTED — FOCUSED TESTS PASS

## Changes

In lib/data/repositories/checkout_repository.dart, first-installment selection now requires canPay == true. A missing field, JSON null, false, or any other non-true value cannot make an installment payable in Flutter.

In test/multi_payment_checkout_test.dart, three mocked API regression cases cover missing, null, and false canPay values. Each case verifies that checkout throws before calling either the installment payment endpoint or the full-payment endpoint. These tests use a MockClient and in-memory test-local maps. They make no network request and do not mutate persistent storage.

Existing behavior remains covered by the same focused run. Single and legacy-null modes retain the full-payment path. A server Split response with no plan still fails without a full-payment fallback. The server response continues to select payment routing.

## Active PaymentPlan Identity

Flutter checks that the plan response has the expected order ID, a string plan ID, matching mode, currency and total, and installment amounts summing to the plan total. The order summary contract does not expose Orders.ActivePaymentPlanId, so Flutter cannot compare the plan ID to that pointer independently.

The backend binds the plan identity. OrderCheckoutRepository.GetPaymentPlanAsync scopes the query to the authenticated owner, requested order, and the order's ActivePaymentPlanId. PaymentRepository.RegisterInstallmentPaymentAttemptAsync reloads the order and verifies that its active plan belongs to the order and owner, then verifies that the installment belongs to that plan and order. No backend change was needed for this task.

## Verification

Focused command executed:

    flutter test --no-pub test/checkout_repository_test.dart test/multi_payment_checkout_test.dart test/split_checkout_draft_widget_test.dart test/hosted_checkout_widget_test.dart

Result: **38 passed, 0 failed, 0 skipped.**

Static analysis command executed:

    flutter analyze --no-pub

Result: **passed, no issues found.**

The initial analyzer run reported one style info for string composition. The test name was changed to use interpolation, then the focused tests and analyzer were rerun successfully.

## Files Changed for This Task

- lib/data/repositories/checkout_repository.dart
- test/multi_payment_checkout_test.dart
- GEARIX_SPLIT_PAYMENT_FINAL_VERIFICATION.md — added a dated follow-up record
- GEARIX_SPLIT_PAYMENT_FLUTTER_HARDENING_REPORT.md — this report

## Safety

No Stripe integration, payment request, order, database, User Secrets, configuration, or running service was changed or accessed. The mock tests did not contact the API. No checkout session or payment was created.

This verifies the Flutter routing guard with unit-level HTTP mocks. It does not verify a live API response, browser redirect, or Stripe Test Mode checkout.
