# Phase 1B runtime shadow observation

## 1. Executive summary

**PARTIALLY COMPLETE** — 2026-12-14 UTC. Development API replaced once. 4 real order summary comparisons, no monetary differences. Two historical expirations lack the required proof marker. All eleven table checks matched. Legacy calculations remain authoritative. 78 tests passed, 36 skipped, no failures. History observed separately through a read-only SQL test. Settlement and isolated calculator overhead remain unobserved.

## 2. Deployment verification

Workspace HEAD 23385c824980c5a765c3c01e423861eea4933a50 with existing uncommitted Phase 1A and 1B work. SDK 9.0.124. From Shopify-Backend-API, `dotnet build Shopify.sln -c Release --no-restore -v:q` succeeded in 5.42 s, zero warnings and errors.

| Artifact under Shopify.Api/bin | SHA-256 |
|---|---|
| Debug/net9.0/Shopify.Api.dll | D92280AD9812A6CF47E6A37FD64F02C1535490E5189AE4FF0A0B32ED6D3209D2 |
| Release/net9.0/Shopify.Api.dll | 64A7A7C08E54D6A9F2B41DF625F36C8056C971100F326D9F2474981280BF1553 |
| Release/net9.0/Shopify.Application.dll | 03D79803E335EB7B41594F3BC75766C6164A3B079DFBB9CCAF1A945351DEDA9A |
| Release/net9.0/Shopify.Infrastructure.dll | 6254073F4FCD034955D4DBC8E0EC5583FC321E8C728DC1D1788EF048501AC044 |

## 3. Backend process before and after

At 00:01:28Z the loopback listener on 5221 was Shopify.Api/bin/Debug/net9.0/Shopify.Api.exe PID 21768 (started 2026-12-13 23:18:01Z), parent dotnet 8392 run --project … --no-launch-profile. Swagger 1.0 returned 200, 21 paths. No listener on 5300. ngrok.exe 3.39.11.0 PID 7596, parent 21520, http 5221, local management 127.0.0.1:4040. SQL baseline 00:03:38Z. Tunnel public Swagger 200 via curl after initial client timeout.

**VERIFIED.** One local backend replacement. The old process belonged to dotnet run; the only established socket at the stop check was ngrok's upstream connection. Stopped only the verified API PID. Started Release host 23008 at 00:06:29.081Z, Development, same API working directory and http://127.0.0.1:5221. The first port probe was premature. Startup logs at 00:06:31Z, subsequent listener PID, loaded API/Application/Infrastructure/Domain modules from Release, Swagger 200 (Shopify.Api 1.0, 21 paths) and GET /api/Product 200 (50 products) confirm readiness. No second restart. Swagger version alone cannot identify this change.

Development configuration checked through Shopify.Api/Program.cs:38–65, 214–257, appsettings and selected User Secrets flags. Integrated local default instance, payment schema ready, payments enabled with Stripe test prefix. No credential values collected in this report. No relevant inherited connection or environment overrides found. The original Swagger route indicates Development; the original process's full private environment was not extracted.

Logging supervisor pwsh PID 23464 runs the API hidden. Process-only console JSON, scopes, request diagnostics and EF command information allow correlation. Sanitized subset at `%TEMP%/gearix-shadow-1214-0001.jsonl`. No raw SQL, bodies, headers, provider IDs or customer fields retained by this observer. Reader timestamps are approximate UTC receipt times. The observer filters unrelated console output and discards stderr. It continues draining the API pipes while the API runs; after 30 minutes the filter narrows to shadow and error diagnostics. No automatic rotation. Keep the parent running with the API. This temporary local logging setup is unsuitable as a permanent logging policy.

## 4. ngrok continuity

**VERIFIED** at checkpoints. Original ngrok PID 7596 started 2026-12-13 23:17:26Z. Tunnel ID prefix 0493eeaa, same HTTPS origin (withheld), http://localhost:5221 upstream, local inspection true. No tunnel command or settings changed. Packaged ngrok.yml hash matched at final check. Only public anonymous Swagger checked; no authenticated traffic sent through ngrok by this audit. First preflight HttpClient check failed within its 12 s budget. curl subsequently returned 200 in 2.022 s before replacement and 200 in 1.648 s after, with the expected Swagger document. This demonstrates endpoint recovery and agent continuity, not uninterrupted upstream availability during the API replacement. Inspection remains a privacy consideration for any future sensitive traffic.

