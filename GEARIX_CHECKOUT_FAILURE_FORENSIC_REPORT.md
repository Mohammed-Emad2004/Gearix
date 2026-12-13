# Gearix checkout failure forensic audit

13 December 2026 · Cairo (UTC+02) · SQL and browser timeline below in UTC

## 1. Executive summary

**VERIFIED** — The failed handoff left one real Gearix test order, one reserved fan, and one Stripe Sandbox attempt with a persisted Checkout Session. The checkout tab and SQL agree on the order, attempt, Session fingerprint and order idempotency fingerprint. **INFERRED** — On the submission that saved these identifiers, Flutter accepted the order and the attempt fields and reached the final owner/hosted-URL guard. **NOT AVAILABLE** — The original response and per-condition diagnostics were absent, so the exact rejected predicate and whether the reported click was a retry cannot be proven. The last SQL check showed an unpaid order with no settlement. Preserve the existing checkout.

## 2. Final verdict

**INCONCLUSIVE — insufficient evidence** for the exact failing predicate. **FAILED** customer handoff as reported. **VERIFIED** partial checkout, with an unresolved payment attempt. **NO-GO** for a new checkout.

## 3. Environment verification

| Evidence | Current observation |
|---|---|
| VERIFIED · API | PID 29264, `127.0.0.1:5221`, `C:\Users\yamim\Gearix\Shopify-Backend-API\Shopify.Api\bin\Release\net9.0\Shopify.Api.exe`. Started 10:31:31 Cairo. Development inferred from successful local Swagger JSON and the Development-only registration at `Shopify.Api/Program.cs:293–296`. Direct process environment dump NOT AVAILABLE. |
| VERIFIED · Flutter | PID 10572, `[::1]:5300`, `D:\SDK\flutter\bin\cache\dart-sdk\bin\dartvm.exe`. Started 11:13:57 Cairo. Launch arguments select `API_BASE_URL=http://127.0.0.1:5221`. An existing Chrome tab was on `http://localhost:5300/#/checkout`. |
| VERIFIED · ngrok | PID 25712, `127.0.0.1:4040`, `C:\Program Files\WindowsApps\ngrok.ngrok_3.39.11.0_x64__1g87z0zv29zzc\ngrok.exe`. Local tunnel metadata reports `https://compactly-headlamp-laboring.ngrok-free.dev` → `http://localhost:5221`, **inspect=false**. This supersedes the earlier local inspection finding. |
| NOT AVAILABLE · cloud | Cloud Traffic Inspector capture settings and current Dashboard delivery status. Local inspection and cloud retention are separate. No historical tunnel bodies were inspected. |
| VERIFIED · SQL | `scripts/windows/gearix.py` configuration resolution and local-only parser accepted `ConnectionStrings:CS` for Windows authentication on `.` and `GearixCheckoutIntegrationTest`. A connection explicitly scoped to that database returned `AmirMohamed`, `GearixCheckoutIntegrationTest`, `ONLINE` and one matching API PID session. Schema and record reads followed this check. |
| VERIFIED · configuration | Local configuration resolved Stripe, enabled payments, schema ready, test-key prefix, webhook version `2026-11-18.endive` and rotation confirmation true. These are local configuration indicators. |

Backend paths below are relative to `Shopify-Backend-API/`. This audit made no Stripe calls, authenticated replays, checkout submissions, event deliveries, database changes, process restarts or storage changes. No production database or live Stripe access. Only this report was authored.

## 4. Checkout execution timeline

