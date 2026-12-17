# Gearix Stripe Return Flow Root Cause Investigation

**Date:** 2026-12-17
**Mode:** Read-only source investigation
**Evidence source:** Source and existing test inspection, plus the Order 3375 facts supplied with the investigation request. No database, API, browser, or Stripe request was made.

## 1. Findings at a Glance

### Stripe return flow

The provided backend evidence says Order 3375 was paid and confirmed, its attempt succeeded, and its charge transaction was verified. The source path can present that as Paid if the authenticated payment-history response contains the matching order, transaction, attempt, session, and processed-success-webhook evidence.

The actual browser failure cannot be assigned one proven runtime cause from the supplied database facts alone. No browser route trace, localStorage/sessionStorage snapshot, API response, or Flutter log was supplied, and this investigation did not access those systems. The code has several concrete, testable conditions:

- The return screen only parses session_id from the route string. It obtains order ID and payment-attempt ID from owner-scoped sessionStorage state.
- The return screen performs GET payment history. It does not call the reconcile endpoint.
- A pending HTTP request leaves the progress indicator visible while it is awaited. The standard ApiClient timeout is 10 seconds, after which the screen should show an error state.
- A delayed webhook can produce a temporary Received or Pending state. Automatic refresh is bounded to 12 status reads, about 55 seconds after the initial read, and then requires a manual Refresh action.
- The app relies on Flutter Web to turn the configured hash URL into an internal Navigator route. The current route tests do not exercise a real browser URL containing a hash fragment.

If the observed loading indicator remained visible beyond the standard request timeout, that behavior is not explained by a normally returning or failing GET through the current ApiClient path. The exact runtime cause remains **UNCONFIRMED**.

### Split draft flow

The source has a concrete state transition that can explain the Single order. When an existing draft is resumed, CheckoutScreen replaces the current checkout request with the saved request. If that request has no paymentPlan, _restorePaymentSelection explicitly sets _paymentMode to Single. The subsequent submit therefore omits paymentPlan. Order creation persists PaymentMode as null, and the full-payment endpoint uses the FULL_ORDER_EGP_V1 attempt fingerprint.

This matches Order 3375's null PaymentMode and full-payment attempt evidence. The saved draft contents were not inspected, so this exact conditional path is **strongly supported, but the historical draft payload itself is unverified**.

## 2. Stripe Return URL and Navigation Sequence

The configured Development URLs were inspected without printing credentials or key material. They resolve to local hash routes with the following shapes:

- Success: http://localhost/#/checkout/success?session_id={CHECKOUT_SESSION_ID}
- Cancel: http://localhost/#/checkout/cancel

Program.cs loads Payments:SuccessUrl and Payments:CancelUrl into PaymentGatewayOptions at Shopify-Backend-API/Shopify.Api/Program.cs:227-230. Startup validation requires secure or Development loopback URLs and the Stripe session placeholder at lines 252-274. StripePaymentGateway forwards those values to Stripe Checkout at Shopify-Backend-API/Shopify.Infrastructure/Services/StripePaymentGateway.cs:82-103.

On Flutter Web, checkout_tab_web.dart calls window.location.assign, which navigates the current browser tab to the hosted Checkout URL. The attempt ID, order ID, and session ID are saved to the checkout repository's owner-scoped state before redirecting. The browser return must therefore reopen Gearix in the same tab context for the current sessionStorage design to recover that state. The non-web checkout_tab_stub.dart throws UnsupportedError, so the inspected implementation does not provide an equivalent native WebView or system-browser return integration.

The route definitions are /checkout/success and /checkout/cancel in lib/navigation/app_routes.dart:15-16. lib/app.dart:81-86 selects these routes by comparing the route name before its query string, then passes the full route name to StripeReturnScreen.success.

StripeReturnScreen.success at lib/screens/checkout/stripe_return_screen.dart:19-32 parses queryParametersAll['session_id'], requires exactly one cs_test_ reference, and rejects missing, malformed, or duplicate values. The parsed session is used as a consistency check against the session saved in local checkout state. It is not used as a standalone proof of payment.

### Hash route limitation

The configured URL carries the route and session_id inside the URL fragment. The app has no explicit code that strips a full browser URL or parses its hash into a route. It expects Flutter Web's route information handling to provide Navigator with an internal route such as /checkout/success?session_id=.... If a full URL or an unnormalized /#/checkout/success?... string reaches _generateRoute, its route prefix will not match /checkout/success and Uri.parse will not find session_id in the URI query.

Existing tests use a normalized route supplied as initialRoute or pushNamed. They do not verify a real browser load from the configured hash URL. The framework's normalization is relied upon, but the live browser behavior was not measured in this read-only investigation.

## 3. Return Status, API Parsing, and Reconciliation

