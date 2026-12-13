# Gearix Order 2 checkout handoff verification

**BLOCKED — Existing Session or retry safety could not be verified.**

The original Session's identity was verified, but it expired before handoff. Stripe returned no hosted URL on the final read. No browser retry was made, so this run establishes neither success nor rejection by the corrected Flutter validator.

## Read-only evidence

All times are UTC on 2026-12-13. Identifiers and results below exclude customer details, credentials, hosted URLs and idempotency keys.

| Time | Source | Observation |
|---|---|---|
| 10:59:08 | Stripe creation timestamp | Original Sandbox Session `cs_test_a0V1…V0U2C` created. |
| 11:27:31 | SQL Server `AmirMohamed`, `GearixCheckoutIntegrationTest`, ONLINE | Order 2, PendingPayment / Unpaid, 250.00 EGP. One Stripe attempt `370034F2-EEB6-4FFD-9540-B944E38E0B19`, RequiresCustomerAction. Product 38, quantity 1, stock 29. Reservation deadline 11:35:08.1878373. |
| Before expiry | Stripe Session GET | Open, unpaid, test mode, 25000 EGP minor units, hosted URL present, no PaymentIntent. The exact Session ID matched SQL. Order and attempt metadata matched both identifiers above. |
| 11:29:59 | SQL Server | Order 2 still PendingPayment / Unpaid. Attempt now NeedsReview after 12 checks, next reconciliation time NULL. Two orders overall, one attempt for Order 2, zero associated ledger and webhook rows. Stock still 29. |
| 11:30:08 | Stripe expires_at | Original Session reached its expiry deadline. |
| 11:30:11 | Stripe Session GET | **Expired, unpaid**, livemode false, no hosted URL, no PaymentIntent. Same Session, order, attempt and 25000 EGP minor units. Investigation stopped. |

The SQL snapshot precedes Stripe expiry. It cannot establish subsequent order closure, reservation release or final stock. The local reservation deadline did not extend the Stripe Session.

## Browser and retry safety

**Verified.** Two Chrome tabs showed the checkout route. Only one contained unfinished state matching Order 2, its attempt and Session. A saved draft was present. In-memory comparisons matched the stored order key against Orders.IdempotencyKey and the owner/order/payment-key digest against PaymentAttempts.ClientIdempotencyKeyHash. This establishes agreement at inspection time. No keys were exported or reset.

**Inferred from source.** With the original owner, unchanged request fingerprint and intact keys, the existing paths support replay without a second purchase.

- `lib/data/repositories/checkout_repository.dart:32–39,91–122,145–179` and `lib/screens/checkout/checkout_screen.dart:175–209` retain pending checkout identity, reuse the keys and validate the handoff.
- Under `Shopify-Backend-API`, `Shopify.Application/Services/OrderCheckoutService.cs:34–35` checks for the matching prior order before creation. `Shopify.Infrastructure/Services/PaymentRepository.cs:14–31` serializes registration and checks the existing attempt before insertion.
- `Shopify.Application/Services/PaymentService.cs:19–30` retrieves the referenced Session and returns its hosted URL when available. Reusing the attempt cannot revive an expired Session.

**Verified runtime discrepancy.** The Flutter server on localhost port 5300 (PID 10572) served a compiled checkout repository module accepting only the c/pay path. Source on disk accepted both c/pay and g/pay. No reload or restart was performed. The updated validator was not exercised in Chrome.

## Handoff and reconciliation

**Not tested.** No click, navigation, payment submission, replacement Session, database write, browser storage change or service restart was initiated. No post-handoff comparison was possible. The two SQL observations show unchanged stock during preflight only. No account-wide Stripe Session count was requested.

**NO-GO for Order 2 handoff.** Preserve the checkout state. Next, obtain a separate read-only check after the reservation deadline of the order, NeedsReview attempt, expiration webhook, ledger and stock release evidence. Resolve any remaining protected reservation through an authorized recovery process before considering a separately approved checkout. Do not retry this expired Session.
