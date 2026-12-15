# Gearix — Phase 1A SQL Server integration and concurrency verification

**COMPLETE — PAY-01 and PAY-08 within the authorized local test scope**  
14 December 2026, Cairo • Final post-cleanup SQL observation 2026-12-13 23:29:16 UTC  
Baseline commit `23385c824980c5a765c3c01e423861eea4933a50` plus the existing unstaged Phase 1A implementation.

## 1. Decision and evidence

Two full runs each passed **65/65**, with **0 failed and 0 skipped**. The final run contained 33 real SQL fixture tests, one SQL migration/schema verification, and 31 isolated tests. Counts below refer to distinct cases in the last run. The prior Phase 1A implementation report documented a then-unavailable SQL gate. The new explicit authorization allowed the existing local dummy database to be used with fixture isolation. No separate database or reset was needed.

The release paths in `Shopify.Infrastructure/Services/OrderCheckoutRepository.cs` (CancelOrderAsync, ExpireDueOrdersAsync, TryReleaseAsync, LockOrderRowAsync), the policy in `Shopify.Infrastructure/Services/InventoryReservationPolicy.cs`, and the real `PaymentRepository` ran against SQL Server. Provider observations came from synthetic objects and test gateways. No Stripe API, genuine hosted Session, live webhook, service restart, migration, deployment or Phase 1B work occurred.

## 2. Target, schema and test isolation

- **PASS** — Explicit localhost default instance, Windows Integrated Authentication, encryption enabled with local certificate trust. Server and machine returned AmirMohamed, catalog GearixCheckoutIntegrationTest, ONLINE, NTLM and shared memory. Before each test command the same process-local SQL settings were checked against server, machine, database, transport and online status. EF test fixtures checked the connected catalog and payment migration, with local host and online checks in SqlTestDatabase.OpenAsync. The test connection variable was set only in the launched PowerShell process. No credentials or connection strings are reproduced here.
- **PASS** — dbo.__EFMigrationsHistory matched the ordered set 20261015140239_InitialCreate, 20261204120000_AddOrderCheckoutFoundation and 20261204222301_AddSecurePaymentFoundation. CurrentModelMatchesLastMigrationSnapshot found no relational differences. RecordedMigrationsHaveExpectedSchemaAndRollbackGuards validated the order columns, snapshot, rowversion, owner idempotency filter, product delete action, bounded status and deadline index. That test generated rollback text in memory for inspection only.
- **PASS** — Live metadata showed 26 enabled indexes on Orders, OrderItems, Products, PaymentAttempts, PaymentTransactions and PaymentWebhookEvents. They include unique owner/order idempotency, attempt key, provider idempotency, Session and Intent reference, provider transaction and event identifiers, and the order deadline and reconciliation indexes. Eight enabled trusted check constraints cover payment amount, currency, status, transaction type and event processing. Amount range 1–99,999,999 minor units. Ten enabled trusted FKs across these tables include the composite attempt/order relationship, related transaction, order lines and product/category. No enabled table triggers were found. Stock safety here depends on conditional application updates and transactions. No new database constraint was assumed.
- **Isolation** — A Debug Gearix API process was already running (PID 21768 at discovery). It was left alone. Initial counts showed zero PendingPayment orders and zero Created/RequiresCustomerAction/Processing/Unknown attempts. The test suite uses a random per-process owner prefix and unique product/category identities. Both order and attempt scans were scoped to that prefix, including the fresh DI recovery context. Synthetic attempt deadlines and worker clocks were moved two days ahead per run to avoid becoming due to running local workers. Existing checkout service calls retained their real quote clock. Only fixture-owned rows were updated and cleaned up. The integration suite ran serially across test cases, with separate concurrent connections inside race cases.

## 3. Commands and results

Working directory `C:\Users\yamim\Gearix\Shopify-Backend-API`, Windows PowerShell environment, .NET SDK 9.0.124. The following commands describe the final run after the local SQL identity gate and process-only test configuration. Do not reuse the filter against another environment without revalidating isolation.