| UTC | Evidence |
|---|---|
| Dec 12 23:47:55 and Dec 13 08:42:20 | VERIFIED · Two earlier unassociated payment success events. Both precede the order. |
| 09:15:42.273 | VERIFIED · Current checkout document performance time origin. The reported review screen showed one product 38 for 250.00 EGP. Quote issue time NOT AVAILABLE. |
| 09:18:53.979 | VERIFIED · `Orders.OrderDate` for order 1. INFERRED · `POST /api/orders` reached Gearix and succeeded. The client saved its ID and the matching order-key fingerprint. Expected HTTP 201. |
| 09:18:54.548 | VERIFIED · `PaymentAttempts.CreatedAtUtc` for the same order and owner, about 569 ms later. INFERRED · `POST /api/orders/1/payment-attempts` succeeded sufficiently for Flutter to save that attempt and Session. Expected HTTP 200. |
| After attempt creation | VERIFIED · The checkout tab retained the matching Session and attempt. FAILED · The user observed the generic verification error. Exact click time, request count, actual HTTP codes, trace IDs and original response bodies NOT AVAILABLE. |
| 09:40:08.222 | VERIFIED · Last recorded reconciliation at the time of inspection. Nine reconciliation checks, one attempt. |
| 09:41:44.326 | VERIFIED · Final SQL sample still showed PendingPayment, Unpaid, RequiresCustomerAction, stock 29, zero ledger rows and zero linked events. |

## 5. Flutter contract validation

`lib/main.dart:24–26` injects the shared client. `lib/data/repositories/auth_repository.dart:103–119` restores and sets the bearer token. `lib/app.dart:81–84,137–138` routes returns and checkout. `lib/screens/checkout/checkout_screen.dart:160–224` guards the button, captures the signed-in email, checks mounted/authenticated/same email, resumes a saved request or requests a quote, and calls `submit` before opening the URL. `lib/data/repositories/checkout_tab_web.dart:3–6` uses session storage and same-tab location assignment.

All occurrences of the shared exception from `lib/data/repositories/checkout_repository.dart:49–51` follow. Results apply to the submission that wrote the matched state. A later click could encounter an earlier guard.

| Method and lines | Condition and timing | Finding |
|---|---|---|
| `pending` 32–39 | Existing unfinished state and decrypted draft must have the same request digest. Before review. | VERIFIED · Draft entry and fingerprint exist. Current draft contents were left private. A mismatch throws at 39. |
| `quote` 68–80 | Typed JSON map, string quoteToken, numeric total, items list, literal EGP. Before order. | INFERRED · Review reached and order persisted. A resumed draft can skip a new quote. |
| `submit` 91–109 | Reject concurrent submission at 91. New or finished state gets two keys. Different request fingerprint at 105 gives a separate message. | VERIFIED · Distinct keys and unfinished state. Concurrent button timing NOT AVAILABLE. |
| 110, 115 | Same owner before and after secure draft save. Before order POST. | INFERRED · Passed on the correlated path. |
| 117–145 | Require map, positive Dart int orderId, numeric equality to quote total, exact currency and agreement with any prior ID. Failure at 142 can follow a committed reservation. | VERIFIED · Browser stored order 1 and proceeded to the attempt. No string-to-number coercion. |
| 147 | Recheck owner after saving order, before attempt POST. | INFERRED · Passed on the correlated path. |
| 148–167 | Require map, matching orderId, string paymentAttemptId, string checkoutSessionId matching `^cs_test_[a-zA-Z0-9]+$`, and prior attempt equality if present. Failure at 161 occurs after the POST. | VERIFIED · Saved fields prove acceptance on at least one response. Flutter checks the attempt type as a string, without UUID parsing. Both Session copies satisfy the regex. |
| 168–179 | Parse hostedCheckoutUrl. Reject owner change, null parse, scheme other than HTTPS, host other than checkout.stripe.com, user info, effective port other than 443, segment count other than three, first segment other than c, second other than pay, or final segment different from checkoutSessionId. | INFERRED · Strongest failure location. Each individual URL predicate and the final owner result are NOT AVAILABLE. Null/missing URL becomes an empty URI and fails the scheme check. A non-string cast error follows the screen's separate fallback. |
| `status` 194–209, 239–246 | Missing correlation returns null. Invalid order/history maps, mismatched IDs, missing transaction list or mismatched attempt/Session throw at 209 or 246. | VERIFIED · Return-page path only. These throws do not explain a review-screen submission error. |

