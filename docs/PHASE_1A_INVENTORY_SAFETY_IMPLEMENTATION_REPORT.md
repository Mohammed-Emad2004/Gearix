# Gearix Phase 1A — Inventory safety

## 1. Executive summary

**PARTIALLY COMPLETE.** The release gates and retry/batch changes are implemented. The build and 31 focused isolated tests passed. SQL concurrency verification remains blocked. No deployment or Phase 1B work.

Scope limited to PAY-01 and PAY-08. Pre-change baseline 23385c824980c5a765c3c01e423861eea4933a50. Backend paths below are relative to Shopify-Backend-API.

## 2. PAY-01 — pre-change evidence

Shopify.Infrastructure/Services/OrderCheckoutRepository.cs, CancelOrderAsync, ExpireDueOrdersAsync and HasPaymentThatMayCompleteAsync (original lines 137–224, 256–260) bypassed both the preliminary attempt check and the conditional update predicate when SchemaReady was false. These are the two reservation restoration paths. The separate product quantity adjustment in Reposatory/ProductReposatory.cs is not order release. The restoration loops did not check affected product counts. Serializable and LockOrderRowAsync already provided the order lock. Missing checks concerned eligibility and proof of a terminal outcome.

## 3. PAY-08 — pre-change evidence

PaymentRepository.ApplyVerifiedProviderStateAsync (original lines 165–285) incremented the same counter for ordinary open sessions and ambiguous observations. At 12 checks a customer could reach NeedsReview before the default 31-minute session ended. GetDueAttemptIdsAsync excludes NeedsReview. An expired response with a missing intent could be treated as final even with incomplete evidence. OrderCheckoutRepository.ExpireDueOrdersAsync picked 100 before filtering protected attempts, with no tie-breaker. PaymentService.ReconcileRecordAsync retrieves provider objects before the repository transaction. Registration and settlement take the order lock. The background expiration service runs independently of payment enablement.

Pre-change review covered SqlServerPaymentFoundationTests, SqlServerPaymentLifecycleTests and SqlServerCheckoutBusinessLogicTests. Existing tests cover active attempts, confirmation races, cancellation, expiration, processing and provider timeout. The shared SQL fixtures create and delete records. No disposable test target was established.

**Implemented PAY-08.** PaymentRepository.ApplyVerifiedProviderStateAsync delegates unresolved outcomes to InventoryReservationPolicy.ScheduleUnsettled. Normal open/unpaid observations without an intent or with a declined card awaiting a payment method schedule another check in two minutes without incrementing the counter. Existing errors are not erased. Incomplete observations and processing stay protected and can still escalate at 12. The transport exception path still uses MarkAttemptUnknownAsync and its backoff. The existing worker alert path for NeedsReview is unchanged.

## 4. Files

New files

- Shopify.Infrastructure/Services/InventoryReservationPolicy.cs — SQL-translatable eligibility, due batch and verification rules.
- Shopify.Auth.Tests/InventoryReservationPolicyTests.cs — isolated policy tests, offline translation, fixed clock and fake unavailable gateway.
- docs/PHASE_1A_INVENTORY_SAFETY_IMPLEMENTATION_REPORT.md at workspace root — this report.

Modified files

- Shopify.Domain/Entities/PaymentAttempt.cs — ProtectsReservation defaults to protection for unknown, successful and unproven failure statuses. A false return alone never authorizes restoration.
- Shopify.Infrastructure/Services/OrderCheckoutRepository.cs — shared eligibility, conditional status claim and restoration.
- Shopify.Infrastructure/Services/PaymentRepository.cs — reservation evidence and open-session scheduling.
- Shopify.Api/Services/OrderReservationExpirationService.cs — structured schema and pass failure diagnostics.
- Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs — new SQL races and fault injection.
- Shopify.Auth.Tests/SqlTestDatabase.cs — optional EF test interceptors on the existing scoped test context.
- Shopify.Auth.Tests/SqlServerCheckoutBusinessLogicTests.cs and Shopify.Auth.Tests/ApiSecurityTests.cs — explicitly set schema readiness for SQL fixtures that expect successful release. No production settings changed.