~~~powershell
dotnet build Shopify.sln -c Release --no-restore -v:q
dotnet test Shopify.Auth.Tests -c Release --no-build --no-restore --filter "FullyQualifiedName~SqlServerPaymentLifecycleTests|FullyQualifiedName~SqlServerPaymentFoundationTests|(FullyQualifiedName~SqlServerCheckoutBusinessLogicTests&FullyQualifiedName!~SqlIdentityCatalogPolicy)|FullyQualifiedName~SqlServerMigrationVerificationTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~InventoryReservationPolicyTests|FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~CheckoutReturnHistoryTests" --logger "console;verbosity=detailed"
dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs Shopify.Auth.Tests/SqlTestDatabase.cs Shopify.Auth.Tests/SqlServerCheckoutBusinessLogicTests.cs
git diff --check
git diff --cached --stat
git --no-optional-locks status --short --untracked-files=all
~~~

| Suite | Passed | Failed | Skipped |
|---|---:|---:|---:|
|OrderCheckoutServiceTests|7|0|0|
|CheckoutModelSnapshotTests|1|0|0|
|InventoryReservationPolicyTests|22|0|0|
|CheckoutReturnHistoryTests|1|0|0|
|SqlServerCheckoutBusinessLogicTests|15|0|0|
|SqlServerMigrationVerificationTests|1|0|0|
|SqlServerPaymentFoundationTests|3|0|0|
|SqlServerPaymentLifecycleTests|15|0|0|
|Total|65|0|0|

Release build **PASS**, 0 warnings and 0 errors. An intermediate test-only CS0106 placement error was corrected before execution. Analyzer and diff checks **PASS**, exit 0. Earlier staged verification runs passed 2 schema/snapshot cases and 30 SQL fixture cases before the additional tests. These and the first 65-case run are excluded from the final count. The unrelated SQL identity/admin test, external integrations and full application startup were outside the selected suite. No test in the filter was skipped.

## 4. Concurrency and exactly-once restoration

- **PASS — lock contention directly observed.** OrderLockBlocksCompetingUpdateAndStaleExpirationLosesToCancellation paused the expiration path after candidate selection and ran cancellation on a second SQL connection. Its interceptor asserted Serializable and UPDLOCK/HOLDLOCK on the order lock. While held, an independent connection requesting UPDLOCK with NOWAIT on the same row received SQL error **1222**. Cancellation committed. The stale expiration then affected zero orders. Final state Cancelled, stock 3 → 4.
- **PASS — parallel expiration.** TwoExpirationWorkersRestoreOneUnitOnce released two independent contexts from a shared barrier. Both completed without exceptions. Their combined count was one, order Expired and stock 3 → 4. A double increment would have yielded 5.
- **PASS — competing paths.** CancellationRacingExpirationRestoresStockExactlyOnce left 3 after a one-unit reservation from 3. The test allows either terminal winner. The controlled stale-candidate case above proves the cancellation-first ordering separately.
- **PASS — registration vs release.** RegistrationAndCancellationHaveOnlyOneWinner observed both outcomes over the two full runs. First run registration won, PendingPayment, one attempt, stock 3. Final run cancellation won, Cancelled, zero attempts, stock 4. In each run the losing request received a repository exception with HTTP status 409. RechecksProtectionWhenAttemptAppearsBetweenScanAndOrderLock separately inserted an attempt after selection and before locking. Expiration count was zero.
- **PASS — payment vs release.** ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger performed distinct races against manual cancellation and expiration. Each had one financial transaction, Paid and unchanged reserved stock 3. ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction also persisted one transaction.
- **PASS — fair bounded processing.** The real checkout flow reserved 101 single units from 102 on one synthetic product. The first 100 orders had protected NeedsReview attempts and earlier deadlines. The last was eligible. Successive pass counts were 1 then 0, with 100 pending, the last expired and stock 2.

## 5. Failure injection

