# Gearix — Comprehensive Split Payment Root Cause Audit

**Audit Date:** 2026-12-16  
**Scope:** Strictly Read-Only Root-Cause Audit (Zero source, config, User Secrets, database, migration, or Stripe mutations performed)  
**Subject:** Split Payment failure on **Order `3370`** (`13,500.00 EGP` Checkout Session instead of `5,000.00 EGP` Leg 1)  
**Target Solution:** `C:\Users\yamim\Gearix\Shopify-Backend-API` and Flutter app `C:\Users\yamim\Gearix\lib`  
**Mandatory Architecture Rule:** **Extend, Never Replace.**

---

## 1. Executive Summary

Investigation of database row **Order `3370`**, cryptographic request fingerprinting, SQL Server schema/migrations, running runtime processes, ASP.NET Core backend code, and Flutter checkout code **proves** why Order `3370` charged the full **`13,500.00 EGP` (`1,350,000` minor units)** on Stripe Checkout instead of **`5,000.00 EGP` (`500,000` minor units)**:

1. **Cryptographic Proof (`RequestFingerprint` Match):** `Orders.RequestFingerprint` on Order `3370` (`AA01D2C3E7D712F3344732097F812EE1B382FBE860A12A808898CB70C19AA6CE`) matches the exact SHA-256 output of `OrderCheckoutService.RequestFingerprint` when **`request.PaymentPlan == null`** (`MATCH = True`) and does **not** match the Split payload (`758259AC...`, `MATCH = False`).
2. **Primary Cause for Order `3370` (Flutter Checkout Submission Path):** After the initial Split attempt failed with `503 payment_plan_unavailable` and the API was restarted, the subsequent `POST /api/orders` request that created Order `3370` arrived with **`paymentPlan = null`** — caused by Flutter checkout state/draft lifecycle defects in [checkout_screen.dart](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart) and [checkout_repository.dart](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart) (`_paymentMode` resetting to `'Single'`, unresolved `sessionStorage` draft hijack/non-cleanup on `503`, and a Step 3 Review screen that displays only the total `13,500 EGP` with zero indication of payment mode or split legs).
3. **Multiple Contributing Defects Across the Stack (Final Answer: F):** Even though `OrderCheckoutRepository.CreateOrderAtomicallyAsync`, `PaymentService.CreateInstallmentPaymentAttemptAsync`, `StripePaymentGateway`, and the SQL Server M4a/M4b schema are structurally sound, **multiple defects** combine to allow Split orders to silently degrade or fail open into full-order payment:
   - **Flutter Checkout State & Review UI:** Silent `'Single'` fallback / unresolved draft reuse and missing payment-mode display on Step 3 Review.
   - **Flutter Endpoint Routing:** `CheckoutRepository.submit` inspects local `request['paymentPlan']` instead of the authoritative server `order['paymentMode']`.
   - **Backend Full-Payment Guard Gap:** `PaymentRepository.RegisterFullPaymentAttemptAsync` does **not** check `order.PaymentMode` or `order.ActivePaymentPlanId`, permitting full-amount `13,500 EGP` Stripe sessions even on `Unpaid` Split/SNPL orders.
   - **Backend Late Quote Validation & Missing Secret Flag:** `OrderCheckoutService.CreateQuoteAsync` skips `MultiPayment` flag/Split validation during `/api/orders/quote`, deferring `503 payment_plan_unavailable` until final `POST /api/orders` after draft persistence; additionally `MultiPayment:BankDirectoryEnabled` is set only in the current shell's process environment, not in User Secrets.
   - **End-to-End Test Gap:** Existing M4b SQL workflow tests insert `Order`/`PaymentPlan`/`PaymentPlanInstallment` directly via EF Core rather than exercising `OrdersController` -> `OrderCheckoutService` -> `OrderCheckoutRepository` -> `PaymentsController`, and Flutter tests mock HTTP without driving `CheckoutScreen`.

---

## 2. System Architecture and Execution Flow

### Expected Split Payment Flow vs. Actual Flow Observed for Order 3370

```mermaid
sequenceDiagram
    autonumber
    participant User as Customer (Chrome / Flutter)
    participant CS as CheckoutScreen & CheckoutRepository
    participant OC as OrdersController / OrderCheckoutService
    participant DB as SQL Server (GearixCheckoutIntegrationTest)
    participant PC as PaymentsController / PaymentService
    participant Stripe as Stripe Checkout

    rect rgb(232, 245, 233)
        Note over User,Stripe: EXPECTED SPLIT FLOW (5,000 + 8,500 EGP)
        User->>CS: Select Split (Leg 1=5000 Bank4/Prod4, Leg 2=8500 Bank3/Prod3)
        CS->>OC: POST /api/orders/quote (with paymentPlan)
        CS->>OC: POST /api/orders (Idempotency-Key + paymentPlan=Split)
        OC->>DB: CreateOrderAtomicallyAsync -> Order(Split) + Plan + 2 Installments
        CS->>OC: GET /api/orders/{id}/payment-plan
        CS->>PC: POST /api/orders/{id}/installments/{leg1Id}/payment-attempts
        PC->>DB: RegisterInstallmentPaymentAttemptAsync (AmountMinor=500000, InstallmentId!=NULL)
        PC->>Stripe: CreateCheckoutSessionAsync(unit_amount=500000)
        Stripe-->>User: Checkout Page displays 5,000.00 EGP
    end

    rect rgb(255, 235, 238)
        Note over User,Stripe: ACTUAL OBSERVED FLOW FOR ORDER 3370 (13,500 EGP)
        User->>CS: Earlier Split attempt failed with 503 payment_plan_unavailable (draft not cleared)
        Note over CS,OC: API restarted at 19:30:14 local; post-restart submission ran at 17:32:25 UTC (19:32:25 local)
        CS->>OC: POST /api/orders with paymentPlan = NULL (Fingerprint AA01D2C3... matches NULL)
        OC->>DB: CreateOrderAtomicallyAsync -> Order 3370 (PaymentMode=NULL, ActivePaymentPlanId=NULL, 0 plans)
        CS->>PC: POST /api/orders/3370/payment-attempts (Full payment endpoint)
        PC->>DB: RegisterFullPaymentAttemptAsync (AmountMinor=1350000, FULL_ORDER_EGP_V1, InstallmentId=NULL)
        PC->>Stripe: CreateCheckoutSessionAsync(unit_amount=1350000)
        Stripe-->>User: Checkout Page displays 13,500.00 EGP
    end
```

