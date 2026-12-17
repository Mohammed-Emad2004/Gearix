# Gearix — Multi-Payment System (Split Payment & Scheduled Installments / SNPL)
## Finalized Architecture & MVP Implementation Plan

**Document Status:** Final Architecture Review Complete — Scope A Approved for Phased Implementation (Zero Source, Schema, Config, or Runtime Changes Applied)
**Date:** 2026-12-15
**Target Codebase:** Gearix (`Shopify-Backend-API` .NET 9 + EF Core 9 / SQL Server + `Stripe.net 53.2.0` + Flutter Web/Mobile)
**Core Mandate:** **Extend, Never Replace.** Every capability builds additively on top of Gearix's verified checkout, payment, webhook, reconciliation, per-charge refund, inventory, and Admin Dashboard architecture.

---

## 1. Final Architectural Decision

After challenging the initial architecture draft against actual Gearix source code and the MVP objective (demonstrating **Split Payment** and **Scheduled Installments / SNPL** cleanly and reliably to a judging committee without unnecessary production bloat), the architecture is finalized around three non-negotiable decisions:

1. **EXTEND, NEVER REPLACE:**
   - All existing single-payment flows (`Order.PaymentMode == null || "Single"`) execute untouched through the existing `OrderCheckoutService`, `PaymentService`, `PaymentRepository`, `StripePaymentGateway`, `OrderPaymentBalanceCalculator`, and `InventoryReservationPolicy` paths.
   - Multi-payment capabilities are implemented strictly by extending `PaymentPlans` / `PaymentPlanInstallments` metadata around existing `PaymentAttempts` (which map 1:1 to Stripe Checkout Sessions) and immutable `PaymentTransactions` (`Type = Charge | Refund`).
   - Zero duplicate payment engines, zero duplicate webhook receivers, and zero breaking changes to historical database rows or API contracts.

2. **SNPL Payment Collection = Option B ONLY (Authenticated In-App Payments + Email Notifications):**
   - Options A (unauthenticated public email bearer-token links) and C (hybrid) are **rejected for MVP**.
   - Customers view their persisted schedule in **Flutter My Orders / Order Details** and tap **Pay Now** on eligible installments while authenticated (`Order.UserId == currentUserId`).
   - Email notifications inform customers when installments are created, due, or overdue and carry a deep link directly to the authenticated Gearix order screen (`https://<client-host>/#/orders/{orderId}`).
   - **Result:** Eliminates public token management (`PayLinkTokenHash`), anonymous payment endpoints, PII-leak risk in email URLs, and the impossible hash-to-plaintext outbox URL generation flaw from the earlier draft (**Issue 5A resolved**).

3. **Refunds Reuse Existing Per-Charge Engine Directly (No Batch Refund Engine in MVP):**
   - Gearix's `RefundService`, `RefundRepository`, `ChargeRefundCapacityCalculator`, and `AdminRefundsController` are already architected per individual captured Stripe Charge (`OriginalTransactionId`), and `GetRefundChargesAsync(orderId)` already enumerates every captured Charge on an order.
   - For MVP, multi-charge orders (`Split` or `SNPL`) are refunded cleanly through the existing per-Charge workflow (`PaymentRefundRequests` per Charge, dual-control `FinancialRefundAdmin`), deferring automated `PaymentRefundBatches` / proportional multi-charge splitting to **Scope B (Post-MVP)**.

### Rollout Configuration and Existing Refund Behavior

- `Refunds:Enabled` is the existing global live-refund execution/readiness gate used by `RefundService` for refund capacity, request, approval/dispatch, reconciliation, and review operations. It applies to ordinary Single orders and multi-payment orders alike. Preserve its current configured value and behavior; never toggle it to roll out Multi-Payment.
- The checked-in API configuration has no explicit `Refunds` section, so the bound `RefundOptions.Enabled` default is `false`; source review confirms refund operations are unavailable under that effective local setting. `Payments:Enabled` is also `false`. This architecture change does not alter those values. In environments where the existing refund feature is enabled, ordinary Single-order refund behavior and its current authorization, Stripe safeguards, idempotency, and dual control remain unchanged.
- No Multi-Payment feature flags currently exist in the inspected source. Add independent flags: `MultiPayment:Enabled` (master), `MultiPayment:SplitEnabled`, `MultiPayment:SnplEnabled`, `MultiPayment:BankDirectoryEnabled`, and `MultiPayment:NotificationsEnabled`. Each defaults to `false`; a child feature is usable only when its own flag and master flag are enabled, and after its stage's verification. These flags guard only the new Multi-Payment capabilities. `Refunds:Enabled` remains governed by its existing operational configuration and is not a Multi-Payment rollout flag.
- Multi-Payment refunds reuse the existing per-Charge refund engine and remain subject to its existing `Refunds:Enabled`, schema readiness, Stripe Test Mode/account checks, financial authorization, and distinct-approver rules. No alternate refund path is introduced.
- **Compatibility decision:** Do not set `Refunds:Enabled = false` as part of M4a/M4b/M4c rollout and do not tie it to `MultiPayment:Enabled`. The current local effective value defaults to `false` because the setting is absent (and `Payments:Enabled` is explicitly `false`); that is the observed local configuration, not a new rollout default and not evidence that refunds are available in this environment. Preserve each deployment's existing refund configuration. The only required rollout defaults introduced here are the independent Multi-Payment flags set to `false`.
- **Source review boundary:** The existing refund controller uses `FinancialRefundRead` for reads and `FinancialRefund` for writes; `FinancialRefundAuthorization` grants writes to `FinancialRefundAdmin` and read access to that role plus `FinancialAudit`. `RefundService.EnsureEnabled()` gates current refund operations on refund/payment enablement, schema readiness, configured account, and Test Mode key prefix; approval also verifies Stripe account. Distinct approver enforcement is already in `RefundService`. `RefundRepository.ApplyProviderStateAsync` currently derives a terminal order refund status from verified ledger totals; PaymentPlan/unpaid installment/collectible-attempt prerequisites are not yet implemented there because the Multi-Payment model does not exist in source. M4b must add the specified safeguards while preserving the existing Single-order path. This plan records intended architecture, not completed implementation.

---

## 2. Simplified Architecture Diagram

```mermaid
flowchart TD
    UI["Flutter App\nCheckout + My Orders + Admin Dashboard"]
    BanksAPI["GET /api/payments/egyptian-banks\n(Informational Directory Only)"]
    OrdersAPI["Orders & Plan Endpoints\nPOST /api/orders\nPOST /api/orders/snpl-preview\nGET /api/orders/{id}/payment-plan\nPOST .../installments/{instId}/payment-attempts"]

    Repo["OrderCheckoutRepository & PaymentRepository\n(Serializable + UPDLOCK, HOLDLOCK)"]
    Calc["OrderPaymentBalanceCalculator &\nPaymentStateMachine.AfterMultiCollection"]
    DB[("SQL Server (Additive Schema)\nOrders | PaymentPlans | PaymentPlanInstallments\nPaymentAttempts | PaymentTransactions\nPaymentNotifications | EgyptianBank*")]

    Stripe["StripePaymentGateway (Stripe.net 53.2.0)\nHosted Checkout Sessions + /expire"]
    Webhooks["PaymentWebhookEvents Inbox\n+ PaymentWebhookRetryService\n+ PaymentReconciliationService"]
    Worker["Single PaymentNotificationWorker\n(UPDLOCK, READPAST lease)"]
    Email["IEmailSender\n(DevelopmentFileEmailSender in Dev/Demo)"]
    Refunds["Existing Per-Charge Refund Engine\nRefundService + RefundRepository +\nChargeRefundCapacityCalculator + RefundWebhookHandler"]
    Exp["Existing OrderReservationExpirationService\n+ Plan-Aware InventoryReservationPolicy"]

    UI --> BanksAPI
    UI --> OrdersAPI
    OrdersAPI --> Repo
    Repo --> Calc
    Repo --> DB
    Repo --> Stripe
    Stripe -->|Signed Webhooks| Webhooks
    Webhooks --> Repo
    Worker --> DB
    Worker --> Email
    UI -->|Admin Per-Charge Refund| Refunds
    Refunds --> DB
    Refunds --> Stripe
    Exp --> DB
```

---

## 3. Existing Components Reused

All paths and responsibilities below are verified directly in `C:\Users\yamim\Gearix`:

