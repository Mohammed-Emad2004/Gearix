# Refund Workflow Regression Test Report

## Scope and safety

Executed SQL Server integration tests using the isolated database `GearixLifecycleTest_4dc6eb5240754135ab9a331e08eb6668`. The shared `GearixCheckoutIntegrationTest` database was inspected read-only for historical baselines. No API or background worker was started. Workflow tests use an in-process fake provider. No Stripe request, real refund, or email was sent.

The shared database baseline and post-test checks matched for Orders 4375, 4376, and 4377, including status, payment status, active payment-plan ID, and reservation timestamp. Their four associated attempts and four transactions remained present. The seven historical webhook events in `NeedsReview` remained unchanged.

## Previous mismatch and root cause

The failing assertion was at the end of `FundedRefundResolutionAsync`. It expected inventory to remain reduced after both refund transactions had succeeded and `CancelPaymentPlanAsync` had been called twice to finalize the refunded order.

That expectation conflicted with the lifecycle under test. Inventory remains reserved while a refund is failed, unknown, pending, or partially complete. Once verified refunds cover the captured amount, the authorized plan-finalization path cancels the order and restores the reservation in the same SQL transaction. The first finalization raises stock to its original quantity. The second is idempotent and does not raise it again.

No duplicate restoration defect was found. The regression assertion was incorrect for the verified full-refund disposition. The assertion now verifies the original stock quantity after full refund and repeated finalization. Earlier assertions continue to verify the reservation is held during unknown, failed, and partial-refund states.

## Source changes

- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs` — corrected the final inventory assertion in the funded SNPL refund workflow to expect the original quantity after verified full refund disposition and duplicate finalization.

The refund repository, provider reconciliation, order finalization, and inventory restoration implementation did not require changes for this failure.

## Test database records

Tests ran with the repository's generated, run-scoped test user identity in the private SQL database. The workflow test creates synthetic orders, plans, installments, fake provider attempts and transaction evidence, refund requests, transitions, and a test approver. Each test's `finally` cleanup targets its specific order ID, installment and plan relationships, and run-scoped user identity. Test data is synthetic and is not associated with Stripe.

The isolated database already contained one order before this run, so it was not empty. Post-run counts are one order (ID 17), one plan, one attempt, zero payment transactions, and zero refund requests. That retained fixture was left intact. No broad delete or database reset was performed. Test fixture queries filter orders and payment attempts by the run-owned user prefix. Product stock is restored to the captured fixture baseline by the test cleanup.

## Scenarios and results

- Funded SNPL expiration preserves the active captured charge and retains inventory pending disposition.
- A previous `Defaulted` plan can enter refund resolution only with the expected terminal marker and consistent payment evidence. An unresolved default marker is rejected.
- Unknown refund outcome reserves capacity and keeps inventory reserved.
- Verified failed refund updates the request without recording a successful refund transaction or releasing inventory.
- Concurrent repeated refund reservation with the same idempotency identity produces one request.
- Partial refund updates payment status to `PartiallyRefunded` and retains inventory.
- Full refund updates payment status to `Refunded`. Duplicate provider-state application does not duplicate the ledger transaction.
- Final plan cancellation after full refund restores inventory once, including duplicate finalization.

These provider outcomes were supplied by deterministic fake evidence in SQL integration tests. No actual Stripe TEST-mode or live-mode refund was performed.

## Commands and results

Backend Release build:

```powershell
dotnet build Shopify-Backend-API/Shopify.sln -c Release --artifacts-path "$env:TEMP\gearix-lifecycle-verification" --nologo
```

Result: succeeded with 0 errors and 5 existing nullable-reference warnings in Domain entity navigation properties.

Focused refund workflow:

```powershell
dotnet vstest "$dir\bin\Shopify.Auth.Tests\release\Shopify.Auth.Tests.dll" --TestCaseFilter:"FullyQualifiedName~FundedSnplExpiryHoldsInventoryUntilRefundResolution|FullyQualifiedName~HistoricalDefaultWithVerifiedPartialCaptureCanResolveRefundWithoutRestocking"
```

Result: 2 passed, 0 failed, 0 skipped.

Full multi-payment SQL workflow suite, using the same isolated database connection:

```powershell
dotnet vstest "$dir\bin\Shopify.Auth.Tests\release\Shopify.Auth.Tests.dll" --TestCaseFilter:"FullyQualifiedName~SqlServerMultiPaymentWorkflowTests"
```

Result: 9 passed, 0 failed, 0 skipped.

Related unit coverage:

```powershell
dotnet vstest "$dir\bin\Shopify.Auth.Tests\release\Shopify.Auth.Tests.dll" --TestCaseFilter:"FullyQualifiedName~PaymentPlanSettlementTests|FullyQualifiedName~PaymentScheduleCalculatorTests|FullyQualifiedName~Refund"
```

Result: 58 passed, 0 failed, 18 skipped, 76 total. Skipped tests require shared SQL test configuration or other unavailable integration prerequisites.

`git diff --check` passed.

## Remaining limitations

- No real Stripe refund or Stripe TEST-mode transaction was exercised.
- No API or hosted worker was started.
- No full backend test suite was run.
- The isolated database contained an existing fixture order before this test run. It was left intact. The test-created run-scoped refund rows were cleaned up by the tests.
