# Gearix Split Payment Remediation Report

**Date:** 2026-12-16  
**Scope:** Full-payment guard, checkout quote validation, Flutter draft lifecycle and server-authoritative payment routing, Review summary, and local Bank Directory flag persistence.

## Executive Summary

The identified fail-open paths were hardened. Multi-payment quotes now reject disabled or invalid plans before order creation; the payment repository rejects full-order attempts for Split/SNPL or any order with an active plan. Flutter now routes using the server-returned payment mode and fails closed when a plan is missing or inconsistent. Existing Single and legacy-null mode orders continue to use the existing full-payment endpoint.

An unresolved checkout draft now requires an explicit resume action. Definitive 4xx rejections (and 503) clear a pre-order draft; ambiguous network failures and unknown 409 conflicts preserve it and its idempotency key. Split Review displays both declared bank/product selections, installment amounts, and total.

**Status: IMPLEMENTED — PARTIALLY VERIFIED.** SQL Server integration tests could not run because the isolated test connection was not configured. No payment-provider or database operation was performed.

## Exact Changes

- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
  - Before idempotency replay or attempt creation, rejects `PaymentMode` other than null/`Single`, or a non-null `ActivePaymentPlanId`, with HTTP 409 and `payment_plan_installment_required`.
- `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs`
  - Shared payment-plan validation is applied during quote generation and order creation.
  - Invalid modes return `payment_plan_invalid`; disabled MultiPayment, Split, SNPL, or Split bank directory configuration returns `payment_plan_unavailable` (503).
  - Split amounts, distinct declared banks, product-to-bank ownership, minimums, and total distribution are validated before a quote is issued.
- `Shopify-Backend-API/Shopify.Auth.Tests/OrderCheckoutServiceTests.cs`
  - Added disabled master/Split flag, invalid amount distribution, and valid Split quote/order coverage.
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs`
  - Added SQL Server coverage for legacy null-mode acceptance, Split/SNPL rejection, and active-plan-pointer rejection even with inconsistent mode metadata.
- `lib/data/repositories/checkout_repository.dart`
  - Uses returned `order.paymentMode` to select the installment endpoint. Verifies plan/order identity, plan mode, currency, total, and installment sum. Missing or mismatched plan data cannot fall back to full payment.
  - Clears drafts for definitive 4xx and 503 responses, while preserving drafts and idempotency keys after network errors or unknown 409 responses.
- `lib/screens/checkout/checkout_screen.dart`
  - Requires explicit user confirmation before resuming a persisted checkout draft and restores its payment selections only after acceptance.
  - Adds Split bank/product, both leg amounts, and total to Review; scheduled installment reviews show each amount and due date.
- `test/multi_payment_checkout_test.dart`
  - Adds server-authoritative routing, fail-closed missing-plan, 503 cleanup, and ambiguous-network idempotency tests.
- `test/split_checkout_draft_widget_test.dart`
  - Adds a widget regression proving explicit draft resume and Split Review detail presentation.
- Shopify.Api Development User Secrets
  - Persisted `MultiPayment:BankDirectoryEnabled = true`. Verification queried only this key; no other secret values were displayed or changed by this operation.

No migrations, database records, payment histories, or configuration files were changed. Existing tracked and untracked workspace changes were preserved.

## Verification Results

### Build and tests

| Verification | Result |
|---|---|
| `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` | PASS — 0 warnings, 0 errors |
| `dotnet test ... --filter "FullyQualifiedName~OrderCheckoutServiceTests"` | PASS — 12 passed, 0 failed, 0 skipped |
| `dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release` | PARTIAL — 237 passed, 1 failed, 80 skipped (318 total) |
| `flutter test --no-pub test/checkout_repository_test.dart test/multi_payment_checkout_test.dart test/split_checkout_draft_widget_test.dart test/hosted_checkout_widget_test.dart` | PASS — 35 passed |
| `flutter test --no-pub` | PASS — 429 passed, 1 skipped, 0 failed |
| `flutter analyze --no-pub` | PASS — no issues found |
| `git diff --check` | PASS — no whitespace errors; Git emitted only line-ending conversion warnings for pre-existing unrelated files |

The backend full-suite failure is `InventoryReservationPolicyTests.ProtectedOrdersAreFilteredBeforeBatchLimit`: its InMemory fixture tracks two `Order` instances with the same key (`InventoryReservationPolicyTests.cs:105`). This is outside the authorized file scope and was not modified. The 80 skipped tests include SQL Server tests skipped because `GEARIX_CHECKOUT_TEST_CONNECTION` was absent; it was not set or inferred from another connection source.

### SQL Server evidence

**NOT RUN.** Preflight found `GEARIX_CHECKOUT_TEST_CONNECTION` unset. The added SQL regression test therefore remains unexecuted. The test database was not opened, and no fixtures were created or cleaned up.

## Backward Compatibility and Safety

- Orders with `PaymentMode = NULL` and no active plan remain permitted by the repository guard. Existing Single checkout routing remains supported and is covered by the passing hosted checkout and repository tests.
- The request body no longer controls routing after order creation. A Split/SNPL server response without a valid plan results in an error before any full-payment call.
- No Stripe API call, Checkout Session creation, payment, refund, or webhook request was made.
- Order 3370 was not queried, modified, reconciled, or otherwise touched.
- No service was restarted. Persisted User Secrets changes take effect in a process only after that process reloads configuration; the running API was left as-is.

## Remaining Risks and Manual Verification

1. Set `GEARIX_CHECKOUT_TEST_CONNECTION` to the approved isolated local `GearixCheckoutIntegrationTest` connection after verifying its local server and database identity. Then run:

   ```powershell
   dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~SqlServerPaymentFoundationTests.FullPaymentIsAllowedForLegacySingleAndRejectedForPlanOrders" --logger "console;verbosity=normal"
   ```

   This is required before claiming the SQL guard is integration-verified.
2. A local application restart/reload was not performed. If a UI verification is later authorized, verify the Development configuration after a controlled reload, check that Single remains independent of MultiPayment flags, and exercise Split only with test data and no payment confirmation.
3. This task did not run the existing SQL sequential-settlement workflow, because SQL isolation could not be established. No live Stripe or end-to-end provider settlement behavior is claimed.

## Final Assessment

The application changes and Flutter behavior are covered by passing Release build, focused backend unit tests, Flutter regressions, full Flutter suite, and static analysis. The backend full suite retains one unrelated existing fixture failure. SQL Server integration evidence is **NOT VERIFIED**; therefore the overall remediation is **PARTIALLY VERIFIED**, pending execution of the isolated SQL regression test. No actual Stripe payment was initiated, and Order 3370 remains untouched.