After route construction, StripeReturnScreen only shows the payment status widget when the user is authenticated and store.checkout is available (stripe_return_screen.dart:94-137). It captures the authenticated email as owner and rechecks ownership before and after asynchronous work.

The status widget calls CheckoutRepository.status at stripe_return_screen.dart:198-230. That method:

1. Loads the order ID, attempt ID, and session ID from the owner's sessionStorage-backed state.
2. Returns no status if that local state is absent or the returned session_id differs from the locally stored session.
3. Calls GET /api/orders/{orderId}/payments at checkout_repository.dart:398-418.
4. Parses SettlementDecision and validates the order, currency, attempt ID, session ID, and transaction evidence at lines 420-440.
5. Accepts Single-payment Paid only when the provider payment is verified, the API PaymentStatus is Paid, the decision says another payment cannot be initiated, and success-webhook evidence is processed. If provider verification exists but success webhook processing is still pending, it returns Received rather than Paid (lines 451-460).
6. Marks Paid and consumes the matching cart only after the above checks pass (lines 470-501).

The return screen does not call POST /api/orders/{orderId}/payment-attempts/{attemptId}/reconcile. That endpoint exists separately at PaymentsController.cs:46-50. On return, reconciliation and webhook recovery are expected to have been handled by the backend worker. Flutter performs a read-only history check.

ApiClient.getJson applies a 10-second timeout and converts timeout and network errors into ApiException types at lib/core/network/api_client.dart:36-52. StripeReturnScreen catches status errors and clears loading, then displays checkoutUnavailable (stripe_return_screen.dart:223-230, 237-255). Therefore an ordinary slow or failed API request should stop showing the progress bar after the timeout.

### What would make a paid order show as unverified

The Flutter client can reject a backend-paid response if the payment-history response does not match local attempt/session state, if its settlement object is malformed, or if providerPaymentVerified, PaymentStatus, canInitiatePayment, or successWebhookProcessed do not meet the checks above. Such a rejection enters the error state. A missing local state or mismatched session returns a null result and displays the missing-reference message. Neither condition should leave the normal widget loading indefinitely.

The supplied Order 3375 facts are consistent with a successful response, assuming the GET response uses the same PaymentIntent, Checkout Session, attempt, and transaction relationships and reports the success webhook as processed. The UI did not receive a captured response during this audit, so this remains a response-level assumption.

## 4. Webhook and Flutter Timing

The PaymentHistory endpoint reads the order, attempts, succeeded ledger rows, and processed success webhook rows in a Serializable transaction at Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs:207-258. For each transaction it sets SuccessWebhookProcessed only when a processed event for the same provider and attempt references the transaction's PaymentIntent or the attempt's Checkout Session (lines 221-237).

Webhook settlement updates the attempt, order, financial transaction, and event ProcessingStatus in one SQL transaction at PaymentRepository.cs:398-420 and 583-597. A concurrent history read therefore observes the committed state before or after that settlement transaction, rather than an intermediate committed subset.

If Flutter reads before webhook settlement commits, the API can report a pending state or provider-verified Received state. The widget retries Pending or Received every five seconds, with at most 12 reads, at stripe_return_screen.dart:218-222. After those reads it stops polling and leaves a Refresh button. A webhook that completes after the polling window will not update the screen until the user refreshes. This can explain a screen that does not transition automatically to success, but it does not explain a persistent progress indicator beyond the HTTP timeout.

For the supplied final state, where both success events are already Processed and the backend charge is Paid, the race should resolve on the next successful history read if the response correlation fields match.

## 5. Order 3375 and Split Draft State Sequence

### Facts supplied

- The persisted Order has PaymentMode null, PaymentStatus Paid, Status Confirmed, and total EGP 13,500.
- Its successful attempt has amount 1,350,000 minor units and fingerprint FULL_ORDER_EGP_V1.
- The charge succeeded and both cited webhook events were processed.

The FULL_ORDER_EGP_V1 value belongs to the full-payment attempt request fingerprint. Combined with the order's null PaymentMode, it proves the order used the Single/legacy full-payment path. It does not by itself prove the contents of the previously saved checkout draft.

### Source transition that can overwrite the selected mode

1. The Split choice chip sets _paymentMode to Split in checkout_screen.dart:880-892.
2. When the user continues to review, _continue checks repo.pending(owner) in checkout_screen.dart:187-198.
3. If an unresolved draft exists and the user chooses Resume, CheckoutScreen replaces the current request with previous['request'] at lines 221-224. This discards the newly assembled request and restores payment selection from the old saved request.
4. _restorePaymentSelection sets _paymentMode to Single whenever request['paymentPlan'] is not a Map at checkout_screen.dart:336-340.
5. The saved quote and restored request are placed into _request and _quote at lines 260-320. When submission later occurs, CheckoutRepository uses that request. A missing paymentPlan is sent as absent/null.
6. OrderCheckoutService.ValidatePaymentPlanAsync returns the calculation unchanged when PaymentPlan is null at Shopify-Backend-API/Shopify.Application/Services/OrderCheckoutService.cs:121-126.
7. OrderCheckoutRepository sets Order.PaymentMode to Split or Snpl only when a payment plan exists, otherwise null, at Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs:220-247.
8. CheckoutRepository.submit routes a null server mode to /api/orders/{id}/payment-attempts at lib/data/repositories/checkout_repository.dart:350-363. PaymentService labels the full-order request FULL_ORDER_EGP_V1.

