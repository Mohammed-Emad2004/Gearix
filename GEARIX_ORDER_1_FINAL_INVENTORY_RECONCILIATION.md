# Gearix Order 1 expiration and inventory reconciliation

13 December 2026 · All timestamps UTC

## A. Executive verdict

**BLOCKED — NO-GO for another checkout.** **VERIFIED** — The original Chrome tab still has an unfinished checkout matching Order 1 and its payment attempt. Both idempotency keys and the draft entry remain present. **INCONCLUSIVE** — Exactly-once inventory restoration cannot be established. The SQL safety check found a write-capable administrator connection, so the audit stopped before business-data queries.

## B. Order 1 final state

**VERIFIED** — At 10:28:05.664, a single metadata SELECT against the explicitly named local database returned server `AmirMohamed`, database `GearixCheckoutIntegrationTest`, state `ONLINE` and updateability `READ_WRITE`. With `sqlcmd -K ReadOnly`, `IS_SRVROLEMEMBER('sysadmin')` and `HAS_PERMS_BY_NAME` for UPDATE on both `dbo.Products` and `dbo.Orders` each returned 1. The connection therefore lacked enforced read-only access. No write was attempted to test privileges.

**VERIFIED — historical evidence only.** The last identification SELECT in this conversation returned one joined row for Order 1 and Stripe attempt `2c7ff5b7-975f-4b97-835e-7f2d484dfab3`. Both statuses were `Expired`. The amounts were 250.00 EGP and 25,000 minor units. That query did not return a timestamp or order payment status.

**VERIFIED — earlier snapshot.** [Local reconciliation](GEARIX_ORDER_1_PAYMENT_RECONCILIATION.md) recorded order creation at 09:18:53.979, attempt creation at 09:18:54.548 per the [forensic audit](GEARIX_CHECKOUT_FAILURE_FORENSIC_REPORT.md), and one line for product 38, quantity 1. At 09:47:38 the attempt reached `NeedsReview` after 12 checks. At 09:47:52 the order was still `PendingPayment / Unpaid` with zero linked events and zero transactions. Those observations precede the reported expiration.

**NOT AVAILABLE** — A fresh reading of `Orders.Status`, `PaymentStatus`, `PaymentAttempts.Status`, reconciliation counters, next run, final event and ledger rows, line count, attempt count and possible duplicate orders. No current database values are inferred from the earlier row counts.

## C. Stripe correlation

**VERIFIED — historical correlation.** The Session reference returned by the prior identification SELECT matches the supplied reference for this attempt. Prior browser and SQL Session fingerprint prefixes both read `B4652C1AD4FC`.

**INFERRED from the supplied provider evidence** — The matching Sandbox Session expired unpaid with no PaymentIntent and live mode false. **NOT AVAILABLE** — Independent provider retrieval, timestamp of Stripe expiration and final webhook delivery evidence. This audit made no Stripe calls. Earlier unrelated success fixtures provide no settlement evidence for Order 1.

## D. Inventory reconciliation

**Classification E — INCONCLUSIVE.** The number of releases cannot be established from the available evidence.

| Measurement | Evidence |
|---|---|
| Product | **VERIFIED** — Historical order line for Veyrin Breezeway Case Fan, product 38, one unit. |
| Stock history | **VERIFIED** — `Products.StockQuantity` was 29 at 09:41:44, 09:47:10, 09:47:38 and 09:47:52. All four samples predate the reservation deadline. |
| Creation and deadline | **INFERRED** — Reservation was created with the order at approximately 09:18:53.979. **VERIFIED** — The historical `Orders.InventoryReservationExpiresAt` was 09:54:54.548. This is a deadline, not an observed release timestamp. |
| Current stock and active reservations | **NOT AVAILABLE** — Current stock, active reservation count and aggregate reserved quantity for product 38 were not read. |
| Release evidence | **NOT AVAILABLE** — No release timestamp, movement ledger or before/after pair spanning expiration. Prior schema inspection found no dedicated reservation or stock table and reported Products as non-temporal with CDC disabled. |
| Expected result | **INFERRED** — A single one-unit restoration from 29 would produce 30 if nothing else changed. Even a later balance of 30 alone would not exclude offsetting movements. |

## E. Reservation integrity

**INFERRED** — If both recorded terminal states still hold, Order 1 contributes zero active units under the application model. The order holds the deadline. An attempt can block release through its status. `Expired` is outside the protected set. A stored deadline can remain on an expired row. It does not establish an active hold or a stock movement.

**INFERRED** — Routine workers exclude expired attempts and orders. The payment scan selects Created, RequiresCustomerAction, Processing or Unknown. The expiration scan selects due PendingPayment / Unpaid orders. Separate event handling remains possible. **NOT AVAILABLE** — Current scheduled timestamps, pending webhook retries and in-flight work.

