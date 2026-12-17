# M4b — Multi-Payment Plans Implementation Report

**Status: IMPLEMENTED BUT PARTIALLY VERIFIED**

This report supersedes the earlier pre-migration status below: M4b is now present in the isolated SQL Server, the payment-plan workflow has been extended through the existing payment repository and provider gateway, and focused SQL and Flutter verification has been executed. M4b is not COMPLETE because complete Stripe TEST MODE Split/SNPL end-to-end verification, plan-specific webhook settlement scenarios, and dedicated Flutter Split/SNPL screen tests have not been demonstrated. Keep every Multi-Payment feature flag disabled and do not start M4c.

## Scope and safety

- M4a and M4b are applied to the existing isolated database `GearixCheckoutIntegrationTest` on SQL Server `AmirMohamed`. Migration history contains `20261215224825_AddEgyptianBankDirectory` and `20261215234208_AddMultiPaymentPlans`.
- Read-only pre/post test counts match: Orders 6, PaymentAttempts 6, PaymentTransactions 4, PaymentRefundRequests 0, PaymentWebhookEvents 21, Products 50. Directory data remains 10 banks and 10 products; two products have published limits and eight have NULL limits. PaymentPlans and PaymentPlanInstallments both have 0 remaining rows after tests.
- No Stripe requests, Checkout Sessions, real payments/refunds, production database access, service restarts, migration beyond M4b, or runtime flag changes were performed. No historical financial rows were changed.
- In `appsettings.json`, Payments remains disabled and schema readiness remains false. `MultiPaymentOptions` booleans default to false; all Multi-Payment capabilities remained disabled.
- Phase 2 remains CLOSED — LOCKED — OUT OF SCOPE; M4c is not implemented.

## Implemented components

### Database and migration

- Added `PaymentPlan` and `PaymentPlanInstallment`; added nullable `Order.PaymentMode`, `Order.ActivePaymentPlanId`, and `PaymentAttempt.PaymentPlanInstallmentId`.
- Added EF Core mappings, ownership alternate keys and composite FKs, declared bank-product ownership FK, Split different-bank filtered uniqueness, active plan/attempt filtered indexes, and documented CHECK constraints. Delete behaviors use `NO ACTION` where required.
- M4b migration ID `20261215234208_AddMultiPaymentPlans` is recorded in the isolated database. Its rollback guard refuses rollback when plan or installment rows exist and does not remove M4a tables.
- Migration consistency and SQL Server migration tests passed. The model snapshot contains the M4b model and migration verification found no unexpected history state.

### Schedule, plan checkout, and payment lifecycle

- `PaymentScheduleCalculator` uses integer minor units, exact-total remainder allocation, UTC dates, and approved SNPL limits: 1,000 EGP minimum, 2–4 total installments including down payment, 25% minimum down payment, 14-day maximum repayment interval, and 48-hour grace period.
- Split validation enforces 50 EGP minimum per leg, exact total, two distinct declared active banks, and active product ownership under each bank.
- Order creation persists the plan and installments atomically with the order and inventory reservation. SNPL preview and owner-scoped plan reads are implemented.
- Added installment-specific attempt registration through existing `PaymentService`, `PaymentRepository`, and `StripePaymentGateway`; it uses independent attempts and Checkout Sessions, idempotency, strict order/plan/installment/amount validation, Stripe metadata validation, and sequential Split eligibility.
- Provider reconciliation creates a separate immutable Charge transaction per successful installment, updates installment and plan status under existing SQL transaction/locking behavior, and blocks fulfillment until every installment is verified paid and full settlement is reached. Duplicate reconciliation does not add duplicate transactions. A late collection after cancellation/expiration is routed to review by the existing settlement protection.
- Added plan-aware refund reservation/approval protection: refunds remain on the existing per-Charge refund engine and are blocked while a plan is active or collectible exposure remains.
- Added Admin plan list and cancellation endpoints. Reads use `FinancialRefundRead`; cancellation uses `FinancialRefund`. Cancellation requires terminally evidenced provider attempts, then atomically cancels unpaid installments, marks the order canceled, and restores reserved stock once. It does not create refunds or alter captured ledger entries.

### Flutter

- Checkout now exposes Single, Split, and SNPL choices. Split uses the M4a directory selectors, customer-declared bank disclaimer, amount validation, and derived second amount. SNPL requests a server-generated schedule preview.
- After order creation, Flutter obtains the persisted plan and creates the first installment attempt using stable order/installment idempotency keys. It supports authenticated Pay Now for eligible installments, partial-payment return messaging, and plan/installment progress in order details.
- Existing Single checkout and Stripe return paths remain available. No M4c notifications or anonymous payment links were added.

