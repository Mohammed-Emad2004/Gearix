# Gearix Phase 1C • Settlement integrity

14 December 2026 · Local development · main at 23385c824980c5a765c3c01e423861eea4933a50, including pre-existing working changes

## 1. Executive summary

**PARTIALLY COMPLETE.** Release implementation and isolated SQL verification succeeded. The authenticated payment history now returns the server's decision about collection and event delivery. The historical SQL survey found one paid order with matching processed success evidence and two expired unpaid orders. No new external payment was attempted. Deployment and a real Sandbox success event remain separate approval gates.

## 2. Findings revalidated

| Finding | Starting evidence | Result |
|---|---|---|
| PAY-05 | PaymentRepository.ApplyVerifiedProviderStateAsync ran after remote I/O and could enter ScheduleUnsettled even for Succeeded. PersistCheckoutSessionAsync overwrote status. MarkAttemptUnknownAsync already checked success but lacked a locked reread. | VERIFIED with independent SQL contexts, stale tracked rows, provider snapshots, retries and rollback. |
| PAY-09 | PaymentService returned a reused URL without uniform validation. StripePaymentGateway sent order and attempt IDs but only mapped the attempt. A single OR query could return an inconsistent match. Session references were assigned before comparison. | VERIFIED locally with mocked objects and signed test payloads. Provider-side identity and live delivery NOT VERIFIED. |
| PAY-02 | CheckoutRepository.status required Confirmed, Paid, a matching charge and webhook in Flutter, even when the server had already verified collection. | VERIFIED in SQL, in-process API and Flutter fixtures. Deployed cross-system flow BLOCKED pending authorization. |

## 3. Architecture

Previously Flutter reconstructed success from multiple reads. Now the authenticated history route reads a consistent snapshot in PaymentRepository and calls PaymentSettlementService.Decide. The Stripe gateway still verifies signatures over the raw payload. Remote provider reads remain outside SQL locks. Reconciliation and webhook handling use the same validation and locked write path. InventoryReservationPolicy continues to determine negative closure evidence. PaymentBalanceShadow still observes committed state or completed reads. Its calculator does not authorize a charge, fulfillment or status change.

## 4. PAY-05

Shopify.Infrastructure/Services/PaymentRepository.cs, OrderIdAsync, LockedAsync, PersistCheckoutSessionAsync, MarkAttemptUnknownAsync and ApplyVerifiedProviderStateAsync (around lines 162–387). The immutable order key is read before Serializable. Each writer takes UPDLOCK and HOLDLOCK on the order then attempt, reloads tracked values, and checks the relationship. The starting RowVersion travels with delayed observations. Non-success results cannot overwrite a newer version. Positive proof is independently revalidated against current references, ownership and the ledger. PaymentStateMachine rejects success regressions, prevents processing from going back to a waiting state, and confines late collection to review. An already recorded success may attach a correlated event without applying the financial update again.

Only one transaction commits order, attempt, charge and event outcome. Rejected observations issue safe reason codes. Conflicting events go to NeedsReview. Stale negative observations can be recorded as handled without establishing success. Existing refunded states are preserved. Ordinary checkout events cannot issue a refund, reverse an entry, or authorize a new refund transition. A new reversal workflow is NOT APPLICABLE.

## 5. PAY-09

StripePaymentGateway maps order metadata on Session and Intent and extracts the event object fields. The direct-account adapter rejects organizational context and does not accept connected-account events as settlement proof. API key scope and webhook signature provide the account boundary. There is no independent account-ID lookup or configured account allowlist. No Stripe API was called by this work.

StripePaymentReferenceValidator checks payment mode, test flags, provider, both metadata IDs, exact references, EGP minor amount and received amount, object status and URL binding. Hosted URLs require HTTPS, checkout.stripe.com, port 443, no userinfo and an exact c/pay or g/pay Session path. PaymentService validates creation, recovery, reuse and lookup. FindAttemptForWebhookAsync takes at most two candidates, requires a single match and checks the additional references. An untrusted event is registered without a claimed attempt FK until correlation. The locked writer cross-checks the inbox object, session and retrieved Intent. Unknown or mismatched references cannot create a charge.

