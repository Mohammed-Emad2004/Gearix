# Gearix SNPL Controlled Preparation Report

**Status: PREPARATION COMPLETE — NOT END-TO-END VERIFIED**

## Summary

Read-only environment checks are complete. M4d was applied to the verified integration database through the guarded repository migration script and verified with a read-only SQL Server migration test. The local notification client origin was saved in API User Secrets. No feature flag was enabled, and the API was not restarted.

SendGrid delivery and Stripe webhook forwarding are not ready. The SendGrid key, sender, and dedicated test-recipient settings are absent. Stripe CLI is unavailable. No email, order, checkout session, payment, or webhook operation was performed.

## API process and database safety

- API process PID `26096` remained running from `2026-12-17 15:55:45` local time and listened on `127.0.0.1:5221`.
- The process was not stopped or restarted. It predates the User Secrets update and has not loaded the newly stored notification client origin.
- Read-only SQL identified server `AmirMohamed` and database `GearixCheckoutIntegrationTest` using the existing local Windows-authenticated configuration.
- Current M4c and M4d migration IDs are present in `dbo.__EFMigrationsHistory`.
- Persisted Stripe settings contain a `sk_test_` or `rk_test_` secret-key prefix, a webhook secret, a webhook API version, and loopback success/cancel URLs. The configured expected account ID matched the known sandbox account ID. Secret values were not displayed. No Stripe call was made, so the provider account was not independently re-verified during this phase.
- All Multi-Payment flags remain `false`. `Payments:Enabled` and `Payments:SchemaReady` remain `true`, with `Payments:Provider` set to Stripe. No payment or refund configuration was changed.

## Expired reservation and worker assessment

The only `PendingPayment` order whose reservation timestamp is expired is Order 4377. Its stored reservation expiry is `2026-12-17 12:18:30`. Read-only inspection showed `PaymentStatus=PartiallyPaid`, an active SNPL plan, one successful charge, and no nonterminal payment attempt. The plan expires `2027-01-02 11:48:30`.

The running reservation worker is registered unconditionally and begins a pass immediately on startup, then polls every 30 seconds. The repository’s ordinary reservation release path requires an unpaid order, no successful transaction, and no active plan. The SNPL expiration path requires the plan to have expired, or no successful charge together with an expired reservation. Order 4377 meets neither current selection path. Its plan is not yet expired and it has a successful charge. The read-only SNPL expiration-candidate query returned zero rows.

Order 4375 was observed read-only as `Expired` and `PartiallyPaid`. Order 4377 remained `PendingPayment` and `PartiallyPaid`. Neither order was modified. The M4d migration touches only the `PaymentNotifications` type constraint and migration history.

There were zero nonterminal payment attempts, zero webhook events in `Received`, `Processing`, or `Retry`, zero pending/processing/failed notification rows, and zero existing `InstallmentReminder` rows at preflight. The five persisted Multi-Payment flags were all false, so the notification worker’s registration gate was closed. No API restart occurred.

## M4d migration evidence

The idempotent script from M4c to M4d was reviewed before application. It contains one transaction that drops and recreates `CK_PaymentNotifications_Type` with `InstallmentReminder`, then inserts the M4d history row. It contains no order, inventory, payment, refund, or notification-row transformations.

The guarded `scripts/windows/init-database.ps1 -ConfirmDatabaseName GearixCheckoutIntegrationTest` runner verified the database identity before executing each SQL batch. M4d was the only pending migration. The runner completed successfully.

Read-only verification confirmed:

- `20261217150808_AddInstallmentReminderNotification` is in migration history.
- `CK_PaymentNotifications_Type` allows `InstallmentReminder`.
- The constraint is enabled and trusted.
- Zero persisted notification rows use unsupported types.
- `SqlServerMigrationVerificationTests.RecordedMigrationsHaveExpectedSchemaAndRollbackGuards` passed. Its source performs schema and history reads and generated-script inspection only.

The reviewed SQL artifact is [`.artifacts/m4d-installment-reminder-idempotent.sql`](../.artifacts/m4d-installment-reminder-idempotent.sql). The rollback review script is [`.artifacts/m4d-installment-reminder-down.sql`](../.artifacts/m4d-installment-reminder-down.sql). The rollback refuses to remove the reminder type while reminder evidence exists.

## Notification configuration

The approved local Flutter Web origin is `http://localhost:5300`, matching `scripts/windows/run-flutter.ps1` and the existing CORS origin. This value is now stored as `PaymentNotifications:ClientBaseUrl` in the Shopify.Api User Secrets. The API process was not restarted, so this value is persisted but not loaded by the running process. No Flutter Web server was listening on port 5300 during inspection.

SendGrid configuration is incomplete. The following are not configured in local settings:

