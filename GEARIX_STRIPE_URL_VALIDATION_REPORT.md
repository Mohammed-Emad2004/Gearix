# Gearix Stripe Checkout URL validation

## Verdict

**Confirmed and fixed in Flutter.** The supplied Order 2 Sandbox Session has a matching test Session ID and a hosted path of `/g/pay/{SESSION_ID}`. In `CheckoutRepository.submit`, the original predicate at `lib/data/repositories/checkout_repository.dart:176` evaluated `uri.pathSegments[0] != 'c'`. For `g` this evaluates to true, causing the exception at line 179 before browser navigation. The supplied path alone is sufficient to produce the reported rejection, even with every other check satisfied.

The test reproduced the exception using synthetic data. The Order 2 provider fields were supplied by the user. The original browser response was not replayed. The result does not establish which path Order 1 received.

## Why the URL is legitimate

Stripe identifies the hosted Session's `url` field as the redirect destination. Its documentation illustrates `/c/pay/`. The evidence for `/g/pay/` is the verified Order 2 response, with the correct HTTPS origin, exact Session ID and matching attempt metadata. Stripe's documentation does not promise an exhaustive list of path prefixes. [Stripe Checkout Session object](https://docs.stripe.com/api/checkout/sessions/object)

Under `Shopify-Backend-API/`, `Shopify.Infrastructure/Services/StripePaymentGateway.cs:45–88,113–118` creates a payment Session and maps the SDK's `x.Url` directly. `Shopify.Application/Services/PaymentService.cs:43–46,172–179,190–192` validates provider state, amount, currency and HTTPS host for a new Session, then returns the hosted URL without rewriting the path. Flutter saves the attempt and Session at lines 163–167 before performing its stricter URL checks. This explains how identifiers can be persisted despite failed navigation.

## Correction

Only one production predicate changed in `lib/data/repositories/checkout_repository.dart:176`.

```diff
-          uri.pathSegments[0] != 'c' ||
+          !const {'c', 'g'}.contains(uri.pathSegments[0]) ||
```

The validator still requires the same owner, a parseable HTTPS URI, exact `checkout.stripe.com` host, empty user information, effective port 443, exactly three parsed segments, literal `pay` in the middle and the exact backend Session ID at the end. It returns the original parsed URI including its fragment. The test Session pattern, order and attempt checks, and separate idempotency keys are unchanged.

## Isolated test evidence

`test/checkout_repository_test.dart` now exercises the real repository with mocked HTTP and in-memory storage. The owner-change case switches identity during the mocked attempt request. The paired success fixtures differ only in the first path segment.

| Check | Before | After |
|---|---|---|
| Matching `/g/pay/` with synthetic fragment | Rejected at 179 | Accepted, fragment preserved |
| Matching `/c/pay/` with synthetic fragment | Accepted | Accepted, fragment preserved |
| Matching `/g/pay/` with explicit port 443 | Rejected at 179 | Accepted |
| Different Session, lookalike host, HTTP on port 443, unknown prefix, wrong middle segment, extra segment, port 8443, user information, owner change | All rejected | All rejected |

Before the fix, 10 passed and 2 failed with `Checkout response could not be verified.` at `CheckoutRepository.submit:179:9`. With only the predicate changed, 12 passed and 0 failed. The combined suite passed 24 tests including those 12. Formatting checked both Dart files with zero changes.

Targeted Dart analysis returned **No issues found**. Reproduce from the Gearix root in PowerShell:

```powershell
dart analyze lib/data/repositories/checkout_repository.dart test/checkout_repository_test.dart
flutter test --no-pub --reporter expanded test/checkout_repository_test.dart --plain-name "Stripe handoff"
flutter test --no-pub --reporter expanded test/checkout_repository_test.dart test/hosted_checkout_widget_test.dart test/stripe_return_test.dart
```

No Stripe or Gearix API requests, SQL operations, browser storage changes, service restarts, orders, Sessions or payments occurred. Live browser navigation and settlement remain untested in this investigation.
