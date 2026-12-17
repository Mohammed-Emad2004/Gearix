# Gearix Split Payment Final Verification

**Audit date:** 2026-12-16
**Scope:** Read-only review of the full-payment guard, SQL test isolation, local configuration, Flutter routing, and backward compatibility.

## 1. Executive Verdict

**BLOCKED — MULTIPLE ISSUES**

The current source contains the intended full-payment guard, and the focused backend and Flutter tests executed in this audit passed. The SQL Server regression test was not run because its fixture is hard-wired to GearixCheckoutIntegrationTest, a shared database with historical checkout evidence. The running API is an older Debug process that started before the relevant source and User Secrets updates. Flutter also accepts a missing canPay field as eligible, which is weaker than fail-closed validation for a malformed plan response.

No checkout, payment, refund, webhook, reconciliation, database query, or service restart was performed during this audit. The report does not establish readiness for a controlled Stripe experiment.

## 2. SQL Server Full-Payment Guard

Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs:15-29 starts a Serializable transaction, locks the order row with UPDLOCK, HOLDLOCK, reloads the order, then rejects a non-null ActivePaymentPlanId or any PaymentMode other than null or the canonical Single value. The guard runs before the idempotency lookup and before attempt insertion. PaymentService.CreateFullPaymentAttemptAsync calls this repository operation before its first gateway call at Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs:17-45.

PaymentsController maps PaymentServiceException.StatusCode to the HTTP problem response and adds its safe error code at Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs:55-70. The expected rejection is HTTP 409 with payment_plan_installment_required.

| Order condition | Source behavior | SQL Server evidence |
|---|---|---|
| PaymentMode = NULL, no active plan | **PASS** — eligible subject to other normal payment checks | **NOT VERIFIED** in SQL during this audit |
| PaymentMode = Single, no active plan | **PASS** — eligible subject to other normal payment checks | **NOT VERIFIED**; the current SQL guard test covers legacy null mode, not this explicit value |
| PaymentMode = Split | **PASS** — conflict, payment_plan_installment_required | **NOT VERIFIED** in SQL during this audit |
| PaymentMode = Snpl | **PASS** — conflict, payment_plan_installment_required | **NOT VERIFIED** in SQL during this audit |
| ActivePaymentPlanId != NULL, including inconsistent mode metadata | **PASS** — conflict, payment_plan_installment_required | **NOT VERIFIED** in SQL during this audit |

The existing SQL test FullPaymentIsAllowedForLegacySingleAndRejectedForPlanOrders at Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs:53-112 covers null-mode acceptance, Split/Snpl rejection, and a plan-pointer rejection with deliberately inconsistent metadata. It asserts attempt rows are absent after rejected calls. The idempotency lookup is intentionally after the plan guard, so a plan order cannot obtain a replayed full-payment result. For eligible Single or legacy-null orders, existing idempotency behavior remains in place.

**Evidence level:** source and HTTP mapping inspected; Release unit suite exercised; SQL execution blocked by isolation policy. The guard is not SQL-integration-verified.

## 3. Database Isolation

Shopify-Backend-API/Shopify.Auth.Tests/SqlTestDatabase.cs:11-54 hard-codes the only permitted database name as GearixCheckoutIntegrationTest. The connection validator restricts the server to a local machine, requires integrated security, and rejects SQL credentials and attached databases. OpenAsync checks the database identity and a baseline migration. The test fixture uses a process-unique RunPrefix and the guard test's cleanup targets its created order and related rows (SqlServerPaymentFoundationTests.cs:57-110, 191-229). The test uses actual SQL Server through EF Core UseSqlServer, not EF InMemory.

These controls do not make the database disposable. The named database has historical checkout evidence, including Order 3370, and was previously used during actual checkout debugging. Cleanup is scoped for this test, but the test can still write into that shared database, and the integration-test collection does not coordinate with the running API. Therefore the targeted SQL test could create and clean its own fixtures, but safe isolation from shared historical data and concurrent API activity is not established. GEARIX_CHECKOUT_TEST_CONNECTION was absent in the current shell. No database connection was opened and no test fixture was created or deleted.

**SQL test status: BLOCKED — NOT RUN.** Do not point this test at GearixCheckoutIntegrationTest for this audit. A safe plan is to provision a separately approved disposable local database named GearixSplitPaymentVerificationTest, then update or separately authorize the test safety allowlist so it explicitly accepts only that database. This audit did not create it, change the guard, or set the connection variable.

**Order 3370:** untouched during this audit. It was not queried or modified.

## 4. Runtime MultiPayment Configuration