## F. Backend expiration behavior

**INFERRED from source** — Paths below are relative to `Shopify-Backend-API/`.

- `Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:27–107` checks an existing owner/key and request fingerprint, conditionally subtracts the requested quantity from available stock and commits the order and lines in the same transaction.
- `Shopify.Infrastructure/Services/PaymentRepository.cs:23–61,119–124,258–286` reuses existing attempt keys, extends protection, excludes terminal attempts from polling and maps an expired unpaid Session without an intent to Expired. NeedsReview stops periodic polling and protects stock. The cause of the later NeedsReview-to-Expired transition is **NOT AVAILABLE**.
- `Shopify.Api/Services/OrderReservationExpirationService.cs:19` invokes `ExpireDueOrdersAsync`. `OrderCheckoutRepository.cs:183–222,256–260` locks each candidate under serializable isolation, rechecks status and deadline, and skips protected attempts including NeedsReview. Only a conditional transition affecting one order row permits addition of each line quantity to stock. Both changes commit together. Cancellation has its own guarded path at lines 139–178. This design guards against a second release. It cannot prove the particular transaction ran.
- `Shopify.Api/Services/PaymentReconciliationService.cs:23` invokes the payment scan. `PaymentRepository.cs:214–226` sends late success on a closed order to review.
- `Shopify.Infrastructure/Persistence/AppDbContext.cs:69–82,101–108,125–130,151–153` defines order owner/key uniqueness, product linkage, attempt order/user relationships, unique attempt keys per order and unique provider references, transaction and event identifiers. **NOT AVAILABLE** — Fresh deployed constraint verification.

## G. New checkout readiness

**VERIFIED** — Read-only observation of the two existing local Flutter tabs found one matching order/attempt entry with `finished=false`, a draft entry and both keys present. The other tab had no matching checkout storage entries. No keys, draft contents or customer data were exported. No tab was navigated or storage changed.

**INFERRED** — `lib/screens/checkout/checkout_screen.dart:182–208` prefers the previous request and quote. `lib/data/repositories/checkout_repository.dart:32–40,94–122,145–152,227–233` reuses unfinished keys and marks a closed checkout finished when owner-scoped status processing observes closure. `lib/screens/checkout/stripe_return_screen.dart:198` calls this status path. Simply waiting for backend expiration does not update that tab. The presence of a draft entry does not prove that it can be decrypted.

**INFERRED** — `Shopify.Application/Services/OrderCheckoutService.cs:34–53` returns a matching prior order before validating a fresh quote. Reusing the old key can therefore return the expired order or reject a different fingerprint. An independent new key and valid fresh quote are supported in principle, subject to current availability and validation. No checkout was exercised.

### Isolated test evidence

**VERIFIED** — Executed from the Gearix root with mock HTTP, memory-only storage and a fake backend repository.

```powershell
flutter test --no-pub --reporter expanded test/checkout_repository_test.dart
dotnet vstest Shopify-Backend-API/Shopify.Auth.Tests/bin/Release/net9.0/Shopify.Auth.Tests.dll --TestCaseFilter:"FullyQualifiedName~OrderCheckoutServiceTests.RepeatedIdempotencyKeyReturnsSamePersistedOrderResult"
```

**VERIFIED** — Flutter reported `+5: All tests passed!` including expired order closure and uncertain retry keys. VSTest reported 1 passed, 0 failed, 0 skipped on the existing Release assembly. Neither proves SQL inventory movements.

**NOT AVAILABLE** — Runtime results for SQL-backed cases. Reviewed `Shopify.Auth.Tests/SqlServerCheckoutBusinessLogicTests.cs:131,196,232,255` and `SqlServerPaymentLifecycleTests.cs:91,131,199` for concurrent idempotency, repeated expiration, cancellation races and payment protection. These suites create or change records and were excluded. No isolated test was identified that proves an independent fresh checkout after this exact expired-draft sequence.

## H. Remaining risks

**VERIFIED** — The original tab retains unresolved client state. **INCONCLUSIVE** — Current database closure, aggregate holds, duplicate counts, final ledger and webhook state, actual release count and availability for a new order. **NOT AVAILABLE** — Enforced read-only access on the checked connection and an independent movement history.

## I. Final recommendation

**BLOCKED — NO-GO.** Preserve the existing tab and records. The next requirement is a database-enforced read-only identity or read-only replica of this exact test database. Recheck the order, all attempts, linked events and ledger, owner/key duplicates, current stock and all protected lines for product 38. Seek an existing movement audit or transaction evidence tying a single restoration to this order and excluding intervening changes. Keep the exactly-once finding inconclusive if such evidence is absent. Separately authorize normal owner-scoped closure handling and verify the draft is finished before considering any fresh checkout. Do not manually release inventory or reuse the existing checkout.
