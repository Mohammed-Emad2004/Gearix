# Gearix SNPL E2E test report

## Current status

**In progress — installments 1 and 2 independently verified as settled.** Installment 3 remains unpaid. This is not a completed E2E pass.

## Runtime and safety

- API listener `localhost:5221`, PID 33008, `Shopify.Api.exe`, Development. SQL Server sessions for that process identify `GearixCheckoutIntegrationTest` on `AmirMohamed`.
- Runtime process inspection found no overriding payment flag environment variables or command-line flags. Development configuration and pre-start User Secrets resolve `MultiPayment:Enabled`, `MultiPayment:SnplEnabled`, `MultiPayment:NotificationsEnabled`, `Payments:Enabled` and `Payments:SchemaReady` to true. This inference is supported by the successful authenticated preview and order creation; no runtime configuration endpoint was used.
- Reservation expiration, payment reconciliation, webhook retry and notification workers are enabled by their default registration settings. Refund reconciliation is registered but exits when its schema readiness guard is false. Startup console logs were not independently accessible. No worker settings or services were changed.
- Stripe account and balance read-only API responses established the configured expected account and test mode. The created Checkout Session independently reports `livemode=false`. The ngrok tunnel targets localhost:5221 and the registered Stripe endpoint has the required events and matching SDK API version. Existing forwarded test events had signatures matching the configured secret. A newly settled webhook remains unverified until payment.
- SendGrid verified-sender lookup confirmed the configured sender. The configured allowlist matches the test checkout recipient. The sender implementation rejects other recipients. A provider message ID and `Sent` indicate acceptance, not confirmed mailbox delivery.
- Read-only before/after row fingerprints found no changes to pre-existing orders, order items, payment plans, installments, attempts, transactions, webhook events, refund requests or notifications. Product 2 stock changed from 11 to 10 for the new order; other product stock was unchanged. Protected orders 4375–4377 and historical webhook rows were preserved in this comparison.

## Preview and order creation

The existing signed-in Flutter session requested Scheduled Installments with three payments, 30% down and a seven-day interval. The review displayed 3,450 EGP and 1,035 / 1,207.50 / 1,207.50 EGP. The persisted schedule uses the order creation timestamp and is internally consistent.

- Order `5276` — `PendingPayment`, `PartiallyPaid`, 3,450 EGP.
- Plan `ab75c7be-3135-4be9-b359-fcb1d90efb68` — `Active`.

| Sequence | Installment ID | Amount EGP | Due UTC | Grace end UTC | Status |
| --- | --- | ---: | --- | --- | --- |
| 1 | `b7cbd0c0-3b32-4e69-946a-646f55e5c9c4` | 1,035.00 | 2026-12-17 21:03 | — | Paid |
| 2 | `408c2e6d-b27c-4c18-b561-2bccd1d486eb` | 1,207.50 | 2026-12-24 21:03 | 2026-12-26 21:03 | Paid |
| 3 | `22644cb8-1450-40ca-b7bd-923dc449ec78` | 1,207.50 | 2026-12-31 21:03 | 2027-01-02 21:03 | Unpaid |

## First checkout

- Attempt `2e417753-ca85-4ffb-a29c-599b83fc2ca3` — `Succeeded`, 1,035 EGP.
- Checkout Session `cs_test_a0PlofX0IVssHzG9Ye0EZ83RkdflufEKPeRp3hVN6EeGO5HwSfVB1GTaOs` — Stripe read-only retrieval returned complete, paid, 103500 minor units, EGP and `livemode=false`.
- Charge transaction `58a4a204-0238-4718-9772-b820e9a486f9` succeeded. Both signed success events were processed, as detailed below. Later installments remain unpaid.
- Notification `69adb874-8074-406c-a7d7-662ddcd91640` (`SnplScheduleCreated`) and `cc9123f3-933d-468d-aac1-a670e6f1fa05` (`InstallmentDue`) were `Sent` with provider message IDs. Mailbox receipt remains unverified.

## First installment settlement and return-flow investigation