`ApiClient.postJson` in `lib/core/network/api_client.dart:75–120` handles 401, non-2xx, malformed JSON and transport errors separately. Empty success bodies become null. The screen displays an ApiException message directly and uses localized unavailability for other exceptions. The generic message combines multiple local guards. No evidence shows a Stripe rejection being converted to this message. The extra owner check after submit can skip navigation silently. The literal question mark at `checkout_screen.dart:593` only separates displayed name and street. Request fields are constructed separately at lines 197–205.

## 6. Backend API contract comparison

Both controllers require authentication. `Shopify.Api/Controllers/OrdersController.cs:12–36` returns direct quote and order DTOs. `PaymentsController.cs:12–21` returns the direct attempt DTO. `Program.cs:46` registers controllers. Running Swagger verified the quote and order JSON field names and types. The payment action returns IActionResult without an exposed response schema in that document. Its shape below comes from source and retained state. No envelope is shown by these actions.

| Field | Backend contract | Client compatibility and observation |
|---|---|---|
| quoteToken, items | string, array | Compatible. Original token and wire body NOT AVAILABLE. |
| orderId | Int32 → JSON integer | Compatible. Browser and SQL show 1. |
| total | decimal → JSON number | Compatible. SQL 250.00 and review 250.00. Numeric equality accepts 250 and 250.0. |
| currency | nullable on legacy order, string on quote | New order EGP matches. Null or different case would fail. |
| paymentAttemptId | Guid → string | Compatible. Same UUID in tab and SQL. |
| amountMinor, currency, status | integer, string, string | SQL 25000, EGP, RequiresCustomerAction. Flutter does not validate these three on submit. |
| checkoutSessionId | nullable string | Matching 66-character test reference persisted. Null would fail before saving it. |
| hostedCheckoutUrl | nullable string from Session.Url | Conditional mismatch. Backend allows null and does not enforce Flutter's exact path grammar. Returned value NOT AVAILABLE. |
| expiresAtUtc | nullable timestamp | `PaymentService.cs:190–192` maps NextReconciliationAtUtc, not Stripe expiry. Unused by the failing guard. |

Relevant wire shapes, reconstructed from DTOs with sensitive fields omitted. These are **INFERRED** examples, not captured responses.

```json
{"items":[{"productId":38,"quantity":1}],"total":250.00,"currency":"EGP","quoteToken":"[redacted]"}
```
```json
{"orderId":1,"total":250.00,"currency":"EGP","status":"PendingPayment","paymentStatus":"Unpaid"}
```
```json
{"orderId":1,"paymentAttemptId":"2c7ff5b7-975f-4b97-835e-7f2d484dfab3","amountMinor":25000,"currency":"EGP","checkoutSessionId":"[redacted]","hostedCheckoutUrl":"[wire value unavailable]"}
```

`Shopify.Application/DTO/Orders/OrderCheckoutRequest.cs` requires unique positive product lines, shipping option, contact and address. Creation adds the protected quote token. `OrderResponses.cs` defines both response types. `Shopify.Application/Services/OrderCheckoutService.cs:14–56` checks the owner-scoped order key and request fingerprint before checking quote expiry and recalculating. `PaymentContracts.cs:57–66` and `PaymentService.cs:13–56` define full payment by order ID and a separate key, with no client amount. A prior Session is looked up on replay. A gateway timeout or provider exception follows a separate 504/502 path. The audit avoided even GET attempt calls because they can contact Stripe.

## 7. Database findings

**VERIFIED** using explicitly targeted SQL SELECTs after identity and schema checks. `INFORMATION_SCHEMA.COLUMNS` confirmed the following tables and fields. No separate stock or reservation table was found.

| Table | Evidence |
|---|---|
| Orders, OrderItems | One order total. ID 1, one line for product 38, quantity 1, unit and total 250.00 EGP. PendingPayment / Unpaid. Reservation deadline 09:54:54.548 UTC. |
| Products | Veyrin Breezeway Case Fan, 250.00, stock 29. Before-image NOT AVAILABLE. |
| PaymentAttempts | One row, `2c7ff5b7-975f-4b97-835e-7f2d484dfab3`, order 1, same owner, Stripe, 25000 EGP minor units, RequiresCustomerAction. Session present, PaymentIntent reference absent, safe failure category null. |
| PaymentTransactions | Zero rows across the table. |
| PaymentWebhookEvents | Two earlier unrelated rows, zero linked to this attempt. |