## 6. PAY-02

PaymentSettlementService.Decide requires one verified successful full Stripe charge, matching attempt, owner, order, currency, amount, test Session and Intent. A processed success event must match the same attempt and exact Session or Intent reference. String comparison is performed in memory to avoid case-insensitive SQL collation. Direct proof permits Paid while event delivery is pending. The existing financial confirmation state is retained. Only CanFulfill authorizes the next fulfillment step. It is false until delivery and also false for an already advanced order. No shipping executor was added.

## 7. Authenticated contract

GET /api/orders/{orderId}/payments retains OrderTotalMinor, ConfirmedPaidMinor, RemainingMinor, currency, paymentStatus and transactions. PaymentHistoryResponse adds a nested camelCase settlement object. The existing legacy totals remain descriptive; they are insufficient to authorize fulfillment.

| Evidence | settlementStatus | verificationSource | providerPaymentVerified | successWebhookProcessed | canInitiatePayment | canFulfill |
|---|---|---|---|---|---|---|
| Full verified collection, webhook delayed | Paid | ProviderReconciliation | true | false | false | false |
| Same plus processed success, Confirmed | Paid | ProviderAndWebhook | true | true | false | true |
| Same plus Processing, Shipped or Delivered | Paid | ProviderAndWebhook | true | true | false | false |
| Unresolved attempt | Processing | None | false | false | false | false |
| Inconsistent evidence or reversal | RequiresReview | None | false | false | false | false |

Decision also includes requiresReview, paymentAttemptId and checkoutSessionId for owner correlation. Unpaid, Failed, Canceled, Expired and Cancelled describe other outcomes. Collection eligibility is advisory and rechecked under lock. No partial collection feature. Provider references are omitted from this report.

## 8. Flutter

lib/data/repositories/checkout_repository.dart, submit and status, check the saved attempt, Session, owner-specific state, order and backend response shape. No redirect is sufficient. Missing decisions and network/authentication errors fail closed. A verified collection awaiting delivery displays a distinct Arabic/English received state and blocks re-submission. The UI polls for delivery and retains the cart until confirmation. The completed quote digest prevents replay of the same quote. A different purchase still needs a fresh quote. The original theme, directional layout, hosted checkout URL guard and scoped cart handling remain in place.

## 9. Database

VERIFIED. Local integrated authentication, shared memory, AmirMohamed, GearixCheckoutIntegrationTest ONLINE. Examined existing unique Session and Intent indexes, provider transaction reference and event identity indexes, order-attempt FK and RowVersion mappings. Migration history contains InitialCreate, AddOrderCheckoutFoundation and AddSecurePaymentFoundation. The migration verification test checked the recorded schema and generated rollback guards in memory. The snapshot regression passed. No schema change, migration application, identity reseed or historical repair.

## 10. SQL concurrency and rollback

The first run had 172 passes and 3 failures. A shared attempt read inside Serializable before the parent update lock caused a deadlock under duplicate confirmations. Moving the immutable parent lookup outside that transaction and checking it again under ordered locks resolved the observed cycle. Two shadow tests also needed to distinguish settlement rejection logs from shadow records and target the shadow projection specifically during injected failure. Invalid currency is now rejected before ledger insertion. An explicitly test-owned historical anomaly separately exercises the prior read path.