## 5. Transaction and concurrency strategy

CancelOrderAsync and ExpireDueOrdersAsync use Serializable and LockOrderRowAsync with UPDLOCK, HOLDLOCK on the same Orders row used by RegisterFullPaymentAttemptAsync and ApplyVerifiedProviderStateAsync. Both paths call TryReleaseAsync. The UPDATE repeats the entire payment and order predicate under the lock, plus owner for manual cancellation or due time for expiration. A losing contender cannot increment stock on a zero-row update. The winning transaction requires exactly one order, nonempty lines, positive quantities, and one updated product per line in ProductId order. Disposal before commit rolls back that order and its stock updates on exceptions. Earlier committed orders in a batch remain committed. No provider request is made inside release.

This is a code-level design guarantee subject to SQL execution tests. The lock only serializes database decisions. It cannot guarantee timing of external payment events. Existing late-success review behavior remains unchanged.

## 6. Reservation protection

Only PendingPayment + Unpaid with verified schema, no successful ledger record and no blocking attempt can release. Missing readiness returns a service-unavailable error for eligible cancellation and stops the worker pass. Already-cancelled retries remain idempotent. Database query failures propagate. Orders without attempts still need successful verification. Created, open, processing, unknown, NeedsReview, mismatched, bare Failed and unsupported states block release. RequiresReview is an order payment status and independently blocks release.

The existing SafeFailureCategory stores a nonsecret classification of verified nonpayment. VerifiedUnpaidExpiry requires a matching expired unpaid test Session with no known intent anywhere or a matched canceled intent with zero received. VerifiedIntentCancellation requires a complete unpaid Session and matched canceled intent with zero received. Checks include the original Session, any original intent reference, attempt, provider, owner, order amount and currency. This covers a definitive unsuccessful outcome. A declined card or requires_payment_method alone cannot establish one. A successful ledger entry vetoes release. LastReconciliationAtUtc must exist and NextReconciliationAtUtc must be absent. No new DTO field was added. Consumers may see the new safe category values.

## 7. Batch and recovery

ReleasableOrders excludes blocked attempts and successful transactions before DueBatch orders by InventoryReservationExpiresAt then Id and takes at most 100. Recheck losses log an order identifier. Schema failure logs a reason and other pass failures log exception type without payloads. No manual recovery, historical reconciliation or changes to provider creation were performed.

## 8. Database impact

Read-only SQL metadata inspection used Windows authentication over local shared memory with an explicit GearixCheckoutIntegrationTest target. Verified AmirMohamed, ONLINE. SELECTs inspected server/database identity, sys.tables, sys.columns, sys.indexes, sys.check_constraints, sys.foreign_keys and dbo.__EFMigrationsHistory. No customer/order rows were queried. Checked 32 relevant column entries and 17 index names across the selected tables, including order/attempt rowversions, deadlines, attempt reference and scheduling fields, OrderItems quantities, product stock and ledger access. Seven relevant checks and seven foreign keys returned enabled and trusted. History included InitialCreate, AddOrderCheckoutFoundation and AddSecurePaymentFoundation. The offline EF model-to-snapshot comparison passed. This was a targeted comparison, not a complete schema drift audit.

No SQL mutations, migrations, schema changes, backfills or changes to settings. No Stripe, checkout or webhook requests. Existing services were not restarted.

## 9. Verification on 2026-12-14

PowerShell working directory C:\Users\yamim\Gearix\Shopify-Backend-API, SDK 9.0.124.