| Existing Component | Verified File(s) | Exact Reuse in MVP | Minimal Additive Extension Required |
|---|---|---|---|
| **Order & Status Constants** | `Shopify.Domain/Entities/Order.cs` | Reuse `OrderStatuses` (`PendingPayment`, `Confirmed`, `Processing`, `Shipped`, `Delivered`, `Cancelled`, `Expired`) & `PaymentStatuses` (`Unpaid`, `PartiallyPaid`, `Paid`, `PartiallyRefunded`, `Refunded`, `RequiresReview`) + `RowVersion`. | Add nullable `PaymentMode` (`Single \| Split \| Snpl`) and nullable `ActivePaymentPlanId` FK. |
| **Order Checkout** | `Shopify.Application/Services/OrderCheckoutService.cs`, `Shopify.Infrastructure/Services/OrderCheckoutRepository.cs` | Reuse signed quotes (`DataProtectionCheckoutQuoteTokenService`), atomic stock deduction, and idempotent order creation. | Populate `ConfirmedPaidAmount` / `RemainingAmount` in `ToResponse` when `PartiallyPaid`; extend `CancelOrderAsync` & `ExpireDueOrdersAsync` to check active `PaymentPlan`. |
| **Inventory Expiration** | `Shopify.Infrastructure/Services/InventoryReservationPolicy.cs`, `Shopify.Api/Services/OrderReservationExpirationService.cs` | Reuse the existing 30-second worker and locked terminal-attempt verification before releasing stock. | Update `ReleasableOrders` for bounded Split/SNPL reservation windows. Release inventory after plan/order cancellation is committed, every open Checkout Session is confirmed expired or resolved, and no unresolved attempt can still collect. Refund settlement proceeds independently and does not hold stock. |
| **Stripe Gateway** | `Shopify.Infrastructure/Services/StripePaymentGateway.cs`, `ShopifyConfigurationValidator.cs` | Reuse Test Mode enforcement, direct-account verification, Checkout Session creation, PaymentIntent reads, and signed webhook parsing. | Add optional plan/installment Stripe metadata tags and `ExpireCheckoutSessionAsync(sessionId)` calling Stripe `/expire`. |
| **Payment Service & Ledger** | `Shopify.Application/Services/PaymentService.cs`, `PaymentStateMachine.cs`, `OrderPaymentBalanceCalculator.cs`, `PaymentRepository.cs`, `PaymentAttempt.cs`, `PaymentTransaction.cs`, `PaymentWebhookEvent.cs` | Reuse `PaymentAttempt` (1:1 per Checkout Session), `PaymentTransaction` (per-Charge ledger + `AK_PaymentTransactions_Id_OrderId_PaymentAttemptId_Provider_CurrencyCode`), webhook inbox (`PaymentWebhookEvents`), and `PaymentReconciliationService`. | Add nullable `PaymentPlanInstallmentId` on `PaymentAttempt` + `UX_PaymentAttempts_ActivePerInstallment`; allow multiple attempts/charges when an active `PaymentPlan` exists; extend `PaymentStateMachine` & `OrderPaymentBalanceCalculator` to emit `PartiallyPaid` before `Paid`. |
| **Refund Subsystem** | `Shopify.Application/Services/RefundService.cs`, `ChargeRefundCapacityCalculator.cs`, `RefundRepository.cs`, `StripeRefundGateway.cs`, `RefundWebhookHandler.cs`, `RefundReconciliationService.cs`, `AdminRefundsController.cs` | Reuse the entire per-Charge refund calculation, dual-control `PaymentRefundRequests`, `ExternalProviderRefunds`, and `refund.*` webhook correlation **unchanged**. | Keep refund processing independent from inventory release. `ApplyProviderStateAsync` may set `PaymentStatus = Refunded` when all captured funds are refunded, no unpaid balance or unresolved collectible attempt remains, and the plan is `Canceled`, `Defaulted`, or `Completed`. |
| **Auth & Admin Dashboard** | `AuthController.cs`, `AdminDashboardController.cs`, `AdminDashboardRepository.cs`, `FinancialRefundAuthorization.cs` | Reuse `FinancialRefundRead` (`FinancialAudit` + `FinancialRefundAdmin`) vs `FinancialRefund` (`FinancialRefundAdmin`), JWT auth, and existing Admin Dashboard shell. | Extend `AdminDashboardOverviewDto`, `AdminOrderDetailView`, and `GET /api/admin/orders` additively with payment plan summary, installments, notification logs, and plan cancellation action. |
| **Flutter Checkout & Orders** | `lib/models/order_summary.dart`, `lib/data/repositories/checkout_repository.dart`, `lib/screens/checkout/checkout_screen.dart`, `stripe_return_screen.dart`, `order_details_screen.dart` | Reuse existing `OrderPayment.partiallyPaid`, quote step, Stripe Checkout redirect & `StripeReturnScreen` polling, and order details layout. | Add payment mode selector (`Full`, `Split 2 Cards`, `SNPL`), Egyptian Bank dropdown with disclaimer, Leg 2 continuation UI, and Order Details installment "Pay Now" buttons. |

---

## 4. Components Removed or Deferred from the Original Plan

To eliminate unnecessary complexity and keep the implementation focused on a clean, rock-solid committee demo:

| Component from Original Draft | Decision | Rationale |
|---|---|---|
| `PayLinkTokenHash` & `PayLinkExpiresAtUtc` on `PaymentPlanInstallments` + `PayLinkTokenHash` on `PaymentNotifications` | **REMOVED (Issue 5A)** | Replaced Option A anonymous links with Option B authenticated in-app payment links (`/#/orders/{orderId}`). Eliminates CSPRNG token storage, anonymous token rotation, and the impossible hash-to-plaintext URL problem in the email worker. |
| `POST /api/snpl/pay-links/{token}/sessions` & Flutter `/pay/installment` anonymous route | **REMOVED** | Unnecessary under Option B; `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts` handles both Split legs and SNPL installments through authenticated order-owner routes. |
| `PartiallyPaidReview` status on `PaymentPlans` | **REMOVED (Issue 5B)** | Normal partial payments keep `PaymentPlan.Status = Active` and `Order.PaymentStatus = PartiallyPaid`. Reserved `NeedsReview` / `RequiresReview` strictly for real anomalies/mismatches. |
| Dedicated `InstallmentSchedulerService` background daemon | **REMOVED / MERGED** | SNPL overdue/due display states (`Scheduled`, `Due`, `Overdue`) are **derived deterministically** from persisted `DueAtUtc` and `GraceEndsAtUtc` when `Status == Unpaid`. Split uses `SplitWindowMinutes` and `Plan.ExpiresAtUtc`, not grace-derived states. Due/overdue email notifications are checked cleanly inside the single `PaymentNotificationWorker`, and bounded plan expiration runs inside the existing `OrderReservationExpirationService`. |
| `PaymentRefundBatches` table & `RefundAllocationService` (proportional/LIFO allocator) | **DEFERRED to Scope B** | Existing `RefundRepository.GetRefundChargesAsync` + `PaymentRefundRequests` already track every Charge on an order independently. Admin refunds each captured Charge directly in MVP. |
| `PaymentPlanTransitions` append-only table | **DEFERRED to Scope B** | `PaymentPlans` & `PaymentPlanInstallments` UTC timestamps/reason columns + `PaymentAttempts` + `PaymentWebhookEvents` + `PaymentRefundTransitions` provide full MVP auditability without a redundant transition log table. |
| `ObservedCardBrand` / `ObservedCardFunding` / `ObservedCardLast4` / `ObservedCardCountry` on `PaymentTransactions` | **DEFERRED to Scope B** | Because customer bank selection is strictly informational and never verified against Stripe, storing observed Stripe card strings on every ledger row adds zero MVP functional value. |
| `POST /api/admin/orders/{orderId}/installments/{installmentId}/reschedule` & `SmtpEmailSender` production SMTP integration | **DEFERRED to Scope B** | Demo uses deterministic server-calculated schedules and `DevelopmentFileEmailSender` (redacted local `.eml`/`.json` preview output). |

---

## 5. Final SNPL Payment and Notification Workflow

### Approach Comparison & Definitive Selection

| Criterion | Option A: Direct Email Pay Links (Anonymous Bearer Token) | Option B: Authenticated In-App Payments + Email Notifications *(SELECTED)* | Option C: Simplified Hybrid |
|---|---|---|---|
| **1. Implementation complexity** | High (token hashing, plaintext-outbox gap, anonymous route, expiry/rotation). | **Lowest.** Reuses existing JWT auth, order ownership check, and Checkout flow. | Medium (still requires token management or OTP verification alongside in-app UX). |
| **2. New backend components** | `InstallmentScheduler`, `NotificationWorker`, public pay-link controller, token service. | **Only `PaymentNotificationWorker` + `IEmailSender` (`DevelopmentFileEmailSender`).** | Same token service overhead + notification worker. |
| **3. Database changes** | Extra `PayLinkTokenHash`, `PayLinkExpiresAtUtc`, hash indexes on 2 tables. | **Zero token columns.** Only `PaymentPlans`, `PaymentPlanInstallments`, `PaymentNotifications`. | Needs token columns or link-session lookup table. |
| **4. Security requirements** | High risk: leaked email forwards payment capability; must scrub PII, rate-limit brute-force, revoke tokens everywhere. | **Standard JWT + `Order.UserId == currentUserId`.** Zero unauthenticated endpoints; zero PII risk. | Hybrid bearer + login still inherits token lifecycle edge cases. |
| **5. Email infrastructure** | Fragile: worker cannot build URL from SHA-256 hash without storing plaintext or delegating token generation inside worker. | **Trivial & reliable (Solves Issue 5A):** Email always links safely to `https://<client-host>/#/orders/{orderId}`. | Still requires passing or generating token at send time. |
| **6. Stripe integration complexity** | Same Checkout Session creation, plus extra `/pay-links` indirection. | **Direct Checkout Session on authenticated `POST .../installments/{instId}/payment-attempts`.** | Same as Option A. |
| **7. Flutter changes** | New unauthenticated `/pay/installment` route + custom error/expired screens. | **Reuse `OrderDetailsScreen`!** Customer clicks email deep link -> signs in if needed -> taps **Pay Now**. | Needs both screens. |
| **8. Testing effort** | Must test token expiry, tampering, replay, PII scrubbing, rate limiting, and in-app flows. | **Focused:** Tests authenticated installment pay + email outbox rendering + ownership `403/404`. | Highest (must test both paths). |
| **9. Committee demonstration** | Worse UX for live demo if clicking local file email opens a token screen disconnected from My Orders. | **Best for demo:** Judge sees scheduled plan -> opens generated local email preview -> views Order Details -> clicks Pay Now -> pays on Stripe -> status updates live. | Unnecessary dual path during presentation. |

### Final Chosen SNPL Workflow (Option B)

1. **Schedule Calculation & Order Creation:**
   - Customer selects **Scheduled Installments (SNPL)** during Flutter Checkout, chooses the **total installment count, including the initial down payment** (`2–4` total), the down-payment percentage (minimum `25%`), and an interval that keeps the complete repayment period within `14` days; optional bank reference remains informational.
   - Flutter calls `POST /api/orders/snpl-preview` -> Backend runs `PaymentScheduleCalculator` using integer minor units. The chosen total count includes Installment #1 (the down payment); the remaining balance is divided across `Count - 1` later installments, with any remainder allocated deterministically so `SUM == OrderTotalMinor` strictly. The preview returns exact EGP amounts and UTC due timestamps.
   - Customer confirms checkout -> `POST /api/orders` atomically deducts stock, creates `Order` (`PendingPayment`, `Unpaid`, initial reservation `Now + 45m`), `PaymentPlan` (`ScheduledSnpl`, `Active`), and exactly `Count` `PaymentPlanInstallments` (`DownPayment` + `Count - 1` `ScheduledInstallment`s, persisted `Status = Unpaid`).