| SQL scenario | Observed assertions |
|---|---|
| ConcurrentDuplicateProviderConfirmationsCreateOneFinancialTransaction | Both operations completed, one charge and Paid |
| StaleScopeCannotRegressSuccessOrReplaceReferences | Older processing, unknown, session persistence, conflicting Session and delayed failure/expiry preserved success and one charge. No fulfillment without success event |
| StaleProviderFetchCompletesAfterConcurrentWebhook | Independent connections, old snapshot held until successful webhook commit. Paid, one entry and fulfillment permitted |
| WebhookRacesReconciliationAndDeliveryIsIdempotent | Parallel manual reconcile and completed event, then duplicate. One processing and one transaction. All four paid order stages preserved. Existing refund status survived replay |
| SettlementRollbackAfterSqlFlushLeavesNoPartialWrites | Exception after SQL flush before commit. Fresh connection saw PendingPayment, Unpaid, RequiresCustomerAction and zero charges |
| ConcurrentPaymentConfirmationAndCancellationOrExpirationDoNotReleaseStockOrDuplicateLedger | Phase 1A inventory and ledger assertions passed |

## 11. Reference evidence

StripePaymentReferenceTests covers incorrect or absent metadata, foreign Intent, differing Session, unsupported mode, live flags, account, amounts, currency, URL and status. StripeWebhookCompatibilityTests uses local signature verification and tampering rejection. AmbiguousEventAndMismatchedReuseCannotSettle checks a cross-attempt event, unassigned NeedsReview record, HTTP conflict semantics on reuse, and no ledger posting. LiveWebhookIsRejectedAndSuccessfulAmountOrCurrencyMismatchNeedsReview now requires zero successful rows on mismatched proof.

## 12. Financial consistency

Read-only ExistingOrderHistoryReadOnlySurvey using the new repository on existing SQL rows produced the following. This was not a call to the running API.

| Order | SQL | New decision | Verified / webhook / fulfill | Shadow |
|---|---|---|---|---|
| 1 | Expired / Unpaid | Expired | false / false / false | UnprovenAttemptOutcome |
| 2 | Expired / Unpaid | Expired | false / false / false | UnprovenAttemptOutcome |
| 3 | Confirmed / Paid | Paid | true / true / true | Agreement |

Both shadow deltas were zero for all three. Historical closure proof gaps remain. Order 3 has one successful charge of 25000 EGP minor units. This reflects persisted evidence only. In the synthetic legacy USD anomaly, legacy history reported 25000 while shadow proposed 0 and review. The new settlement gate withholds success on this condition. No rewrite of legacy sums or stored history.

## 13. SQL integrity

Each SQL run checked the local machine and database before enabling the test-only connection. Test identities use a fresh run prefix or unique HTTP fixture token, owner/ID-scoped cleanup and future deadlines where applicable. Full-row ordered JSON fingerprints (SHA-256, including nulls) and counts matched before and after test runs. Baseline was recaptured on resumption after the earlier equality check. These checks establish equality across each test window. Normal SQL identity and rowversion counters may advance.

| Table | Before | After |
|---|---:|---:|
| AspNetUsers | 2 | 2 |
| AspNetRoles | 1 | 1 |
| AspNetUserRoles | 1 | 1 |
| Categories | 13 | 13 |
| Products | 50 | 50 |
| Orders | 3 | 3 |
| OrderItems | 3 | 3 |
| PaymentAttempts | 3 | 3 |
| PaymentTransactions | 1 | 1 |
| PaymentWebhookEvents | 6 | 6 |
| __EFMigrationsHistory | 3 | 3 |

Product 38 remained at 29 units. Total stock 880. Each order contains one unit and totals 250.00 EGP. No extra financial rows remained.

## 14. Regression results

Final Release build VERIFIED, 0 warnings and 0 errors. Backend analyzers on the changed files exited 0. Backend selected suite **183 passed, 0 failed, 0 skipped**, including 44 SQL cases. The first five concurrency and rollback cases in section 10 were each rerun three more times, **15/15 passed**, with matching fingerprints after each repeat. Repeats excluded from the unique total.