| Scenario | Observed result |
|---|---|
|SchemaReady false|Manual cancellation returned a service-unavailable exception and the expiration pass threw. No release. The schema itself remained intact.|
|Verification command failure|EF command interceptor threw before the SQL conditional update referencing PaymentAttempts. A fresh context read PendingPayment and stock 3.|
|Failure after SQL product update|Interceptor threw after the product command executed, before commit. Independent read found PendingPayment and stock 3.|
|Real second-line database failure|After reservation, two products held 3 and 8. A fixture-only adjustment set the higher ID to Int32.MaxValue. Ordered restoration attempted +2 then +1. SQL error **8115** on overflow rolled back the order claim and first increment. New connection read 3 and 2147483647, PendingPayment. The intermediate first increment is inferred from ordered execution, the final values were queried.|
|Order insert failure|A missing synthetic owner caused DbUpdateException after reservation. Stock 3 remained, no fixture lines persisted.|
|Open, processing and ambiguous attempts|RequiresCustomerAction, Processing, Unknown, NeedsReview, bare Failed, Expired and Canceled each blocked cancellation with 409 and returned zero expirations. A terminal label without the verified marker was insufficient.|
|Retry accounting|15 open observations consumed zero failure budget. ProviderUnavailable advanced it to one and Unknown. A separate fake gateway timeout produced Unknown before fresh-scope recovery to Processing. No release.|
|Expiry evidence|Expired Session with processing Intent retained stock. Verified unpaid expiration with canceled Intent or no Intent restored one unit and repeated expiration did nothing.|

## 6. Per-test stock evidence

The checkout suite recorded stock from SQL immediately before cleanup. Starts are fixture inputs. Arrows include intermediate quantities from assertions or the known ordered quantity. Lifecycle fixtures start at **3 available with one unit already reserved**. They simulate the post-reservation state. The checkout suite independently verifies the actual deduction. No existing catalog item served as a fixture.

### SqlServerCheckoutBusinessLogicTests

| Case | Available units | Observation |
|---|---|---|
|FailedOrderInsertRollsBackThePriorInventoryReservation|3 → 3|Failed insert rolled back|
|ConcurrentRestocksAreAdditiveAndOverflowOrHistoryDeletionAreRejectedSafely|0 → 16 → 2147483647 → 2147483646|Fixture boundary adjustment then one reservation|
|CancellationReleaseRacingWithRestockDoesNotLoseEitherUpdate|3 → 2 → 7|Cancellation plus restock of four|
|CheckoutRejectsInsufficientInventoryBeforeCreatingAnOrder|1 → 1|Insufficient inventory|
|RealCheckoutQuotesPersistsSnapshotsReservesStockAndEnforcesOwnership|4 → 3|One reservation and ownership denial|
|ConcurrentCheckoutAndStockMutationsRemainAtomicAndNonnegative|3 → 1|Only one competing decrement won|
|SecondLineSqlOverflowRollsBackFirstProductAndOrderClaim|5,9 → 3,8 → 3,2147483647 → 3,2147483647|Injected overflow and rollback|
|ConcurrentIdenticalIdempotencyRequestsCreateOneOrderAndOneReservation|8 → 6|Identical key reserved two once|
|CompetingCheckoutsCannotReserveTheLastUnitTwice|1 → 0|Only one last-unit winner|
|ConcurrentMetadataUpdateDoesNotOverwriteReservedStock|5 → 4|Metadata change preserved stock|
|ConcurrentDifferentRequestsWithSameIdempotencyKeyDoNotCreateTwoOrders|10 → 8|One winning request for two|
|CancellationRacingExpirationRestoresStockExactlyOnce|3 → 2 → 3|One release|
|ConcurrentCheckoutAndRestockPreserveBothStockChanges|5 → 6|Reserve two and add three|
|CancellationIsIdempotentAndFreshScopeExpiresPersistedReservationOnce|6 → 4 → 6 → 5 → 6|Repeated cancellation and fresh-scope expiry|
|HundredEarlierProtectedOrdersCannotStarveEligibleReservation|102 → 1 → 2|Protected prefix did not starve eligible order|

### SqlServerPaymentLifecycleTests