- `PaymentNotifications:EmailProvider`
- `PaymentNotifications:SendGrid:ApiKey`
- `PaymentNotifications:SendGrid:FromAddress`
- `PaymentNotifications:SendGrid:AllowedRecipientEmail`

The API key, a verified sender address, and an explicitly selected test-recipient address are needed before SendGrid can be selected. No recipient was invented. The sender code filters claimed messages to exactly the configured allowed recipient when SendGrid is selected. With all flags disabled and no pending notification rows, no historical notification can be dispatched by this preparation.

The existing notification worker performs an immediate enqueue-and-claim cycle when registered. A later restart with the required notification gates enabled will therefore begin processing immediately. In SendGrid mode, only rows for the configured test recipient are claimable. The worker must not be enabled with DevelopmentFile mode for a run that might create notifications addressed to historical customers, even though that mode writes previews rather than sending mail.

## Stripe CLI and webhook forwarding

`stripe` is not installed or on PATH. Stripe’s official Windows installation command is `winget install Stripe.StripeCLI`. [Stripe CLI installation](https://github.com/stripe/stripe-cli)

After installing and authenticating against the intended sandbox account, the forwarding command is:

```powershell
stripe login
stripe listen --events payment_intent.succeeded,checkout.session.completed,payment_intent.payment_failed,checkout.session.expired --forward-to http://127.0.0.1:5221/api/webhooks/stripe
```

The listener defaults to test mode. Do not add `--live`.

The route is defined by `Shopify.Api/Controllers/PaymentsController.cs`. The CLI listener will provide a webhook signing secret. Store it through the secure local configuration mechanism without printing it. Stripe’s CLI documentation describes listener forwarding and local endpoints. [Stripe CLI listen command](https://github.com/stripe/stripe-cli/wiki/Listen-command)

## Remaining blockers

1. SendGrid API key, verified sender, and owner-selected dedicated test recipient are missing.
2. Stripe CLI installation and sandbox-account authentication remain outstanding.
3. The running API predates the User Secrets client-origin update and the implementation build. It must be deliberately restarted to load the new code and configuration.
4. Enabling the minimum SNPL notification gates requires explicit approval. The current API has Payments enabled, so payment reconciliation and webhook retry workers also run immediately after startup. Reservation expiration also runs immediately. Current preflight found no eligible expiration candidate, no nonterminal attempts, and no retryable webhook events, while Order 4377 remains excluded by its successful charge and future plan expiry.
5. A dedicated new test order and actual email/Stripe Test Mode actions require the separately authorized runtime phase. Orders 4375 and 4377 must remain excluded.

## Subsequent runtime commands

The API startup script is `scripts/windows/run-backend.ps1`. The active PID must not be terminated until a controlled restart is approved. Restarting it will reload the code and settings, run reservation expiration immediately, run payment reconciliation and webhook retry immediately because payments are enabled, and register the notification worker only if all notification gates are enabled. The notification worker will enqueue and claim immediately. No restart was performed.

After credentials and the test recipient are configured and restart approval is recorded, the exact local restart sequence is:

```powershell
Stop-Process -Id 26096
.\scripts\windows\run-backend.ps1 -Urls http://127.0.0.1:5221
```

Do not run this sequence as part of preparation. PID `26096` is the existing API process.

After SendGrid credentials and recipient are securely configured, the provider selection command is:

```powershell
dotnet user-secrets set PaymentNotifications:EmailProvider SendGrid --project Shopify.Api/Shopify.Api.csproj
```

The associated settings must be stored under the exact keys listed above. Supply the API key from a secure local secret source and do not put its value in chat, a tracked file, or a command transcript.

Only after approval, the minimum SNPL notification gates for a later runtime run are:

```powershell
dotnet user-secrets set MultiPayment:Enabled true --project Shopify.Api/Shopify.Api.csproj
dotnet user-secrets set MultiPayment:SnplEnabled true --project Shopify.Api/Shopify.Api.csproj
dotnet user-secrets set MultiPayment:NotificationsEnabled true --project Shopify.Api/Shopify.Api.csproj
```

Split, Bank Directory, and unrelated feature flags are not required for the SNPL notification journey and should remain disabled. After the approved restart, install and authenticate Stripe CLI, start the listener above, verify the test account and signing secret, then create one new test-customer SNPL order and complete the signed Test Mode journey. Do not include Orders 4375 or 4377.

## Final safety state

- M4d was applied only to `GearixCheckoutIntegrationTest` through the guarded initializer.
- No payment, refund, checkout, email, webhook replay, fulfillment, or inventory operation was performed.
- No Multi-Payment flag was changed.
- No API or worker was stopped or restarted.
- Orders 4375 and 4377 were read only and remain unmodified by this preparation.
- The task is **PREPARATION COMPLETE**. It is **NOT END-TO-END VERIFIED**.