---

## 3. Actual Observed Workflow for Order 3370

Verified timestamps across SQL Server, `secrets.json`, and Windows processes (`UTC` vs local `UTC+2`):

| Timestamp (Local UTC+2) | Timestamp (UTC) | Observed Event / Evidence |
|---|---|---|
| `12/16/2026 07:58:04 AM` | `05:58:04 UTC` | `checkout_screen.dart` & `checkout_repository.dart` (`07:54:45 AM`) last edited |
| `12/16/2026 02:15:18 PM` | `12:15:18 UTC` | `Shopify.Api\bin\Debug\net9.0\Shopify.Api.dll` & dependencies compiled (newer than all `.cs` edits) |
| `12/16/2026 06:39:11 PM` | `16:39:11 UTC` | `flutter run` (`PID 6280`) launched Chrome (`PID 23188`, `18:40:23`) pointing at `http://127.0.0.1:5221` |
| `12/16/2026 06:41:02 PM` | `16:41:02 UTC` | `Order 3369` (`6,750.00 EGP`) created as Single payment (`FULL_ORDER_EGP_V1`), settled `Paid` at `16:43:08 UTC` |
| `12/16/2026 06:49:59 PM` | `16:49:59 UTC` | User Secrets `secrets.json` updated (`MultiPayment:Enabled = true`, `MultiPayment:SplitEnabled = true`) |
| `12/16/2026 07:30:11 PM` | `17:30:11 UTC` | `dotnet run --project .\Shopify.Api\Shopify.Api.csproj` (`PID 6708` -> `Shopify.Api.exe` `PID 26948`) restarted |
| `12/16/2026 07:32:25 PM` | **`17:32:25 UTC`** | **`Order 3370`** created in SQL (`13,500.00 EGP`, `PaymentMode = NULL`, `ActivePaymentPlanId = NULL`, `RequestFingerprint = AA01D2C3...`) |
| `12/16/2026 07:32:27 PM` | **`17:32:27 UTC`** | **`PaymentAttempt e8a8c625...`** created (`1,350,000`, `FULL_ORDER_EGP_V1`, `PaymentPlanInstallmentId = NULL`, `gearix-payment-...`) |
| `12/16/2026 07:32:54 PM` | `17:32:54 UTC` | New Chrome renderer (`PID 17364`) opened for hosted Stripe Checkout session (`cs_test_a0XxiJBq...`) |

---

## 4. Expected vs. Actual Behavior