| Backend suite | Passed |
|---|---:|
| StripePaymentReferenceTests | 3 |
| PaymentStateMachineTests | 9 |
| StripeConfigurationValidationTests | 24 |
| StripeWebhookCompatibilityTests | 2 |
| OrderPaymentBalanceCalculatorTests | 45 |
| OrderCheckoutServiceTests | 7 |
| ApiSecurityTests | 3 |
| CheckoutModelSnapshotTests | 1 |
| InventoryReservationPolicyTests | 22 |
| CheckoutReturnHistoryTests | 1 |
| SqlServerApiWorkflowTests | 1 |
| SqlServerCheckoutBusinessLogicTests | 16 |
| SqlServerMigrationVerificationTests | 1 |
| SqlServerPaymentBalanceShadowTests | 3 |
| SqlServerPaymentFoundationTests | 3 |
| SqlServerPaymentLifecycleTests | 20 |

Flutter focused tests **21 passed, 0 failed, 0 skipped**. Final VM suite **394 passed, 0 failed, 1 platform skip**. Counts overlap. Initial analysis found three missing brace diagnostics, corrected. Final Flutter analysis reported no issues. git diff --check passed with a Windows line-ending advisory for test/hosted_checkout_widget_test.dart.

**BLOCKED web-only case.** test/api_environment_test.dart → Web debug default reaches the local backend is marked skip when !kIsWeb. No SQL writes or fixture required. Separate Chrome JS and WebAssembly launches both failed loading the suite before assertions (three-minute hard timeout, Iframe JS Execution Stalled). A responsive Chrome host did not establish successful browser execution. A functioning isolated browser test harness is required. These are two failed launches of the same case, not VM assertion failures.

Commands in Shopify-Backend-API. The test connection was passed only to guarded child test processes. No credentials reproduced.

```powershell
dotnet build Shopify.sln -c Release --no-restore -p:BaseOutputPath=bin/Phase1C/ -v:q
dotnet test Shopify.Auth.Tests -c Release -p:BaseOutputPath=bin/Phase1C/ --no-build --no-restore --filter "FullyQualifiedName~SqlServerPaymentLifecycleTests|FullyQualifiedName~SqlServerPaymentFoundationTests|FullyQualifiedName~SqlServerCheckoutBusinessLogicTests|FullyQualifiedName~SqlServerMigrationVerificationTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~InventoryReservationPolicyTests|FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~CheckoutReturnHistoryTests|FullyQualifiedName~OrderPaymentBalanceCalculatorTests|FullyQualifiedName~SqlServerPaymentBalanceShadowTests|FullyQualifiedName~PaymentStateMachineTests|FullyQualifiedName~StripePaymentReferenceTests|FullyQualifiedName~StripeWebhookCompatibilityTests|FullyQualifiedName~StripeConfigurationValidationTests|FullyQualifiedName~SqlServerApiWorkflowTests|FullyQualifiedName~ApiSecurityTests" --logger "console;verbosity=detailed"
dotnet format analyzers Shopify.sln --verify-no-changes --no-restore --severity warn --include Shopify.Application/Services/PaymentContracts.cs Shopify.Application/Services/PaymentService.cs Shopify.Application/Services/PaymentSettlementService.cs Shopify.Application/Services/PaymentStateMachine.cs Shopify.Application/Services/StripePaymentReferenceValidator.cs Shopify.Infrastructure/Services/PaymentRepository.cs Shopify.Infrastructure/Services/MockPaymentGateway.cs Shopify.Infrastructure/Services/StripePaymentGateway.cs Shopify.Auth.Tests/SqlServerApiWorkflowTests.cs Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs Shopify.Auth.Tests/PaymentStateMachineTests.cs Shopify.Auth.Tests/StripePaymentReferenceTests.cs
```

Commands from the Gearix root.

```powershell
flutter gen-l10n
flutter analyze --no-pub
flutter test --no-pub --reporter expanded test/checkout_repository_test.dart test/hosted_checkout_widget_test.dart
flutter test --no-pub --reporter expanded --concurrency=3
flutter test --no-pub --platform chrome --reporter expanded test/api_environment_test.dart --plain-name "Web debug default reaches the local backend"
flutter test --no-pub --platform chrome --wasm --reporter expanded test/api_environment_test.dart --plain-name "Web debug default reaches the local backend"
git diff --check
```