This is the exact code transition that changes the mode during resumption when the stored draft has no paymentPlan. If the actual saved draft contained a Split paymentPlan, this branch would restore Split instead. The contents of the historical draft were not read, so the conditional source cause is confirmed while its occurrence in that particular browser draft is not independently confirmed.

The resume dialog explicitly says it will use the saved items and payment method (checkout_screen.dart:197-218), but it does not compare that saved mode with the user's current selection or ask which selection to keep. That permits the older Single choice to replace the newly selected Split mode.

## 6. Existing Test Evidence and Gaps

- test/stripe_return_test.dart:9-39 covers valid, missing, malformed, invalid-encoding, and duplicate session_id values by passing internal route strings as initialRoute. It does not load the actual full hash URL in a browser.
- test/hosted_checkout_widget_test.dart:38-111 builds mocked checkout and payment-history APIs. Lines 152-176 push an internal named success route and demonstrate a Received state followed by Paid after a manual Refresh. The test uses a fake repository redirect and does not visit Stripe or test actual browser navigation.
- test/checkout_repository_test.dart:259-298 covers owner/session mismatch, delayed webhook evidence, and transition from Received to Paid. It tests the repository with mocked HTTP and status data, not the web return router.
- test/split_checkout_draft_widget_test.dart:35-140 tests explicit resumption of a saved Split draft after an ambiguous network failure. Its saved request already contains a Split paymentPlan. It does not test resuming a stale Single draft after the user currently selects Split.
- No inspected test asserts bounded automatic polling stops after the twelfth read or that a history timeout leaves the loading state.

No tests were executed for this read-only investigation.

## 7. Proven Findings and Unresolved Questions

### Proven from source and supplied evidence

- Backend settlement for Order 3375 is reported complete and correlated.
- The Stripe return page requires a valid session_id and locally persisted owner, order, attempt, and session state.
- The success return reads payment history and does not invoke reconciliation.
- The client requires webhook success evidence before displaying Paid for a Single Payment.
- The normal HTTP client times out GET requests after 10 seconds.
- Webhook settlement and the event's Processed status are saved in one transaction.
- Automatic payment status polling is finite, followed by a manual Refresh action.
- Resuming a saved draft with no paymentPlan resets _paymentMode to Single and replaces current request state.
- A null PaymentMode order is created when the backend receives a checkout request without a validated PaymentPlan.

### Unverified for the reported runtime incident

- The actual Navigator route string received after Stripe returned to the hash URL.
- Whether the return opened in the same browser tab/context that owns the sessionStorage values.
- The stored Order 3375 checkout draft contents.
- The HTTP status and JSON body returned by GET /api/orders/3375/payments when the spinner appeared.
- Whether the Flutter process had completed authentication hydration and retained the same owner.
- Whether the status request reached the 10-second timeout, or the observed loading was the app initialization state.

## 8. Smallest Safe Remediation

1. Add a small return-route normalizer that accepts Flutter's internal route and the configured hash URL shape, extracts the route and session_id exactly once, and rejects duplicate or malformed IDs. Keep session_id as a correlation check only.
2. Add a real web-route test using the same URL shape as the configured success URL, including the hash fragment and session_id. Verify that it constructs the success screen and that the session ID matches the locally saved attempt.
3. Preserve a finite refresh policy, but make the terminal state after automatic retries clear and actionable. Verify that a user can refresh an already processed payment without starting another attempt.
4. For stale draft recovery, compare the stored payment mode to the current selection before replacing the current request. If they differ, require a clear choice to resume the saved payment method or discard the stale draft and continue with the current selection. Do not silently convert Split to Single.
5. Add a widget test with an unresolved saved Single draft, current Split selection, and explicit resume. Assert that the mismatch is surfaced and no full-payment request is sent. Add a complementary test proving a saved Split draft resumes with both legs intact.

The incident's exact browser-time root cause should remain unassigned until a route trace and sanitized payment-history response from the failing return are available. The Split draft overwrite path is a confirmed source defect when the resumed draft lacks paymentPlan and is consistent with the supplied Order 3375 mode and attempt fingerprint.

## 9. Safety Confirmation

This investigation did not modify source code, configuration, User Secrets, database records, or Stripe. It created only this requested investigation report. It made no API call, database connection, Stripe request, payment, refund, webhook, reconciliation operation, or service restart.