- Stripe read-only retrieval returned Session `complete` / `paid`, PaymentIntent `pi_3UnltCKF3Vpirb9i0VQ2LFD3` succeeded, and charge `ch_3UnltCKF3Vpirb9i02WtIm4L` paid and captured 103500 EGP minor units. All three reported non-live mode.
- The `payment_intent.succeeded` event `evt_3UnltCKF3Vpirb9i0KasQNr6` and `checkout.session.completed` event `evt_1UnltDKF3Vpirb9intty4aFb` both returned HTTP 200 at the local forwarding endpoint. Their signatures independently matched the configured signing secret. Both database events are Processed and correlated to attempt `2e417753-ca85-4ffb-a29c-599b83fc2ca3`.
- The attempt is Succeeded. Charge transaction `58a4a204-0238-4718-9772-b820e9a486f9` is Succeeded for 1035 EGP. Installment 1 is Paid, installments 2 and 3 are Unpaid, the plan is Active and the order remains PendingPayment / PartiallyPaid. The remaining balance is 2415 EGP.
- Receipt notification `17045efe-0d87-44ce-8405-5bd16ca2c794` is Sent with a provider message ID. Mailbox receipt was not independently verified.
- The Flutter partial-settlement parser required mode Split and exactly two installments. A valid three-installment SNPL response therefore raised a contract error that the return screen displayed as checkout unavailable. Source inspection found startup awaits authentication restoration and the status request is authenticated. The actual browser request/error trace was not captured, so authentication or network failures in that browser cannot be ruled out independently.
- Changed `lib/data/repositories/checkout_repository.dart` to validate the saved plan mode, selected installment, matching charge and summed paid amounts for both plan modes. It returns a verification-pending state until the matching charge webhook is processed. Changed `lib/screens/checkout/stripe_return_screen.dart` to display all installments. Added regression coverage in `test/checkout_repository_test.dart`.
- `flutter test --no-pub test/checkout_repository_test.dart test/stripe_return_test.dart test/stripe_return_web_route_test.dart test/auth_store_test.dart test/auth_repository_test.dart --reporter expanded` passed 60 tests. No backend changes or tests were needed. The running browser build was not independently verified with the fix.
- Focused `dart analyze` on the three changed Dart files and `git diff --check` both passed.
- At the first-installment check, historical row fingerprints remained unchanged. The comparison then included one test order, one attempt, one successful transaction and two correlated webhook events.

## Reload and notification timing

The Flutter development server was rebuilt on the same localhost:5300 origin. At that check the existing return route displayed order 5276, confirmed 1,035 EGP, remaining 2,415 EGP, installment 1 Paid and installments 2 and 3 Scheduled. SQL then identified installments 2 and 3 as Unpaid. The API was not restarted.

The immediate `InstallmentDue` notification `cc9123f3-933d-468d-aac1-a670e6f1fa05` references installment 1, whose due time equals plan creation at 2026-12-17 21:03:04 UTC. The notification worker selects unpaid installments with `DueAtUtc <= nowUtc` and schedules the message at that due time. Installment 2 is due 2026-12-24 21:03:04 UTC and had no due notification at inspection. The first installment was still unpaid when the worker selected it, before settlement at 21:07 UTC. No scheduling code was changed.

The return screen offers the normal continuation action. Activating it creates an installment payment attempt and Checkout Session. No action was taken because the current instruction also prohibits creating another payment attempt.

## Second installment independent verification

**VERIFIED — Second installment successfully settled exactly once.**

| Evidence | Observed result |
| --- | --- |
| Stripe Checkout | Complete / paid, non-live, 120750 minor units EGP |
| PaymentIntent | Succeeded, non-live, 120750 received |
| Signed webhooks | Both signatures matched, HTTP 200, Processed |
| PaymentAttempt | Succeeded, one attempt for installment 2 |
| Charge transaction | One successful charge for installment 2 |
| Installments 1 / 2 / 3 | Paid / Paid / Unpaid |
| Plan | Active, no completion timestamp |
| Order | PendingPayment / PartiallyPaid |
| Captured / remaining | 2242.50 / 1207.50 EGP |
| Receipt | Sent, one attempt, provider message ID present |
| Historical records | Original row fingerprints unchanged |

Stripe MCP read-only retrieval in the Gearix sandbox confirmed session `cs_test_a0xsHCmiDHyB16zCIyPfVd8WOU8BJje6EgHEuqpsHKn9e8Zuwf0mLqlbID`, intent `pi_3UnmBQKF3Vpirb9i116ULdWL` and captured charge `ch_3UnmBQKF3Vpirb9i1iOkW8Jz`. Session and intent metadata identify order 5276, the plan, installment 2 and attempt `f174fd54-a43d-4560-8bd7-f082fd65ff79`. The corresponding successful database charge transaction is `1c4968e4-0fbd-48ba-a2fd-ecbf4cdf6286`. Its provider reference matches the intent.