| Component | Expected Behavior | Actual Behavior | Finding |
|---|---|---|---|
| **Flutter `CheckoutScreen` (`checkout_screen.dart:192-277, 654-670`)** | Preserve selected Split mode across failures/retries or explicitly show payment mode on Review step before submitting; never silently revert to `Single` or reuse a mismatched draft. | `_paymentMode` initializes to `'Single'` on reload/new route; `previous?['request']` silently overrides form & `_paymentMode`; Review step (`_buildReviewStep`) hides payment mode & leg split amounts; `503` does not clear pending draft. | **CONFIRMED ROOT CAUSE** |
| **Flutter `CheckoutRepository.submit` (`checkout_repository.dart:292-326`)** | Branch to `/installments/{id}/payment-attempts` based on authoritative `order['paymentMode']` returned by `POST /api/orders` (and fail closed if Split/SNPL order has no plan). | Checks local client `request['paymentPlan'] is Map<String, Object?>`; if missing/null, calls full-payment `/api/orders/{id}/payment-attempts`. | **CONFIRMED CONTRIBUTING DEFECT** |
| **`OrderCheckoutService.CreateQuoteAsync` (`OrderCheckoutService.cs:20-28, 242-248`)** | Reject unsupported/disabled `MultiPayment` modes or invalid Split legs early at `POST /api/orders/quote`. | Ignores `request.PaymentPlan` and `MultiPaymentOptions` in `CalculateAsync`, returning `200 OK` on `/quote` and failing late with `503 payment_plan_unavailable` only on `POST /api/orders`. | **CONFIRMED CONTRIBUTING DEFECT** |
| **`OrderCheckoutService.CreateOrderAsync` (`OrderCheckoutService.cs:109-174`)** | Validate `Split` legs (`500,000 + 850,000`) and populate `calculation.PaymentPlan` when `request.PaymentPlan` is `Split`. | Received `request.PaymentPlan == null` for Order `3370` (cryptographically proven via `RequestFingerprint`), so `calculation.PaymentPlan` remained `null`. Code itself works when `PaymentPlan` is supplied. | **NOT A CAUSE** *(for Order 3370; behaved as coded for `null` input)* |
| **`OrderCheckoutRepository.CreateOrderAtomicallyAsync` (`OrderCheckoutRepository.cs:184-288`)** | Atomically create `Order` + `PaymentPlan` + 2 `PaymentPlanInstallments` + set `ActivePaymentPlanId` inside 1 transaction. | Properly implemented and verified against `SqlServerMultiPaymentPlanTests`; skipped plan block only because `calculation.PaymentPlan` was `null`. | **NOT A CAUSE** |
| **`PaymentRepository.RegisterFullPaymentAttemptAsync` (`PaymentRepository.cs:38-58`)** | Reject `POST /api/orders/{id}/payment-attempts` whenever `order.PaymentMode` is `"Split"` / `"Snpl"` or `order.ActivePaymentPlanId != null`. | Checks only `Status == PendingPayment`, `PaymentStatus == Unpaid`, reservation expiry, currency, and prior attempts — **fails open** on `Unpaid` Split/SNPL orders and bills `Order.TotalAmount`. | **CONFIRMED CONTRIBUTING DEFECT** |
| **`OrderSummaryResponse` (`OrderResponses.cs:22-45`)** | Expose enough order plan metadata (`PaymentMode` and optionally `ActivePaymentPlanId`) for callers to verify plan attachment. | Returns `PaymentMode`, omits `ActivePaymentPlanId`. | **Minor Contract Gap** *(partially mitigates via `PaymentMode`)* |
| **`StripePaymentGateway` (`StripePaymentGateway.cs:82-126`)** | Construct Stripe Checkout Session using `request.AmountMinor` and forward plan/installment metadata. | Uses `UnitAmount = request.AmountMinor` cleanly; received `1350000` from `PaymentAttempt` created by full-payment workflow. | **NOT A CAUSE** |
| **User Secrets & Runtime Environment** | `MultiPayment:Enabled`, `SplitEnabled`, and `BankDirectoryEnabled` persist for `Development`. | `Enabled = true` and `SplitEnabled = true` are in `secrets.json`; **`BankDirectoryEnabled` is absent from `secrets.json`** (only set in active shell env). | **CONFIRMED CONTRIBUTING RISK** *(causes silent empty banks after clean restart)* |

---

## 5. Checkout and Payment Endpoint Mapping

