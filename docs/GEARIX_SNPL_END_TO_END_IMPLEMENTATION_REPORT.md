# Gearix SNPL End-to-End Implementation Report

**Status: IMPLEMENTED — PARTIALLY VERIFIED**

## Executive summary

The M4c notification scheduler now generates pre-due, due, and overdue outbox items with stable deduplication keys and batch selection that can drain backlogs. A SendGrid v3 sender is implemented behind explicit configuration, while Development file previews remain the default. The Admin notification history now exposes the provider message reference.

The implementation is not end-to-end verified. The new M4d schema migration has been generated and reviewed but not applied. SQL Server integration tests were not run because the existing API is active against the shared integration database and the read-only preflight found one expired reservation that its startup reservation worker may process. Multi-Payment flags remain disabled, the notification worker is not active, notification client URL and SendGrid configuration are not available, and Stripe CLI is not installed. No email, Stripe request, signed webhook, order, payment, or database write was performed.

## 1. Implemented changes

### Scheduler and transactional outbox

- Added `InstallmentReminder`, scheduled for 48 hours before the stored due time.
- Schedule-created notifications continue to be enqueued in the same transaction as SNPL order and plan creation.
- Verified installment settlement continues to enqueue its receipt in the payment settlement transaction.
- The scheduler now selects reminder, due, and overdue candidates independently. Existing notification types are filtered out before each batch limit is applied, so already-enqueued old rows cannot occupy every batch indefinitely.
- An installment approaching its due date after a missed poll is enqueued with the original reminder timestamp. Because that timestamp is in the past, the next worker claim can catch it up. Due and overdue events are also recovered after missed polling cycles.
- Only Active SNPL plans, PendingPayment orders, and Unpaid installments are eligible. Paid installments are excluded. Completed, canceled, defaulted, and other non-Active plans are excluded by the plan status predicate.
- Existing deduplication keys and the database unique index remain the source of duplicate prevention. Concurrent unique-key collisions continue to be handled safely.
- Reminder, due, and overdue content is revalidated before delivery. A paid installment or plan that is no longer Active is canceled from dispatch.
- Existing SQL Server `UPDLOCK` / `READPAST` / `ROWLOCK` lease claiming remains unchanged.

Notification lifecycle:

| Type | Creation point | Scheduled time | Delivery behavior |
|---|---|---|---|
| `SnplScheduleCreated` | Atomic plan/order creation | Creation time | Worker claims and sends after creation |
| `InstallmentReminder` | First poll within 48 hours before due | Due time minus 48 hours | Missed reminder is claimable immediately on the next poll |
| `InstallmentDue` | Due time or later | Stored due time | Missed due event is claimable immediately |
| `InstallmentOverdue` | After grace end | Stored grace end | Missed overdue event is claimable immediately |
| `InstallmentPaidReceipt` | Verified ledger settlement | Settlement time | Enqueued only by verified settlement code |
| `PlanCanceled` | Existing authorized plan cancellation | Cancellation time | Existing event; no new cancellation policy added |

Scheduling creates durable outbox rows. Sending remains a separate worker action. The worker performs the initial poll on startup and then polls at its configured interval. The worker is registered only when the required payment and Multi-Payment notification flags are enabled.

### Real email provider integration

- Added a SendGrid v3 Mail Send adapter using `HttpClient` and the existing `IEmailSender` abstraction.
- The adapter sends both plain-text and HTML alternatives, includes a notification correlation value, uses a configured verified sender, and records `X-Message-Id` when returned.
- Provider credentials and sender details are configuration values. No credential is hardcoded or written to the repository.
- Development file previews remain available and remain the default. Production still has no implicit sender. SendGrid selection is explicit.
- SendGrid delivery is restricted to one configured `AllowedRecipientEmail`. The worker filters claims to that recipient, so pending historical customer notices are not dispatched by a test configuration.
- Provider errors do not expose response bodies. Existing bounded retry and DeadLetter handling remains in the worker. HttpClient timeout is bounded at 20 seconds.
- No SendGrid call was made. The SendGrid payload and recipient restriction were tested with mocked HTTP.

Configuration keys supported by the implementation are:

- `PaymentNotifications:EmailProvider`
- `PaymentNotifications:SendGrid:ApiKey`
- `PaymentNotifications:SendGrid:FromAddress`
- `PaymentNotifications:SendGrid:FromName`
- `PaymentNotifications:SendGrid:AllowedRecipientEmail`
- Existing `PaymentNotifications:ClientBaseUrl`

