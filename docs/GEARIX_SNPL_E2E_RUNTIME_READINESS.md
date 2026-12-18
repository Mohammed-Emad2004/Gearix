# SNPL runtime readiness

## PARTIALLY READY

Worker registration controls are implemented and tested. The configured Stripe key authenticated to the expected sandbox account with a non-live balance. SendGrid reports the configured sender verified. The shared database contains historical work, including the active plan for Order 4377. **Do not activate the proposed workers on the shared database.** The gates control whole workers and do not scope their queries to a test run.

No API, hosted worker, payment, email, migration or database write was executed. Read-only SQL and provider GET requests were used for this assessment. The SNPL journey remains untested.

## Worker isolation

Every worker starts its first cycle immediately when its runtime conditions are satisfied. All five registration switches below default to true when absent. A false value omits the hosted service. Controllers and payment services remain registered.

| Worker | Registration and runtime conditions | Records and effects |
| --- | --- | --- |
| OrderReservationExpirationService | `ReservationExpiration:WorkerEnabled` | Reads due orders, plans, installments, attempts and ledger evidence. Can expire eligible orders, change plans and installments, and restore product stock. Runs every 30 seconds. Funded plans can move to review. |
| PaymentReconciliationService | `PaymentReconciliation:WorkerEnabled`; loop requires `Payments:Enabled`, reconciliation requires `Payments:SchemaReady` | Reads due created, customer action, processing and unknown attempts. Provider reads can change attempts, orders, plans and ledger evidence. Counts review attempts. Interval `Payments:ReconciliationIntervalSeconds`, default 30. |
| PaymentWebhookRetryService | `PaymentWebhookRetry:WorkerEnabled`; loop requires `Payments:Enabled` and `Payments:SchemaReady` | Claims Received, Retry and expired Processing leases, then processes payment or refund evidence and updates inbox and financial records. NeedsReview is excluded from claims. Interval `Payments:WebhookPollIntervalSeconds`, default 5. |
| RefundReconciliationService | `RefundReconciliation:WorkerEnabled`; loop requires `Refunds:SchemaReady` | Every 30 seconds reads due dispatching, pending, unknown and expired reserved refund requests. Can update requests, refund evidence and order review state after provider reads. **Recovery is not gated by `Refunds:Enabled`.** External discovery additionally requires refunds enabled, account ID and positive discovery settings. Disable this worker explicitly for this test. |
| PaymentNotificationWorker | `PaymentNotifications:WorkerEnabled` plus `MultiPayment:Enabled`, `MultiPayment:SnplEnabled`, `MultiPayment:NotificationsEnabled`, `Payments:Enabled`, `Payments:SchemaReady` | Enqueues reminders, due and overdue notifications for active SNPL plans, claims eligible outbox records and updates delivery status. Can send email. Interval `PaymentNotifications:PollIntervalSeconds`, default 30. Even with SendGrid recipient filtering, enqueueing can affect historical plans. |

Disabling webhook retry leaves accepted signed events in the durable inbox without automatic settlement. Disabling payment reconciliation removes recovery for missed webhooks. Review pending attempts and inbox records explicitly before ending a controlled run and restore recovery on the isolated environment if needed. Disabled switches produce startup warnings. No automatic refund or payment rules were changed.

The existing `Refunds:Enabled` flag alone cannot isolate recovery. The new registration gate controls it without changing refund API authorization or business rules. Notification feature validation and API options remain independent of the worker gate.

## Configuration observed

The local Development configuration was evaluated from appsettings, Development appsettings if present, API User Secrets and environment overrides. Launch profile overrides and future process settings may differ.

