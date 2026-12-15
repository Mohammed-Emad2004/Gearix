# Phase 1C Runtime Deployment Verification Report

**Date:** 14 December 2026 (UTC)  
**Scope:** Local Release deployment and read-only runtime observation  
**Overall result:** **PARTIALLY COMPLETE**

## A. Deployment

**PASS —** The local Backend was restarted once under the explicit authorization for this task. Before restart, PID `22616` was the Gearix Debug API executable, launched by `dotnet run`, with its sole listener on `127.0.0.1:5221`. Its working directory was `C:\Users\yamim\Gearix\Shopify-Backend-API\Shopify.Api`; the effective environment was `Development` and the configured URL was `http://127.0.0.1:5221`.

**PASS —** The selected artifact was `Shopify-Backend-API/Shopify.Api/bin/Phase1C/Release/net9.0/Shopify.Api.exe`. Its pre-deployment SHA-256 was `454412D6210A1C2B972739892D9FF7569CDC752B51FD93137F02E3D2709D7BFC`. The deployed process is PID `20196`, running from that Release path, with the original working directory and environment preserved. Its loaded Shopify assemblies resolve from the Phase1C Release output. It listened on `127.0.0.1:5221`; startup logged `Application started` and `Hosting environment: Development` at 07:40:45 UTC.

**PASS —** The Release artifact’s configuration/dependency files were present and its appsettings matched the project’s appsettings. The effective environment was carried forward from the original process rather than reconstructed from guessed values. No credentials or connection strings are included here.

**PASS —** `GET http://127.0.0.1:5221/swagger/index.html` returned HTTP 200. No separate health route is mapped in `Shopify.Api/Program.cs`; Swagger was used as the non-mutating startup probe. The Swagger document reports API version `1.0`, which is not a unique build identifier; the process executable path and loaded assembly paths provide the Release-build evidence.

## B. ngrok Continuity

**PASS —** ngrok remained PID `21748` throughout the operation. Its management endpoint reported the existing public URL `https://compactly-headlamp-laboring.ngrok-free.dev` forwarding to `http://localhost:5221`; a GET of the public Swagger page returned HTTP 200 after deployment. The API restart did not require an ngrok restart, URL change, or configuration change. No ngrok configuration was edited.

The tunnel’s current process, URL, and upstream were independently checked. This report does not claim a cryptographic comparison against a historical configuration-file hash; none was recorded in the deployment evidence file.

## C. API Verification

| Read-only request | Result | Meaning |
|---|---:|---|
| `GET /swagger/index.html` on local API | 200 | API host and Swagger are reachable |
| `GET /api/orders` without credentials | 401 | Authentication remains required |
| `GET /api/orders/3` without credentials | 401 | Owner-scoped order endpoint remains protected |
| `GET /api/orders/3/payments` without credentials | 401 | Payment history remains protected |
| Public tunnel `GET /swagger/index.html` | 200 | Existing tunnel still reaches the API |

**PARTIALLY VERIFIED —** An existing authenticated Flutter session successfully loaded My Orders and Order Details, demonstrating that the application can read its existing customer-owned order data. An authenticated payment-history HTTP response was not captured. The anonymous response cannot establish settlement field values.

The endpoint implementation is `GET /api/orders/{orderId}/payments` in `Shopify.Api/Controllers/PaymentsController.cs`; it delegates through `PaymentService.GetHistoryAsync` to `PaymentRepository.GetHistoryAsync`. The settlement contract is represented by `PaymentHistoryResponse.Settlement` and `SettlementDecision`. Runtime values for `settlementStatus`, `verificationSource`, `providerPaymentVerified`, `successWebhookProcessed`, `canInitiatePayment`, `canFulfill`, and `requiresReview` are **NOT VERIFIED** in this observation.

## D. Flutter Verification

**PASS —** Existing Flutter web process PID `22184` remained on `[::1]:5300`. Chrome displayed the existing Gearix application at `localhost:5300`. Using the already-authenticated session, My Orders displayed three orders (one active, zero delivered), and Order Details opened for order `#3`. The UI displayed order `#3` as `Confirmed` / `Paid`, with its existing product and total.