| Case | Available units | Observation |
|---|---|---|
|FailedCardInOpenSessionCanBeRetriedAndExpiredCanceledSessionReleasesOnce|3 → 4|Open decline then verified unpaid expiry|
|ExpiredSessionWithProcessingIntentKeepsInventoryReserved|3 → 3|Processing retained|
|SchemaDisabledAndUnverifiedAttemptsBlockBothReleasePaths|3 → 3|Schema and seven protected states|
|FullWebhookProcessingIsIdempotentForDuplicateAndOutOfOrderDelivery|3 → 3|Duplicate and older synthetic notifications|
|RechecksProtectionWhenAttemptAppearsBetweenScanAndOrderLock|3 → 3|New protection after scan|
|CustomerWaitAndVerificationFailureLeaveStockProtected|3 → 3|Open polls then provider failure|
|ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction|3 → 3|One transaction|
|TwoExpirationWorkersRestoreOneUnitOnce|3 → 4|One worker claimed|
|ProviderTimeoutRemainsUnknownAndFreshScopeCanReconcile|3 → 3|Unknown then processing|
|OrderLockBlocksCompetingUpdateAndStaleExpirationLosesToCancellation|3 → 4|Cancellation won and stale worker skipped|
|LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview|3 → 3 each of three|Synthetic live rejection, amount and currency mismatches|
|ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger|3 → 3 each of two|Confirmation vs cancellation and expiration|
|PaymentQueryFailureAndFailureAfterStockUpdateRollbackCancellation|3 → 3 both injections|Both rolled back|
|VerifiedExpiryWithoutIntentReleasesOnlyOnce|3 → 4|One release across two passes|
|RegistrationAndCancellationHaveOnlyOneWinner|3 → 4 final run, 3 → 3 prior run|Mutually exclusive winners|

### Cases without stock fixtures

SqlServerPaymentFoundationTests used orders without product lines. ConcurrentSameKeyRequestsPersistOneAttemptWithExactMinorUnits verified one attempt, ActivePaymentAttemptSerializesAgainstCancellationAndKeepsReservation verified a protected order, and VerifiedProviderPaymentIsRecordedOnceAndConfirmsOrderAtomically verified one charge and confirmation. Stock is **N/A** for these, migration inspection and the 31 isolated tests.

## 7. Cleanup and historical integrity

A read-only baseline used ordered full-row SQL JSON projections including nulls hashed with SHA-256 inside SQL Server. Only aggregate counts and digests were compared. No customer rows or secrets are reported. After the initial fixture run and both complete runs, all 11 comparisons matched. Zero test-prefix users remained.

| Table | Before | After | Content |
|---|---:|---:|---|
|AspNetUsers|2|2|Matched|
|AspNetRoles|1|1|Matched|
|AspNetUserRoles|1|1|Matched|
|Categories|13|13|Matched|
|Products|50|50|Matched|
|Orders|3|3|Matched|
|OrderItems|3|3|Matched|
|PaymentAttempts|3|3|Matched|
|PaymentTransactions|1|1|Matched|
|PaymentWebhookEvents|6|6|Matched|
|__EFMigrationsHistory|3|3|Matched|

Fixture insertions advance identity and database rowversion generators. No reseeding or attempt to revert counters was made. The comparison covers stored rows in the named tables, not internal counters or every database object.

## 8. Workspace and limits

Changed during this verification within `Shopify-Backend-API/Shopify.Auth.Tests/` only:

- `SqlTestDatabase.cs` — local connected target guard, owner filtering for attempt scans, common future test clock.
- `SqlServerPaymentFoundationTests.cs` — synthetic time for registration and verification.
- `SqlServerPaymentLifecycleTests.cs` — scoped recovery context, synthetic clock, SQL state, lock, race and evidence tests, stock observations.
- `SqlServerCheckoutBusinessLogicTests.cs` — scheduled fixture deadlines, two-line overflow, protected batch and final stock capture.
- New report `docs/PHASE_1A_SQL_SERVER_CONCURRENCY_VERIFICATION_REPORT.md` at repository root.

Prior edits to SqlTestDatabase, lifecycle and checkout tests were retained. Existing changes to the expiration service, API test factory, domain attempt and two repositories were left in place, along with untracked policy and policy tests, both earlier reports and theultimateplan.md. No staging, history changes, production code edits or configuration changes during this verification.

**Limitations.** Results establish the listed local SQL scenarios, not all possible production schedules, external Stripe delivery, or historical hold resolution. The missing-schema path was tested via configuration and fault injection without dropping schema. Historical terminal attempts lacking verification evidence remain conservatively protected. Keep these under review. No Phase 1B development or deployment was started.