## 5. Actual observation period

**VERIFIED.** 14 December 2026, UTC. API start 00:06:29Z. Authenticated observations from 00:08:43.2611918Z to 00:08:45.0513034Z. Observer cutoff 2026-12-14T00:10:41.5564489Z. User confirmed Account → My Orders → order 3 details. Authenticated requests originate from normal use. Anonymous checks are excluded. Each trace is a request, each output row is one comparison, and repeated orders are not additional purchases.

| UTC receipt | Request trace | GET path | HTTP | Server ms | EF read commands ms in order | Shadow SQL ms | Orders evaluated |
|---|---|---|---:|---:|---|---:|---|
| 00:08:43.2611918Z | 9efc747890f0d444658fd44139eb087c | /api/orders | 200 | 769.7162 | 3, 18, 27 | 27 | 3 |
| 00:08:45.0513034Z | 282ab69b54f0ccd04df6f2e80fab0441 | /api/orders | 200 | 59.2471 | 1, 1, 6 | 6 | 1, 2, 3 |

## 6. Diagnostic events

**VERIFIED for captured records only.** Summary comparisons 4, Agreement 2, UnprovenAttemptOutcome 2, RequiresReview 2 (overlaps unproven). FinancialDifference 0 by numeric deltas. LegacyDifference 0, ForeignCurrency 0, DuplicateEvidence (RepeatedEvidence) 0. SnapshotChanged 0, SnapshotUnavailable 0, CalculatorFailure proxy CalculationUnavailable 0. DiagnosticFailure has no reliable counter. Collector parse errors 0, observed Error/Critical markers 0. No runtime History or Settlement comparison captured.

| UTC observer time | Trace prefix | Path | Order | Currency | Paid old/new/Δ | Remaining old/new/Δ | Class | Reason | Review |
|---|---|---|---:|---|---|---|---|---|---|
| 00:08:43.2210329Z | 9efc747890 | Summary | 3 | EGP | 25000/25000/0 | 0/0/0 | Eligible | Agreement | false |
| 00:08:45.0231087Z | 282ab69b54 | Summary | 1 | EGP | 0/0/0 | 25000/25000/0 | Quarantined | UnprovenAttemptOutcome | true |
| 00:08:45.0390332Z | 282ab69b54 | Summary | 2 | EGP | 0/0/0 | 25000/25000/0 | Quarantined | UnprovenAttemptOutcome | true |
| 00:08:45.0437605Z | 282ab69b54 | Summary | 3 | EGP | 25000/25000/0 | 0/0/0 | Eligible | Agreement | false |

## 7. Old vs new

**VERIFIED.** All amounts above are EGP minor units. Orders 1 and 2 each show 0 paid and 25000 outstanding. Unpaid balance on an expired order does not grant collection permission. Both old and proposed eligibility were false. Shadow allocation and availability were unknown, fulfillment false. Order 3 showed 25000 paid, zero outstanding, allocated and available, both eligibility flags false and proposed fulfillment true. No shadow value was used to make a fulfillment decision.

The two historical Expired rows have reconciliation timestamps, no next check and a session reference, but neither has the VerifiedUnpaidExpiry category required by Shopify.Infrastructure/Services/PaymentBalanceShadow.cs:36–44 and InventoryReservationPolicy.VerifiedExpiry. Shopify.Application/Services/OrderPaymentBalanceCalculator.cs:158–192 therefore quarantines the outcome. This is an evidence gap, not evidence of a second payment or incorrect stock. The read-only SQL history survey separately returned Agreement on 3 and UnprovenAttemptOutcome on 1 and 2 with both deltas zero on every row. No foreign, duplicate or refund scenario was introduced.

## 8. Snapshot consistency

**PARTIALLY VERIFIED.** Shopify.Infrastructure/Services/PaymentBalanceShadow.cs:17–74 reads a single AsNoTracking projection with a two-second cancellation budget. Checks include owner, order RowVersion and, for history, successful transaction tuples. Compare checks observed legacy totals when supplied (76–98). That does not prove snapshot isolation for independently changing child rows. No skipped or failed comparisons logged. Early returns on active transaction, pre-cancellation, empty input or null logger and sink exceptions are not counted. No forced fault injection. ShadowSkipsChangedLegacySnapshot passed in isolation.

## 9. Performance

