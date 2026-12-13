# Gearix Stripe Sandbox checkout integration

**BLOCKED at the purchase preflight.** Chrome ran the updated Flutter application, signed in with the existing local account, selected in-stock product **38**, added one unit to the cart, and obtained a **250.00 EGP** Gearix quote. The review screen displayed the selected item, quoted total, and **Continue to Stripe**. The test stopped there. This run created **zero orders and zero payment attempts**.

## Runtime evidence

| Objective | Status | Evidence |
|---|---|---|
| Identify the API | PASS | Port 5221 belonged to PID 8588, running `Shopify-Backend-API/Shopify.Api/bin/Debug/net9.0/Shopify.Api.exe` in this checkout. |
| Confirm the database and catalog | PASS | Windows-authenticated SQL on `.` returned server `AmirMohamed`, database `GearixCheckoutIntegrationTest`, state `ONLINE`, and 50 products. SQL showed a connection from the API PID in this database. `GET /api/Product` also returned HTTP 200 and 50 products. |
| Check local payment configuration | PASS | Local configuration selects Stripe, enables payments, marks the schema ready, and has a test-prefixed API credential, webhook signing secret, rotation confirmation, matching return URLs, and webhook version `2026-11-18.endive`. |
| Check the origin and authentication | PASS | The running Flutter launch specifies `API_BASE_URL=http://127.0.0.1:5221`. The checkout CORS preflight allowed `http://localhost:5300` and the authorization, content type and idempotency headers. Local login and the owner-scoped order list returned HTTP 200. |
| Verify Flutter through quote review | PASS | An isolated Chrome session ran a debug build of the edited application. A browser-only hostname mapping served this build at the normal Flutter origin while requests reached the existing API. Chrome observed HTTP 200 for login, catalog and quote, and HTTP 204 for their CORS preflights. |
| Verify browser return pages | PASS | Direct visits to the success route with a synthetic Session ID and to the cancel route displayed their respective headings. Neither displayed payment confirmation. |
| Check Stripe account and currency | PASS for configuration | A read-only Sandbox request found an active default test payment-method configuration with cards available. The account country specification lists EGP and card payments. The account object separately returned `charges_enabled=false` with no active `card_payments` capability reported. Actual acceptance of this EGP purchase remains untested. |
| Verify destination | PASS for configuration | The existing HTTPS ngrok hostname forwards to `http://localhost:5221`. Stripe returned an enabled test destination for the exact webhook path, matching API version and all five expected event subscriptions. |
| Keep webhook secrets out of request capture | FAIL | The running ngrok agent reported `config.inspect=true`. Its inspector captures incoming headers and payloads. A field-presence check confirmed that a prior Sandbox `payment_intent.succeeded` snapshot contains a nonempty `client_secret`. No secret value or captured request was printed. |
| Execute one purchase | BLOCKED | Delivery through this tunnel would expose sensitive webhook content in inspection history. The current authorization requires preserving the tunnel configuration. |
| Verify settlement and inventory | NOT TESTED | There is no order from this run to reconcile. Confirmed/Paid, paid amount and currency, transaction count, provider references, processed event, and stock movement remain unverified on an actual purchase. |