| Key | Observed value or presence |
| --- | --- |
| `ReservationExpiration:WorkerEnabled` | Missing in inspected sources, so effective true. Supply false explicitly in the future process. |
| Four new worker switches | Missing, so default true subject to the worker conditions above. |
| `MultiPayment:Enabled` | true |
| `MultiPayment:SnplEnabled`, `MultiPayment:NotificationsEnabled` | false, false |
| `Payments:Enabled`, `Payments:SchemaReady`, `Payments:Provider` | true, true, Stripe |
| `Refunds:Enabled`, `Refunds:SchemaReady` | Missing, default false |
| `PaymentNotifications:EmailProvider` | SendGrid |
| `PaymentNotifications:SendGrid:ApiKey`, `FromAddress`, `AllowedRecipientEmail` | Present |
| `PaymentNotifications:SendGrid:FromName` | Missing, optional |
| `PaymentNotifications:ClientBaseUrl` | Present, absolute loopback HTTP URL |
| `Stripe:SecretKey`, `Stripe:WebhookSecret`, `Stripe:WebhookApiVersion` | Present |
| `Stripe:ExpectedAccountId` | Matches the account authenticated with the local key |
| `Stripe:WebhookSecretRotationConfirmed` | true |

## SendGrid

A read-only verified senders request returned one sender matching the configured FromAddress with verified true. The configured recipient is present. Its designation as the intended test mailbox requires operator confirmation. No email was sent or received.

SendGridEmailSender rejects messages whose recipient differs from AllowedRecipientEmail, and sends a single To recipient. The worker filters claims by that address when SendGrid is selected. A mismatched customer email will not receive mail. In Development, DevelopmentFile is selected only when configured as such or when the provider is absent and defaults to DevelopmentFile. The current explicit SendGrid selection uses the real sender if the notification worker is activated.

## Stripe and webhooks

The Stripe MCP account list contained Gearix and Gearix sandbox, both marked non-live. Its sandbox account ID matches the configured expected account. Read-only calls using the local configured key independently returned the matching account and a balance with livemode false. MCP access does not configure the local key or forwarding.

The local key could list two enabled non-live webhook endpoints at `/api/webhooks/stripe`. The active local ngrok tunnel matched one endpoint and forwarded to localhost:5221. That endpoint subscribed to checkout completion and expiry, payment intent success, failure and processing, and refund creation, update and failure. Its API version was 2026-11-18.endive. The other endpoint lacked refund subscriptions.

StripePaymentGateway verifies signatures using EventUtility.ConstructEvent with API version mismatch rejection. PaymentService rejects live events and persists accepted events to the inbox; the retry worker performs settlement. Payment creation uses stored provider idempotency keys. No signed event was delivered in this assessment. Matching the configured signing secret to the active endpoint and verifying a real signed delivery remain open. Check the configured API version against the installed SDK and the endpoint before activation. Stripe CLI was not found on PATH. The observed ngrok tunnel is an alternative, provided it is deliberately bound to the isolated API.

## Database preflight

Read-only connection reported server AmirMohamed and database GearixCheckoutIntegrationTest, configured through ConnectionStrings:CS with integrated authentication. The connection requested read-only intent. Migration history contained all ten repository migrations, through `20261217150808_AddInstallmentReminderNotification`. No migration was applied.

| Read-only observation | Result |
| --- | --- |
| Payment plans | 1 Active, 2 Completed, 1 Defaulted. Active plan belongs to Order 4377. |
| Payment attempts | 12 Succeeded, 3 Expired. No created, customer action, processing, unknown or review attempts found. |
| Webhook inbox | 31 Processed, 7 NeedsReview. No Received, Retry or Processing found. |
| Notification outbox | No records returned by status grouping. |
| Refund requests | No records returned by status grouping. |
| Expired pending reservations | One, Order 4377, PartiallyPaid. |
| Protected orders | 4375 Expired/PartiallyPaid, 4376 Confirmed/Paid, 4377 PendingPayment/PartiallyPaid. |

These are point-in-time observations, not a guarantee against subsequent writes. No historical records were processed. The read-only queries did not establish a full before/after ledger fingerprint.

## Remaining blockers

1. Whole-worker gates do not isolate the shared database. Provision an isolated database with test-owned data and the current schema, or implement and test per-run scoping of every affected worker before using the shared database. Do not enable the notification worker there.
2. Confirm the designated mailbox, endpoint signing secret, SDK version compatibility and signed delivery for the isolated target. The two existing endpoints do not prove the secret matches.
3. Verify that no other webhook destination sends duplicate events to the isolated API. Recheck tunnel target and database identity immediately before startup.
4. Decide how to handle unresolved evidence and missed webhooks when a worker is disabled. Payment reconciliation is recommended on an isolated database during the journey.