**NOT VERIFIED —** The return-screen settlement polling path was not opened, because that could require a session-correlated return flow and was not necessary for the read-only order inspection. Consequently, the runtime was not shown rendering “payment received / fulfillment pending” for a delayed webhook, nor the unresolved-attempt state. The source client reads `settlement` in `lib/data/repositories/checkout_repository.dart`, but source inspection alone does not prove the running browser exercised that code path.

No order creation, payment attempt, payment, retry, cancellation, or Stripe navigation was initiated.

## E. Shadow Observation and Performance

The Release process’s sanitized log collector recorded these comparison events:

| UTC timestamp | Path | Order | Recorded classification |
|---|---|---:|---|
| 2026-12-14 08:08:41.899 | Summary | 3 | Agreement |
| 2026-12-14 08:10:10.349 | Summary | 1 | UnprovenAttemptOutcome |
| 2026-12-14 08:10:10.350 | Summary | 2 | UnprovenAttemptOutcome |
| 2026-12-14 08:10:10.351 | Summary | 3 | Agreement |

This is **four observed Summary comparisons**: two agreements and two conservative review classifications for the expired attempts. No History or Settlement comparison was observed. These sanitized records retain only path, order ID, and reason; they do not retain the full amounts, currency, evidence-class list, trace ID, or diagnostic duration.

**NOT MEASURED —** The deployed shadow implementation in `Shopify.Infrastructure/Services/PaymentBalanceShadow.cs` has a two-second cancellation budget for its snapshot query but emits no elapsed-time metric. The process collector deliberately retained no raw log payload. There is no valid pre-deployment latency baseline or per-path timing sample here, so min/average/P50/P95/max overhead and before/after latency cannot be reported. Database query time and calculator duration were not instrumented. No performance improvement or regression is claimed.

The collector did not preserve every warning/skip diagnostic. Therefore absence of a captured `SnapshotChanged`, `SnapshotUnavailable`, `RequiresReview`, or `CalculatorFailure` line is not proof that the category could never occur. The two `UnprovenAttemptOutcome` entries are directly observed; other diagnostic counts remain **NOT AVAILABLE**.

## F. Database Integrity

Every SQL command in this phase was SELECT-only and connected with Windows Integrated Authentication to the explicitly named local database. SQL returned:

- Server: `AmirMohamed`
- Database: `GearixCheckoutIntegrationTest`
- State: `ONLINE`
- Final snapshot time: `2026-12-14 08:17:30.7565006 UTC`

| Table | Pre-observation baseline (07:38:16 UTC) | Final SELECT snapshot |
|---|---:|---:|
| Orders | 3 | 3 |
| OrderItems | 3 | 3 |
| PaymentAttempts | 3 | 3 |
| PaymentTransactions | 1 | 1 |
| PaymentWebhookEvents | 6 | 6 |
| Products | 50 | 50 |

The observed order/payment state and ledger were unchanged:

- Order 1: Expired / Unpaid; its attempt remains Expired.
- Order 2: Expired / Unpaid; its attempt remains Expired.
- Order 3: Confirmed / Paid; its attempt remains Succeeded.
- One existing successful Charge transaction remains associated with order 3: `25000` minor units, `EGP`.
- Webhook event counts remain 4 Processed and 2 NeedsReview.
- Product 38 stock remains 29; total stock remains 880.

**PASS —** The final snapshot matched the pre-observation counts and selected financial/inventory values. The pre-deployment report also records that a database content fingerprint matched immediately after deployment. A full-table fingerprint was not recomputed after the UI observation, so this is a comparison of the listed counts and relevant records, not a claim of byte-for-byte equality across every database row.

No database writes, migrations, Stripe API calls, webhook injections, or financial operations were executed. The only observed financial/inventory records are the pre-existing test records.

## G. Automated Verification