SendGrid's official API documents a JSON Mail Send endpoint with bearer API-key authentication and content alternatives. [SendGrid Mail Send API](https://www.twilio.com/docs/sendgrid/api-reference/mail-send/mail-send)

An uncertain timeout after provider acceptance may still result in a duplicate email on retry. The outbox prevents duplicate logical notification rows and leases concurrent workers, while the provider message identifier supports later tracing. SendGrid Mail Send does not provide a verified exactly-once guarantee in this implementation.

### Admin monitoring

- Existing read-only plan and notification history APIs and role policies were retained.
- Admin notification history now returns and displays `ProviderMessageId` when available, alongside the existing type, status, masked recipient, attempt count, scheduling/sent time, and safe failure code.
- Read access remains `FinancialRefundRead`. Resend remains `FinancialRefund`. This work did not grant new roles.
- The Flutter Admin Dashboard mock-backed widget test verifies provider message reference display and existing resend affordance. Live API authorization was not exercised.

## 2. Migration and database changes

Generated migration:

- ID: `20261217150808_AddInstallmentReminderNotification`
- File: `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261217150808_AddInstallmentReminderNotification.cs`
- Designer and model snapshot were generated by EF Core tooling.
- The migration only replaces the `CK_PaymentNotifications_Type` check constraint to allow `InstallmentReminder`.
- Its rollback checks for `InstallmentReminder` evidence and refuses to remove the new type while such rows exist.

The idempotent review script is at [`.artifacts/m4d-installment-reminder-idempotent.sql`](../.artifacts/m4d-installment-reminder-idempotent.sql). It contains a transaction, drops and recreates that single check constraint, and inserts the migration history row. It contains no table drops or data transformations.

`dotnet ef migrations has-pending-model-changes` reported no model changes after migration generation. **M4d was not applied.** No database records or schema were modified.

## 3. Stripe payment lifecycle

Existing Stripe Checkout, signed webhook verification, exact persisted-amount settlement, immutable payment transaction recording, and receipt enqueueing were preserved. No Stripe code or financial settlement behavior was changed.