## API endpoints implemented

- `POST /api/orders/snpl-preview`
- `POST /api/orders` with optional `paymentPlan`; omission preserves Single behavior
- `GET /api/orders/{orderId}/payment-plan` (owner-scoped)
- `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts` (authenticated, owner-scoped)
- `GET /api/admin/payment-plans` (`FinancialRefundRead`)
- `POST /api/admin/orders/{orderId}/payment-plan/cancel` (`FinancialRefund`)

These contracts compile and the repository/service paths are exercised by focused tests. No live API runtime session was started for this task.

## Verification results

### Build and static checks

- `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` — **PASS**, 0 warnings, 0 errors (after the final backend changes).
- `flutter analyze --no-pub` — **PASS**, no issues found.
- `git diff --check` — **PASS**, no whitespace errors; Git emitted only Windows LF-to-CRLF advisories for existing edited C# files.

### Backend tests

- Focused SQL run: `SqlServerMigrationVerificationTests`, `SqlServerMultiPaymentPlanTests`, `SqlServerMultiPaymentWorkflowTests`, and `SqlServerPaymentLifecycleTests` — **28 passed, 0 failed, 0 skipped**. Verified M4b ownership/legacy NULL/index constraints, migration history, sequential Split attempt creation and settlement via the existing fake provider/reconciliation path, and payment lifecycle regressions.
- Focused SQL refund/webhook run: `SqlServerRefundFoundationTests`, `PaymentWebhookRetryPolicyTests`, `SqlServerWebhookInboxTests`, and `SqlServerWebhookRecoveryTests` — **20 passed, 0 failed, 0 skipped**. This is regression evidence; it is not a plan-specific refund/webhook end-to-end proof.
- Final SQL workflow run: `SqlServerMultiPaymentWorkflowTests` — **2 passed, 0 failed, 0 skipped**, including sequential Split settlement and `AdminPlanCancellationReleasesReservationAtomicallyAndOnlyOnce`.
- `PaymentScheduleCalculatorTests` and `PaymentPlanSettlementTests` — **11 passed, 0 failed, 0 skipped** in the earlier focused run; the full suite also exercised these tests.
- Full backend suite: `dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --logger "console;verbosity=minimal"` — **313 passed, 1 failed, 0 skipped**. The failure is the unchanged `InventoryReservationPolicyTests.ProtectedOrdersAreFilteredBeforeBatchLimit`: EF InMemory throws a duplicate tracked `Order` key while adding that test's fixture (`InventoryReservationPolicyTests.cs:105`). It is unrelated to SQL Server and was not altered or suppressed.

### Flutter tests

- Focused tests: `multi_payment_checkout_test.dart`, `checkout_repository_test.dart`, `hosted_checkout_widget_test.dart`, `stripe_return_test.dart`, `orders_integration_test.dart` — **48 passed, 0 failed, 0 skipped**.
- Full Flutter suite: `flutter test --no-pub --reporter expanded` — **424 passed, 0 failed, 1 skipped**. The skipped test is an existing platform-specific skip; it was not presented as a pass.

### SQL Server identity and cleanup

The read-only identity query returned `ServerName = AmirMohamed` and `DatabaseName = GearixCheckoutIntegrationTest`. M4a/M4b migration IDs were confirmed in `dbo.__EFMigrationsHistory`. The before/after financial and order counts listed above match. No test-owned plan, installment, or order fixtures remained. The cancellation test's temporary inventory reservation was restored to its baseline in targeted cleanup.

## Not verified / remaining acceptance blockers

1. No Stripe TEST MODE Checkout Session was created. Therefore actual Stripe account/session behavior and a complete Split or SNPL browser checkout were not verified.
2. The Split SQL workflow used a fake gateway and repository reconciliation; it did not submit signed plan-specific webhook events. Plan-specific duplicate/out-of-order webhook metadata and settlement cases remain unverified.
3. SNPL schedule and generic settlement logic have unit coverage, but no SQL-backed down-payment -> reservation-extension -> subsequent installment -> final settlement lifecycle test was executed.
4. Flutter tests verify repository idempotency and existing checkout/order regressions. Dedicated widget tests for selecting Split banks/products, SNPL preview display, Arabic plan UI, and installment payment in Order Details remain absent.
5. Admin authorization route behavior has not been exercised through API integration tests. The controller uses the existing financial read/write policies, but route-level 401/403 verification remains outstanding.
6. The complete backend suite has one failing InMemory fixture test as recorded above. Its local test fixture needs separate correction and rerun; no financial assertion was weakened.
7. Plan-aware refund rejection is not yet covered by a dedicated SQL test with an active/unresolved plan, although the existing refund foundation SQL regression suite passes.

