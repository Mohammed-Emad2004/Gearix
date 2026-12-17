# Split Draft Integrity and Stripe Return Remediation Report

**Date:** 2026-12-17

**Scope:** Flutter checkout draft conflict handling, Stripe return URL routing, and return-status behavior.

## Result

The stale-draft mode replacement and hash-route parsing gaps have been corrected. The owner-scoped attempt/session validation remains in place. Return status remains read-only and cannot create payment attempts or fall back to full payment.

## Changes

### Draft integrity

- Checkout compares the currently selected mode with the mode stored in a pending draft before resuming it.
- A mismatch now requires a deliberate choice. Resuming restores the saved mode and saved payment details. Keeping the current choice leaves it unchanged and prevents checkout submission until the unresolved draft is handled.
- An explicit “discard unsent and continue” option appears only for a draft whose persisted state proves the order request was prepared but never dispatched.
- The repository records `orderRequestState` as `prepared`, then persists `sent` immediately before the order POST. Legacy and ambiguous states are treated as unsafe to discard. Discarding a prepared draft marks its idempotency state finished before deleting the draft, so a new attempt receives fresh keys only when no request could have reached the server.
- Split resumption retains both legs, declared banks, products, and amounts.

### Browser return routing and status

- `AppRoutes.normalizeBrowserRoute` accepts internal routes, root hash routes such as `/#/checkout/success?session_id=...`, and full HTTP(S) URLs containing those hash routes. External URLs with unsupported schemes or user information are not normalized into application paths.
- The success screen parses the normalized route, requires the exact success path and exactly one syntactically valid `cs_test_` session ID, and continues to treat it only as a correlation value. Backend owner, attempt, session, and verified-settlement checks are unchanged.
- Return-status reads now leave the loading state on every path, including account-scope changes and timeouts. Automatic polling remains capped at 12 status reads, five seconds apart. Pending, Received, review, unsuccessful, closed, missing-reference, and failed states have a manual refresh action. The return screen does not start payment attempts or call reconciliation.
- The hosted-checkout regression now verifies the automatic Received-to-Paid transition after backend webhook evidence becomes available.

## Files changed for this task

- `lib/app.dart`
- `lib/data/repositories/checkout_repository.dart`
- `lib/navigation/app_routes.dart`
- `lib/screens/checkout/checkout_screen.dart`
- `lib/screens/checkout/stripe_return_screen.dart`
- `test/hosted_checkout_widget_test.dart`
- `test/split_checkout_draft_widget_test.dart`
- `test/stripe_return_test.dart`
- `test/stripe_return_web_route_test.dart` — new
- `GEARIX_SPLIT_DRAFT_AND_RETURN_REMEDIATION_REPORT.md` — new

The working tree already contained unrelated modifications and untracked files before this task. They were preserved and not included in this task's changes. No backend or Stripe gateway file was changed.

## Verification

| Command | Result |
|---|---|
| `flutter test --no-pub test/checkout_repository_test.dart` | PASS — 28 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/multi_payment_checkout_test.dart` | PASS — 8 passed, 0 failed, 0 skipped. Includes missing, null, and false `canPay` fail-closed cases and no full-payment fallback for malformed Split plans. |
| `flutter test --no-pub test/split_checkout_draft_widget_test.dart` | PASS — 4 passed, 0 failed, 0 skipped. Covers current Split/saved Single, current Single/saved Split, preservation of both Split legs on resume, and discarding a proven-unsent draft while retaining Split selection. |
| `flutter test --no-pub test/stripe_return_test.dart` | PASS — 11 passed, 0 failed, 0 skipped. Covers valid, missing, malformed, duplicate, full hash success/cancel URLs, and timeout leaving loading with a refresh action. |
| `flutter test --no-pub test/hosted_checkout_widget_test.dart` | PASS — 1 passed, 0 failed, 0 skipped. Received transitioned to Paid on the scheduled status refresh after mocked verified backend evidence. |
| `flutter test --no-pub test/stripe_return_web_route_test.dart` | PASS — 1 passed, 0 failed, 0 skipped. Hash URL normalization checks passed on the standard test runner. |
| `flutter test --no-pub --platform=chrome test/stripe_return_web_route_test.dart` | NOT VERIFIED. Chrome launched, but Flutter's browser test iframe stalled before reporting or executing a test body (`Iframe JS Execution Stalled`). The run was stopped. |
| `flutter analyze --no-pub` | PASS — no issues found. |
| `git diff --check` | PASS. Git emitted existing LF-to-CRLF advisory warnings for unrelated working-tree files. |

Completed native test commands total 53 passed, 0 failed, and 0 skipped. The Chrome invocation produced no test count and is not included in that total.

## Remaining limitation

Actual browser execution of the Flutter Web test is not verified because the local Flutter Chrome test harness stalled before running the test body. The route normalizer passed its dedicated test on the standard runner, and full hash success/cancel routing passed the Flutter widget tests. Re-run the Chrome route test after the browser-test harness is operational before treating browser runtime navigation as verified.

## Safety

No order or payment attempt was created. Tests used mocked HTTP only. No Stripe API call, payment, refund, webhook, reconciliation, database operation, migration, configuration or User Secrets change, or service restart occurred. Existing owner-scoped session and payment-attempt validation remains required before a return can display verified payment success.
