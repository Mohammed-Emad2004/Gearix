# Gearix — Payment Installment Notification & Scheduler Audit

**Audit Date:** 2026-12-18  
**Scope:** Strictly read-only audit of the Gearix (`Shopify-Backend-API` & `lib/`) SNPL installment notification and scheduling subsystem.  
**Constraints Respected:** No source code, migrations, database records, configuration, or User Secrets were modified; no emails, SMS/WhatsApp messages, or Stripe Checkout Sessions were sent or created; no secrets or full customer PII are exposed.

---

## Executive Summary

Gearix's SNPL installment notification system is implemented on top of an **ASP.NET Core `BackgroundService` (`PaymentNotificationWorker`) backed by a SQL Server transactional outbox (`dbo.PaymentNotifications`)**. It does **not** use Hangfire, Quartz.NET, Windows Task Scheduler, or external job runners, and it currently supports **email only** (zero SMS, WhatsApp, or push integrations exist).

Payment collection follows **Option B (Authenticated In-App Deep Links + On-Demand Stripe Checkout Sessions)**: emails link to `{ClientBaseUrl}/#/orders/{OrderId}` inside the authenticated Flutter app rather than embedding raw Stripe URLs or anonymous payment tokens. Stripe Checkout Sessions are created or reused only when the signed-in customer initiates payment for an unpaid installment.

Live read-only verification against `GearixCheckoutIntegrationTest` confirms the outbox is operational (`12` historical notifications all `Sent`: `3` `SnplScheduleCreated`, `1` `InstallmentReminder`, `3` `InstallmentDue`, `5` `InstallmentPaidReceipt`). It also reveals why developers cannot trigger a reminder/due email immediately for an active test order such as **Order `4377`**: its unpaid Installment `#2` (`DueAtUtc = 2026-12-24 11:48:30Z`) and Installment `#3` (`DueAtUtc = 2026-12-31 11:48:30Z`) are outside the **48-hour lead-time reminder window** (`InstallmentReminder`) and not yet due (`InstallmentDue`), while the existing admin endpoint `POST /api/admin/payment-notifications/{notificationId}/resend` can only clone an *already-existing* `PaymentNotification` row.

---

## 1. Scheduling Technology Identified

| Question | Verified Finding | Evidence |
|---|---|---|
| Scheduling mechanism | Built-in .NET `BackgroundService` + `PeriodicTimer` | `Shopify.Api/Services/PaymentNotificationWorker.cs` (`PaymentNotificationWorker : BackgroundService`, `PeriodicTimer(TimeSpan.FromSeconds(options.PollIntervalSeconds))`) |
| External job frameworks (Hangfire / Quartz.NET / Cron / Azure Functions) | **None** | Zero Hangfire/Quartz packages or job registrations anywhere in `Shopify-Backend-API` |
| State persistence across restarts | **Yes — SQL Server outbox (`dbo.PaymentNotifications`) + persisted schedule columns (`dbo.PaymentPlanInstallments.DueAtUtc`, `GraceEndsAtUtc`)** | `Shopify.Infrastructure/Persistence/AppDbContext.cs:270-315`; survives restarts because `PaymentNotificationWorker` scans `dbo.PaymentPlanInstallments` and `dbo.PaymentNotifications` on every tick |
| Worker registration & gating | Registered conditionally in DI via `AddControlledWorker<PaymentNotificationWorker>` when `notificationsEnabled` is `true` AND `PaymentNotifications:WorkerEnabled` (default `true` when omitted) is `true` | `Shopify.Api/Program.cs:40-49`, `302-335`, `392-401` |
| Polling frequency | **30 seconds** default (`PaymentNotificationOptions.PollIntervalSeconds = 30`, valid range `10..3600`) | `Shopify.Application/Services/PaymentNotificationContracts.cs:13`, `Program.cs:317` |
| Batch & lease defaults | `BatchSize = 25` (valid `1..100`), `LeaseSeconds = 120` (valid `30..600`), `MaximumAttempts = 6` (valid `1..12`) | `PaymentNotificationContracts.cs:14-16`, `Program.cs:318-319` |

### Worker Enablement Chain (`Program.cs:302-335`)

`PaymentNotificationWorker` starts **only** when **all** of the following hold:
1. `MultiPayment:Enabled == true`
2. `MultiPayment:SnplEnabled == true`
3. `MultiPayment:NotificationsEnabled == true`
4. `Payments:Enabled == true` and `Payments:SchemaReady == true`
5. `PaymentNotifications:WorkerEnabled` is not explicitly `false` (`IsWorkerEnabled` defaults to `true` via `configuration.GetValue<bool?>(key) ?? true`)
6. Delivery & origin validation passes (valid `ClientBaseUrl`, and either `EmailProvider == "DevelopmentFile"` in Development or complete `SendGrid` config including `ApiKey`, `FromAddress`, and `AllowedRecipientEmail`).

Note: `OrderReservationExpirationService` (`Shopify.Api/Services/OrderReservationExpirationService.cs`) is a separate 30-second `BackgroundService` gated by `ReservationExpiration:WorkerEnabled` that handles plan expiry/defaulting (`OrderCheckoutRepository.ExpireDueOrdersAsync`), not notification delivery.

---

## 2. Complete End-to-End Installment Notification & Payment Flow