## M4c boundary and decision

No notification outbox, worker, email sender, SMTP/provider integration, resend operation, or anonymous installment link has been implemented. M4b is **IMPLEMENTED BUT PARTIALLY VERIFIED**. Keep all Multi-Payment flags false. Do not begin M4c until the remaining M4b acceptance blockers above are verified.

## Files changed or created in this continuation

- `Shopify-Backend-API/Shopify.Api/Controllers/AdminPaymentPlansController.cs` (new)
- `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs`
- `docs/M4B_MULTI_PAYMENT_PLANS_IMPLEMENTATION_REPORT.md`

Earlier M4a/M4b files listed in prior workspace status remain preserved and are not repeated here.
## Files changed or created in the M4a/M4b worktree

The preserved worktree contains the following modified or untracked M4a/M4b files (including work that predated this final continuation):

- `Shopify-Backend-API/Shopify.Api/Controllers/AdminPaymentPlansController.cs` (new)
- `Shopify-Backend-API/Shopify.Api/Controllers/EgyptianBankDirectoryController.cs` (new)
- `Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs`
- `Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs`
- `Shopify-Backend-API/Shopify.Api/Program.cs`
- `Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderCheckoutRequest.cs`
- `Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderResponses.cs`
- `Shopify-Backend-API/Shopify.Application/Services/EgyptianBankDirectoryContracts.cs` (new)
- `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentScheduleCalculator.cs` (new)
- `Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs`
- `Shopify-Backend-API/Shopify.Application/Services/StripePaymentReferenceValidator.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/EgyptianBankDirectoryTests.cs` (new)
- `Shopify-Backend-API/Shopify.Auth.Tests/OrderCheckoutServiceTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentPlanSettlementTests.cs` (new)
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentScheduleCalculatorTests.cs` (new)
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerEgyptianBankDirectoryTests.cs` (new)
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentPlanTests.cs` (new)
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs` (new)
- `Shopify-Backend-API/Shopify.Domain/Entities/EgyptianBankCardProduct.cs` (new)
- `Shopify-Backend-API/Shopify.Domain/Entities/EgyptianBankDirectoryEntry.cs` (new)
- `Shopify-Backend-API/Shopify.Domain/Entities/Order.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentAttempt.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentPlan.cs` (new)
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentPlanInstallment.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215224825_AddEgyptianBankDirectory.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215224825_AddEgyptianBankDirectory.Designer.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215234208_AddMultiPaymentPlans.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215234208_AddMultiPaymentPlans.Designer.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/EgyptianBankDirectoryRepository.cs` (new)
- `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/RefundRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs`
- `lib/data/repositories/checkout_repository.dart`
- `lib/models/order_summary.dart`
- `lib/screens/checkout/checkout_screen.dart`
- `lib/screens/checkout/stripe_return_screen.dart`
- `lib/screens/orders/order_details_screen.dart`
- `scripts/windows/common.ps1`
- `scripts/windows/test-scripts.ps1`
- `test/multi_payment_checkout_test.dart` (new)
- `docs/M4A_EGYPTIAN_BANK_DIRECTORY_IMPLEMENTATION_REPORT.md` (new)
- `docs/M4B_MULTI_PAYMENT_PLANS_IMPLEMENTATION_REPORT.md`
- `docs/MULTI_PAYMENT_ARCHITECTURE_AND_IMPLEMENTATION_PLAN.md` (new in this worktree)

No commit or push was made.

---

## Continuation Verification Addendum — 2026-12-17

This addendum preserves the historical M4b findings above and records the later Scope A continuation. The M4b report's earlier partial-verification statement is retained as historical evidence. New evidence below does not claim a real customer SNPL completion or activate fulfillment.

### Additional implementation

- Added SQL-backed SNPL workflow coverage for independently settling the down payment and remaining installment. The first verified collection leaves the plan Active, `Order.PaymentStatus = PartiallyPaid`, and `Order.Status = PendingPayment`. The final exact collection completes the plan and produces Paid/Confirmed state only at the full captured total.
- Added the M4c durable `PaymentNotifications` outbox, leasing repository, bounded retry/dead-letter handling, development-only file preview sender, and gated Admin history/resend APIs.
- Added a customer-safe suppression check before dispatch. Due/overdue messages are canceled if the installment is no longer Unpaid or its plan is no longer Active.
- Added an Admin Payment Plans view with installment progress and notification history. Resend and cancel controls are visible only to actors with the existing financial write permission. FinancialAudit remains read-only.
- Fixed an existing InMemory test fixture that assigned duplicate default Order IDs. This was a test-fixture correction, with its original query/batch assertions preserved.

Files changed for this continuation include:

- `Shopify-Backend-API/Shopify.Api/Controllers/AdminPaymentPlansController.cs`
- `Shopify-Backend-API/Shopify.Api/Program.cs`
- `Shopify-Backend-API/Shopify.Api/Services/PaymentNotificationWorker.cs`
- `Shopify-Backend-API/Shopify.Application/Services/PaymentNotificationContracts.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/InventoryReservationPolicyTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentNotificationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentNotificationTests.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentNotification.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261217130718_AddPaymentNotificationsOutbox.cs` and its generated designer
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationOutbox.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationRepository.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs`
- `lib/data/repositories/admin_dashboard_repository.dart`
- `lib/l10n/app_ar.arb`
- `lib/l10n/app_en.arb`
- `lib/l10n/generated/app_localizations.dart` and generated locale files
- `lib/screens/admin/admin_dashboard_screen.dart`
- `test/admin_dashboard_test.dart`
- `docs/M4B_MULTI_PAYMENT_PLANS_IMPLEMENTATION_REPORT.md`