Runtime evidence is unavailable. Stripe CLI was not found, so webhook forwarding was not prepared and no signed runtime webhook was observed. The current API webhook route is `POST /api/webhooks/stripe`. The Development launch profile lists port `5221`. Stripe documents CLI installation and `listen --forward-to` forwarding. [Stripe CLI installation](https://github.com/stripe/stripe-cli/wiki/Installation), [Stripe CLI listen command](https://github.com/stripe/stripe-cli/wiki/Listen-command)

After the database and worker safety prerequisites are resolved, the forwarding command can be:

```powershell
stripe listen --events payment_intent.succeeded,checkout.session.completed,payment_intent.payment_failed,checkout.session.expired --forward-to http://localhost:5221/api/webhooks/stripe
```

The listener-provided webhook secret must be entered through a secure local configuration mechanism. No secret or test account was used in this task.

## 4. Runtime safety and Admin status

The existing read-only preflight identified the expected integration database and M4a/M4b/M4c migration/schema state. It also found one expired reservation and an already-running API process with the reservation expiration worker registered. That process was not stopped or restarted. SQL Server test fixtures write and clean up their own rows, and therefore were not run against this shared database while the worker and overdue reservation remained present.

The inspected Development configuration had Multi-Payment flags disabled. `PaymentNotifications:ClientBaseUrl` and SendGrid test-recipient/provider configuration were not available. The notification worker was therefore not active. Configuration and User Secrets were not changed.

Admin routes remain:

- `GET /api/admin/payment-plans` — `FinancialRefundRead`
- `GET /api/admin/payment-plans/{paymentPlanId}/notifications` — `FinancialRefundRead`
- `POST /api/admin/payment-notifications/{notificationId}/resend` — `FinancialRefund`
- `POST /api/admin/orders/{orderId}/payment-plan/cancel` — `FinancialRefund`

Routes also require the applicable Multi-Payment or notification feature gates. No live authorization request was sent.

## 5. Files changed for this task

- `Shopify-Backend-API/Shopify.Api/Program.cs` — sender selection, safe configuration validation, and bounded SendGrid HttpClient.
- `Shopify-Backend-API/Shopify.Api/Services/PaymentNotificationWorker.cs` — dedicated-recipient claim filtering and reminder composition.
- `Shopify-Backend-API/Shopify.Api/Services/SendGridEmailSender.cs` — new configured SendGrid adapter.
- `Shopify-Backend-API/Shopify.Application/Services/PaymentNotificationContracts.cs` — provider options and Admin response contract.
- `Shopify-Backend-API/Shopify.Domain/Entities/PaymentNotification.cs` — reminder type constant.
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs` — reminder type check constraint in the model.
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationOutbox.cs` — scheduled timestamp support.
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationRepository.cs` — scheduler fairness, 48-hour reminders, due/overdue recovery, status revalidation, recipient filtering, and provider ID projection.
- `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs` — preserved the existing outbox call with its cancellation token after adding scheduled-time support.
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261217150808_AddInstallmentReminderNotification.cs` and generated designer/snapshot — additive M4d schema change and protected rollback.
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentNotificationTests.cs` — mock sender, content, allow-list, and safe provider error tests.
- `Shopify-Backend-API/Shopify.Auth.Tests/PaymentNotificationSchedulerTests.cs` — in-memory scheduler backlog, duplicate, missed-poll, paid suppression, and completed-plan tests.
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentNotificationTests.cs` — SQL Server backlog, scheduler timing, and existing concurrent lease test coverage.
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs` — M4d history, constraint, and rollback-guard verification expectations.
- `lib/data/repositories/admin_dashboard_repository.dart` — optional provider message ID parsing.
- `lib/screens/admin/admin_dashboard_screen.dart` — provider message reference display.
- `test/admin_dashboard_test.dart` — Admin display regression assertion.

The repository already contained extensive uncommitted and untracked work before this task. Those pre-existing changes were preserved and are not attributed to this implementation.

## 6. Verification results

| Verification | Result |
|---|---|
| Release build using isolated output | PASS — 0 warnings, 0 errors |
| Focused notification/scheduler tests | PASS — 14 passed, 0 failed |
| SQL Server notification/migration tests | NOT RUN — 3 tests were skipped by the absent test-connection setting; shared database unsafe with live reservation worker and overdue reservation |
| EF Core pending model changes | PASS — none |
| Idempotent migration script review | PASS — one check constraint plus migration history only |
| Flutter Admin Dashboard widget tests | PASS — 5 passed |
| `flutter analyze --no-pub` | PASS — no issues |
| `git diff --check` | PASS — no whitespace errors; Git emitted line-ending normalization warnings for pre-existing modified files |
| Stripe Test Mode checkout/webhook | NOT VERIFIED — no Stripe API request or checkout was created |
| SendGrid delivery | NOT VERIFIED — no provider request or email was sent |
| Admin live authorization | NOT VERIFIED — source and mocked UI only |

The combined focused backend test command discovered 17 tests, with 14 passed and 3 SQL Server tests skipped. The SQL tests require the shared database connection and perform fixture writes/cleanup, so they were not enabled.

## 7. Remaining limitations and next actions

1. Resolve the safe test window for the one overdue reservation while preserving the current API process and historical records. Do not restart or run write fixtures until its impact is understood.
2. Review and apply M4d only after verifying exact database identity, migration history, and the generated SQL in the intended safe window.
3. Configure a dedicated test recipient, SendGrid credentials, sender identity, and authenticated client base URL through secure environment-specific configuration. These values remain absent/unconfigured in this work.
4. Install and authenticate Stripe CLI against the sandbox account, then forward only the four event types shown above. The CLI is currently unavailable.
5. After presenting the runtime test plan and receiving explicit approval, run a new test-customer SNPL flow. Do not involve Orders 4375 or 4377. Observe signed webhook settlement, notification dispatch, receipts, authenticated installment continuation, and final plan completion.
6. Run SQL Server integration and Admin authorization tests only after the safe test window and M4d schema are established.

## 8. Final safety statement

- No Stripe API request, checkout session, payment, or refund was initiated.
- No email was sent.
- No webhook was generated, replayed, or simulated against the API.
- No database migration was applied and no database record was changed.
- No feature flag, User Secret, or other configuration was changed.
- No API or worker was started, stopped, or restarted.
- Orders 4375 and 4377 were not used or modified.
- No fulfillment, inventory, or reservation operation was initiated by this work.

The implementation is ready for a controlled preparation phase, but the complete SNPL customer journey remains **PARTIALLY VERIFIED** until M4d is safely applied, the test recipient/provider and webhook forwarding are configured, SQL Server checks execute, and actual signed Stripe Test Mode and approved email evidence are collected.