2. **Down Payment (`Installment #1` of the total count):**
   - Customer immediately pays Down Payment via `POST /api/orders/{orderId}/installments/{installment1Id}/payment-attempts`.
   - Verified webhook settles `PaymentTransaction #1`, marks `Installment #1 = Paid`, `Order.PaymentStatus = PartiallyPaid`, and extends `Order.InventoryReservationExpiresAt` to `Plan.ExpiresAtUtc` (`FinalDueAtUtc + GracePeriodHours`).
3. **Derived Status + Single Notification Worker (`PaymentNotificationWorker`):**
   - Installment display state is **derived deterministically** whenever queried or displayed:
     - `NeedsReview` / `Canceled` / `Paid` -> returned directly from persisted `Status`.
     - `Unpaid && now < DueAtUtc` -> **`Scheduled`**
     - `Unpaid && DueAtUtc <= now <= GraceEndsAtUtc` -> **`Due`** (eligible for due notification)
     - `Unpaid && now > GraceEndsAtUtc` -> **`Overdue`** (bounded default handled at plan expiry)
   - One minimal `PaymentNotificationWorker : BackgroundService` runs on a 30–60s interval:
     1. Enqueues deduplicated `PaymentNotifications` rows for `Unpaid` installments crossing `DueAtUtc` (`NotificationType = InstallmentDue`, `DeduplicationKey = "inst:{id}:due"`) or `GraceEndsAtUtc` warning (`"inst:{id}:overdue"`), plus event-driven inserts on `SnplScheduleCreated`, `InstallmentPaidReceipt`, `PlanCanceled`, and `AdminResentNotification`.
     2. Claims due `Pending` rows via Gearix's existing `WITH (UPDLOCK, READPAST, ROWLOCK)` lease pattern and dispatches through `IEmailSender` with bounded exponential backoff retries (up to 5–8 attempts -> `DeadLetter`).
   - **Development/Demo Mail Delivery:** `DevelopmentFileEmailSender` writes clean `.html`/`.json` email previews (Order ID, Installment #/N, Amount EGP, Due Date, and deep link `/#/orders/{orderId}`) into a gitignored local folder (`artifacts/emails/`), sending zero real emails.
4. **Subsequent Installments & Early Payment:**
   - Customer opens the deep link `/#/orders/{orderId}` (authenticating via Gearix login if signed out), sees all installments (`Paid`, `Due`, `Scheduled` — early payment allowed anytime for any `Unpaid` installment on an `Active` plan!), clicks **Pay Now**, pays via Stripe Checkout, and signed webhooks settle the `PaymentTransaction`.
   - Once the final installment is verified `Paid` and `NetSettledMinor == OrderTotalMinor`, `Order.PaymentStatus` transitions `PartiallyPaid -> Paid`, `PaymentPlan.Status -> Completed`, and `Order.Status -> Confirmed` (eligible for fulfillment). Plan completion still requires every planned installment to have a verified successful capture.

---

## 6. Final Split Payment Workflow

1. **Order & Plan Creation:** Customer picks **Split Payment (2 Cards)** (`PaymentMode = "Split"`), selects optional Card 1 & Card 2 Bank/Product references from the Egyptian Bank Directory, and enters `Amount1Minor` + `Amount2Minor` (`Amount1Minor + Amount2Minor == OrderTotalMinor`, each `>= MinSplitLegMinor` e.g., `5,000` = `50.00 EGP`).
2. **Atomic Persistence:** `POST /api/orders` accepts customer-declared `bankId` and `cardProductId` for each Split leg; it validates both are present, each product belongs to the selected bank, and the two bank IDs differ before creating the plan. It then creates `Order` (`PendingPayment`, `Unpaid`, reservation `Now + 45m`), `PaymentPlan` (`SplitTwoCard`, `Active`), and 2 `PaymentPlanInstallments` (`SplitLeg` Seq 1 & Seq 2, `Status = Unpaid`, `DueAtUtc = CreatedAtUtc`). Only Leg 1 is initially eligible for a payment attempt. If the customer cannot identify two different banks, Flutter explains the declared-bank requirement and offers switching to Single or SNPL; Backend rejects the Split request rather than guessing or substituting a bank.
3. **Leg 1 Collection:** Customer pays Card 1 via `POST /api/orders/{orderId}/installments/{leg1Id}/payment-attempts` -> Stripe Checkout Session #1 (`cs_test_...`). On verified webhook (`checkout.session.completed` / `payment_intent.succeeded`): `PaymentTransaction #1` is written, Leg 1 becomes `Paid`, and `Order.PaymentStatus = PartiallyPaid` (`Order.Status` remains `PendingPayment`).
4. **Leg 2 Continuation & Completion:** Only after the Backend verifies Leg 1 as `Paid` does `StripeReturnScreen` (and `OrderDetailsScreen`) detect `PartiallyPaid` + unpaid Leg 2 and present **Pay Remaining Balance (Card 2: 4,000 EGP)**. The Leg 2 payment-attempt endpoint fails closed until this condition is true. Customer then pays Leg 2 -> Stripe Checkout Session #2 -> verified evidence writes `PaymentTransaction #2`, marks Leg 2 `Paid`, Plan `Completed`, `Order.PaymentStatus = Paid`, and promotes `Order.Status = Confirmed`.
5. **Edge-Case Guarantees:**
   - **Leg 1 succeeds, Leg 2 fails/expires:** Leg 1 remains safely `Paid`; Leg 2 stays `Unpaid` (`Failed`/`Expired` on `PaymentAttempt #2`), allowing safe retry with a new `Idempotency-Key` within the `45 min` Split window. If the plan is canceled, release stock after all Sessions/attempts are confirmed unable to collect; route the captured Leg 1 amount through the existing refund engine independently.
   - **Duplicate attempts / idempotency:** Filtered unique index `UX_PaymentAttempts_ActivePerInstallment`, `Serializable` lock `Orders -> PaymentPlans -> PaymentPlanInstallments`, and idempotency replay prevent duplicate sessions for the currently eligible leg. Leg 2 cannot be initiated until Leg 1 is verified `Paid`; the two legs are not initiated concurrently. Duplicate webhook delivery remains idempotent, and webhook arrival order cannot bypass the sequential eligibility gate.
   - **Webhook ordering:** Each webhook strictly resolves via `PaymentAttemptId -> PaymentPlanInstallmentId`. A delayed Leg 1 webhook may arrive after a verified Leg 1 reconciliation and after Leg 2 becomes eligible; processing remains idempotent and cannot create a second ledger entry. A Leg 2 event alone can never make Leg 1 or the order appear paid.
   - **Customer-declared Bank Info:** Gearix records `DeclaredBankId` / `DeclaredBankProductId` purely as customer-declared metadata on the installment. API and database constraints enforce that both declarations are present, banks differ, and each product belongs to its selected bank. Flutter clearly states declarations are not independently verified by Gearix. Stripe never rejects or reverses an otherwise successful payment because an observed BIN/issuer differs.

---

## 7. Final Bank/Card Reference Directory Design

The **Egyptian Bank and Credit Card Reference Directory** is **retained in full for MVP**.

### Candidate Egyptian Banks (Directory Entries Require Source Verification)

The following institutions are directory candidates only. The domains are navigation starting points, **not verified evidence for a card product or numeric limit**. Do not label the listed institutions/products or any limit as verified until an exact official source page/document and its verification timestamp are recorded.

| Code | Bank Name (EN / AR) | Candidate Official Website | Product/Limit Verification |
|---|---|---|---|
| `NBE` | National Bank of Egypt / البنك الأهلي المصري | `https://www.nbe.com.eg` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `BM` | Banque Misr / بنك مصر | `https://www.banquemisr.com` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `CIB` | Commercial International Bank / البنك التجاري الدولي | `https://www.cibeg.com` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `QNB` | QNB Alahli / بنك قطر الوطني الأهلي | `https://www.qnbalahli.com` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `BDC` | Banque du Caire / بنك القاهرة | `https://www.bdc.com.eg` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `ALEX` | AlexBank / بنك الإسكندرية | `https://www.alexbank.com` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `AAIB` | Arab African International Bank / البنك العربي الأفريقي الدولي | `https://www.aaib.com` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `HSBC` | HSBC Bank Egypt / بنك إتش إس بي سي مصر | `https://www.hsbc.com.eg` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `ADIB` | ADIB Egypt / مصرف أبوظبي الإسلامي مصر | `https://www.adib.eg` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |
| `FAB` | FABMISR / بنك أبوظبي الأول مصر | `https://www.fabmisr.com.eg` | Exact product source URL: `NULL`; verification timestamp: `NULL`; published limit values: `NULL`. |

### Mandatory Data & Financial Safety Rules
1. **Customer-Declared Only (`IsReferenceOnly = true`):** Customer chooses Bank, Card Category (`Credit | Debit | Prepaid`), and Card Product (`Classic`, `Gold`, `Titanium`, `Platinum`, etc.) to inform their own split allocation.
2. **No Payment Blocking:** Gearix NEVER blocks a checkout amount or rejects a Stripe payment based on published bank limits or Stripe's observed issuer string.
3. **Credit Limit Data Policy:** Never seed approximate, inferred, remembered, or otherwise unverified numeric limits as official values. Every published limit requires an **exact official source URL** (specific tariff/product document or page, not a generic bank homepage) and a `LastVerifiedAtUtc` timestamp for that value. If the value is unpublished, unavailable, or not verified, keep it `NULL`; do not substitute an estimate.
4. **Keep Limit Concepts Separate in UI, API, and Storage:** `PublishedMinimumLimitMinor` / `PublishedMaximumLimitMinor` represent only an officially published **credit-card credit line**. A daily online purchase limit is a separate spending control and must never be stored or displayed as a credit limit. Gearix cannot know a customer's actual available credit; it is account-specific and remains unknown to Gearix, so do not infer or display it as a bank-published product value. Debit and prepaid cards have no credit limit in this directory: both credit-limit fields must remain `NULL` and the UI must not show a credit-limit label/value for them.
5. **Zero Card Storage:** Never store full card numbers (PAN), CVV, PINs, or Stripe card tokens in Gearix tables. Keep unverified product/limit source URLs and verification timestamps `NULL`; retain numeric values only when backed by the exact verified official source.

---

## 8. Final Database Schema and Split Additive Migration Sequence

Addressing **Issue 5F**, schema updates are split into **three clean, small, purely additive migrations** (`M4a`, `M4b`, `M4c`) — never modifying or reinterpreting historical `Orders`, `PaymentAttempts`, `PaymentTransactions`, or `PaymentRefundRequests`.

### Migration M4a — `AddEgyptianBankDirectory`
- **`dbo.EgyptianBankDirectory`:** `Id` (`INT IDENTITY PK`), `BankCode` (`NVARCHAR(16) UNIQUE`), `BankNameArabic` (`NVARCHAR(120)`), `BankNameEnglish` (`NVARCHAR(120)`), `OfficialWebsiteUrl` (`NVARCHAR(300)`), `IsActive` (`BIT`), `DisplayOrder` (`INT`), `LastVerifiedAtUtc` (`DATETIME2`).
- **`dbo.EgyptianBankCardProducts`:** `Id` (`INT IDENTITY PK`), `BankId` (`INT FK -> EgyptianBankDirectory(Id)`), `CardProductNameEn` (`NVARCHAR(120)`), `CardProductNameAr` (`NVARCHAR(120)`), `CardType` (`NVARCHAR(24) CHECK IN ('Credit','Debit','Prepaid')`), `CardNetwork` (`NVARCHAR(24) CHECK IN ('Visa','Mastercard','Meeza')`), `PublishedMinimumLimitMinor` (`BIGINT NULL`), `PublishedMaximumLimitMinor` (`BIGINT NULL`), `CurrencyCode` (`NCHAR(3) CHECK (= 'EGP')`), `LimitNotes` (`NVARCHAR(300) NULL`), exact official product/tariff `SourceUrl` (`NVARCHAR(400) NULL`), per-value `LastVerifiedAtUtc` (`DATETIME2 NULL`), `IsActive` (`BIT`). Credit-limit fields are permitted only for `CardType = 'Credit'`; Debit/Prepaid rows keep both NULL. Populated limit values require an exact official source URL and verification timestamp. These fields never store daily online purchase limits or customer-available credit. Add unique alternate key `(Id, BankId)` to support the M4b product-to-declared-bank composite FK.
- *Zero impact on checkout/payment tables; can be seeded and verified independently.*

### Migration M4b — `AddMultiPaymentPlans`
- **Safe execution order:** (1) create `dbo.PaymentPlans` with its primary key; (2) create `dbo.PaymentPlanInstallments` with its primary key; (3) add nullable extensions to existing tables; (4) create required principal alternate keys, including `(PaymentPlans.Id, PaymentPlans.OrderId)`; (5) create foreign keys in dependency order; (6) create remaining unique/filtered/supporting indexes and check constraints. Ensure every referenced table/key exists before its dependent FK. Review generated SQL and rollback guards before applying.
- **Order-to-plan ownership (SQL-enforced):** retain `PaymentPlans.Id` as its PK and add alternate key `AK_PaymentPlans_Id_OrderId (Id, OrderId)`. Define `Orders` FK `(ActivePaymentPlanId, Id) -> PaymentPlans(Id, OrderId)` with `NO ACTION`; because SQL Server composite foreign keys use nullable-key semantics and `ActivePaymentPlanId` is nullable, historical rows with NULL remain unaffected, while any non-NULL active-plan reference must match the same order. EF Core 9 maps this with `HasOne<PaymentPlan>().WithMany().HasForeignKey(o => new { o.ActivePaymentPlanId, o.Id }).HasPrincipalKey(p => new { p.Id, p.OrderId }).OnDelete(NoAction)` (adapt types/names to entities); SQL Server enforces it independently of application checks. Keep the separate required `PaymentPlans.OrderId -> Orders.Id` ownership FK; defer the Orders-to-plan FK creation until after both tables, the nullable column, and principal alternate key exist. Use `NO ACTION` on both directions to avoid cascade cycles.
- **Installment and bank ownership constraints:** retain `(PaymentPlanId, OrderId) -> PaymentPlans(Id, OrderId)` for installment ownership. M4a provides alternate key `(EgyptianBankCardProducts.Id, BankId)`; M4b adds composite FK `(DeclaredBankProductId, DeclaredBankId) -> EgyptianBankCardProducts(Id, BankId)` so a product cannot be paired with another bank. Require both declared bank and product for `Kind = 'SplitLeg'`; add a filtered unique index on `(PaymentPlanId, DeclaredBankId) WHERE Kind = 'SplitLeg' AND DeclaredBankId IS NOT NULL` so the two Split legs cannot declare the same bank. This does not claim issuer verification; API validation repeats these checks in the locked plan-creation operation.
- **SQL Server / EF Core / rollback compatibility:** composite keys and alternate keys are supported by the installed EF Core 9 / SQL Server provider; the current `AppDbContext` already uses `HasAlternateKey` and composite `HasForeignKey` / `HasPrincipalKey` patterns. SQL Server does not check a composite FK row when a referencing component is NULL, so legacy `ActivePaymentPlanId = NULL` is compatible. Use `DeleteBehavior.NoAction` to avoid cascade cycles between Order ownership and the optional active-plan pointer. The M4b `Down()` guard must refuse rollback if any plan or installment rows exist; it may remove only the newly added constraints/columns/tables after proving those feature-owned tables are empty. Do not rewrite or backfill historical financial rows.
- **Additive Nullable Extensions on Existing Tables:**
  - `dbo.Orders`: `PaymentMode NVARCHAR(24) NULL` (`CHECK (PaymentMode IS NULL OR PaymentMode IN ('Single','Split','Snpl'))`), `ActivePaymentPlanId UNIQUEIDENTIFIER NULL`; ownership is enforced by composite FK `(ActivePaymentPlanId, Id) -> PaymentPlans(Id, OrderId) NO ACTION`.
  - `dbo.PaymentAttempts`: `PaymentPlanInstallmentId UNIQUEIDENTIFIER NULL` (`FK -> PaymentPlanInstallments(Id) NO ACTION`), plus unique filtered index `UX_PaymentAttempts_ActivePerInstallment` on `(PaymentPlanInstallmentId)` `WHERE [PaymentPlanInstallmentId] IS NOT NULL AND [Status] IN ('Created','RequiresCustomerAction','Processing','Succeeded','Unknown','NeedsReview')` -> guarantees max 1 active/settled attempt per installment at DB level.
- **`dbo.PaymentPlans`:**
  - `Id` (`UNIQUEIDENTIFIER PK`), `OrderId` (`INT FK -> Orders(Id) NO ACTION`), `UserId` (`NVARCHAR(450) FK -> AspNetUsers(Id)`), `PlanType` (`NVARCHAR(24) CHECK IN ('SplitTwoCard','ScheduledSnpl')`), `Status` (`NVARCHAR(24) CHECK IN ('Active','Completed','Defaulted','Canceled','NeedsReview')` — **`PartiallyPaidReview` removed!**), `TotalAmountMinor` (`BIGINT CHECK (> 0 AND <= 99999999)`), `CurrencyCode` (`NCHAR(3) CHECK (= 'EGP')`), `InstallmentCount` (`INT CHECK (>= 2 AND <= 4)`; Split is exactly `2`, SNPL is `2–4` total including the initial down payment), `IntervalDays` (`INT NULL`), `CancellationReason` (`NVARCHAR(256) NULL`), `ExpiresAtUtc` (`DATETIME2`), `CreatedAtUtc` (`DATETIME2`), `UpdatedAtUtc` (`DATETIME2`), `CompletedAtUtc` (`DATETIME2 NULL`), `CanceledAtUtc` (`DATETIME2 NULL`), `RowVersion` (`ROWVERSION`).
  - Alternate unique key `AK_PaymentPlans_Id_OrderId` (`Id, OrderId`) + filtered unique index `UX_PaymentPlans_OneActivePerOrder` on `(OrderId)` `WHERE [Status] IN ('Active','NeedsReview')`.
- **`dbo.PaymentPlanInstallments`:**
  - `Id` (`UNIQUEIDENTIFIER PK`), `PaymentPlanId` (`UNIQUEIDENTIFIER`), `OrderId` (`INT`), composite FK `(PaymentPlanId, OrderId) -> PaymentPlans(Id, OrderId)` (*prevents cross-order installment linkage!*), `SequenceNumber` (`INT CHECK (>= 1)`), `Kind` (`NVARCHAR(24) CHECK IN ('SplitLeg','DownPayment','ScheduledInstallment')`), `PlannedAmountMinor` (`BIGINT CHECK (> 0 AND <= 99999999)`), `CurrencyCode` (`NCHAR(3) CHECK (= 'EGP')`), `DueAtUtc` (`DATETIME2`), `GraceEndsAtUtc` (`DATETIME2 NULL`), `Status` (`NVARCHAR(24) CHECK IN ('Unpaid','Paid','Canceled','NeedsReview')` — *derived `Scheduled`/`Due`/`Overdue` computed dynamically!*), `SettledTransactionId` (`UNIQUEIDENTIFIER NULL FK -> PaymentTransactions(Id)`), `DeclaredBankId` (`INT NULL FK -> EgyptianBankDirectory(Id)`), `DeclaredBankProductId` (`INT NULL FK -> EgyptianBankCardProducts(Id)`), `LastFailureCode` (`NVARCHAR(64) NULL`), `PaidAtUtc` (`DATETIME2 NULL`), `CanceledAtUtc` (`DATETIME2 NULL`), `CreatedAtUtc` (`DATETIME2`), `UpdatedAtUtc` (`DATETIME2`), `RowVersion` (`ROWVERSION`). For SNPL, `InstallmentCount` is the total including its initial `DownPayment`.
  - Indexes/constraints: `UX_PaymentPlanInstallments_Plan_Seq` (`PaymentPlanId, SequenceNumber`), `UX_PaymentPlanInstallments_SettledTx` (`SettledTransactionId` `WHERE SettledTransactionId IS NOT NULL`), `IX_PaymentPlanInstallments_Status_DueAtUtc` (`Status, DueAtUtc`), and filtered unique `(PaymentPlanId, DeclaredBankId) WHERE Kind = 'SplitLeg' AND DeclaredBankId IS NOT NULL`. A check requires `DeclaredBankId` and `DeclaredBankProductId` for SplitLeg rows; the composite product/bank FK enforces product ownership. *(No `PayLinkTokenHash` column!)*

### Migration M4c — `AddPaymentNotificationsOutbox`
- **`dbo.PaymentNotifications`:**
  - `Id` (`UNIQUEIDENTIFIER PK`), `OrderId` (`INT FK -> Orders(Id)`), `PaymentPlanId` (`UNIQUEIDENTIFIER FK -> PaymentPlans(Id)`), `InstallmentId` (`UNIQUEIDENTIFIER NULL FK -> PaymentPlanInstallments(Id)`), `RecipientEmail` (`NVARCHAR(256)`), `NotificationType` (`NVARCHAR(40)` — `SnplScheduleCreated`, `InstallmentDue`, `InstallmentOverdue`, `InstallmentPaidReceipt`, `PlanCanceled`, `AdminResentNotification`), `DeduplicationKey` (`NVARCHAR(128) UNIQUE`), `ScheduledForUtc` (`DATETIME2`), `Status` (`NVARCHAR(24) CHECK IN ('Pending','Processing','Sent','Failed','Canceled','DeadLetter')`), `AttemptCount` (`INT`), `NextAttemptAtUtc` (`DATETIME2 NULL`), `LeasedUntilUtc` (`DATETIME2 NULL`), `SentAtUtc` (`DATETIME2 NULL`), `ProviderMessageId` (`NVARCHAR(128) NULL`), `SafeErrorCode` (`NVARCHAR(64) NULL`), `CreatedAtUtc` (`DATETIME2`), `RowVersion` (`ROWVERSION`). *(No `PayLinkTokenHash` column!)*

All three migrations include clean, guarded `Down()` methods and must pass `SqlServerMigrationVerificationTests` + `HasPendingModelChanges() == false` on `GearixCheckoutIntegrationTest` before activation.

---

## 9. Final API Endpoints

Existing endpoints (`/api/orders`, `/api/orders/{id}/payment-attempts`, `/api/webhooks/stripe`, `/api/admin/...`) remain 100% preserved for existing callers.

| Method & Route | Auth / Policy | Purpose | Notes |
|---|---|---|---|
| `GET /api/payments/egyptian-banks` | `[AllowAnonymous]` | Returns active `EgyptianBankDirectory` + `EgyptianBankCardProducts` + disclaimer (`IsReferenceOnly = true`) + `LastVerifiedAtUtc`. | Static/reference catalog only. |
| `POST /api/orders/snpl-preview` | `[Authorize]` | Computes authoritative server schedule (amounts & UTC due dates) without writing to DB. | Validates bounds (`SnplOptions`). |
| `POST /api/orders` *(Extended)* | `[Authorize]` | Optional `paymentPlan` (`mode: "Single" \| "Split" \| "Snpl"`, split legs or SNPL settings). | Omitting `paymentPlan` runs untouched `Single` order creation. Each Split leg supplies `declaredBankId` and `declaredBankProductId`; reject missing references, a product not owned by its declared bank, or identical bank IDs before persistence. Return a stable validation code for invalid customer declarations. |
| `GET /api/orders/{orderId}/payment-plan` | `[Authorize]` (Owner) | Returns `PaymentPlan`, all installments (with persisted + derived status, remaining balance, `canPay`, declared bank ref). | Enforces `Order.UserId == currentUserId`. |
| `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts` | `[Authorize]` (Owner + `Idempotency-Key`) | Initiates or safely replays Stripe Checkout Session for a specific Split leg or SNPL installment. | Works for both Split Card 1/2 and SNPL Down Payment & Installments 2..N. |
| `GET /api/admin/orders` *(Extended)* | `FinancialRefundRead` | Adds optional `paymentMode` & `planStatus` filters + `PaymentMode` & installment progress summary. | Preserves existing pagination & filters. |
| `GET /api/admin/orders/{orderId}` *(Extended)* | `FinancialRefundRead` | Includes `PaymentPlan`, installments, `PaymentNotifications` delivery status, 6-figure accounting summary, & `InventoryReservationExpiresAt`. | Side-effect free (`FinancialAudit` allowed). |
| `GET /api/admin/payment-plans` | `FinancialRefundRead` | Paginated operational view of active, overdue, defaulted, completed, and canceled multi-payment plans. | Read-only monitoring view. |
| `POST /api/admin/orders/{orderId}/payment-plan/cancel` | `FinancialRefund` (`FinancialRefundAdmin`) | Cancels unpaid installments (`Unpaid -> Canceled`), expires open Stripe Sessions (`/expire`), cancels plan (`Canceled`). | Required before full refund of partially-paid SNPL orders. |
| `POST /api/admin/orders/{orderId}/installments/{installmentId}/resend-notification` | `FinancialRefund` (`FinancialRefundAdmin`) | Enqueues a new `PaymentNotification` (`resend:{Guid}`) for an unpaid installment. | Audited; no public tokens created. |

*(Refund creation/approval/dispatch continues to use existing per-Charge `AdminRefundsController` endpoints unchanged.)*

---

## 10. Final Payment, Installment, and Plan State Machines

Addressing **Issue 5B** and **Issue 5C**, the state model clearly separates five independent layers:

### Layer 1 — `PaymentAttempt.Status` (Existing — Unchanged)
`Created -> RequiresCustomerAction -> Processing | Unknown -> Succeeded | Failed | Canceled | Expired | NeedsReview`
- A failed or expired attempt affects ONLY that attempt; the parent installment remains `Unpaid` and safely retryable.

### Layer 2 — `PaymentPlanInstallment` (Persisted Status vs Derived Display Status)
- **Persisted DB `Status` (4 crisp states):**
  - `Unpaid` -> initial state for every Split leg and SNPL installment.
  - `Paid` -> **only** after verified `PaymentTransaction (Type = Charge, Succeeded)` matches exact `PlannedAmountMinor`, `CurrencyCode = EGP`, and `OrderId`. Linked immutably via `SettledTransactionId`.
  - `Canceled` -> plan canceled or expired/defaulted while installment remained `Unpaid`. Never creates a Refund transaction.
  - `NeedsReview` -> amount/currency/metadata mismatch or late Stripe payment captured after installment was `Canceled`.
- **Derived UI/Query State when `Status == Unpaid`:**
  - `HasActiveAttempt` (`RequiresCustomerAction` / `Processing` / `Unknown`) -> `AttemptInProgress` (returns existing Checkout URL or awaits reconciliation; blocks concurrent second attempt).
  - For **Split**, expiry and second-leg eligibility use `SplitWindowMinutes` and `PaymentPlan.ExpiresAtUtc`. Do not apply SNPL `GraceEndsAtUtc`-derived `Due`/`Overdue` logic to Split installments; `GraceEndsAtUtc` is NULL for Split and does not define Split eligibility or expiry.
  - For SNPL only: `now < DueAtUtc` -> **`Scheduled`** *(early payment allowed in Option B if Plan == `Active`)*; `DueAtUtc <= now <= GraceEndsAtUtc` -> **`Due`**; `now > GraceEndsAtUtc` -> **`Overdue`**. These grace-derived states do not apply to Split.
- **Failure & Retry Rule:** If a customer's attempt fails or times out (`Failed` / `Expired` / `Canceled`), `Installment.Status` stays **`Unpaid`**, `LastFailureCode` records safe code, and customer may retry with a fresh `Idempotency-Key` as long as `PaymentPlan.Status == Active` and `now <= Plan.ExpiresAtUtc`.

### Layer 3 — `PaymentPlan.Status` (5 Crisp States — `PartiallyPaidReview` Removed)
`Active -> Completed | Defaulted | Canceled | NeedsReview`
- `Active`: Default on order creation; remains **`Active`** throughout normal partial payments (`Split` Card 1 paid, or `SNPL` Down Payment paid). **Issue 5B resolved.**
- `Completed`: All installments `Paid` and `TotalCapturedMinor == TotalAmountMinor`.
- `Canceled`: Canceled by customer (only allowed directly when `TotalCapturedMinor == 0`) or by `FinancialRefundAdmin` (`POST .../payment-plan/cancel` marks unpaid installments `Canceled`).
- `Defaulted`: Automated plan expiration at `PaymentPlan.ExpiresAtUtc`; for SNPL this includes the configured grace period after the final due date. Split expiration is governed by `SplitWindowMinutes` and `PaymentPlan.ExpiresAtUtc`, never by nullable `GraceEndsAtUtc`. Marks unpaid installments `Canceled` and retains collected funds cleanly for admin/refund clearance.
- `NeedsReview`: Overpayment, late webhook after plan closure, amount mismatch, or contradictory Stripe evidence.

### Layer 4 & 5 — `Order.PaymentStatus` & `Order.Status` (Existing Constants Preserved)
- `Order.PaymentStatus`:
  - `Unpaid`: `NetSettledMinor == 0` when no refund/review classification takes precedence.
  - `PartiallyPaid`: `0 < NetSettledMinor < OrderTotalMinor` (including an active refund pending on a partially paid plan where applicable).
  - `Paid`: `NetSettledMinor == OrderTotalMinor` -> **ONLY state eligible to transition `Order.Status`: `PendingPayment -> Confirmed`!** Use the single authoritative calculation defined above.
  - `PartiallyRefunded`: `TotalRefundedMinor > 0 && NetSettledMinor > 0`.
  - `Refunded`: `NetSettledMinor == 0 && TotalCapturedMinor > 0 && RemainingUncollectedMinor == 0 && no unresolved PaymentAttempt can still collect && (PaymentPlan == null || Plan.Status in [Canceled, Defaulted, Completed])`. A `Completed` plan is valid here after every captured charge has been fully refunded; `Completed` does not prevent a fully refunded order from reaching `Refunded`.
  - `RequiresReview`: Latches on any anomaly (`PaymentPlan.NeedsReview`, over-collection, negative refund capacity, late payment on closed order).

**Authoritative precedence (all payment modes):** Evaluate financial contradictions first and latch `RequiresReview`; otherwise classify only from verified successful capture/refund evidence and `NetSettledMinor`. A pending or failed refund is not included in `TotalRefundedMinor` and cannot cause either refund status. If any attempt can still collect, do not report the order as fully `Refunded`; preserve the safe nonterminal state or require review until that exposure is resolved. A successful partial refund takes precedence over `PartiallyPaid` whenever the order retains a positive net amount. The financial status precedence is:

| Verified evidence | `Order.PaymentStatus` |
|---|---|
| Mismatch, over-collection, negative balance, or contradictory provider evidence | `RequiresReview` |
| No successful collection and no successful refund (`NetSettledMinor = 0`) | `Unpaid` |
| `TotalRefundedMinor > 0` and `NetSettledMinor > 0` | `PartiallyRefunded` (takes precedence over `PartiallyPaid`) |
| Captured funds are fully refunded (`TotalCapturedMinor > 0`, `NetSettledMinor = 0`), no collectible attempt/unpaid balance remains, and all other refund closure conditions hold | `Refunded` |
| `TotalRefundedMinor = 0` and `0 < NetSettledMinor < OrderTotalMinor` | `PartiallyPaid` |
| `NetSettledMinor = OrderTotalMinor`, with all required installments verified Paid | `Paid` |

Payment and fulfillment share this one net calculation. Fulfillment additionally requires every required installment to be verified `Paid`; for Single orders that installment condition is vacuous. Representative transitions:

| Mode | Evidence | Expected status / fulfillment |
|---|---|---|
| Single | Order 10,000; captured 10,000; no successful refund | `Paid`; fulfillment may proceed only if all other existing gates pass. |
| Single | Same charge; successful refund 2,500 | `PartiallyRefunded`; fulfillment blocked. |
| Split | Order 10,000; Leg 1 captured 5,000; Leg 2 unpaid | `PartiallyPaid`; fulfillment blocked. After Leg 2 is verified Paid and net equals 10,000: `Paid`. |
| Split | Both legs captured 10,000; successful refunds 3,000 | `PartiallyRefunded`; fulfillment blocked. |
| SNPL | Order 10,000; down payment 2,500 captured; remaining installments unpaid | `PartiallyPaid`; fulfillment blocked. |
| SNPL | All installments captured and verified Paid, then all captured funds successfully refunded and no collection exposure remains | `Refunded`, including when plan status is `Completed`; fulfillment blocked. |

The existing Single-payment path and refund engine remain authoritative for Single orders. Multi-Payment implementation must extend the shared status calculation to account for plans and installment completion without changing historical transaction interpretation.

### Failure & Concurrency Recovery Matrix (Issue 5C Guarantees)
1. **Stripe Checkout Session created, local SQL save fails:** `RegisterPlanPaymentAttemptAsync` persists `PaymentAttempt` (`Created`) **before** calling Stripe, updates Checkout Session ID in short follow-up SQL transaction, and if Session save fails while client already redirected, webhook (`checkout.session.completed` carrying metadata `gearix_payment_attempt_id`) + `PaymentReconciliationService` still locate `PaymentAttempt` cleanly and settle the installment without creating a duplicate Charge.
2. **Stripe payment succeeds, webhook handler temporarily down:** Webhook returns HTTP non-2xx or remains `Pending`/`Failed` in `PaymentWebhookEvents` and is recovered automatically by `PaymentWebhookRetryService` and `PaymentReconciliationService` (`RequiresCustomerAction` / `Unknown` polling).
3. **Duplicate webhook delivery:** Deduplicated by `PaymentWebhookEvents` unique `(Provider, ProviderEventId)` and guarded by `SettledTransactionId` unique filtered index + `IsStaleAfterConfirmedSuccess`.
4. **Customer rapid double-click / multiple browser tabs:** Client sends `Idempotency-Key` -> `(OrderId, ClientIdempotencyKeyHash)` replays the existing session URL. Distinct `Idempotency-Key` on two tabs targeting the same currently eligible installment hits `Serializable` lock `Orders -> PaymentPlans -> PaymentPlanInstallments` + `UX_PaymentAttempts_ActivePerInstallment` (second request cleanly receives `409 Conflict` or replays the open attempt per endpoint contract, never launching 2 Checkout Sessions for one installment). Split Leg 2 is ineligible until Leg 1 is verified `Paid`; attempts for the two legs are never initiated concurrently. Capacity is checked under the order lock before either eligible leg can collect.
5. **Timeout with `Unknown` outcome:** `PaymentAttempt` enters `Unknown` (counted in `ActiveAttempts`, keeping capacity reserved!). `PaymentReconciliationService` reads Stripe by `ProviderSessionId` / `ProviderPaymentIntentId`. Gearix **never** issues a second Checkout Session for that installment until the `Unknown` attempt is resolved.

---

## 11. Refund and Cancellation Workflows (Issue 5D Resolution)

### Authoritative Six-Amount Financial Model

Every multi-payment order exposes these exact, checked integer minor-unit figures (`BIGINT`):

**Single authoritative net-settlement formula:** `NetSettledMinor = TotalCapturedMinor - TotalRefundedMinor`. `NetRetainedMinor` is a backward-compatible alias and must always equal `NetSettledMinor`. Derive both from verified successful captures and verified refunds using checked integer arithmetic; do not maintain competing formulas. The same value governs payment status, payment completion and fulfillment eligibility, and the order-level net amount used by refund processing. Per-charge refundable capacity continues to reserve successful, pending, and unknown refunds under the existing refund engine, and its verified refund totals must reconcile to `TotalRefundedMinor`. Negative or contradictory results require review; never clamp them to zero.

1. `OrderTotalMinor` — Immutable sum of `OrderItems` at checkout (e.g., `1,200,000` minor = `12,000.00 EGP`).
2. `TotalCapturedMinor` — `SUM(PaymentTransactions.AmountMinor)` where `Type == 'Charge' && Status == 'Succeeded'`.
3. `TotalRefundedMinor` — `SUM(Succeeded Internal Refunds)` + `SUM(Verified External Refunds)` linked to this order's Charges.
4. `RemainingUncollectedMinor` — `SUM(PaymentPlanInstallments.PlannedAmountMinor)` where `Status == 'Unpaid'`.
5. `NetSettledMinor` — `TotalCapturedMinor - TotalRefundedMinor`; `NetRetainedMinor` is an alias and must equal it.
6. `CanceledUnpaidMinor` — `SUM(PaymentPlanInstallments.PlannedAmountMinor)` where `Status == 'Canceled'`.

**Strict Accounting Rule:** Only `TotalCapturedMinor` (money actually collected by Stripe) can ever be refunded. Unpaid or canceled installments (`CanceledUnpaidMinor`) are **NEVER** represented as refund transactions.

### Resolution of the Mandatory SNPL Partial-Payment Cancellation Scenario
Example: **Order = 12,000 EGP | Captured = 8,000 EGP (`Inst 1` 4,000 + `Inst 2` 4,000) | Unpaid = 4,000 EGP (`Inst 3`)**

1. **Step 1 — Cancel Plan (`POST /api/admin/orders/{id}/payment-plan/cancel`, `FinancialRefundAdmin`):**
   - Serializes `Order -> PaymentPlan -> PaymentPlanInstallments`.
   - Marks `Inst 3` (`4,000 EGP`) `Status = Canceled` -> `RemainingUncollectedMinor` becomes `0`, `CanceledUnpaidMinor` becomes `4,000 EGP`. Zero `PaymentTransaction (Refund)` written!
   - Marks `PaymentPlan.Status = Canceled`. Expires any open Stripe Checkout Session for `Inst 3` via `/expire` and verifies every related attempt is terminal or otherwise cannot collect. A failed, ambiguous, or unavailable expiration/attempt check keeps the reservation held.
   - Once order/plan cancellation is committed, every open Session is confirmed expired or resolved, and no unresolved attempt can still collect, `Order.Status` may transition to `Cancelled` and reserved stock is released atomically. This release is independent of refund settlement. `Order.PaymentStatus` remains `PartiallyPaid` (`8,000` captured retained) until refund evidence changes it.
2. **Step 2 — Refund Captured Charges (Reusing Existing Per-Charge Engine):**
   - Existing `RefundRepository.GetRefundChargesAsync(orderId)` displays both Charges (`Charge 1: 4,000 available`, `Charge 2: 4,000 available`).
   - `FinancialRefundAdmin #1` submits standard `PaymentRefundRequests` (`4,000` on Charge 1, `4,000` on Charge 2); `FinancialRefundAdmin #2` approves & dispatches (when `Refunds:Enabled == true`).
3. **Step 3 — Final Ledger & Order Resolution (`RefundRepository.ApplyProviderStateAsync`):**
   - After Charge 1 refunds (`4,000` refunded, `4,000` retained): `Order.PaymentStatus = PartiallyRefunded`.
   - After Charge 2 refunds (`8,000` total refunded == `TotalCapturedMinor`):
     - Because `RemainingUncollectedMinor == 0`, no unresolved attempt can still collect, and `PaymentPlan.Status` is `Canceled`, `Defaulted`, or `Completed`, `Order.PaymentStatus` transitions cleanly to **`Refunded`**. The order may already be `Cancelled` and inventory released after safe plan cancellation; refund settlement does not gate or repeat inventory release.
   - **Safety Guard:** `RefundRepository` rejects/blocks creating refunds against a `PartiallyPaid` SNPL/Split order whose `PaymentPlan.Status == Active` until the unpaid installments are canceled first, preventing an active installment from paying after a refund started.

---

## 12. Inventory and Fulfillment Rules (Issue 5E Resolution)

Simplified, fixed-default MVP policy (no over-engineered policy engine):

| Mode | Initial Hold at Order Creation | Hold Extension After First Payment | Fulfillment Eligibility (`Order.Status = Confirmed`) | Stock Release on Expiration / Cancel |
|---|---|---|---|---|
| **Single (`Full`)** | `30 minutes` (`InventoryReservationExpiresAt`) | N/A | `Paid` (`100%` captured) | Existing `OrderReservationExpirationService` (`Unpaid`, 0 captured) |
| **Split (2 Cards)** | `45 minutes` (`SplitWindowMinutes`) | Keeps original `45 min` deadline after verified Leg 1 payment | Strictly when **both** legs verified `Paid` (`NetSettled == Total`) | If `0` captured -> auto-release on expiry. If Leg 1 captured and the plan is canceled/defaulted, release stock only after cancellation is committed, all open Sessions are confirmed expired/resolved, and no unresolved attempt can still collect. Refund captured funds independently through the existing refund engine; do not wait for `PaymentStatus == Refunded` to release inventory. |
| **SNPL** | `45 minutes` until Down Payment completes (minimum down payment `25%`, `2–4` **total** installments including down payment, repayment period `<= 14` days, `GracePeriodHours = 48`) | **On Down Payment verified `Paid`**, extend `InventoryReservationExpiresAt = Plan.ExpiresAtUtc` (`FinalDueAt + 48h`) | Strictly when **all** installments `Paid` (`NetSettled == Total`) | Never prematurely release by the 30m timeout once Down Payment is `Paid`. On unpaid timeout -> auto-release only after all Sessions/attempts are terminal. On default/cancel after partial payment, release stock once plan cancellation is committed, every open Session is expired/resolved, and no unresolved attempt can still collect; refund captured funds independently. |

**Hard Invariants:**
- Unit prices freeze in `OrderItems` at checkout; later catalog changes do not alter an active SNPL schedule.
- Fulfillment (`Confirmed` -> `Processing` -> `Shipped` -> `Delivered`) is gated unconditionally on `Order.PaymentStatus == PaymentStatuses.Paid && NetSettledMinor == OrderTotalMinor`, using the same authoritative calculation; no separate captured-minus-refunded variant is permitted.
- **Inventory/refund decoupling:** Releasing a canceled order's reservation does not wait for a Stripe refund to settle. The release requires a committed order/plan cancellation, confirmed expiration or resolution of all open Checkout Sessions, and no unresolved attempt that can still collect. If these facts cannot be established, keep stock reserved. Any late successful collection after release is routed to review and cannot confirm or fulfill the canceled order. Refund requests/reconciliation continue independently against captured charges through the existing refund engine.

---

## 13. Backend and Flutter Implementation Scope

### Backend (`Shopify-Backend-API`)
- **Domain (`Shopify.Domain`):** Add `PaymentPlan`, `PaymentPlanInstallment`, `PaymentNotification`, `EgyptianBank`, `EgyptianBankCardProduct`; add nullable `PaymentMode`/`ActivePaymentPlanId` on `Order` and `PaymentPlanInstallmentId` on `PaymentAttempt`.
- **Application (`Shopify.Application`):**
  - `PaymentScheduleCalculator` (integer minor-unit SNPL division & UTC schedule generation + Split validation).
  - `OrderPaymentBalanceCalculator` & `PaymentStateMachine.AfterMultiCollection` (opt-in multi-payment balance mode keeping single-payment `FULL_ORDER_EGP_V1` untouched).
  - `INotificationServices` (`IEmailSender`, `EmailMessage`).
  - Additive contracts in `OrderContracts`, `PaymentContracts`, `AdminDashboardContracts`.
- **Infrastructure (`Shopify.Infrastructure`):**
  - EF configurations + split migrations (`M4a`, `M4b`, `M4c`) + Bank directory reference seed helper.
  - `PaymentPlanRepository` / extensions inside `OrderCheckoutRepository`, `PaymentRepository`, `InventoryReservationPolicy`, `RefundRepository`, `AdminDashboardRepository`.
  - `StripePaymentGateway.ExpireCheckoutSessionAsync`.
  - `NotificationRepository` (outbox enqueue + `UPDLOCK, READPAST` claim) + `DevelopmentFileEmailSender`.
- **API (`Shopify.Api`):**
  - `EgyptianBanksController` (read-only list), `OrdersController` (`snpl-preview`, extended `POST /api/orders`, `GET .../payment-plan`), `PaymentsController` (`POST .../installments/{instId}/payment-attempts`), `AdminDashboardController` / `AdminOrdersController` extensions (`cancel` plan, `resend-notification`, `payment-plans` read), `PaymentNotificationWorker` (`BackgroundService`).

### Flutter (`lib/`)
- **Models & Repositories:** Update `OrderSummary`/`OrderDetail` models, add `EgyptianBanksRepository` & `PaymentPlan` models, extend `CheckoutRepository` & `AdminDashboardRepository`.
- **Checkout (`CheckoutScreen` & `StripeReturnScreen`):**
  - Payment Mode selector: `Pay Full Now` | `Split Across 2 Cards` | `Scheduled Installments (SNPL)`.
  - Split has separate bank and card-product selectors for each leg. Require two distinct selected banks and ensure a selected product belongs to the selected bank; disable submission and explain the error if the user cannot make a valid selection. Show an explicit EN/AR notice that bank selections are customer-declared and not verified by Gearix. Preserve the informational directory disclaimer (`IsReferenceOnly`); never request or store PAN/CVV/PIN.
  - Split inputs (`Card 1 EGP` + auto-calculated `Card 2 EGP` validation) and SNPL server preview widget (down payment %, installment schedule & local dates).
  - Multi-step return screen showing `Card 1 Paid -> Pay Remaining Card 2 Now` or `Down Payment Paid -> View Schedule`.
- **Customer Order Details (`OrderDetailsScreen`):** Display Payment Plan progress bar, per-installment cards (`Paid`, `Due`, `Overdue`, `Scheduled`, `Canceled`) with authenticated **Pay Now** button for any eligible unpaid installment.
- **Admin Dashboard:** Add Payment Mode badge & filter on Admin Orders, **Payment Plan & Installments** panel + **Notification Outbox History** inside Admin Order Detail, and `FinancialRefundAdmin`-only buttons (**Cancel Unpaid Plan**, **Resend Notification**).

### Scope A Implementation Handoff Checklist

1. **M4a — Bank Directory:** Add directory/product schema, the `(Id, BankId)` product alternate key, and only verified reference data; keep `MultiPayment:Enabled` and `MultiPayment:BankDirectoryEnabled` false until M4a tests and migration verification pass.
2. **M4b — Payment Plans:** Add plan/installment entities and constraints; enforce same-order active-plan ownership, same-plan installment ownership, valid product/bank pairing, and different declared banks for the two Split legs in both locked API validation and SQL constraints. Keep Split/SNPL flags false until M4b verification passes.
3. **M4c — Notifications:** Add the outbox and worker using existing notification infrastructure; keep `MultiPayment:NotificationsEnabled` false until M4c verification passes.
4. **Feature activation:** Enable only the verified feature stage under `MultiPayment:Enabled`; enable only its matching child flag. Never couple Multi-Payment switches to `Refunds:Enabled`. Preserve the existing refund configuration and Single-payment flows.
5. **Verification gates:** Run generated-SQL review, EF model/snapshot consistency, migration guard tests, SQL ownership/bank-constraint tests, payment status and refund regression tests, Split/SNPL concurrency tests, Flutter EN/AR validation tests, and the relevant Release build before each controlled activation. No production or Live-mode activation is implied.

---

## 14. Testing and Acceptance Criteria

| Suite / Area | Environment | Required Passing Coverage |
|---|---|---|
| **Pure Unit Tests** | xUnit (`Shopify.Auth.Tests`) | `PaymentScheduleCalculator` rounding (`SUM == Total`), UTC dates, `OrderPaymentBalanceCalculator` Split/SNPL vs `Single`, `AfterMultiCollection` (`Unpaid -> PartiallyPaid -> Paid -> RequiresReview`), derived installment status (`Scheduled`/`Due`/`Overdue`). |
| **SQL Concurrency & Lifecycle** | `GearixCheckoutIntegrationTest` (isolated `RunPrefix` test records, zero destructive DB resets) | Concurrent duplicate attempts on the same currently eligible `InstallmentId` (unique filtered index blocks a second session); Leg 2 attempt is rejected until Leg 1 is verified `Paid`; sequential Split collection respects the order total; SNPL with paid down payment survives the initial 45m window (`OrderReservationExpirationService` skips it); unpaid order expires safely only after no attempt can collect; backward compatibility for existing `Single` orders. |
| **Refund, Cancellation & Inventory SQL** | `GearixCheckoutIntegrationTest` | Split 2-charge refunds via standard `PaymentRefundRequests`; canceling a partially paid plan releases stock only after all Sessions/attempts are safely terminal, without waiting for refunds; SNPL 12,000 / 8,000 captured / 4,000 canceled unpaid creates **0** refund rows for the unpaid installment; `PaymentStatus = Refunded` is reached only after all captured funds are refunded (including a `Completed` plan); attempt to refund while plan is still `Active` is blocked. |
| **Refund compatibility and rollout flags** | Unit + API integration | `Refunds:Enabled` behavior for existing Single-order endpoints is unchanged; MultiPayment flags default false and gate only Multi-Payment; refund requests still use existing per-Charge engine and authorization. |
| **Status precedence** | Unit + SQL Server | Cover every row of the authoritative status table, including PartiallyRefunded precedence, pending/failed refund exclusion, RequiresReview precedence, and Single/Split/SNPL examples; fulfillment requires net equals total and every required installment Paid. |
| **Plan ownership constraints** | SQL Server migration + integration | Reject cross-order `Orders.ActivePaymentPlanId`; reject cross-order installment plan linkage; permit legacy NULL active plan references; verify SQL Server FK creation and EF Core model snapshot consistency. |
| **Split bank declaration** | API + SQL Server + Flutter | Reject missing/identical declared banks and product/bank mismatch; SQL constraints reject cross-bank product association and same-bank Split legs; Flutter validates and explains customer-declared/unverified status; successful provider payment is not rejected for issuer mismatch. |
| **Migration ordering and rollback** | Migration verification + generated SQL review | Exercise M4b dependencies in the prescribed creation order, confirm all FKs reference established principal keys, verify `NO ACTION` avoids cascade cycles, and confirm guarded `Down()` refuses rollback if payment-plan records exist. No historical rows are rewritten. |
| **Notification Outbox** | Unit + SQL Server + `DevelopmentFileEmailSender` | `DeduplicationKey` stops duplicate `InstallmentDue` inserts; `UPDLOCK, READPAST` leases cleanly under concurrency; backoff retries -> `DeadLetter`; preview `.html`/`.json` files generated cleanly. |
| **Authorization & Security** | `WebApplicationFactory` + SQL Identity | Customer cannot view/pay another customer's `PaymentPlan` (`403`/`404`); `FinancialAudit` reads all Admin Plan/Notification views (`200`) and receives `403` on `/cancel` & `/resend-notification`; generic `Admin` & anonymous get `403`/`401`. |
| **Stripe Fake HTTP & Webhook** | `FakeStripeHandler` | Metadata verification, sequential Leg 1 verification before Leg 2 Session creation, delayed/duplicate webhook delivery remains idempotent, Stripe `/expire` called on canceled installment, and no webhook alone bypasses installment eligibility. |
| **Flutter & Build Gates** | `flutter test --no-pub`, `flutter analyze --no-pub`, `dotnet build -c Release`, `dotnet test -c Release` | All existing + new widget/navigation tests (Split, SNPL preview, Order Details `Pay Now`, Admin Dashboard `FinancialAudit` vs `FinancialRefundAdmin`, EN/AR RTL) pass with zero analyzer/compiler warnings. |

---

## 15. Committee Demonstration Scenario (Live Walkthrough Script)

1. **Baseline & Bank Directory:** Show Checkout `Pay Full` (existing behavior unchanged), then switch to **Split Payment (2 Cards)**, open the **Egyptian Bank Directory** dropdown (`NBE`, `CIB`, `Banque Misr`, etc.), show that limits remain unavailable (`NULL`) until an exact official source URL and verification timestamp are recorded, and present the reference-only disclaimer.
2. **Split Payment Live Flow (10,000 EGP Order):**
   - Split as `6,000 EGP` (Card 1) + `4,000 EGP` (Card 2). Pay Card 1 on Stripe Test Checkout.
   - Show Gearix return screen & SQL/Admin state: `Order.PaymentStatus = PartiallyPaid`, `Order.Status = PendingPayment` (fulfillment locked!), `Remaining = 4,000 EGP`.
   - Click **Pay Card 2 Remaining (4,000 EGP)** -> pay Card 2 on Stripe Test Checkout -> Order updates to `Paid` + `Confirmed`, backed by **two independent Stripe Charges**.
3. **SNPL Live Flow (12,000 EGP Order, 3 Total Installments Including Down Payment):**
   - Select SNPL, choose `3` total installments (the initial down payment is Installment #1), trigger server-calculated preview (`Day 1: 4,000` down payment, `Day 2: 4,000`, `Day 3: 4,000`), pay Down Payment -> `PartiallyPaid`, Plan `Active`, reservation extended beyond 30 minutes.
   - Open generated email preview from `DevelopmentFileEmailSender` (`artifacts/emails/`) -> click the deep link to `/#/orders/{orderId}` -> pay remaining installments via **Pay Now** -> reaches `Paid` & `Confirmed`.
4. **Partial Cancellation & Refund Accounting:**
   - On a second SNPL order (`8,000` captured, `4,000` unpaid `Inst 3`), login as `FinancialRefundAdmin` (or inspect Admin Dashboard audit view), cancel the plan -> show `Inst 3 = Canceled` (**0 refund transactions created for unpaid 4,000 EGP**), and demonstrate independent per-Charge refund capacity on the 2 captured Charges (`4,000` + `4,000`).
5. **Admin Governance:** Switch between `FinancialAudit` (read-only access to all Overview, Plans, Orders, Notifications, Permissions) and customer accounts (`403` isolation).

---

## 16. MVP vs. Post-MVP Feature Classification

| Capability / Component | Scope A: Committee-Ready MVP *(Implement Now)* | Scope B: Post-MVP Enhancements *(Deferred)* |
|---|---|---|
| **Split Payment (2 Cards)** | Full checkout flow, atomic 2-leg plan, independent Checkout Sessions, `PartiallyPaid -> Paid`, retries, full concurrency guards. | Arbitrary N-card splits (`> 2` cards). |
| **SNPL (Option B)** | Server `PaymentScheduleCalculator`, `2–4` total installments including the initial down payment (`<= 14` days), authenticated in-app **Pay Now**, early pay, derived `Scheduled/Due/Overdue` display states. | Automated off-session card-on-file charging / SEPA / Fawry cash-code integration, customer self-service rescheduling. |
| **Notifications & Email** | `IEmailSender`, `DevelopmentFileEmailSender`, `PaymentNotifications` outbox + single `PaymentNotificationWorker`, due/overdue/receipt emails, admin manual resend. | Production SMTP/SendGrid/Resend provisioning, SMS/WhatsApp reminders, Arabic/English localization template editor UI. |
| **Egyptian Bank Directory** | Candidate institution reference catalog (`M4a`); numeric credit-limit values remain NULL until individually verified against an exact official source URL and timestamp; read API, checkout selector + reference-only disclaimer. | Automated bank tariff scraper / Admin CRUD catalog manager, storing observed Stripe `PaymentMethod.Card` analytics columns. |
| **Refunds & Cancellation** | Existing per-Charge `PaymentRefundRequests` (`RefundService`/`RefundRepository`), Admin cancel unpaid plan (`/expire` Stripe Sessions), fixed `RefundRepository` `PartiallyPaid -> Refunded` on canceled plan. | `PaymentRefundBatches` table, one-click proportional/LIFO `RefundAllocationService`, automated abandonment refund enqueueing. |
| **Audit & Admin Dashboard** | Extended Orders filter, Order Detail plan/installments/notifications view, `PaymentPlans` monitor, Cancel Plan & Resend buttons gated on `FinancialRefund`. | Dedicated `PaymentPlanTransitions` append-only table, automated BI/cohort default reporting, manual installment reschedule UI. |

---

## 17. Owner Decision Register — Approved

All architectural choices (`Option B` authenticated SNPL, per-Charge refund reuse, 3 split migrations, single notification worker, `PartiallyPaidReview` removal) are finalized above. The Project Owner has approved the documented MVP defaults, inventory policy, and phased Scope A implementation authorization; no further owner decision is pending for these items.

| ID | Decision | Owner-Approved Decision | Status |
|---|---|---|---|
| **OD-MVP-1** | MVP policy defaults: `SplitWindow = 45m`, `MinSplitLeg = 50 EGP`, `SNPL MinOrder = 1,000 EGP`, `Count = 2–4 total installments including the initial down payment`, `MinDownPayment = 25%`, `MaxRepaymentDays = 14`, `GracePeriod = 48h`. | **APPROVED BY THE PROJECT OWNER** — use these defaults via `IOptions<MultiPaymentOptions>`. | **Approved.** |
| **OD-MVP-2** | Partial-payment inventory release policy. | **APPROVED BY THE PROJECT OWNER** — release only after plan/order cancellation is committed, every open Session is confirmed expired or resolved, and no unresolved attempt can still collect. Refunds continue independently through the existing refund engine; uncertain collection state keeps stock reserved. | **Approved.** |
| **OD-MVP-3** | Phased Scope A implementation in order M4a (`EgyptianBankDirectory`) -> M4b (`PaymentPlans`) -> M4c (`PaymentNotifications`), keeping all `MultiPayment` feature flags `false` until their respective stages pass verification and preserving the existing `Refunds:Enabled` value independently. | **APPROVED BY THE PROJECT OWNER** — phased Scope A implementation is authorized. | **Approved; no further owner decision is pending.** |

## FINAL ARCHITECTURE DECISIONS — READY FOR IMPLEMENTATION

The four final concerns are resolved: (1) existing refund configuration and Single-order refund behavior remain independent of Multi-Payment rollout flags; (2) payment status uses one mathematically consistent net-settlement precedence and installment-aware fulfillment gate; (3) SQL Server composite foreign keys enforce order/plan and installment/plan ownership while preserving legacy NULL references; and (4) Split requires two distinct customer-declared banks with matching products, enforced by API, database, and Flutter validation without claiming issuer verification.

**Acceptance gates:**
- Refund rollout: existing Single refund configuration and authorization behavior are unchanged; new Multi-Payment flags default false and do not gate or disable the existing refund subsystem.
- Financial status: checked `NetSettledMinor = TotalCapturedMinor - TotalRefundedMinor`, `NetRetainedMinor` equals it; status precedence follows the matrix above, pending/failed refunds do not count as successful refunds, and fulfillment requires full net settlement plus every required installment verified Paid.
- Ownership integrity: SQL Server rejects an order pointing to another order's plan and an installment pointing to another order's plan; legacy NULL active-plan references remain valid; generated migration ordering and guarded rollback are verified before deployment.
- Split declaration: every leg has a bank and a product belonging to that bank; the two banks differ; invalid declarations are rejected with a stable API error and clear Flutter guidance; declarations remain informational and no provider issuer mismatch reverses successful payment evidence.

No additional owner decisions are pending. OD-MVP-1, OD-MVP-2, and OD-MVP-3 are approved by the Project Owner. Scope A is ready to begin with M4a, followed by M4b and M4c, using the handoff checklist above and stage-by-stage verification. Existing Single Payment and refund paths are extended, never replaced; do not change the existing `Refunds:Enabled` configuration to control Multi-Payment rollout. Multi-Payment flags start false and are activated individually only after their stage passes verification.