~~~powershell
dotnet test Shopify.Auth.Tests --no-build --no-restore --filter FullyQualifiedName~CheckoutModelSnapshotTests --configuration Release --logger "console;verbosity=minimal"
dotnet build Shopify.sln -c Release --no-restore -v:q
dotnet test Shopify.Auth.Tests -c Release --no-restore --filter "FullyQualifiedName~InventoryReservationPolicyTests|FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~CheckoutReturnHistoryTests" --logger "console;verbosity=minimal"
dotnet test Shopify.Auth.Tests -c Release --no-build --no-restore --filter FullyQualifiedName~InventoryReservationPolicyTests --logger "console;verbosity=minimal"
dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Api/Services/OrderReservationExpirationService.cs Shopify.Domain/Entities/PaymentAttempt.cs Shopify.Infrastructure/Services/InventoryReservationPolicy.cs Shopify.Infrastructure/Services/PaymentRepository.cs Shopify.Infrastructure/Services/OrderCheckoutRepository.cs Shopify.Auth.Tests/InventoryReservationPolicyTests.cs Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs Shopify.Auth.Tests/SqlTestDatabase.cs Shopify.Auth.Tests/ApiSecurityTests.cs Shopify.Auth.Tests/SqlServerCheckoutBusinessLogicTests.cs
git diff --check
~~~

| Check | Result | Evidence |
|---|---|---|
|Baseline snapshot|PASS|1 passed, no SQL connection|
|Final incremental Release build|PASS|0 errors, 0 warnings. Domain recompilation separately emitted five existing CS8618 warnings in OrderItem, CartItem and Product. Earlier misplaced method declarations caused compile failures and were corrected before final verification.|
|Focused combined run|PASS|31 passed, 0 failed, 0 skipped. Includes OrderCheckoutServiceTests, CheckoutReturnHistoryTests and CheckoutModelSnapshotTests.|
|Inventory-only rerun|PASS|22 passed, 0 failed, 0 skipped. Included in 31, not additional.|
|Analyzer and tracked diff checks|PASS|Both exit codes 0|
|SQL Server checkout, lifecycle, concurrency and rollback|NOT RUN|GEARIX_CHECKOUT_TEST_CONNECTION absent. The known local Gearix database has existing application data and is not proven disposable.|
|Phase 1A completion gate|BLOCKED|Real SQL locking, conditional update execution, idempotent restoration and rollback evidence outstanding.|

Offline tests covered missing schema, rejected connection before opening, SQL Server candidate query generation, protected statuses, verified negative outcomes, ledger disagreement, repeated customer waits, a transient provider exception, ambiguous evidence and 100 protected rows followed by eligible rows. InMemory and query translation do not demonstrate transaction isolation.

## 10. Remaining risks and required proof

- In a separately approved disposable SQL Server environment with the expected schema already provisioned, verify actual server identity, dedicated ownership, isolation from all application services and lack of persistent data before enabling the SQL fixtures. The existing name check alone is insufficient. Never use the shared Gearix database for this proof.
- Run TwoExpirationWorkersRestoreOneUnitOnce, RechecksProtectionWhenAttemptAppearsBetweenScanAndOrderLock and PaymentQueryFailureAndFailureAfterStockUpdateRollbackCancellation. Require a single restoration across workers, no release after protection appears, and unchanged order and stock after both injected failures.
- Run existing CancellationRacingExpirationRestoresStockExactlyOnce, ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger, FailedCardInOpenSessionCanBeRetriedAndExpiredCanceledSessionReleasesOnce, ExpiredSessionWithProcessingIntentKeepsInventoryReserved and ProviderTimeoutRemainsUnknownAndFreshScopeCanReconcile. Require no restoration alongside confirmation, a single charge on success and exactly one release on definitive expiry. Repeat with independent contexts and inspect persisted counts.
- Legacy terminal attempts without the new evidence marker remain protected on pending orders. Existing NeedsReview attempts are not automatically reopened. Existing review procedures must verify them separately. With SchemaReady false, unpaid orders also remain held even if no attempt exists. Monitor for accumulated holds. No historical correction was authorized.
- A persistent data error during restoration aborts that pass. Investigate the failed record before resuming. This work addresses starvation by protected orders, not unrelated malformed data or other payment findings.

## 11. Workspace preservation

Initial git --no-optional-locks status --short --untracked-files=all listed only docs/PAYMENT_FOUNDATION_HARDENING_REMEDIATION_PLAN.md and theultimateplan.md as untracked. Both remain untouched and untracked. No staging, reset, checkout, stash, deployment or unrelated edits.

## 12. Phase 1B readiness

**BLOCKED.** Finish isolated SQL evidence and review the conservative legacy hold policy first. No Phase 1B changes were started.