The API project is Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj, target net9.0, with UserSecretsId 24c7709e-d506-48b8-9bdc-6586b8a9db91 (lines 3-8). Program.cs uses the standard ASP.NET Core builder configuration, binds MultiPayment and Payments at lines 222-235, and explicitly loads Payments:SchemaReady at lines 227-230. launchSettings.json profiles specify ASPNETCORE_ENVIRONMENT=Development, but the current shell has no ASPNETCORE_ENVIRONMENT value and the running process environment was not independently inspected.

The current User Secrets file has the following safe, non-secret values/presence:

| Setting | Persisted value |
|---|---|
| Payments:Enabled | true |
| Payments:SchemaReady | true |
| Payments:Provider | Stripe |
| MultiPayment:Enabled | true |
| MultiPayment:SplitEnabled | true |
| MultiPayment:BankDirectoryEnabled | true |
| MultiPayment:SnplEnabled | absent, therefore default-disabled |
| Stripe secret key | Present; prefix classified as sk_test_ without displaying the key |
| Stripe expected account ID | Present; no Stripe request made to verify provider-side identity |

The User Secrets file last changed at 2026-12-16 20:28:06 +02:00. appsettings.json has Payments:Enabled=false and Payments:SchemaReady=false. Standard Development configuration loads User Secrets after appsettings, while environment variables and command-line configuration can override them. No value from the running process was used to assert which configuration won.

The API process is PID 26948, executable Shopify-Backend-API/Shopify.Api/bin/Debug/net9.0/Shopify.Api.exe, started 2026-12-16 19:30:14 +02:00. Its Debug DLL timestamp is 14:15:18 +02:00, before the current PaymentRepository.cs (20:18:38), OrderCheckoutService.cs (20:27:56), and the User Secrets update. A Release API DLL exists with timestamp 20:28:31, but the running process is the older Debug executable.

**PERSISTED CONFIGURATION: PASS** for the listed User Secrets values.
**RUNTIME CONFIGURATION: NOT VERIFIED — CONTROLLED REBUILD AND API RESTART REQUIRED.**
**RUNNING API BUILD: OUTDATED relative to the reviewed source.**

## 5. Flutter Fail-Closed Routing

lib/data/repositories/checkout_repository.dart:299-363 branches on the server-returned order.paymentMode. Split/Snpl responses fetch the server-side plan, validate order ID, mode, currency, total, first unpaid installment, and installment sum, then call the installment endpoint. Missing or invalid plan data throws before the full-payment branch. The full-payment endpoint is reachable only for server null or Single mode when the client request also did not request a plan. The server plan lookup at Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:21-28 scopes the plan to the order, owner, and active plan pointer.

| Case | Source review | Existing test evidence |
|---|---|---|
| Single | **PASS** — calls existing full-payment endpoint | **PARTIALLY VERIFIED** by repository/hosted-checkout tests; no live API call |
| Legacy Single (paymentMode = null, no plan request) | **PASS** — full-payment compatibility path | **PARTIALLY VERIFIED** by existing unit coverage; SQL guard not run |
| Split | **PASS** — retrieves plan and calls first installment endpoint after validation | **PASS** for server-mode routing in multi_payment_checkout_test.dart; mocked API only |
| Missing Split plan | **PASS** — throws before full-payment fallback | **PASS** — missing server plan never falls back to full payment |
| Inconsistent plan | **PARTIAL** — rejects wrong order ID, mode, currency, total, installment sum, missing/duplicate first installment, and canPay == false; API query supplies the active plan. Client does not have ActivePaymentPlanId in the order response to independently compare the plan ID. Also, canPay == null is accepted at line 320, so a malformed response missing this field is not fully fail-closed. | **NOT VERIFIED** for individual malformed-field permutations |
| SNPL | **PASS** — routes through server plan and installment endpoint; no full-payment fallback for server Snpl | **PARTIALLY VERIFIED** by mocked server-mode routing; full SNPL workflow is outside these tests |

Focused Flutter tests that actually ran used mocked HTTP clients and test-local storage. Results were **35 passed, 0 failed, 0 skipped** across checkout_repository_test.dart, multi_payment_checkout_test.dart, split_checkout_draft_widget_test.dart, and hosted_checkout_widget_test.dart. No live API or browser navigation was exercised.

The implementation does not silently fall back to full-order payment for an order response marked Split or Snpl. The nullable canPay acceptance is a remaining client contract-validation weakness. The current backend response emits a non-nullable boolean, so the weakness concerns malformed or incompatible API responses rather than the normal current response.

## 6. Backward Compatibility

Canonical PaymentMode = "Single" and legacy null mode with no active plan pass the source guard. Full-payment idempotency replay is still processed for those modes. An active plan pointer always blocks full payment, even if mode metadata is missing or inconsistent. The guard compares the mode ordinally to the canonical "Single" value, so noncanonical values such as lowercase single fail closed. Existing persisted values should be confirmed to use canonical names before runtime testing; this audit did not inspect database rows.