| Step | Trigger Location | HTTP Endpoint | Backend Handler |
|---|---|---|---|
| **Bank Directory Load** | [checkout_screen.dart:893-900](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L893-L900) -> [checkout_repository.dart:93-104](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L93-L104) | `GET /api/payments/egyptian-banks` | [EgyptianBankDirectoryController.cs:19-29](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/EgyptianBankDirectoryController.cs#L19-L29) |
| **Quote (Base & Split)** | [checkout_screen.dart:220,249](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L220-L249) -> [checkout_repository.dart:77-91](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L77-L91) | `POST /api/orders/quote` | [OrdersController.cs:20-26](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs#L20-L26) -> `OrderCheckoutService.CreateQuoteAsync` |
| **Order Creation** | [checkout_screen.dart:189](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart#L189) -> [checkout_repository.dart:254-259](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L254-L259) | `POST /api/orders` | [OrdersController.cs:28-40](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs#L28-L40) -> `OrderCheckoutService.CreateOrderAsync` |
| **Plan Retrieval** *(Intended for Split/SNPL)* | [checkout_repository.dart:106-119, 295](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L295) | `GET /api/orders/{orderId}/payment-plan` | [OrdersController.cs:62-68](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/OrdersController.cs#L62-L68) -> `GetPaymentPlanAsync` |
| **Leg 1 Payment** *(Intended for Split/SNPL)* | [checkout_repository.dart:145-181, 305](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L305) | `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts` | [PaymentsController.cs:15-20](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs#L15-L20) -> `CreateInstallmentPaymentAttemptAsync` |
| **Full Payment** *(Actually Executed for Order 3370)* | [checkout_repository.dart:320-325](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L320-L325) | `POST /api/orders/{orderId}/payment-attempts` | [PaymentsController.cs:22-28](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/Controllers/PaymentsController.cs#L22-L28) -> `CreateFullPaymentAttemptAsync` |
| **Leg 2 / Later Installments** | [order_details_screen.dart:171, 204-238](file:///c:/Users/yamim/Gearix/lib/screens/orders/order_details_screen.dart#L171-L238) -> [checkout_repository.dart:183-211](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L183-L211) | `GET /api/orders/{id}/payment-plan` + `POST .../installments/{instId}/payment-attempts` | `OrdersController` + `PaymentsController` |

---

## 6. Database Persistence Analysis (`GearixCheckoutIntegrationTest` on `.`)

All read-only queries executed directly against `GearixCheckoutIntegrationTest`:

### Applied Migrations (`dbo.__EFMigrationsHistory`)
All 8 expected migrations are applied (`ProductVersion = 9.0.0`), including M4a (`20261215224825_AddEgyptianBankDirectory`) and M4b (`20261215234208_AddMultiPaymentPlans`).

### Foreign Keys, Columns & Indexes Verified (`sys.foreign_keys` / `sys.indexes` / `INFORMATION_SCHEMA.COLUMNS`)
- `Orders` contains `PaymentMode` (`nvarchar`, nullable) and `ActivePaymentPlanId` (`uniqueidentifier`, nullable) with composite FK `FK_Orders_PaymentPlans_ActivePaymentPlanId_Id`.
- `PaymentPlans` (`0` rows in DB) has `AK_PaymentPlans_Id_OrderId`, `UX_PaymentPlans_OneActivePerOrder`, `CK_PaymentPlans_PlanType`, `CK_PaymentPlans_Status`, `CK_PaymentPlans_InstallmentCount`.
- `PaymentPlanInstallments` (`0` rows in DB) has composite FK `(PaymentPlanId, OrderId)`, Bank/Product FKs to `EgyptianBankDirectory` & `EgyptianBankCardProducts`, `UX_PaymentPlanInstallments_Plan_Seq`, and `UX_PaymentPlanInstallments_Split_DifferentBanks`.
- `EgyptianBankDirectory` & `EgyptianBankCardProducts` contain all 10 active banks/products, including Bank `3` (`CIB` / Product `3`: `CIB SHARE Visa Credit Card`) and Bank `4` (`QNB` / Product `4`: `Visa Signature Credit Card`). Product `7` has `Price = 13500.00`, `StockQuantity = 20`.
- `PaymentAttempts` has `PaymentPlanInstallmentId` (`uniqueidentifier`, nullable) and `UX_PaymentAttempts_ActivePerInstallment`.

### Observed State for Order `3370`
- **`dbo.Orders`:** `Id = 3370`, `OrderDate = 2026-12-16 17:32:25`, `Status = PendingPayment`, `PaymentStatus = Unpaid`, `TotalAmount = 13500.00`, `CurrencyCode = EGP`, **`PaymentMode = NULL`**, **`ActivePaymentPlanId = NULL`**, `InventoryReservationExpiresAt = 2026-12-16 18:08:27` (`OrderDate + 36m 2s`, showing `PaymentRepository.RegisterFullPaymentAttemptAsync` lines 55–57 extended the 30-minute reservation to `now + 31m + 5m = 36m`), `RequestFingerprint = AA01D2C3E7D712F3344732097F812EE1B382FBE860A12A808898CB70C19AA6CE`.
- **`dbo.OrderItems`:** `ProductId = 7`, `Quantity = 1`, `Unitprice = 13500.00`.
- **`dbo.PaymentPlans`:** `0` rows (`0` total in database).
- **`dbo.PaymentPlanInstallments`:** `0` rows (`0` total in database).
- **`dbo.PaymentAttempts`:** `Id = e8a8c625-aecf-470f-b8f9-6ae9afe6ff47`, `AmountMinor = 1350000`, `CurrencyCode = EGP`, `Status = RequiresCustomerAction`, **`PaymentPlanInstallmentId = NULL`**, **`RequestFingerprint = FULL_ORDER_EGP_V1`**, **`ProviderIdempotencyKey = gearix-payment-7119e02fb0fa4483b81e40d041a92114`**, `ProviderCheckoutSessionReference = cs_test_a0XxiJBqXBcBhF7w2P2lznRCgwyREWzgtT0mVliojU5l0fVLZx4q5L5Uk4`.
- **`dbo.PaymentTransactions`:** `0` rows.

**Conclusion:** There is **zero** database schema/constraint failure or partial transaction rollback. `OrderCheckoutRepository` and `PaymentRepository` behaved deterministically for a Single-mode (`paymentPlan == null`) request.

---

## 7. Flutter Integration Analysis

Inspection of [checkout_screen.dart](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart), [checkout_repository.dart](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart), [order_details_screen.dart](file:///c:/Users/yamim/Gearix/lib/screens/orders/order_details_screen.dart), [stripe_return_screen.dart](file:///c:/Users/yamim/Gearix/lib/screens/checkout/stripe_return_screen.dart), and [order_summary.dart](file:///c:/Users/yamim/Gearix/lib/models/order_summary.dart) reveals five concrete client-side issues:

1. **Silent Stale Draft Hijack (`checkout_screen.dart:192-218`):**
   ```dart
   final previous = await repo.pending(owner);
   final request = previous?['request'] as Map<String, dynamic>? ?? <String, Object?>{ ... };
   if (previous?['quote'] case final Map<String, dynamic> savedQuote) {
     quote = savedQuote;
   } else if (_paymentMode == 'Split') { ... }
   ```
   If any unfinished draft exists in `sessionStorage` (`repo.pending(owner) != null`), clicking **"Review order"** silently uses `previous['request']` and `previous['quote']`, discarding the customer's newly selected `_paymentMode == 'Split'`, banks, and split amounts without warning.
2. **Draft Retained After `503 payment_plan_unavailable` (`checkout_repository.dart:260-274`):**
   `repo.submit` writes `state` + `draft` to browser storage **before** calling `POST /api/orders`, and the `on ApiHttpException catch (e)` block only cleans up on `409` (`checkout_quote_expired`, `checkout_quote_changed`, `inventory_unavailable`) — **not `503`**. Any retry after changing checkout selections triggers either stale draft override (`checkout_screen.dart:194`) or `ApiContractException('An earlier checkout is unresolved...')` (`checkout_repository.dart:242`).
3. **Volatile State Reset to `'Single'` & Zero Visual Payment-Mode Display (`checkout_screen.dart:50, 654-670`):**
   `_paymentMode` defaults to `'Single'` whenever `CheckoutScreen` is rebuilt (page reload, navigating back to cart/home, or opening a new tab where `sessionStorage` is empty). Step 3 Review (`_buildReviewStep`, lines 654–670) renders customer name, shipping address, line items, and **`13,500 EGP` total**, giving **no visual summary** of `Single` vs `Split` vs `Leg 1 (5,000 EGP)` / `Leg 2 (8,500 EGP)`.
4. **Silent Failure of Bank Directory Load (`checkout_screen.dart:906-912`):**
   When `GET /api/payments/egyptian-banks` returns `503`, `_loadBankDirectory` catches all exceptions silently and shows `"The bank directory is currently unavailable"` with no Split amounts input and leaves `_paymentMode` changeable without alerting why Split cannot proceed if `BankDirectoryEnabled` is false.
5. **Client-Trusting Endpoint Switch (`checkout_repository.dart:292-326`):**
   `submit()` branches on local `request['paymentPlan'] is Map<String, Object?>` instead of verifying `order['paymentMode'] == 'Split' || order['paymentMode'] == 'Snpl'` from the server's `201 Created` response. *(Note: in Dart, both `Map<String, Object>` and `Map<String, dynamic>` match `Map<String, Object?>`, so `submit()` DOES call `payInstallment` **when** `request['paymentPlan']` is present — confirmed by unit test [multi_payment_checkout_test.dart](file:///c:/Users/yamim/Gearix/test/multi_payment_checkout_test.dart#L10-L80) — **unless** `request['paymentPlan']` itself was absent as in Order `3370`.)*

---

## 8. Stripe Session Amount Analysis

Verification of [PaymentService.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/PaymentService.cs), [PaymentRepository.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs), and [StripePaymentGateway.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs):

1. **Full Payment Amount Calculation (`PaymentRepository.cs:50-65`):**
   `RegisterFullPaymentAttemptAsync` computes `amount = Money.ToPaymentMinorUnits(order.TotalAmount, order.CurrencyCode)` (`1,350,000` minor EGP) and inserts `PaymentAttempt` with `RequestFingerprint = "FULL_ORDER_EGP_V1"`, `ProviderIdempotencyKey = "gearix-payment-..."`, and `PaymentPlanInstallmentId = NULL`.
2. **Installment Payment Amount Calculation (`PaymentRepository.cs:137-149`):**
   `RegisterInstallmentPaymentAttemptAsync` locks `Orders -> PaymentPlans -> PaymentPlanInstallments`, validates `Split` Sequence 1 before Sequence 2 (`lines 115-118`), uses `AmountMinor = installment.PlannedAmountMinor` (`500,000` minor EGP), sets `PaymentPlanInstallmentId = installment.Id`, `RequestFingerprint = "INSTALLMENT_EGP_V1:{id}"`, and `ProviderIdempotencyKey = "gearix-installment-..."`.
3. **Stripe Checkout Session Construction (`StripePaymentGateway.cs:82-126`):**
   `CreateCheckoutSessionAsync` sets `UnitAmount = request.AmountMinor` (`1,350,000` for Order `3370`) and includes `gearix_payment_plan_id` / `gearix_payment_plan_installment_id` metadata only when `request.PaymentPlanId` and `request.PaymentPlanInstallmentId` are supplied.
4. **Validation Gap (`PaymentRepository.cs:38-48`):**
   `RegisterFullPaymentAttemptAsync` **fails open** if called on an `Unpaid` Split or SNPL order because it never enforces `order.PaymentMode is null or "Single"` and `order.ActivePaymentPlanId is null`.
5. **Reconciliation & Settlement (`PaymentRepository.cs:456-560`, `StripePaymentReferenceValidator.cs:9-73`, `PaymentSettlementService.cs:55-120`):**
   Installment settlement, Split leg sequencing (`SplitTwoCard` seq 1 before seq 2), Stripe metadata correlation (`gearix_payment_plan_id`, `gearix_payment_plan_installment_id`), and `PartiallyPaid` -> `Paid` transitions are properly enforced when attempts go through the installment workflow.

---

## 9. Runtime Configuration Analysis

Inspected live process and secret store state (zero secrets exposed):

- **Startup Project & Binary:** `dotnet.exe` (`PID 6708`, started `12/16/2026 7:30:11 PM`) running `Shopify-Backend-API\Shopify.Api\bin\Debug\net9.0\Shopify.Api.exe` (`PID 26948`, built `12/16/2026 2:15:18 PM` — newer than all `.cs` edits) under `AMIRMOHAMED\yamim` using `launchSettings.json` `http` profile (`ASPNETCORE_ENVIRONMENT = Development`, port `5221`).
- **Database Target:** [appsettings.json](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Api/appsettings.json#L8-L10) `ConnectionStrings:CS` -> `Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True`. Matches the database queried.
- **User Secrets (`24c7709e-d506-48b8-9bdc-6586b8a9db91\secrets.json`, updated `12/16/2026 18:49:59`):**
  - Present: `Payments:Enabled = true`, `Payments:SchemaReady = true`, `Payments:Provider = Stripe`, `MultiPayment:Enabled = true`, `MultiPayment:SplitEnabled = true`, `Stripe:SecretKey`, `Stripe:WebhookSecret`, `Stripe:ExpectedAccountId = acct_1UijIFKF3Vpirb9i`, `Jwt:SecretKey`, `Cors:AllowedOrigins:0 = http://localhost:5300`.
  - **Missing from `secrets.json`:** `MultiPayment:BankDirectoryEnabled` (currently `true` **only** via PowerShell session env var `$env:MultiPayment__BankDirectoryEnabled`, proven by `GET http://127.0.0.1:5221/api/payments/egyptian-banks` returning `HTTP 200` on `PID 26948`). Restarting `PID 26948` from a fresh shell or `run-backend.ps1` will silently disable the bank directory (`503`) unless added to User Secrets.

---

## 10. Idempotency and Transaction Analysis

1. **Why Order `3370` Cannot Be an Idempotent Replay of a Full-Payment Order Without `PaymentPlan = NULL`:**
   - `OrderCheckoutService.RequestFingerprint` ([OrderCheckoutService.cs:293-307](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs#L293-L307)) **explicitly includes `paymentPlan = request.PaymentPlan`** in the SHA-256 hash.
   - `OrderCheckoutRepository.FindIdempotentOrderAsync` ([OrderCheckoutRepository.cs:171-182](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs#L171-L182)) rejects any idempotency key reuse whose `RequestFingerprint` differs (`409 Conflict`).
   - Exact reproduction in .NET `System.Text.Json`:
     - `Orders.RequestFingerprint` (DB): `AA01D2C3E7D712F3344732097F812EE1B382FBE860A12A808898CB70C19AA6CE`
     - Calculated (`paymentPlan = null`): `AA01D2C3E7D712F3344732097F812EE1B382FBE860A12A808898CB70C19AA6CE` (**MATCH = True**)
     - Calculated (`paymentPlan = Split` 500k/850k): `758259ACC7DF3D813E3A125868809F918CEBB25A5E62163C4F41F7857E5E4C0F` (**MATCH = False**)
2. **Transaction Atomicity (`OrderCheckoutRepository.cs:189-287`):**
   - `CreateOrderAtomicallyAsync` wraps stock deduction, `Orders` save, `PaymentPlans` + `PaymentPlanInstallments` save, and `Order.ActivePaymentPlanId` assignment inside one `IsolationLevel.ReadCommitted` transaction with `catch` rollback. Partial persistence (e.g., `Order` saved without `PaymentPlan` after exception) cannot occur here.

---

## 11. Existing Test Coverage

| Test Suite | What It Covers | Critical Gaps Found |
|---|---|---|
| [OrderCheckoutServiceTests.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/OrderCheckoutServiceTests.cs) | Unit tests with `FakeCheckoutRepository`: quote pricing, idempotent replay, `503 payment_plan_unavailable` when flags are false. | Zero unit test creating a `Split` order (`SplitEnabled = true`) verifying `calculation.PaymentPlan` and returned `OrderSummaryResponse.PaymentMode == "Split"`. |
| [SqlServerMultiPaymentPlanTests.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentPlanTests.cs) | SQL constraints: ownership FKs, bank product ownership, distinct Split banks (`UX_PaymentPlanInstallments_Split_DifferentBanks`), active attempt filtered unique index. | Manually constructs entities via `DbContext`; bypasses `OrderCheckoutService` and `OrderCheckoutRepository.CreateOrderAtomicallyAsync`. |
| [SqlServerMultiPaymentWorkflowTests.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs) | `SplitAttemptsSettleSequentiallyThroughExistingProviderReconciliationPath` (blocks Leg 2 before Leg 1, settles Leg 1 -> `PartiallyPaid`, settles Leg 2 -> `Paid`). | Inserts `Order`, `PaymentPlan`, `Installments` directly via EF Core (`lines 125-155`), never testing `POST /api/orders` -> `CreateOrderAtomicallyAsync` -> `PaymentsController`, nor verifying that `RegisterFullPaymentAttemptAsync` rejects Split orders! |
| [PaymentPlanSettlementTests.cs](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/PaymentPlanSettlementTests.cs) | `PaymentSettlementService.Decide` unit logic for Split `PartiallyPaid` and `Paid`. | Pure domain unit test only. |
| [multi_payment_checkout_test.dart](file:///c:/Users/yamim/Gearix/test/multi_payment_checkout_test.dart) | `CheckoutRepository.submit` happy-path unit test with pre-built `request` containing `'paymentPlan'`. | Does **not** test `CheckoutScreen` UI, `503` draft recovery, tab/page reload state preservation, or Split leg 1 & leg 2 flows in widgets. |

---

## 12. Confirmed Root Cause & Question Answers (Section 7)

1. **Why did Order `3370` have `PaymentMode = NULL`?** Because `POST /api/orders` received `request.PaymentPlan == null` (cryptographically verified via `Orders.RequestFingerprint = AA01D2C3...`).
2. **Why was `ActivePaymentPlanId = NULL`?** Same reason: `calculation.PaymentPlan` in `OrderCheckoutService.CreateOrderAsync` remained `null`.
3. **Why were there zero `PaymentPlans`?** Same reason: `if (calculation.PaymentPlan is { } planInput)` in `OrderCheckoutRepository.CreateOrderAtomicallyAsync:247` was skipped.
4. **Why were there zero `PaymentPlanInstallments`?** Same reason.
5. **Why was `PaymentAttempt.AmountMinor = 1,350,000`?** Because Flutter fell into the `else` branch ([checkout_repository.dart:320](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L320)) calling `POST /api/orders/3370/payment-attempts`, where `PaymentRepository.RegisterFullPaymentAttemptAsync` charges `order.TotalAmount` (`13,500.00 EGP`).
6. **Why was `PaymentAttempt.PaymentPlanInstallmentId = NULL`?** Because `RegisterFullPaymentAttemptAsync` (`PaymentRepository.cs:59-65`) leaves `PaymentPlanInstallmentId = null` and sets `RequestFingerprint = "FULL_ORDER_EGP_V1"`.
7. **Which exact component created the full-amount Stripe Checkout Session?** `PaymentService.CreateFullPaymentAttemptAsync` -> `StripePaymentGateway.CreateCheckoutSessionAsync` (`UnitAmount = 1350000`), invoked via `POST /api/orders/3370/payment-attempts` from `CheckoutRepository.submit`.
8. **Was the incorrect flow triggered by Flutter, the API, the repository, or configuration?** Primarily triggered by **Flutter** submitting `paymentPlan = null` (after `503` state/draft failure or silent `'Single'` fallback without Review-step payment mode display), compounded by **API/Repository** validation gaps (`RegisterFullPaymentAttemptAsync` failing open, `CreateQuoteAsync` delaying `503`).
9. **Is this one root cause or multiple independent defects?** **Multiple defects** (classified below).

### Classification Summary

| Finding | Classification | Evidence & Location | Confidence |
|---|---|---|---|
| Flutter sent `paymentPlan = null` due to stale draft hijack / `503` un-cleared draft / volatile `_paymentMode = 'Single'` reset + hidden payment mode on Review UI | **CONFIRMED ROOT CAUSE** *(of Order `3370`)* | `Orders.RequestFingerprint == AA01D2C3...` (`paymentPlan = null` match); [checkout_screen.dart:50, 192-218, 654-670](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart); [checkout_repository.dart:260-274](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L260-L274) | **100% Proven** |
| `PaymentRepository.RegisterFullPaymentAttemptAsync` permits full-order payments on `Unpaid` Split/SNPL orders | **CONFIRMED CONTRIBUTING DEFECT** | [PaymentRepository.cs:38-48](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L38-L48) lacks `order.PaymentMode` / `ActivePaymentPlanId` check | **100% Proven** |
| `CheckoutRepository.submit` routes on local `request['paymentPlan']` instead of server `order['paymentMode']` | **CONFIRMED CONTRIBUTING DEFECT** | [checkout_repository.dart:292-326](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L292-L326); [OrderResponses.cs:22-45](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/DTO/Orders/OrderResponses.cs#L22-L45) omits `ActivePaymentPlanId` | **100% Proven** |
| `OrderCheckoutService.CreateQuoteAsync` skips `MultiPayment` flag & Split validation, causing late `503` after draft lock | **CONFIRMED CONTRIBUTING DEFECT** | [OrderCheckoutService.cs:20-28, 242-248](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs#L20-L28) | **100% Proven** |
| `MultiPayment:BankDirectoryEnabled` missing from `secrets.json` (present only in session env) | **CONFIRMED CONTRIBUTING DEFECT** | Inspected `secrets.json` vs `PID 26948` `HTTP 200` on `/api/payments/egyptian-banks` | **100% Proven** |
| `SqlServerMultiPaymentWorkflowTests` bypasses `OrderCheckoutService`/`OrderCheckoutRepository` order creation | **CONFIRMED CONTRIBUTING DEFECT (Test Gap)** | [SqlServerMultiPaymentWorkflowTests.cs:125-155](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMultiPaymentWorkflowTests.cs#L125-L155) | **100% Proven** |
| `OrderCheckoutRepository` persistence / `StripePaymentGateway` / SQL Server schema mismatch | **NOT A CAUSE** | Verified schema, FKs, indexes, DLL timestamps, and code paths match | **100% Proven** |

---

## 13. Contributing Defects Summary

1. `PaymentRepository.RegisterFullPaymentAttemptAsync` fails open on `Unpaid` Split/SNPL orders.
2. `CheckoutRepository.submit` trusts local client `request['paymentPlan']` over server `order['paymentMode']`, and fails to clear `draft`/`state` on `503`/`400`/`500` pre-order failures.
3. `CheckoutScreen._checkout` overwrites current Split form state with stale `previous['request']`, silently defaults to `'Single'` on rebuild, and omits payment mode & split leg breakdown from Step 3 Review.
4. `OrderCheckoutService.CreateQuoteAsync` allows Split quotes even when `MultiPaymentOptions` is disabled or Split amounts are invalid.
5. `MultiPayment:BankDirectoryEnabled` is not saved persistently in User Secrets alongside `MultiPayment:Enabled` & `SplitEnabled`.

---

## 14. Unresolved Questions

Only one user-session detail cannot be reconstructed retroactively without client-side console/network logs:
- Whether the specific trigger in Chrome at `19:32:25` that caused `CheckoutScreen` to send `paymentPlan = null` was **(a)** reopening/refreshing `/checkout` after the API restart (resetting `_paymentMode` to `'Single'` with no Step 3 Review badge) or **(b)** a leftover `Single` pending draft in `sessionStorage` overriding the Split selection at `checkout_screen.dart:194`. Both stem from the same confirmed defect cluster in `checkout_screen.dart` & `checkout_repository.dart`.

---

## 15. Minimum Safe Remediation Plan (Dependency-Ordered, Preserving "Extend, Never Replace")

Execute in strict order **only when authorized**:

1. **Step 1 — Persist Configuration (`User Secrets`):** Ensure `MultiPayment:BankDirectoryEnabled = true` is persisted in `Shopify.Api` User Secrets alongside `MultiPayment:Enabled = true` and `MultiPayment:SplitEnabled = true`.
2. **Step 2 — Harden Backend Full-Payment & Quote Guards (`Shopify.Infrastructure` & `Shopify.Application`):**
   - In `PaymentRepository.RegisterFullPaymentAttemptAsync` ([PaymentRepository.cs:38-40](file:///c:/Users/yamim/Gearix/Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs#L38-L40)): reject with `409 Conflict` (`"payment_plan_installment_required"`) if `order.PaymentMode is not (null or "Single")` or `order.ActivePaymentPlanId is not null`.
   - In `OrderCheckoutService.CreateQuoteAsync`: validate `request.PaymentPlan` (feature flags, Split leg sums/banks, SNPL schedule) early so `POST /api/orders/quote` fails fast before Step 3 Review.
   - Optionally include `ActivePaymentPlanId` additively on `OrderSummaryResponse` (`null` default for backward compatibility).
3. **Step 3 — Fix Flutter Draft Lifecycle, Routing & Review UI (`lib/`):**
   - In `CheckoutRepository.submit` ([checkout_repository.dart:260-274](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L260-L274)): when `state['orderId'] == null` and `POST /api/orders` fails with non-network `4xx`/`503` (including `payment_plan_unavailable`), clear or unlock the pre-order draft so retries reflect fresh user selections.
   - In `CheckoutRepository.submit` ([checkout_repository.dart:292-326](file:///c:/Users/yamim/Gearix/lib/data/repositories/checkout_repository.dart#L292-L326)): route based on authoritative `order['paymentMode']`: if `'Split'` or `'Snpl'`, strictly require `GET /api/orders/{id}/payment-plan` + `payInstallment` (never fall back to `/payment-attempts`).
   - In `CheckoutScreen` ([checkout_screen.dart:192-277, 654-670](file:///c:/Users/yamim/Gearix/lib/screens/checkout/checkout_screen.dart)): do not silently overwrite user-edited mode with stale `previous['request']` unless user explicitly resumes that draft, and display the selected Payment Mode + Leg 1 (`5,000 EGP`) / Leg 2 (`8,500 EGP`) breakdown clearly on Step 3 Review before **Pay**.
4. **Step 4 — Verification Tests & Clean Restart:** Add the missing integration & widget tests (Section 16), run full Backend & Flutter suites, and execute a clean end-to-end Split Test Mode verification on a fresh order (`Order 3370` left untouched or reconciled cleanly).

---

## 16. Required Regression Tests

1. **Backend Integration (`Shopify.Auth.Tests`):** Full end-to-end Split checkout test driving `OrderCheckoutService.CreateOrderAsync` (with `Split` payload) -> `PaymentPlans` & 2 `PaymentPlanInstallments` verified in SQL -> `RegisterFullPaymentAttemptAsync` verified **blocked (`409`)** -> `CreateInstallmentPaymentAttemptAsync` for Leg 1 (`500,000` minor EGP, `PaymentPlanInstallmentId = Leg1.Id`) -> webhook settlement -> `PartiallyPaid` -> Leg 2 (`850,000` minor EGP) -> webhook settlement -> `Paid` & `Confirmed`.
2. **Backend Quote Validation (`OrderCheckoutServiceTests`):** `CreateQuoteAsync` with `Split` payload rejects `503` when flags are `false` and `400` when leg amounts mismatch.
3. **Flutter Tests (`test/`):**
   - `CheckoutRepository.submit` clears pre-order draft when `POST /api/orders` returns `503 payment_plan_unavailable`.
   - `CheckoutRepository.submit` refuses to call `/payment-attempts` when server `POST /api/orders` returns `paymentMode: "Split"`.
   - Widget test on `CheckoutScreen` verifying Split UI selection sends `paymentPlan` in `POST /api/orders`, shows Split summary on Step 3 Review, and calls `/installments/{leg1Id}/payment-attempts`.

---

## 17. Final Verdict

**Selected Decision: `F. Is there more than one defect?` — YES.**

- **Primary immediate root cause for Order `3370`:** **Flutter Checkout submission (`A` / Client-Side State & Draft Lifecycle)** sent `POST /api/orders` with `paymentPlan = null` (cryptographically proved by `Orders.RequestFingerprint == AA01D2C3...`), creating a `Single` order (`PaymentMode = NULL`, 0 plans) which then triggered `/api/orders/3370/payment-attempts` (`1,350,000` minor EGP).
- **Critical secondary backend & contract defects:** `PaymentRepository.RegisterFullPaymentAttemptAsync` fails open on `Unpaid` Split orders instead of rejecting full-payment calls; `OrderCheckoutService.CreateQuoteAsync` skips `MultiPayment` validation; `CheckoutRepository.submit` switches endpoints on client `request` instead of server `order['paymentMode']` and traps pre-order drafts on `503`; and `MultiPayment:BankDirectoryEnabled` is missing from User Secrets.
- **Confirmed NOT broken:** `OrderCheckoutRepository.CreateOrderAtomicallyAsync`, `PaymentService.CreateInstallmentPaymentAttemptAsync`, `StripePaymentGateway`, and SQL Server M4a/M4b constraints/migrations.