| Command | Result |
|---|---|
| `dotnet build Shopify.Api/Shopify.Api.csproj --configuration Release --no-restore` | **PASS**, 0 warnings, 0 errors |
| `dotnet test Shopify.Auth.Tests/Shopify.Auth.Tests.csproj --configuration Release --no-restore` (filtered to the three named classes below) | **PASS**, 57 passed, 0 failed, 0 skipped |
| `flutter test --no-pub --timeout 30s test/checkout_repository_test.dart` | **PASS**, 21 passed |
| `flutter test --no-pub --timeout 30s test/hosted_checkout_widget_test.dart` | **PASS**, 8 passed |
| `flutter test --no-pub --timeout 30s test/stripe_return_test.dart` | **PASS**, 7 passed |
| `git diff --check` | **PASS**, with an existing LF-to-CRLF advisory for `test/hosted_checkout_widget_test.dart` |

An initial combined Flutter invocation stalled during loading and was interrupted; the same three files passed individually as shown above. No SQL Server integration/concurrency test suite was run during runtime observation: those suites use fixture writes/cleanup, which conflicts with the requirement to keep this deployment verification read-only. The Phase 1C implementation report contains the earlier isolated SQL test evidence; it is not represented as a new post-deployment concurrency run. Full Flutter regression and Flutter analysis were not rerun as part of this runtime task.

The backend test filter was:

```powershell
dotnet test Shopify.Auth.Tests/Shopify.Auth.Tests.csproj --configuration Release --no-restore --filter "FullyQualifiedName~OrderPaymentBalanceCalculatorTests|FullyQualifiedName~PaymentStateMachineTests|FullyQualifiedName~StripePaymentReferenceTests" --logger "console;verbosity=minimal"
```

## H. Final Status

| Requirement | Status | Evidence / limitation |
|---|---|---|
| Phase 1C Release is running successfully | **PASS** | PID 20196, Release executable path, listener, startup logs, Swagger 200 |
| Existing Backend functionality and auth boundary | **PARTIAL** | Anonymous protected routes return 401; existing authenticated Flutter order views succeed; authenticated settlement JSON not captured |
| Flutter My Orders and Order Details | **PASS** | Existing Chrome session visibly loaded 3 orders and order #3 details |
| Flutter consumes new settlement contract at runtime | **NOT VERIFIED** | Settlement return flow/API response not exercised in this read-only visit |
| SQL financial and inventory integrity | **PASS** | Final SELECT snapshot matched relevant baseline counts, states, ledger, and stock |
| ngrok remains unchanged and operational | **PASS** | Same PID, URL/upstream; public Swagger 200; no ngrok changes made |
| Shadow Summary observation | **PASS, LIMITED** | Four sanitized events; only Summary path observed |
| Shadow performance overhead | **NOT VERIFIED** | No timing instrumentation or valid baseline/sample set |
| Post-deployment SQL concurrency verification | **NOT RUN** | Fixture-writing tests excluded to keep this phase read-only |
| No real payment or Stripe action | **PASS** | No Stripe API calls or payment flows were made |

**Final decision: PARTIALLY COMPLETE.** The approved Release build is running, ngrok stayed intact, real order summary shadow diagnostics were observed, and the listed database evidence remained unchanged. Authenticated settlement response values, Flutter’s delayed-webhook settlement display, History/Settlement shadow paths, performance metrics, and new post-deployment SQL concurrency evidence remain unverified.

## I. Files and Workspace Preservation

No application source or configuration files were changed by this runtime verification. This report is the only deliverable created/updated for the task. Existing Phase 1A/1B/1C modifications and reports remain in the Git workspace; they were preserved. No commit or push was performed.

## J. Recommended Next Steps

1. Add or use an approved, non-sensitive way to capture authenticated payment-history response fields without exposing the JWT.
2. If the application has an existing safe payment-history screen, inspect it with the already-authenticated session; otherwise exercise the return screen only with a safely correlated existing test session and explicit authorization.
3. Add timing instrumentation in a separately approved change before attempting shadow overhead measurement; current logs do not contain timings.
4. Run SQL Server integration/concurrency suites only in a verified disposable database or under a separately authorized fixture-writing test phase.
5. Keep Phase 1B Shadow Mode non-authoritative. Do not proceed to Phase 1D or payment testing based on this observation.