## 15. Runtime verification

**PARTIALLY VERIFIED.** Initial process check showed Release PID 23008 and ngrok PID 7596. After interruption and resumption, the actual development API was Debug PID 22616 on 127.0.0.1:5221 and ngrok PID 21748 on 127.0.0.1:4040. At 07:28 UTC local Swagger and anonymous tunnel Swagger returned 200. The public origin matched the earlier value and upstream remained http://localhost:5221. Inspection is enabled. No private requests sent through it. Process continuity across the interruption is NOT VERIFIED. No backend or tunnel stop, restart or configuration change was performed by this work.

Anonymous local GET /api/orders/3/payments returned 401. No existing authenticated client was available to this audit. In-process SQL HTTP test used normal registration and JWT login on owned fixtures, disabled hosted financial workers and a fake provider. Anonymous 401, other user 404, owner 200 with Unpaid decision. This is separate from runtime deployment. Release outputs are isolated under bin/Phase1C/Release/net9.0. Current runtime execution of this build is NOT VERIFIED.

## 16. Files

New backend files are PaymentSettlementService, PaymentStateMachine, StripePaymentReferenceValidator, PaymentStateMachineTests and StripePaymentReferenceTests. Other backend files below were edited in place, including pre-existing work in PaymentRepository and the SQL tests.

- `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentStateMachine.cs`
- `Shopify-Backend-API/Shopify.Application/Services/StripePaymentReferenceValidator.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/MockPaymentGateway.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerApiWorkflowTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentBalanceShadowTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentFoundationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentLifecycleTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentStateMachineTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/StripePaymentReferenceTests.cs`
- `lib/data/repositories/checkout_repository.dart`
- `lib/screens/checkout/stripe_return_screen.dart`
- `lib/l10n/app_ar.arb`, `lib/l10n/app_en.arb`
- `lib/l10n/generated/app_localizations.dart`, `lib/l10n/generated/app_localizations_ar.dart`, `lib/l10n/generated/app_localizations_en.dart`
- `test/checkout_repository_test.dart`, `test/hosted_checkout_widget_test.dart`
- `docs/PHASE_1C_SETTLEMENT_INTEGRITY_IMPLEMENTATION_REPORT.md` (new)

Pre-existing Phase 1A and 1B changes, reports and theultimateplan.md retained. No commit, reset, stash, push or configuration edit.

## 17. Limitations

**NOT VERIFIED** real provider metadata, Stripe delivery, connected account operation, live browser return and running authenticated history under the new binary. Sandbox acceptance requires separate authorization. Existing records do not store the original raw metadata or a complete provider audit trail, so historical validation depends on persisted verified ledger and correlated event records. No historical data rewritten. No new refund or installment workflow.

## 18. Risks

Legacy clients still use their old success logic. The new Flutter client fails closed when the settlement object is absent. Deploy the backend first. A fulfillment consumer must enforce canFulfill, never infer release from Confirmed alone. The legacy history totals remain subject to old financial anomalies, while the decision fails closed. Operational review remains necessary for ambiguous events and missing historical proof. No webhook retry worker changes. Serializing history and adding locks may increase latency under load. Passing race tests cannot prove every possible interleaving.

## 19. Rollback

No rollout performed. Retain the currently running service until approval. Preserve a diff of the mixed workspace before any future rollback. If activated later, suspend new payment initiation through an approved operational procedure, preserve inbox and ledger evidence, reconcile in-flight attempts, roll the Flutter contract back first and only then replace the backend with a compatible reviewed artifact. Do not redeploy known unsafe writers during unresolved activity. No migration rollback, deletion or manual stock adjustment.

## 20. Decision

**PARTIALLY COMPLETE.** Local implementation, guarded SQL and VM regression evidence established. Remaining gates are the browser harness, approved backend restart, authenticated deployed history and a separately approved controlled Stripe Sandbox flow proving actual correlated event processing. Do not enable Live mode, switch shadow authority, or proceed to Phase 1D.