```
1. Checkout Plan Creation
   OrderCheckoutService.PlaceOrderAsync -> ValidatePaymentPlanAsync -> PaymentScheduleCalculator.CalculateSnpl
        |
        v
2. Atomic SQL Persistence + Schedule Notification
   OrderCheckoutRepository.CreateOrderAtomicallyAsync
     - Persists Order (ActivePaymentPlanId) + PaymentPlan (ScheduledSnpl, Active) + PaymentPlanInstallments (Unpaid)
     - Calls PaymentNotificationOutbox.EnqueueAsync(..., SnplScheduleCreated, "plan:{planId:N}:schedule-created", ScheduledForUtc = nowUtc)
        |
        v
3. Periodic Detection (every 30s)
   PaymentNotificationWorker.ExecuteAsync -> ProcessBatchAsync
     - Calls IPaymentNotificationRepository.EnqueueDueAndOverdueAsync(nowUtc, BatchSize)
       Queries Active ScheduledSnpl plans on PendingPayment orders with Unpaid installments:
         * InstallmentReminder : DueAtUtc > nowUtc && DueAtUtc <= nowUtc.AddHours(48)
         * InstallmentDue      : DueAtUtc <= nowUtc
         * InstallmentOverdue  : GraceEndsAtUtc != null && GraceEndsAtUtc < nowUtc
        |
        v
4. Pessimistic SQL Lease Claim
   PaymentNotificationRepository.ClaimDueAsync(nowUtc, nowUtc + LeaseSeconds, BatchSize, recipientFilter)
     - SELECT TOP (batchSize) * FROM [dbo].[PaymentNotifications] WITH (UPDLOCK, READPAST, ROWLOCK) ...
     - Sets Status = Processing, LeasedUntilUtc = leaseUntilUtc, AttemptCount++, NextAttemptAtUtc = null
     - Returns PaymentNotificationDispatch with RowVersion
        |
        v
5. Pre-Send Applicability Re-Validation
   PaymentNotificationRepository.GetContentAsync(claim.Id)
     - For Reminder/Due/Overdue: requires Plan.Status == Active, Order.Status == PendingPayment,
       and target Installment.Status == Unpaid.
     - If null -> MarkCanceledAsync(claim, now, "notification_no_longer_applicable")
        |
        v
6. Email Composition (Option B Deep Link — no Stripe link in email)
   PaymentNotificationEmailComposer.Compose(claim, content, options.ClientBaseUrl)
     - Embeds bilingual summary + link: "{ClientBaseUrl}/#/orders/{OrderId}"
        |
        v
7. Provider Dispatch + Lease-Fenced Completion
   IEmailSender.SendAsync(message) [DevelopmentFileEmailSender | SendGridEmailSender | DisabledEmailSender]
     - On success: MarkSentAsync (checks Status == Processing && RowVersion == claim.RowVersion)
     - On failure: MarkFailedAsync (exponential backoff via PaymentNotificationRetryPolicy or DeadLetter at AttemptCount >= MaximumAttempts)
        |
        v
8. Customer In-App Payment Initiation (when customer opens link & taps Pay Now)
   Flutter OrderDetailsScreen -> CheckoutRepository -> POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts
     - PaymentService.CreateInstallmentPaymentAttemptAsync
     - PaymentRepository.RegisterInstallmentPaymentAttemptAsync (Serializable + UPDLOCK,HOLDLOCK on Order/Plan/Installment)
     - StripePaymentGateway.CreateCheckoutSessionAsync (or ValidatedResponseAsync reuses open unpaid CheckoutSessionReference)
        |
        v
9. Stripe Webhook Settlement -> Paid Receipt Notification
   POST /api/webhooks/stripe -> PaymentService.ProcessWebhookAsync -> PaymentRepository.ApplyAsync
     - Marks installment Paid, updates Order/Plan statuses, extends reservation if SequenceNumber == 1
     - If PlanType == ScheduledSnpl && newTransaction != null:
       PaymentNotificationOutbox.EnqueueAsync(..., InstallmentPaidReceipt, "inst:{installmentId:N}:paid:{txId:N}", ScheduledForUtc = nowUtc)
```

---

## 3. Relevant Source Files and Method Names