The API project User Secrets were updated only for the five MultiPayment boolean flags, all set to `false`. No values from the secret store are included in this report.

### Migration and database evidence

- M4c migration `20261217130718_AddPaymentNotificationsOutbox` was applied to the already-existing isolated `GearixCheckoutIntegrationTest` database on local SQL Server `AmirMohamed` after reviewing the complete generated idempotent SQL and guarded Down SQL.
- Reviewed SQL artifacts were `.artifacts/migrations/m4c-review.sql` and `.artifacts/migrations/m4c-down-review.sql`. The forward script added only the notification outbox table, constraints, indexes, and migration-history row. The reverse script checks for notification evidence before dropping the table.
- The M4c `Down()` guard refuses rollback when notification evidence exists. No M4a tables were changed.
- Read-only post-run counts matched the pre-run baseline: Orders 12, PaymentAttempts 13, PaymentTransactions 10, PaymentPlans 3, PaymentPlanInstallments 7. PaymentNotifications was 0 after SQL test cleanup. Migration history contains the M4c ID.
- M4c was the only new migration applied. No historical order, payment, refund, webhook, or plan data was changed.

### Verification results

- Backend Release build: PASS, 0 warnings, 0 errors.
- Complete backend Release test suite against the verified isolated SQL Server database: 334 passed, 0 failed, 0 skipped.
- Flutter full suite: 452 passed, 0 failed, 1 intentionally skipped physical-Android networking test.
- `flutter analyze --no-pub`: PASS, no issues.
- `git diff --check`: PASS. Git emitted only line-ending normalization warnings for existing mixed-CRLF files.
- SQL migration/model consistency and migration verification tests passed as part of the backend suite.
- M4c SQL tests passed for outbox deduplication, concurrent claim fencing, retry timing, stale-lease rejection, masked notification history, and suppression after payment or plan cancellation.
- Admin Flutter tests passed for plan/installment visibility and the difference between financial write and read-only audit permissions.

### Current limits and final status

- Verification used the fake payment gateway and SQL Server integration fixtures. No new Stripe Session, payment, refund, webhook, fulfillment, or external email operation was performed.
- `DevelopmentFileEmailSender` is unit-tested with a temporary local file and refuses non-Development delivery. No SMTP or production sender is configured. `MultiPayment:NotificationsEnabled` is unset and therefore false.
- Persisted local values at the start of this continuation were `Payments:Enabled=true`, `Payments:SchemaReady=true`, and `MultiPayment:Enabled`, `SplitEnabled`, `SnplEnabled`, and `BankDirectoryEnabled` true. To honor the rollout gate, all five `MultiPayment` flags were then set to `false` in the Shopify.Api Development User Secrets. Final configuration inspection confirmed all five are false. `Payments` and `Refunds` values were left unchanged. The API was not restarted, so its currently running process may still hold the prior in-memory values until a controlled restart.
- The repository is not ready to be called fully end-to-end verified. No full real Stripe TEST MODE SNPL customer journey, notification-worker runtime delivery, or authenticated live Admin API flow was performed. The persisted MultiPayment flags are now all false. A controlled API restart is still required before treating the running process as having loaded those disabled values.
- Physical fulfillment architecture remains deferred and was not implemented.

**Continuation status: IMPLEMENTED BUT PARTIALLY VERIFIED.** Automated backend, SQL Server, Flutter, and localization gates pass. Full controlled SNPL and notification runtime evidence remains outstanding, so Multi-Payment is not declared complete or ready for an unqualified demonstration.