The checkout tab retained the order ID, attempt, Session, distinct keys, request/cart fingerprints and encrypted draft entry. The SHA-256 prefix of its Session matched SQL (`B4652C1AD4FC`). The browser order-key SHA-256 prefix matched the stored order hash (`D10E188866`). The persisted payment key hash prefix is `768194A468`. Its input includes owner and order per `PaymentService.cs:19`. Independent recomputation of that hash was NOT TESTED. No duplicate order or attempt exists in this snapshot.

## 8. Stripe findings

**VERIFIED** Gearix holds a matching Sandbox Session reference for the EGP attempt. **INFERRED** Stripe created the Session. `Shopify.Infrastructure/Services/StripePaymentGateway.cs:45–88,113–118` sends a card payment Session using persisted minor units and currency, order/attempt metadata and provider idempotency, then maps the provider ID and URL separately. `PaymentService.cs:171–188` checks test mode, provider, attempt, amount, currency and non-null URL origin on the fresh path. The existing-Session replay branch at 26–30 returns the fetched URL directly. A stored Session supports creation for this EGP order. Card authorization, charge and present provider status are NOT AVAILABLE. No Stripe requests were made.

The previously described CLI USD 20.00 fixture lacked Gearix metadata. Its HTTP 200 shows handler reachability only. Neither prior row can be assigned to this purchase or individually identified as that fixture from the metadata inspected.

## 9. Webhook findings

`PaymentsController.cs:63–86` reads raw body and Stripe-Signature at `/api/webhooks/stripe`. `StripePaymentGateway.cs:16–43` uses SDK signature, timestamp and version verification. `PaymentService.cs:87–119,142–169` rejects live events, handles checkout.session.completed/expired and payment_intent.succeeded/payment_failed/processing, registers events and resolves the attempt via metadata or provider references. Both earlier payment_intent.succeeded rows have null attempt, NeedsReview and AttemptNotFound.

`Shopify.Infrastructure/Services/PaymentRepository.cs:175–226,289–321` checks Session/intent linkage, test mode, payment status, actual amount received, order total and currency, and records a successful charge before full settlement. `AppDbContext.cs:106,129,152` in `Shopify.Infrastructure/Persistence` defines unique Session, provider transaction and event indexes. **NOT AVAILABLE** purchase-specific signature, event ID, delivery response or duplicate delivery. **VERIFIED** no linked event or local settlement at inspection.

## 10. Root cause

**INCONCLUSIVE — insufficient evidence.** The strongest supported failure site is `CheckoutRepository.submit` in `lib/data/repositories/checkout_repository.dart:168–179`. Lines 163–167 save attempt and Session before URL validation. The matched browser state rules out rejection of those IDs on the submission that saved them. The combined guard at 179 is the only remaining explicit verification throw in that invocation. It does not record which predicate failed. Saved state survives retries, so it cannot independently identify the last click. A specific malformed URL, null URL, changed owner or serialization defect is unproven. The webhook is downstream of this handoff.

## 11. Financial and inventory safety

**VERIFIED** order and attempt exist. **INFERRED** one unit was deducted for reservation. `OrderCheckoutRepository.cs:45–101` in `Shopify.Infrastructure/Services` conditionally decrements stock and commits the order and line together. The single quantity-one line supports that deduction. A measured 30→29 change is NOT AVAILABLE. `PaymentRepository.cs:13–66` registers the attempt in a separate serializable transaction and extends protection before the external call. Settlement does not deduct stock again. `OrderCheckoutRepository.cs:183–221` can defer expiry while a payment may complete. Do not infer release from clock time. **VERIFIED** no local paid ledger entry. **NOT AVAILABLE** independent provider charge evidence.

## 12. Missing evidence and isolated tests