Events `evt_3UnmBQKF3Vpirb9i1Ak5hzAN` and `evt_1UnmBRKF3Vpirb9iMEmWDgzj` are both Processed, correlated to the same attempt and intent, with one processing attempt each and no diagnostic code. The local forwarding inspector retained both requests. Independent HMAC checks matched the configured signing secret, with receipt about one second after signing. Backend code verifies signatures before accepting events.

Receipt `755e96df-e987-47f9-8f22-7a183e314e4d` is linked to installment 2, Sent at 2026-12-17 21:26:23 UTC, with provider message ID `8DrCO6ihSoepdleA9LeSAQ`, one send attempt and no safe error code. The recipient matches the configured allowlist. Provider acceptance is recorded; SendGrid delivery and mailbox receipt were not independently verified. No SendGrid activity connector was available.

Read-only SQL found two distinct successful charge transactions and provider references across this order, totaling 224250 minor units. Installment 3 has no payment attempts. Historical fingerprint comparison against the pre-test baseline found no missing or changed original rows, including the protected orders and historical webhook events. Only the expected test-order additions and the earlier one-unit product stock reservation differed.

**READY FOR INSTALLMENT 3 — WAITING FOR DEVELOPER ACTION.** No payment, notification, refund or fulfillment was initiated during this verification.

## Remaining verification

After the developer confirms each payment, inspect the correlated signed webhook, attempt, transaction, installment, plan, order and notification before opening the next payment. Verify the final total of 345,000 minor units and absence of duplicate transactions. Check notification receipt in the designated test mailbox. Admin visibility and role-based resend authorization remain unverified. Do not resend notifications or create duplicate orders or attempts. No refunds or fulfillment were performed.

## New-order scheduled reminder test — awaiting initial payment

The new order was created once through the Gearix checkout UI. The server preview and persisted plan show 13,500 EGP across three installments, with 30% down and seven-day intervals.

| Item | Observed value |
| --- | --- |
| Database | AmirMohamed / GearixCheckoutIntegrationTest |
| Order | 5279, PendingPayment / Unpaid |
| Plan | 082c5969-93ce-49fe-8c76-1ecfdaa88f39, ScheduledSnpl / Active |
| Installment 1 | c1d77f45-0d70-4674-9f5d-ef5ed7afa676, 4,050 EGP, Unpaid |
| Installment 2 | 3eaf2342-55e7-4a93-b940-119eb3ad2918, 4,725 EGP, Unpaid, 2026-12-25 01:13:01 UTC |
| Target installment 3 | 83fb0520-3ec5-4cec-b312-0ae1cdb7aa81, 4,725 EGP, Unpaid, 2027-01-01 01:13:01 UTC |
| Proposed simulated evaluation | Target due timestamp minus 48 hours; not executed |
| Initial attempt | 30b35115-b590-45f3-86f9-55d2bda3b443, RequiresCustomerAction |
| Stripe | Read-only sandbox retrieval confirmed non-live, open / unpaid, 4,050 EGP |

The developer must confirm the initial test payment before the reminder test proceeds. No reminder notification, provider message ID, deduplication result or delivery evidence exists for this test yet. Existing schedule-created and due outbox entries were observed; their delivery was not verified.

Read-only fingerprint comparison against the pre-order baseline found no changed original rows in orders, order items, plans, installments, attempts, transactions, webhooks, refunds or notifications. The expected new order added one item, one plan, three installments, one pending attempt and two notification records. Product 7 stock changed from 15 to 14 during order creation. No new transaction, refund or webhook was observed at this check.

The scheduler normally selects unpaid future installments within 48 hours on active scheduled plans for pending-payment orders. Its reminder deduplication key is installment-specific. A simulated evaluation alone cannot make the normal worker claim a future-scheduled message; a safe scoped dispatch mechanism must be verified before sending. No simulated scheduling or SendGrid send was initiated for the reminder test. Focused tests and Release build remain pending.

**BLOCKED — Safe execution was not possible** until the developer confirms the initial sandbox payment and settlement is verified. This is a payment-confirmation gate, with no observed financial inconsistency.