## Proposed Development settings

Use process-local overrides only. The following is a proposal for a later controlled run after isolation is verified. The settings were not applied during this assessment.

| Setting | Proposed value |
| --- | --- |
| ReservationExpiration:WorkerEnabled | false |
| PaymentReconciliation:WorkerEnabled | true |
| PaymentWebhookRetry:WorkerEnabled | true |
| RefundReconciliation:WorkerEnabled | false |
| PaymentNotifications:WorkerEnabled | true only on isolated data with the verified recipient |
| MultiPayment:Enabled, MultiPayment:SnplEnabled, MultiPayment:NotificationsEnabled | true only in the isolated process |
| Payments:Enabled, Payments:SchemaReady | true after schema and sandbox verification |
| Refunds:Enabled | false |

## Commands for the later controlled run

Run in a fresh PowerShell window only after provisioning the isolated database and configuring the matching sandbox webhook endpoint and signing secret. Supply `GEARIX_ISOLATED_CONNECTION` securely in that process beforehand. It must point to a dedicated database named `GearixSnplE2E_<unique>`. The guard checks the actual database using a read-only query. This example does not provision a database or change shared settings.

```powershell
Set-Location C:\Users\yamim\Gearix\Shopify-Backend-API
$cs = [System.Data.SqlClient.SqlConnectionStringBuilder]::new($env:GEARIX_ISOLATED_CONNECTION)
if ($cs.InitialCatalog -notmatch '^GearixSnplE2E_[A-Za-z0-9]+$') { throw 'Isolated database required' }
$cs.ApplicationIntent = [System.Data.SqlClient.ApplicationIntent]::ReadOnly
$db = [System.Data.SqlClient.SqlConnection]::new($cs.ConnectionString)
try {
    $db.Open()
    $cmd = $db.CreateCommand()
    $cmd.CommandText = 'SELECT DB_NAME()'
    if ($cmd.ExecuteScalar() -ne $cs.InitialCatalog) { throw 'Database identity mismatch' }
} finally { $db.Dispose() }
$env:ASPNETCORE_ENVIRONMENT = 'Development'
$env:ConnectionStrings__CS = $env:GEARIX_ISOLATED_CONNECTION
$env:ReservationExpiration__WorkerEnabled = 'false'
$env:PaymentReconciliation__WorkerEnabled = 'true'
$env:PaymentWebhookRetry__WorkerEnabled = 'true'
$env:RefundReconciliation__WorkerEnabled = 'false'
$env:PaymentNotifications__WorkerEnabled = 'true'
$env:MultiPayment__Enabled = 'true'
$env:MultiPayment__SnplEnabled = 'true'
$env:MultiPayment__NotificationsEnabled = 'true'
$env:Payments__Enabled = 'true'
$env:Payments__SchemaReady = 'true'
$env:Refunds__Enabled = 'false'
dotnet run --project Shopify.Api/Shopify.Api.csproj -c Release --no-launch-profile --urls http://localhost:5221
```

Before the final command, verify the isolated schema, account, sender, recipient, signing secret and forwarding target. Close this shell after the later run to discard its overrides. No command above was used to start the API in this assessment.

## Verification and files

Changes are in `Shopify.Api/Program.cs` and `Shopify.Auth.Tests/ControlledWorkerRegistrationTests.cs`, plus this report. Existing workspace changes were preserved.

From the backend directory, `dotnet test Shopify.Auth.Tests/Shopify.Auth.Tests.csproj -c Release --no-restore --filter "FullyQualifiedName~ControlledWorkerRegistrationTests|FullyQualifiedName~ReservationExpirationWorkerRegistrationTests" --logger "console;verbosity=minimal"` passed 16, failed 0, skipped 0. These tests use service collections and do not start a host or connect to SQL.

`dotnet build Shopify.Api/Shopify.Api.csproj -c Release --no-restore` succeeded with 0 warnings and 0 errors. SQL integration tests and runtime journeys were not run.