**PARTIALLY VERIFIED.** Milliseconds, nearest-rank percentiles. GET times are ASP.NET request durations, inclusive of work in the pipeline. Snapshot SQL identified by RelatedTransactionId and SafeFailureCategory in the same EF command correlated by trace. EF command timings are rounded and exclude subsequent materialization. They are a component of cost. Log receipt gaps include queueing and observer work and cannot measure the calculator.

| Measure | n | min | mean | P50 | P95 | max |
|---|---:|---:|---:|---:|---:|---:|
| Summary GET all | 2 | 59.247 | 414.482 | 59.247 | 769.716 | 769.716 |
| Summary GET after first | 1 | 59.247 | 59.247 | 59.247 | 59.247 | 59.247 |
| Shadow SQL command | 2 | 6.000 | 16.500 | 6.000 | 27.000 | 27.000 |
| Selected EF command sum per GET incl. shadow | 2 | 8.000 | 28.000 | 8.000 | 48.000 | 48.000 |
| History GET | 0 | — | — | — | — | — |
| Settlement | 0 | — | — | — | — | — |
| Debug anonymous 401 client (warmup excluded) | 5 | 0.516 | 4.962 | 1.025 | 15.427 | 15.427 |
| Release anonymous 401 client (warmup excluded) | 5 | 3.203 | 9.185 | 3.869 | 23.038 | 23.038 |

The initial 769.7162 ms sample included a 27 ms shadow command. Most elapsed time cannot be assigned to snapshot SQL. First use may include translation, JIT and serialization. The one-order and three-order reads match the page-size-one count in lib/screens/account/account_screen.dart:526 and history in lib/data/repositories/orders_repository.dart:9–43. Query strings were excluded. Anonymous controls stop before repository access. No matched authenticated Debug baseline, no isolated shadow/Calculate timer and too few samples for a production tail estimate. No quantitative incremental latency or throughput conclusion is supported.

## 10. SQL Server integrity

**VERIFIED at sampled boundaries.** Windows integrated connection to localhost, server AmirMohamed, GearixCheckoutIntegrationTest ONLINE, shared memory, NTLM. First full baseline before 00:03:38 UTC. Compared server-side SHA-256 over all columns serialized as ordered JSON including nulls by primary key, plus row counts. Rechecked immediately before replacement, after startup and following test execution and at the observation cutoff 2026-12-14T00:10:41.5564489Z. All eleven digests and counts matched at each recheck. Only aggregate digests used for comparisons. No row contents exported from those checks.

| Table | Before | After |
|---|---:|---:|
| Orders |3|3|
| OrderItems |3|3|
| Products |50|50|
| PaymentAttempts |3|3|
| PaymentTransactions |1|1|
| PaymentWebhookEvents |6|6|
| Categories |13|13|
| AspNetUsers / AspNetRoles / AspNetUserRoles |2 / 1 / 1|2 / 1 / 1|
| __EFMigrationsHistory |3|3|

Orders 1 and 2 Expired / Unpaid with Expired attempts. Order 3 Confirmed / Paid with Succeeded attempt. Each total 250.00 EGP and attempt 25000 minor. Sole ledger row is a successful 25000 EGP-minor charge for order 3. No refund rows. Four Processed and two NeedsReview webhook rows, separate from shadow review flags. No attribution of those two events to particular orders assumed.

## 11. Inventory

**VERIFIED at sampled boundaries.** Each order has one unit of product 38. Its stock was 29, total stock 880, range 5–30. No pending order or unresolved attempt observed before startup. No intentional reconciliation or expiration trigger. Equality of full-table fingerprints covers reservation fields and stock. Point checks cannot exclude transient reverted writes or attribute invisible activity to workers. No historical repair or stock adjustment performed.

## 12. Automated regressions

| Suite | Pass | Fail | Skipped |
|---|---:|---:|---:|
| OrderPaymentBalanceCalculatorTests |45|0|0|
| InventoryReservationPolicyTests |22|0|0|
| OrderCheckoutServiceTests |7|0|0|
| CheckoutModelSnapshotTests |1|0|0|
| CheckoutReturnHistoryTests |1|0|0|
| SqlServerPaymentBalanceShadowTests |1|0|2|
| SqlServerMigrationVerificationTests |1|0|0|
| SqlServerCheckoutBusinessLogicTests |0|0|16|
| SqlServerPaymentFoundationTests |0|0|3|
| SqlServerPaymentLifecycleTests |0|0|15|
| **Total** | **78** | **0** | **36** |