The focused Flutter tests cover existing hosted Checkout URL validation and Single/legacy route behavior with mocked responses. No actual Checkout Session was created or opened.

## 7. Existing Backend Test Failure

The reported failure is InventoryReservationPolicyTests.ProtectedOrdersAreFilteredBeforeBatchLimit at Shopify-Backend-API/Shopify.Auth.Tests/InventoryReservationPolicyTests.cs:97-120. Its InMemory fixture adds 100 attempts, each with a newly constructed Order whose integer key remains the default zero, at lines 101-105. This produces duplicate tracked Order keys when EF Core saves the graph, matching the previously reported duplicate-key failure mechanism.

The current test file exactly matches HEAD (FailureTestMatchesHead=True), so the failing fixture was not introduced by the current Split remediation changes. No baseline test run predating those changes was available, so the report does not claim when the failure first appeared. This fixture issue weakens confidence in a green full backend suite; it does not invalidate the passing focused unit results. The test was not modified or rerun during this audit.

## 8. Remaining Blockers

1. SQL Server guard regression is not verified because the only configured test database is shared and historical. Use a separately approved disposable database with an explicitly authorized test guard before running SQL tests.
2. Running API is an older Debug build and predates current source and persisted configuration. Runtime configuration and actual server behavior are not verified.
3. Flutter accepts a null/missing canPay field as eligible and lacks an independent client comparison against the order's active plan ID. Current backend plan lookup provides ownership and active-plan scoping, but malformed-response behavior is incompletely fail-closed and the corresponding negative cases lack tests.
4. Full backend suite retains the reported InMemory duplicate-key test failure. Focused checkout unit tests passed; the full suite was not rerun.
5. No real API-to-Flutter redirect or Stripe Test Mode Checkout Session was exercised. Provider-side account identity was not independently verified.

## 9. Exact Next Actions

1. Prepare and approve a dedicated disposable local SQL Server database named GearixSplitPaymentVerificationTest. Separately authorize the minimal test-fixture allowlist change needed for this exact database. Do not use the historical GearixCheckoutIntegrationTest for this SQL test.
2. Verify the dedicated database server and name read-only, then run FullPaymentIsAllowedForLegacySingleAndRejectedForPlanOrders against that database. Confirm fixture cleanup and that the database contains no unrelated records.
3. Make the minimal Flutter contract hardening so missing canPay fails closed, and add focused negative tests for malformed plan fields, including the plan identity contract. Re-run the targeted Flutter tests.
4. Rebuild and perform a controlled restart of the local API so it runs the current source and loads Development User Secrets. Verify the process path, start time, environment, and safe configuration values after restart. No restart was performed in this audit.
5. Before a fresh Split experiment, use a newly created test order and confirm the server response mode and plan/first-leg amount. Only then perform the separately authorized Stripe Test Mode Checkout URL experiment. Do not use or reconcile Order 3370.

## 10. Final Safety Statement

- No application source, Flutter source, configuration file, or User Secrets was modified.
- No database was connected to; no database records were modified.
- No Stripe operation, payment, refund, webhook, or reconciliation was initiated.
- No service was stopped or restarted.
- Order 3370 was not queried or modified.
- The existing working tree was preserved. This requested verification report is the only file created by this audit.

The repository git diff --check completed successfully. The new untracked report was also checked for trailing whitespace.
Commands executed:

```powershell
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~OrderCheckoutServiceTests" --logger "console;verbosity=normal"
```

Result: 12 passed, 0 failed, 0 skipped.

```powershell
flutter test --no-pub test/checkout_repository_test.dart test/multi_payment_checkout_test.dart test/split_checkout_draft_widget_test.dart test/hosted_checkout_widget_test.dart
```

Result: 35 passed, 0 failed, 0 skipped.

```powershell
git diff --check
```

Result: passed. Git printed line-ending conversion warnings for pre-existing modified files.

## Follow-up — Flutter canPay Hardening

**Date:** 2026-12-17

The follow-up change now requires the first installment's canPay value to be exactly true. Missing, null, and false values all stop checkout before any installment or full-payment endpoint is invoked. Regression tests cover each of those three response shapes and assert both payment-call counters remain zero.

The active PaymentPlan identity is enforced by the backend lookup and payment-attempt path. The lookup is scoped to the requested order, authenticated owner, and Orders.ActivePaymentPlanId. Attempt creation reloads the order, verifies its active plan belongs to that order and owner, and verifies the installment belongs to that plan and order. The order summary does not expose ActivePaymentPlanId, so Flutter cannot independently compare the plan response to that pointer. Routing therefore relies on the authenticated, order-scoped backend contract.

Focused Flutter tests after this correction passed **38/38**. flutter analyze --no-pub passed with no issues. Full API runtime routing and Stripe Test Mode behavior remain unverified, and no API or Stripe operation was made.