The existing Flutter process (PID 13800), API and ngrok (PID 10972) were left running. The edited backend was built in Release for tests. The existing API still runs its previous Debug binary. The earlier synthetic webhook HTTP 200 is delivery evidence only. The ngrok inspector exposes request payloads, and a Stripe PaymentIntent can include a client secret. [ngrok inspection documentation](https://ngrok.com/docs/gateway/agent/web-inspection-interface) · [Stripe PaymentIntent fields](https://docs.stripe.com/api/payment_intents/object)

## Initial audit and implementation

The original checkout collected demo payment details, waited on a timer, inserted a mock order, cleared the cart and navigated to a local confirmation screen. The backend already had authenticated quote, reservation, hosted Checkout and reconciliation paths. The Flutter return pages explained webhook confirmation but could not retrieve it.

1. **Quote and review.** Flutter sends cart product IDs and quantities, shipping option, contact and address fields, and any promotion code to `POST /api/orders/quote` using the existing authenticated API client. The customer reviews the returned items, currency and total.
2. **Order and reservation.** Confirmation sends the original request and protected quote token to `POST /api/orders`. Gearix checks ownership, quote and pricing, then persists the order and reserves stock. Flutter supplies no unit price or payment amount.
3. **Payment attempt.** Flutter sends the returned order ID to `POST /api/orders/{id}/payment-attempts`. The gateway uses the persisted amount and currency. Flutter checks the returned order, attempt and Sandbox Session reference and accepts only the matching HTTPS Checkout URL on `checkout.stripe.com`. Card entry takes place on Stripe.
4. **Retries and security.** Order and attempt submissions have independent random idempotency keys persisted before writes and reused on uncertain retries. Repeated clicks are guarded. The approved request and quote use encrypted tab-scoped storage. JWT handling remains in the existing auth repository. Provider retries use the original attempt creation time to keep the Stripe expiry parameter stable under the same provider key.
5. **Returns.** The success reference must match the owner and Session saved in the tab. Cancel looks up status without submitting a cancellation. Flutter reads the owner order and payment history and can look up an unresolved attempt. It polls pending status for a bounded period and offers manual refresh. Confirmation requires a confirmed order, paid ledger, full amount, matching charge, attempt, Session, currency and processed success event. A matching cart can be cleared once after confirmation. Closing the tab loses its return correlation. Resolve an uncertain order from the owner's records before starting another.
6. **Reconciliation.** The webhook handler reads the raw request body and signature header. The Stripe SDK verifies the signature, timestamp and compatible API version. The service rejects live events, deduplicates provider event IDs and correlates provider objects to the attempt. Reconciliation checks the Session, PaymentIntent, amount received, currency and persisted order. Owner history now reports whether a processed success event matches the recorded charge or Checkout Session. Flutter can distinguish webhook-backed confirmation from background reconciliation. No schema migration was necessary.

## Tests

| Command or check | Status | Result |
|---|---|---|
| `flutter test --no-pub` | PASS | 368 passed, 1 platform-specific skip, 0 failed. Includes the authenticated checkout widget flow, retry keys, redirect checks, delayed confirmation, cancel, expired/failed attempts, manual success URLs, localized layouts and cart behavior. |
| `flutter analyze --no-pub` | PASS | No issues. |
| `flutter build web --no-pub` | PASS | Release bundle built and Wasm dry run succeeded. The local HTTP browser test used a separate debug build. |
| Focused .NET tests, Release | PASS | 56 passed, 0 failed, 0 skipped. Includes quote/order service behavior, Stripe validation, signed-event verification, tampering, owner-scoped payment history and duplicate processed-event detection. The new history test uses EF Core InMemory. |
| Additional `flutter test --platform chrome` run | FAIL | The runner returned HTTP 404 for Chromium CanvasKit JS and WASM. The first iframe timed out before tests ran and the remaining suites could not load. The independent Chrome test above used locally bundled renderer assets. |
| Real Stripe cancellation, expiry, failure, delayed and duplicate delivery | NOT TESTED | Flutter and backend tests used isolated fixtures. SQL Server lifecycle suites that create and clean up records were excluded. |

Backend test selection, from `C:\Users\yamim\Gearix\Shopify-Backend-API` in PowerShell:

```powershell
dotnet test Shopify.Auth.Tests/Shopify.Auth.Tests.csproj --no-restore -c Release --filter "FullyQualifiedName~OrderCheckoutServiceTests|FullyQualifiedName~StripeWebhookCompatibilityTests|FullyQualifiedName~StripeConfigurationValidationTests|FullyQualifiedName~CheckoutReturnHistoryTests"
```

## Files changed for this work

| Files | Purpose |
|---|---|
| `lib/screens/checkout/checkout_screen.dart` | Preserve the shipping form and replace demo payment entry, local total and mock submission with hosted checkout. |
| `lib/screens/checkout/stripe_return_screen.dart`, `lib/app.dart` | Connect localized return routes to owner-scoped status. Direct visits to the legacy success route also avoid demo confirmation. |
| `lib/data/repositories/checkout_repository.dart`, `checkout_tab_web.dart`, `checkout_tab_stub.dart` in the same directory | Quote, submission, recovery, same-tab redirect and verification. Hosted navigation targets Flutter Web. |
| `lib/main.dart`, `lib/state/app_store.dart`, `lib/core/network/api_client.dart` | Share the authenticated API client and support per-request idempotency headers. |
| `lib/l10n/app_en.arb`, `lib/l10n/app_ar.arb`, `lib/l10n/generated/app_localizations.dart`, `app_localizations_en.dart`, `app_localizations_ar.dart` | English and Arabic checkout, pending, review, failure and confirmation copy. |
| `pubspec.yaml`, `pubspec.lock` | Declare web and crypto as direct dependencies. |
| `Shopify-Backend-API/Shopify.Application/Services/PaymentContracts.cs`, `PaymentService.cs` in the same directory | Owner-visible correlation fields and stable provider request expiry across retries. |
| `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs` | Project processed-event evidence into owner payment history. |
| `Shopify-Backend-API/Shopify.Auth.Tests/CheckoutReturnHistoryTests.cs` | Verify ownership, provider-reference matching and processed-event deduplication with an isolated store. |
| `test/checkout_repository_test.dart`, `test/hosted_checkout_widget_test.dart`, `test/forms_ux_test.dart`, `test/shop_localization_test.dart` | Exercise the customer flow and replace expectations tied to demo payment methods. |
| `GEARIX_STRIPE_E2E_INTEGRATION_REPORT.md` | Record runtime evidence and the outstanding gate. |

## Purchase identifiers and remaining gate

**Product 38 was quoted. Order ID, payment attempt ID, Checkout Session ID, PaymentIntent ID and webhook Event ID for this purchase are all absent.** No payment POST, reservation, charge or webhook delivery was initiated by this run. Production `Shopify` and live Stripe were never accessed. No existing records were deleted. No migration or payment configuration change was made.

Before a purchase, the same Sandbox destination needs forwarding with sensitive request capture disabled. Changing or restarting the current tunnel requires separate authorization. The running API and Flutter app must also load the tested changes together before order creation. The outstanding test is one purchase traced from its order ID through the matching verified event, ledger transaction and inventory checks.