**NOT AVAILABLE** original Network response, exact HTTP statuses, click count, method-level request logs, trace/request IDs, final owner check, URL shape, branch-specific exception stack, provider-side charge and delivery records, stock before-image and current cloud capture settings. Both browser performance buffers contained 250 entries and no API entries. No relevant preserved HAR or incident log was located in checked project, temporary and common export locations. Earlier test logs predate the incident. No browser reload, storage clear or webhook inspection was used.

**VERIFIED** isolated runner results from the repository root in PowerShell:

```powershell
flutter test --no-pub --reporter expanded test/checkout_repository_test.dart test/hosted_checkout_widget_test.dart test/stripe_return_test.dart
dotnet vstest Shopify-Backend-API/Shopify.Auth.Tests/bin/Release/net9.0/Shopify.Auth.Tests.dll --TestCaseFilter:"FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~StripeWebhookCompatibilityTests|FullyQualifiedName~CheckoutReturnHistoryTests"
```

Flutter reported `+13: All tests passed!`. VSTest reported `Failed: 0, Passed: 18, Skipped: 0, Total: 18` against the existing Release assembly. Flutter uses mocked HTTP and test storage. Backend coverage uses fake quote/order dependencies, synthetic signed inputs with a test HTTP handler and EF InMemory. No actual hosted checkout occurred in these tests.

**NOT TESTED** full controller-to-Dart wire compatibility, every malformed response or URL branch, owner changes during awaits, encrypted draft recovery across reload, true Stripe retry or concurrent SQL settlement. `test/checkout_repository_test.dart:121–184` exercises retry keys, wrong host/Session, delayed settlement and terminal states. `test/hosted_checkout_widget_test.dart:38–86` supplies an idealized Checkout URL. `OrderCheckoutServiceTests.cs:84` exercises repeated order keys. `CheckoutReturnHistoryTests.cs` checks processed-event deduplication. `SqlServerPaymentLifecycleTests.cs:21,199,240` covers duplicate delivery and concurrency with database writes and was excluded.

## 13. Recommended fix

1. **First isolate the failing guard.** In `lib/data/repositories/checkout_repository.dart`, `submit` lines 136–179, replace indistinguishable failures with safe stage and predicate codes. Preserve every security check. Record only booleans or reason codes, never the URL, tokens, headers or bodies. Test each order/attempt type, null URL, wrong origin, credentials, port, path, Session and owner change. Verify errors contain no sensitive input.
2. **Align handoff semantics.** In `Shopify.Application/Services/PaymentService.cs`, `CreateFullPaymentAttemptAsync` and `ValidateSession`, distinguish a resumable validated hosted URL from a terminal or unresolved attempt on both fresh and replay paths. In Flutter `submit` and `checkout_screen.dart` `_checkout`, direct non-redirectable states to owner status recovery. Test the serialized controller response through the Dart parser and retry the same keys after a simulated lost response. Change path rules only if a sanitized actual shape proves incompatibility.
3. **Separate display correction.** In `lib/screens/checkout/checkout_screen.dart:593`, `_hostedStep`, replace the literal question mark with a localized separator. Verify Arabic and English review rendering and unchanged submitted address fields.

## 14. Next execution plan

1. Preserve the checkout tab and keys. Recheck order 1, its attempt, ledger, event linkage and stock read-only. The snapshot is time-sensitive.
2. Under separate provider-read authorization, check the existing Sandbox Session and any associated intent. Obtain only sanitized URL predicate results. A later lookup cannot prove the original response body.
3. Resolve the existing order first. If paid, verify reconciliation and stop. If still payable, consider resuming that same Session only after review and authorization. If expired, verify terminal state and actual stock release. Keep uncertain outcomes on hold.
4. After approval, implement and test only the evidenced correction. Recheck tunnel privacy and destination, owner, eligibility and database. Authorize at most one purchase, preserve baseline stock and correlate all IDs through verified settlement. Do not submit a fresh order to diagnose this incident.

## 15. Final go/no-go decision

**NO-GO.** Order 1 has an unresolved payment attempt and a matching Sandbox Session. The next action is read-only reconciliation of that existing order, with the browser state preserved.