**PARTIALLY VERIFIED.** Runner discovered 112 in the first filter, 76 passed and 36 skipped via SqlServerFact with no connection in that child. SQL fixture creation, financial changes and cleanup are prohibited in this observation. A second runner enabled the guarded local connection exclusively for two read-only cases. Both passed. ExistingOrderHistoryReadOnlySurvey asserted zero writes and an empty change tracker. Migration test reads metadata and generates scripts in memory without applying them. No historical test passes added. Static analyzers exit 0. git diff --check exit 0 with existing LF/CRLF advisories on .metadata and pubspec.lock.

Commands from Shopify-Backend-API, connection value omitted.

```powershell
dotnet test Shopify.Auth.Tests -c Release --no-build --no-restore --filter "(FullyQualifiedName~SqlServerPaymentLifecycleTests|FullyQualifiedName~SqlServerPaymentFoundationTests|FullyQualifiedName~SqlServerCheckoutBusinessLogicTests|FullyQualifiedName~SqlServerMigrationVerificationTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~InventoryReservationPolicyTests|FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~CheckoutReturnHistoryTests|FullyQualifiedName~OrderPaymentBalanceCalculatorTests|FullyQualifiedName~SqlServerPaymentBalanceShadowTests)&FullyQualifiedName!~ExistingOrderHistoryReadOnlySurvey&FullyQualifiedName!~SqlServerMigrationVerificationTests" --logger "console;verbosity=detailed"
dotnet test Shopify.Auth.Tests -c Release --no-build --no-restore --filter "FullyQualifiedName~ExistingOrderHistoryReadOnlySurvey|FullyQualifiedName~SqlServerMigrationVerificationTests" --logger "console;verbosity=detailed"
dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Application/Services/OrderPaymentBalanceCalculator.cs Shopify.Infrastructure/Services/PaymentBalanceShadow.cs Shopify.Infrastructure/Services/OrderCheckoutRepository.cs Shopify.Infrastructure/Services/PaymentRepository.cs Shopify.Auth.Tests/OrderPaymentBalanceCalculatorTests.cs Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs
git diff --check
```

## 13. Issues and risks

- **VERIFIED** local traffic inspection remains enabled. No ngrok history retrieved. No tunnel changes or authenticated probes via the tunnel.
- **VERIFIED** historical evidence gap on two expired attempts. Do not infer eligibility or retrofit closure flags from status alone.
- **PARTIALLY VERIFIED** synchronous observation adds one snapshot query per captured list request. Projection joins child collections. Cost with larger histories and silent diagnostic failures remains unmeasured.
- **VERIFIED by source review** Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:120–141, 213–235 builds authoritative summaries before awaiting the observer. PaymentRepository.cs:102–123 constructs history before observation and 290–292 saves and commits before settlement observation. PaymentBalanceShadow.cs:65–134 passes immutable data to Calculate, returns no financial result, performs no writes and contains diagnostic/sink exceptions. No change to checkout authorization. Dedicated sink-failure SQL fixtures at Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs:94–102 were skipped due to their setup writes. Runtime injected failure safety remains unproven.

## 14. Evidence gaps

**NOT OBSERVED** authenticated GET /api/orders/{id}, GET /api/orders/{id}/payments, runtime Settlement, currency conflicts, duplicate evidence, refunds, failure and contention paths. lib/app.dart:150–153 and lib/screens/orders/order_details_screen.dart:15–32 pass a scoped summary to details, so opening order 3 need not perform a separate GET. lib/data/repositories/checkout_repository.dart:199–201 reads detail and payments during checkout verification. No return route or payment operation was triggered. No Stripe call, test event, new order, migration, manual worker or reconciliation action initiated.

## 15. Recommended next steps

Keep comparison only. Seek separate approval for method-level elapsed metrics, skipped/sink-failure counters and a matched read-only authenticated baseline before attributing overhead. Collect history from an authorized owner session independently of checkout. Review historical closure evidence without changing records. Run the 36 isolated write-dependent tests only under separate fixture authorization. Observe settlement only when independently authorized, never synthesize a financial event for monitoring.

## 16. Final engineering decision

**PARTIALLY COMPLETE.** Local Release serving real shadow comparisons. No authority switch. No Phase 1C. Operational confidence is limited by coverage and performance attribution. No application source, deployment configuration files, Flutter, database schema or historical records edited. Deliverable is this report plus temporary sanitized process diagnostics and normal build outputs.