| Layer | File | Key Types & Methods |
|---|---|---|
| Host / Registration | [`Program.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Program.cs) | `IsWorkerEnabled`, `AddControlledWorker<T>`, `Main` (configuration binding & startup validation lines `241-335`, `392-401`) |
| Background Worker & Email Composer | [`PaymentNotificationWorker.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Services/PaymentNotificationWorker.cs) | `PaymentNotificationWorker.ExecuteAsync`, `ProcessBatchAsync`; `DisabledEmailSender.SendAsync`; `DevelopmentFileEmailSender.SendAsync`; `PaymentNotificationEmailComposer.Compose` |
| Production Email Provider | [`SendGridEmailSender.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Services/SendGridEmailSender.cs) | `SendGridEmailSender.SendAsync` |
| Admin Notification Endpoints | [`AdminPaymentPlansController.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/AdminPaymentPlansController.cs) | `Notifications` (`GET /api/admin/payment-plans/{paymentPlanId}/notifications`), `ResendNotification` (`POST /api/admin/payment-notifications/{notificationId}/resend`), `NotificationsEnabled` |
| Customer Installment Payment Endpoint | [`PaymentsController.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs) | `CreateInstallmentAttempt` (`POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts`) |
| Expiration Worker | [`OrderReservationExpirationService.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Services/OrderReservationExpirationService.cs) | `ExecuteAsync` (calls `IOrderCheckoutRepository.ExpireDueOrdersAsync`) |
| Contracts & Retry Policy | [`PaymentNotificationContracts.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentNotificationContracts.cs) | `PaymentNotificationOptions`, `IEmailSender`, `IPaymentNotificationRepository`, `PaymentNotificationRetryPolicy` (`GetNextAttemptUtc`, `IsDeadLetter`) |
| Schedule Calculator | [`PaymentScheduleCalculator.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentScheduleCalculator.cs) | `CalculateSnpl` (`MinimumSnplOrderMinor = 100_000`, `2..4` installments, max `14` days, `GracePeriodHours = 48`) |
| Checkout & Plan Validation | [`OrderCheckoutService.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs) | `ValidatePaymentPlanAsync` |
| Checkout Session Orchestration | [`PaymentService.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs) | `CreateInstallmentPaymentAttemptAsync`, `ValidatedResponseAsync`, `ToResponse` |
| Outbox Repository | [`PaymentNotificationRepository.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationRepository.cs) | `EnqueueDueAndOverdueAsync`, `ClaimDueAsync`, `GetContentAsync`, `MarkCanceledAsync`, `MarkSentAsync`, `MarkFailedAsync`, `GetForPlanAsync`, `EnqueueAdminResendAsync` |
| Outbox Enqueue Helper | [`PaymentNotificationOutbox.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentNotificationOutbox.cs) | `PaymentNotificationOutbox.EnqueueAsync` |
| Checkout / Cancel / Expiry Persistence | [`OrderCheckoutRepository.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs) | `CreateOrderAtomicallyAsync`, `CancelPaymentPlanAsync`, `ExpireDueOrdersAsync` |
| Payment Attempt & Settlement Ledger | [`PaymentRepository.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs) | `RegisterInstallmentPaymentAttemptAsync`, `ApplyAsync` |
| Stripe Gateway | [`StripePaymentGateway.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs) | `CreateCheckoutSessionAsync`, `GetCheckoutSessionAsync` |
| Domain Entity & Constants | [`PaymentNotification.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Domain/Entities/PaymentNotification.cs) | `PaymentNotification`, `PaymentNotificationTypes`, `PaymentNotificationStatuses` |
| EF Schema & Constraints | [`AppDbContext.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs) | `OnModelCreating` lines `270-315` (`PaymentNotifications` table constraints & indexes) |
| Flutter Admin Client | [`admin_dashboard_repository.dart`](file:///C:/Users/yamim/Gearix/lib/data/repositories/admin_dashboard_repository.dart) | Calls `POST /api/admin/payment-notifications/$notificationId/resend` (line `675`) |
| Flutter Customer Client | [`checkout_repository.dart`](file:///C:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart) | Calls `POST /api/orders/$orderId/installments/$installmentId/payment-attempts` (line `175`) |
| Automated Tests | [`PaymentNotificationTests.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/PaymentNotificationTests.cs), [`SqlServerPaymentNotificationTests.cs`](file:///C:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerPaymentNotificationTests.cs) | Unit + SQL Server integration tests for enqueue, claim concurrency, cancellation, retry backoff, composer, and SendGrid/dev file guards |

---

## 4. Installment Notification Timing Rules (Verified Implementation)

### SNPL Schedule Calculation (`PaymentScheduleCalculator.CalculateSnpl`)

- **Installment #1 (`DownPayment`):** `DueAtUtc = createdAtUtc`, `GraceEndsAtUtc = null`.
- **Installments #2..N (`ScheduledInstallment`):** `DueAtUtc = createdAtUtc.AddDays(intervalDays * (index + 1))`, `GraceEndsAtUtc = DueAtUtc.AddHours(48)` (`GracePeriodHours = 48`), with total repayment span capped at `MaximumRepaymentDays = 14`.
- **Plan Expiry (`OrderCheckoutService.cs:165`):** `ExpiresAtUtc = schedule[^1].GraceEndsAtUtc ?? schedule[^1].DueAtUtc`.
- **Split (`SplitTwoCard`) Plans:** Notifications are **only** created for `PaymentPlanTypes.ScheduledSnpl`. Split orders never enqueue `PaymentNotification` rows.

### Exact Notification Type Rules

| NotificationType | Trigger / Evaluation Location | Timing Rule | `ScheduledForUtc` | Deduplication Key |
|---|---|---|---|---|
| `SnplScheduleCreated` | `OrderCheckoutRepository.CreateOrderAtomicallyAsync` (`:259-262`) | Immediately when SNPL order + plan are created atomically | `nowUtc` | `plan:{planId:N}:schedule-created` |
| `InstallmentReminder` | `PaymentNotificationRepository.EnqueueDueAndOverdueAsync` (`:25-30, 44-51`) | **48 hours before `DueAtUtc`** (NOT 24 hours): `DueAtUtc > nowUtc && DueAtUtc <= nowUtc.AddHours(48)` while `Unpaid`, plan `Active`, order `PendingPayment` | `DueAtUtc.AddHours(-48)` (eligible immediately on claim because `<= nowUtc`) | `inst:{installmentId:N}:reminder-48h` |
| `InstallmentDue` | `PaymentNotificationRepository.EnqueueDueAndOverdueAsync` (`:31-35, 53-60`) | On/after due timestamp: `DueAtUtc <= nowUtc` while `Unpaid`, plan `Active`, order `PendingPayment`. (Applies to DownPayment too if unpaid!) | `DueAtUtc` | `inst:{installmentId:N}:due` |
| `InstallmentOverdue` | `PaymentNotificationRepository.EnqueueDueAndOverdueAsync` (`:36-41, 62-69`) | After 48h grace period passes: `GraceEndsAtUtc != null && GraceEndsAtUtc < nowUtc` while `Unpaid`, plan `Active`, order `PendingPayment` | `GraceEndsAtUtc` | `inst:{installmentId:N}:overdue` |
| `InstallmentPaidReceipt` | `PaymentRepository.ApplyAsync` (`:576-580`) | Immediately upon recording a **new** successful captured `PaymentTransaction` for an SNPL installment | `nowUtc` | `inst:{installmentId:N}:paid:{newTransaction.Id:N}` |
| `PlanCanceled` | `OrderCheckoutRepository.CancelPaymentPlanAsync` (`:136-139`) | Admin manual plan cancellation (when not a full-refund disposition) | `nowUtc` | `plan:{planId:N}:canceled` |
| `AdminResentNotification` | `PaymentNotificationRepository.EnqueueAdminResendAsync` (`:201-224`) | Admin calls `POST /api/admin/payment-notifications/{id}/resend` on an existing SNPL notification | `nowUtc` | `admin-resend:{notificationId:N}:{Guid.NewGuid():N}` |

### Answering Key Business-Rule Questions

- **Is there a 24-hour delay?** **No.**
  - `SnplScheduleCreated` is enqueued immediately (`ScheduledForUtc = nowUtc`) and dispatched within ~30s (`PollIntervalSeconds`).
  - Pre-due reminder (`InstallmentReminder`) triggers at **`DueAtUtc - 48 hours`**, not 24 hours.
  - Because `DownPayment` (`#1`) has `DueAtUtc = createdAtUtc`, if Installment `#1` remains `Unpaid` when the worker polls (`<= nowUtc`), it becomes immediately eligible for `InstallmentDue` (within 30 seconds).
- **Can the system send repeated reminders?** **No automatic recurring reminder loop exists.** Each installment can receive at most one `InstallmentReminder`, one `InstallmentDue`, and one `InstallmentOverdue` via `EnqueueDueAndOverdueAsync`. Additional manual notifications require `AdminResentNotification`.
- **What happens if payment succeeds before a scheduled notification executes?**
  1. If paid **before `EnqueueDueAndOverdueAsync` runs**: `installment.Status != Unpaid` (or `order.Status != PendingPayment` / `plan.Status != Active`), so reminder/due/overdue rows are never enqueued.
  2. If paid **after enqueuing while `Pending`/`Failed`**, when `PaymentNotificationWorker` claims the row and calls `GetContentAsync`, `GetContentAsync` (`:123-131`) returns `null`, and the worker immediately transitions the row to `Canceled` with `SafeErrorCode = "notification_no_longer_applicable"` (`MarkCanceledAsync`).
- **What happens if an installment remains unpaid until plan expiry?**
  - `OrderReservationExpirationService` -> `OrderCheckoutRepository.ExpireDueOrdersAsync` (`:361-423`):
    - If `funds.Captured == 0` and no active/unresolved attempts exist, marks unpaid installments `Canceled`, plan `Defaulted`, order `Expired`, and restores inventory.
    - If `funds.Captured > 0` (partially paid, like an SNPL plan where down payment succeeded), transitions plan to `NeedsReview` (`CancellationReason = "FundedExpiry"`) instead of silently cancelling/restoring inventory.
    - Note: `ExpireDueOrdersAsync` does **not** enqueue `PlanCanceled` nor directly update `PaymentNotifications`, so any `Pending`/`Failed` reminder/due/overdue rows are safely stopped only when claimed via `GetContentAsync` (`plan.Status != Active` -> `Canceled`).
- **Delivery Failure Retries (`PaymentNotificationRetryPolicy`):**
  - Failure updates status to `Failed` with backoff `nowUtc.AddMinutes(Math.Min(360, Math.Pow(2, Math.Clamp(attemptCount - 1, 0, 9))))` -> delays of **1m, 2m, 4m, 8m, 16m** (capped at 360m / 6h).
  - At `attemptCount >= options.MaximumAttempts` (default `6`), status becomes `DeadLetter` with `NextAttemptAtUtc = null`.

---

## 5. Email and Messaging Provider Integrations

### Email (`IEmailSender`)
Registered in `Program.cs:329-332`:
1. **`SendGridEmailSender`** (`Shopify.Api/Services/SendGridEmailSender.cs`, selected when `PaymentNotifications:EmailProvider == "SendGrid"`):
   - Sends HTTP `POST` to `https://api.sendgrid.com/v3/mail/send` (`20s` timeout) using `Authorization: Bearer {SendGridApiKey}`, multipart `text/plain` + `text/html`, and `custom_args.gearix_notification_id`.
   - Captures response header `X-Message-Id` into `PaymentNotification.ProviderMessageId`.
   - **Hard Safety Allowlist (`:13-17`):** Refuses to send (`throw new EmailDeliveryDisabledException()`) unless `SendGridApiKey`, `SendGridFromAddress`, and `AllowedRecipientEmail` are all configured **AND** `message.RecipientEmail` matches `options.AllowedRecipientEmail` (case-insensitive).
   - **SQL Recipient Pushdown (`PaymentNotificationWorker.cs:49-52` & `ClaimDueAsync:93`):** When `EmailProvider == "SendGrid"`, the worker passes `recipientFilter = options.AllowedRecipientEmail` to `ClaimDueAsync`, preventing rows for other addresses from being leased, incremented, or failed.
2. **`DevelopmentFileEmailSender`** (`PaymentNotificationWorker.cs:101-147`, selected when `EmailProvider != "SendGrid"` and `IsDevelopment()`):
   - Throws `EmailDeliveryDisabledException` if `!environment.IsDevelopment()`.
   - Writes atomic `.eml` MIME files to `options.PreviewDirectory ?? "{ContentRootPath}/.artifacts/emails/{NotificationId:N}.eml"` and returns `ProviderMessageId = "development-file:{id:N}"`.
3. **`DisabledEmailSender`** (`PaymentNotificationWorker.cs:95-99`, fallback when non-Development and not SendGrid):
   - Always throws `EmailDeliveryDisabledException`.

### Non-Email Channels (WhatsApp / SMS / Push)
- **Not implemented.** There are no Twilio, WhatsApp Business, SMS, or FCM/APNs SDKs, interfaces, configuration keys, or repositories in `Shopify-Backend-API` or `lib/`. Notifications are strictly email-only.

### Current Local Configuration Observed (Secrets Masked)
From `Shopify.Api` User Secrets (`24c7709e-d506-48b8-9bdc-6586b8a9db91`, inspected safely without printing secret values):
- `MultiPayment:Enabled = true`, `MultiPayment:SnplEnabled = true`, `MultiPayment:NotificationsEnabled = true`
- `Payments:Enabled = true`, `Payments:SchemaReady = true`
- `PaymentNotifications:EmailProvider = SendGrid`
- `PaymentNotifications:ClientBaseUrl = http://localhost:5300`
- `PaymentNotifications:SendGrid:FromAddress` and `AllowedRecipientEmail` are configured to the single test sandbox mailbox; `SendGrid:ApiKey` is present (`<REDACTED>`).
- `PaymentNotifications:WorkerEnabled` is absent (defaults to `true`).

---

## 6. Stripe Payment-Link Generation and Reuse Behavior

1. **Emails do NOT contain Stripe Checkout URLs or single-use payment tokens.**  
   `PaymentNotificationEmailComposer.Compose` (`PaymentNotificationWorker.cs:151-175`) builds an authenticated client deep link:
   ```text
   {ClientBaseUrl}/#/orders/{OrderId}
   ```
   Startup validation (`Program.cs:320-324`) restricts `ClientBaseUrl` to valid `http`/`https` origins without `UserInfo` (HTTPS mandatory outside `Development`; loopback HTTP allowed in `Development`).
2. **Customer-initiated on-demand Stripe Checkout Session creation & reuse:**  
   When the authenticated customer opens the order and initiates payment, Flutter calls `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts`:
   - `PaymentService.CreateInstallmentPaymentAttemptAsync` computes a deterministic `keyHash = SHA256(userId + "\n" + orderId + "\n" + installmentId + "\n" + idempotencyKey.Trim())`.
   - `PaymentRepository.RegisterInstallmentPaymentAttemptAsync` acquires `Serializable` + `UPDLOCK, HOLDLOCK` locks on `Order`, `PaymentPlan`, and `PaymentPlanInstallment`, validates ownership, `Active` plan status, `Unpaid` installment status, reservation/funding consistency, and checks both `keyHash` idempotency and active-attempt exclusivity.
   - **Reuse (`PaymentService.cs:86-87, 408-430`):** If the same client retries with the same `Idempotency-Key` while an attempt already has `CheckoutSessionReference`, `ValidatedResponseAsync` calls Stripe `SessionService.GetAsync` + `PaymentIntentService.GetAsync`, validates references, and returns the existing `HostedUrl` **without creating a new Stripe Checkout Session** while `session is { SessionStatus: "open", PaymentStatus: "unpaid" }` and attempt status is `RequiresCustomerAction`.
   - **Timeout/Failure Safety:** If `RegisterInstallmentPaymentAttemptAsync` finds another active attempt (e.g., `RequiresCustomerAction`, `Processing`, `Unknown`) under a *different* `Idempotency-Key`, it returns `409 Conflict` (`"An active payment attempt already exists for this installment."`) rather than creating a second Stripe Checkout Session! (Note: the customer can recover/resume their existing open attempt via `GET /api/orders/{orderId}/payments` or `payment-attempts/{attemptId}`, rather than generating duplicate sessions.)

---

## 7. Existing Idempotency and Concurrency Mechanisms

1. **Outbox Enqueue Deduplication:**
   - `PaymentNotificationOutbox.EnqueueAsync` checks `AnyAsync(x => x.DeduplicationKey == deduplicationKey)` before adding.
   - Enforced at the SQL level by unique index `UX_PaymentNotifications_DeduplicationKey` on `dbo.PaymentNotifications(DeduplicationKey)`.
   - `EnqueueDueAndOverdueAsync` catches `DbUpdateException` SQL error `2601`/`2627` so parallel enqueuers cannot crash or double-insert.
2. **Concurrent Worker Claim Isolation:**
   - `ClaimDueAsync` opens `ReadCommitted` transaction and runs `SELECT TOP (@batchSize) * FROM [dbo].[PaymentNotifications] WITH (UPDLOCK, READPAST, ROWLOCK) ...`, immediately setting `Status = Processing`, `LeasedUntilUtc`, and `AttemptCount++`.
   - Covered by concurrent `Barrier(2)` SQL test in `SqlServerPaymentNotificationTests.cs:206-226`.
3. **Optimistic Lease Completion Fencing:**
   - `MarkSentAsync`, `MarkFailedAsync`, and `MarkCanceledAsync` use `ExecuteUpdateAsync` guarded by `WHERE Id == @id AND Status == 'Processing' AND RowVersion == @claimRowVersion`. A stale worker whose lease expired and was reclaimed gets `0` rows updated (`MarkSentAsync` returns `false`, logs warning).
4. **Checkout & Ledger Safety:**
   - `Orders`: `IdempotencyKey` + `RequestFingerprint` prevents duplicate order/plan creation.
   - `PaymentAttempts`: SQL `Serializable` + `UPDLOCK, HOLDLOCK`, `ClientIdempotencyKeyHash`, unique `ProviderIdempotencyKey` (`"gearix-installment-" + Guid.NewGuid().ToString("N")`), and active-attempt conflict check prevent concurrent attempts for the same installment.
   - `PaymentWebhookEvents` + `PaymentTransactions`: Stripe webhooks are deduplicated via the webhook inbox; `InstallmentPaidReceipt` uses `inst:{installmentId:N}:paid:{newTransaction.Id:N}`, so webhook redelivery never double-pays an installment or enqueues duplicate receipts.

---

## 8. Duplicate Notification Risks & Architectural Gaps

1. **At-Least-Once Email Delivery on Crash Window (Small Residual Risk):**  
   If the host crashes or network stalls *after* `SendGridEmailSender.SendAsync` returns HTTP 202 from SendGrid and *before* `MarkSentAsync` commits within `LeaseSeconds` (120s), the lease expires (`LeasedUntilUtc <= nowUtc`) and another poll reclaims the `Processing` row and sends a duplicate email. (`RowVersion` prevents overwriting final state once committed, not post-HTTP crash before commit.)
2. **Unbounded Admin Resend Clicks (`EnqueueAdminResendAsync`):**  
   `DeduplicationKey = $"admin-resend:{notificationId:N}:{Guid.NewGuid():N}"` generates a fresh GUID every call with no cooldown and no check for already-`Pending` resends on the same plan/installment. Double-clicking the UI Resend button enqueues two immediate emails. (Also, resending a notification whose installment was later paid still skips `InstallmentReminder`/`Due`/`Overdue`? Actually note: `EnqueueAdminResendAsync` sets `NotificationType = AdminResentNotification`, and `GetContentAsync` only checks `Unpaid` for `InstallmentReminder`/`Due`/`Overdue` — NOT for `AdminResentNotification`! So `AdminResentNotification` will still dispatch a schedule snapshot even if the plan changed state unless canceled.)
3. **Batch Size Limit & Multi-Query Evaluation (`EnqueueDueAndOverdueAsync`):**  
   Takes `limit` (`BatchSize = 25`) independently for reminders, due, and overdue. Safe under normal volume, and backlog clears sequentially across 30s ticks; only if >25 notifications become due at once will excess items wait one 30s cycle.
4. **Recipient Filter Silent Hold (`ClaimDueAsync` with SendGrid):**  
   When `EmailProvider = SendGrid`, rows whose `RecipientEmail != AllowedRecipientEmail` are never claimed (not even failed/canceled), so they silently stay `Pending` indefinitely if a test order used any other email (e.g., `alice@example.com`).
5. **No Automated Notification When `ExpireDueOrdersAsync` Defaults a Plan:**  
   Unfunded expired plans transition to `Defaulted` without enqueuing `PlanCanceled`; any pre-existing `Pending` rows rely on `GetContentAsync` returning `null` upon claim to become `Canceled`.

---

## 9. Current Testing Limitations (Confirmed on `Order 4377`)

Live read-only SQL check against `GearixCheckoutIntegrationTest` on `Order 4377`:

| Seq | Kind | PlannedAmountMinor | Status | `DueAtUtc` | `GraceEndsAtUtc` | Eligible Now (`2026-12-18`)? |
|---:|---|---:|---|---|---|---|
| 1 | `DownPayment` | 405000 | `Paid` | `2026-12-17 11:48:30` | `NULL` | No (already `Paid`) |
| 2 | `ScheduledInstallment` | 472500 | `Unpaid` | `2026-12-24 11:48:30` | `2026-12-26 11:48:30` | **No** (`~6 days` until `DueAtUtc`, outside `<= 48h` reminder window) |
| 3 | `ScheduledInstallment` | 472500 | `Unpaid` | `2026-12-31 11:48:30` | `2027-01-02 11:48:30` | **No** (`~13 days` away) |

Why developers are currently blocked from immediate runtime notification testing without hacking SQL dates:
1. **`InstallmentReminder` has a strict 48-hour lookahead (`DueAtUtc <= nowUtc.AddHours(48)`), and `InstallmentDue` requires `DueAtUtc <= nowUtc`.** Future test installments (created with `intervalDays >= 3`, like Order `4377`'s 7-day intervals) wait days before `EnqueueDueAndOverdueAsync` creates any outbox row.
2. **`POST /api/admin/payment-notifications/{notificationId}/resend` cannot target an installment without an existing notification.** It accepts only an existing `PaymentNotification.Id` (`Guid`), cloning it as `AdminResentNotification` (`"Payment plan update / تحديث خطة السداد"`), so it cannot generate or test `InstallmentReminder`, `InstallmentDue`, or `InstallmentOverdue` templates or target a specific `installmentId` before its window.
3. **Resending changes `NotificationType` to `AdminResentNotification`**, which hides bugs or differences in `InstallmentReminder`/`InstallmentDue`/`InstallmentOverdue` subject formatting and applicability checks (`GetContentAsync` only checks installment `Unpaid` status for those three types).
4. **30-second `PeriodicTimer` latency** means even after an enqueue happens, an API caller has no synchronous or immediate flush feedback unless waiting up to 30 seconds or checking `GET /api/admin/payment-plans/{planId}/notifications`.

---

## 10. Recommended Immediate Notification Testing Solution

### Design Principle: Trigger Outbox Dispatch *Safely* Without Mutating Schedules or Payments

The smallest, cleanest addition is an **Admin Immediate Installment Notification Test Trigger** that:
1. Targets an existing `(orderId, installmentId)` (with a chosen type from `InstallmentReminder`, `InstallmentDue`, or `InstallmentOverdue`, defaulting to `InstallmentReminder`).
2. **Reads** the live `Order`, `PaymentPlan`, and `PaymentPlanInstallment` without modifying `DueAtUtc`, `GraceEndsAtUtc`, `Installment.Status`, `Plan.Status`, `PaymentAttempts`, or `PaymentTransactions`.
3. Validates that the plan is `ScheduledSnpl` + `Active`, order is `PendingPayment`, and the target installment is `Unpaid`.
4. **Reuses the exact production notification pipeline** (`PaymentNotificationEmailComposer` -> `IEmailSender` -> `dbo.PaymentNotifications`), recording the real `AttemptCount`, `SentAtUtc`, `ProviderMessageId`, `SafeErrorCode`, and `RequestedByUserId`.
5. Prevents accidental duplicate spam and **preserves future production schedule idempotency** (see key subtlety below).

### Critical Subtlety on `DeduplicationKey` & `NotificationType` (Zero-Migration Design)

Inspecting `AppDbContext.cs:270-315` and `PaymentNotificationRepository.cs:25-39`:
- `CK_PaymentNotifications_Type` restricts `NotificationType` to the 7 existing constants (no `Test*` enum value exists without a migration).
- `UX_PaymentNotifications_DeduplicationKey` enforces uniqueness on `DeduplicationKey` (not on `(InstallmentId, NotificationType)`).
- However, `EnqueueDueAndOverdueAsync` checks:
  ```csharp
  !db.PaymentNotifications.Any(n => n.InstallmentId == x.Installment.Id &&
      n.NotificationType == PaymentNotificationTypes.InstallmentReminder)
  ```
- Therefore:
  - **Recommended Zero-Migration Behavior:** Enqueue using the real requested `NotificationType` (`InstallmentReminder`, `InstallmentDue`, or `InstallmentOverdue`) with a deterministic test deduplication key scoped by caller-supplied `idempotencyKey` (or time-bucket/sequence), **OR** optionally `dispatchImmediately = true` inside the admin service/endpoint using `IEmailSender` + `MarkSentAsync` / `MarkFailedAsync` if sub-second test feedback is desired, **OR** let `PaymentNotificationWorker` pick it up within <=30s (`ScheduledForUtc = nowUtc`).
  - Document explicitly for QA that once an `InstallmentReminder` row exists for an `InstallmentId`, `EnqueueDueAndOverdueAsync` considers that installment's 48h reminder satisfied and will not auto-enqueue a second `InstallmentReminder` later (whereas `InstallmentDue` and `InstallmentOverdue` remain independently eligible when their timestamps arrive).
  - If repeated immediate test runs against the *same* installment are needed without consuming the real `InstallmentReminder` slot, support an optional `notificationType` = `AdminResentNotification` (with `InstallmentId` populated) and a short-window dedup key (e.g., `admin-test:{installmentId:N}:{type}:{minuteBucketOrKey}`), while updating `GetContentAsync` (if desired later) so `AdminResentNotification` with non-null `InstallmentId` also respects `Unpaid` applicability. Keeping the choice explicit (`InstallmentReminder` / `InstallmentDue` / `InstallmentOverdue`) gives full fidelity with **zero schema migrations**.

### Reusing Existing Payment Links
No Stripe Checkout Session needs to be created during notification testing: `PaymentNotificationEmailComposer` already generates `{ClientBaseUrl}/#/orders/{OrderId}`. When the tester clicks that link and signs in as the test customer, `OrderDetailsScreen` fetches the installment and `PaymentsController.CreateInstallmentAttempt` creates or reuses any open unpaid Stripe Checkout Session on demand.

---

## 11. Proposed API Endpoint & Internal Service Design

### A. Configuration Option (`PaymentNotificationOptions`)
Add a single boolean option defaulting to `false`:
```csharp
public bool AllowManualTestTrigger { get; set; } // binds PaymentNotifications:AllowManualTestTrigger (default false)
```
In `Program.cs`, treat `AllowManualTestTrigger` as `false` whenever `!builder.Environment.IsDevelopment()` (Defense in Depth).

### B. Minimal Repository Contract (`IPaymentNotificationRepository`)
Add one additive method (no schema changes required):
```csharp
Task<TestTriggerNotificationResult> EnqueueImmediateTestAsync(
    int orderId,
    Guid installmentId,
    string notificationType,
    string actorUserId,
    string idempotencyKey,
    DateTime nowUtc,
    CancellationToken cancellationToken);
```
**Behavior inside `PaymentNotificationRepository.EnqueueImmediateTestAsync`:**
1. Validate `notificationType` is one of `InstallmentReminder`, `InstallmentDue`, `InstallmentOverdue` (or `AdminResentNotification`).
2. Validate `idempotencyKey` (required or normalized, max length bounded) and build `deduplicationKey = $"admin-test:{installmentId:N}:{notificationType}:{Sha256HexPrefix(idempotencyKey)}"`.
3. Query `Orders` + `PaymentPlans` + `PaymentPlanInstallments` (`AsNoTracking`):
   - Confirm `order.ActivePaymentPlanId == plan.Id`, `plan.PlanType == ScheduledSnpl`, `plan.Status == Active`, `order.Status == PendingPayment`, `installment.Status == Unpaid`.
   - Confirm valid `order.CustomerEmailSnapshot`.
4. Check `AnyAsync(x => x.DeduplicationKey == deduplicationKey)` -> if already exists, return idempotent `AlreadyQueued` without creating another row (prevents accidental double-clicks).
5. Insert `PaymentNotification` with:
   - `ScheduledForUtc = nowUtc`
   - `Status = Pending`
   - `AttemptCount = 0`
   - `RequestedByUserId = actorUserId`
   - `DeduplicationKey = deduplicationKey`
   Catch SQL unique constraint violation (`2601`/`2627`) and return idempotent result safely.
6. Return the newly created notification ID + masked recipient + status.

**Optional Instant Delivery Without Waiting 30 Seconds (Alternative / Enhancement):**  
Rather than invoking `SendGridEmailSender` directly inside the HTTP controller (which could race with `PaymentNotificationWorker`), keep `PaymentNotificationWorker` as the **single dispatcher** (`ScheduledForUtc = nowUtc` picks up within <=30s cleanly via `WITH (UPDLOCK, READPAST, ROWLOCK)`), OR expose an internal `IPaymentNotificationDispatcher` helper used by both `PaymentNotificationWorker.ProcessBatchAsync` and the test endpoint that claims that exact row via `UPDLOCK, ROWLOCK` so concurrent dispatch is mathematically impossible. Keeping worker-only dispatch initially is the **smallest, zero-race change**.

### C. Minimal Admin API Endpoint (`AdminPaymentPlansController`)
```text
POST /api/admin/orders/{orderId:int}/installments/{installmentId:guid}/notifications/test-trigger
Header: Idempotency-Key: <required non-empty test key>
Body: { "notificationType": "InstallmentReminder" }
```
- `[Authorize(Policy = "FinancialRefund")]` (same elevated authorization policy as `ResendNotification`, never accessible to customers or `FinancialAudit` read-only users).
- Returns `404` in non-Development environments or when `PaymentNotifications:AllowManualTestTrigger != true`.
- Returns `503` (`payment_notifications_unavailable`) when `NotificationsEnabled()` is `false`.
- Validates that when `EmailProvider == "SendGrid"`, `order.CustomerEmailSnapshot` matches `PaymentNotifications:SendGrid:AllowedRecipientEmail` up front (`409` `recipient_not_allowlisted`) so an admin gets an immediate explicit error instead of a silently stuck `Pending` row.
- Returns `202 Accepted` with `{ notificationId, status, notificationType, scheduledForUtc, idempotentReplay }` — traceable immediately via `GET /api/admin/payment-plans/{paymentPlanId}/notifications`.

---

## 12. Security and Production Safeguards

1. **Strict Environment Guard (Hard Block in Production/Staging):**  
   Manual immediate triggers must check `IHostEnvironment.IsDevelopment()` (or an explicit `IsDevelopment()`-only binding in `Program.cs` forcing `AllowManualTestTrigger = false` in Production/Staging) so a misconfigured `appsettings` / environment variable in Production can never trigger out-of-schedule notifications.
2. **Recipient Allowlist Enforcement Before Enqueue:**  
   Preserve `SendGridEmailSender`'s `AllowedRecipientEmail` check (`SendGridEmailSender.cs:13-17`) and fail fast in the admin trigger if the order's `CustomerEmailSnapshot` is not the configured test sandbox address (when using SendGrid), or require `EmailProvider = DevelopmentFile` for synthetic `@example` orders. Real customer mailboxes cannot be emailed during testing.
3. **Strict RBAC & Audit Trail:**  
   Protect with `[Authorize(Policy = "FinancialRefund")]` and record `RequestedByUserId` on `PaymentNotification` (already persisted in `dbo.PaymentNotifications`). Require an `Idempotency-Key` header and apply rate limiting.
4. **Immutable Financial & Schedule State:**  
   The test endpoint/service must never accept or mutate `DueAtUtc`, `GraceEndsAtUtc`, `ExpiresAtUtc`, installment/plan/order statuses, `PaymentAttempts`, `PaymentTransactions`, or call `StripePaymentGateway` / Stripe APIs.
5. **No Secret or PII Leakage:**  
   Continue masking recipient emails in `AdminPaymentNotificationView` (`MaskEmail` in `PaymentNotificationRepository.cs`) and `SafeErrorCode` redaction (`SendGridEmailSender` & `PaymentNotificationWorker`).
