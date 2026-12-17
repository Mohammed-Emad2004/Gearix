# Gearix Split Payment Settlement and Return Remediation

**Final status: IMPLEMENTED — PARTIALLY VERIFIED**

The Flutter settlement contract, partial-payment return experience, and authenticated continuation flow are implemented and pass their focused native Flutter tests. The full native Flutter suite and static analysis pass. The Chrome test runner could not complete because its test iframe JavaScript stalled, so browser execution remains unverified.

## Root cause

The backend plan settlement path in `Shopify-Backend-API/Shopify.Application/Services/PaymentSettlementService.cs` legitimately returns `PartiallyPaid`, `Provider`, a verified provider payment, and permission to initiate the next installment. The Flutter `SettlementDecision` parser did not recognize `PartiallyPaid` or `Provider`, and its consistency checks treated provider verification and permission to initiate another payment as mutually exclusive. A valid first-leg settlement therefore became a contract error and the return screen showed its generic unavailable state.

No backend settlement or Stripe implementation change was needed.

## Implemented changes

- `lib/models/settlement_decision.dart` accepts backend-confirmed settlement states and verification-source values. It validates status, payment totals, remaining balance, fulfillment permission, and payment initiation permission together. `PartiallyPaid` requires positive confirmed funds and positive remaining funds, disallows fulfillment, and permits continuation only when the backend says it is allowed. Review, pending, and failed results cannot be treated as successful payment. Unknown verification sources fail closed.
- `lib/data/repositories/checkout_repository.dart` validates the payment-history totals and settlement decision. For `PartiallyPaid`, it requires a matching successful charge, the same active Split plan, a Paid first leg, an Unpaid second leg, and consistent installment amounts. `payPlanInstallment` fetches the authenticated server plan, checks its order, plan mode, active state, currency, totals, installment identity, eligibility, and Split sequence. It does not require the first checkout tab's saved order or plan values. The client sends no amount, leaving amount selection to the server. Idempotency keys are scoped to owner, order, and installment, with ambiguous attempts retaining their key.
- `lib/screens/checkout/stripe_return_screen.dart` shows order number, total, confirmed amount, remaining amount, both installment states, backend verification confirmation, and the blocked fulfillment state. It offers continuation only when the settlement decision and next installment both explicitly permit it. The action uses the existing installment endpoint and never falls back to a full-order payment.
- `test/settlement_decision_test.dart` adds valid partial combinations and contradictory-state rejection coverage.
- `test/checkout_repository_test.dart` verifies partial settlement parsing, amounts and installment identity, continuation without prior tab state, and rejection of a non-payable installment before POST.
- `test/hosted_checkout_widget_test.dart` exercises a mocked two-leg Split lifecycle from first-leg partial settlement through second-leg `Received` to backend-confirmed `Paid`.
- `GEARIX_SPLIT_PAYMENT_FINAL_REMEDIATION_REPORT.md` records this implementation and verification.

The repository and several Flutter files already had unrelated workspace modifications before this task. Those changes were preserved. The paths above identify files this task extended. No backend files were modified for this remediation.

## Settlement contract

Accepted statuses include `Pending` states (`Processing`, `Created`, `RequiresCustomerAction`, `Unknown`, `Unpaid`), `PartiallyPaid`, `Paid`, `RequiresReview`, terminal failure/closure states, and refund states returned by the existing contract. Accepted verification sources are `None`, `Provider`, `ProviderReconciliation`, and `ProviderAndWebhook`. `Provider` is accepted for a verified partial collection. `Paid` requires the full total, zero remaining balance, and no further payment initiation. `PartiallyPaid` requires positive confirmed and remaining amounts, no fulfillment eligibility, and explicit backend permission before another installment can be started. `RequiresReview` always blocks initiation and fulfillment.

## Second installment and backend protections

The client retrieves `GET /api/orders/{orderId}/payment-plan` and posts to `POST /api/orders/{orderId}/installments/{installmentId}/payment-attempts`. Backend source inspection confirmed that plan retrieval is scoped to the authenticated user, order, and active plan in `Shopify-Backend-API/Shopify.Infrastructure/Services/OrderCheckoutRepository.cs`. The attempt registration in `Shopify-Backend-API/Shopify.Infrastructure/Services/PaymentRepository.cs` uses a serializable transaction, locks order, plan, and installment, verifies ownership and active plan status, rejects settled or ineligible installments, requires the first Split leg to be Paid before leg two, and enforces idempotency and active-attempt uniqueness.

These backend guarantees were confirmed by source inspection. No backend test suite was run as no backend code changed. Client tests use mocked HTTP and do not create orders, attempts, sessions, or payments against a service.

## Security verification

- Split-to-full-payment fallback: absent in the partial-return continuation path. The continuation calls only the installment endpoint.
- Duplicate installment payment: the client reuses the idempotency key for an ambiguous response. Backend source enforces active attempt uniqueness and settled-installment rejection.
- Ownership and active-plan checks: enforced by the backend request path and revalidated from the returned plan in Flutter.
- Client-authoritative amount: not used. No amount is sent with the installment request.
- Partially paid fulfillment: remains disabled by the accepted contract and return UI.
- Session IDs: remain routing references only. The return screen requires owner-scoped stored attempt/session context and backend payment history before showing payment state.
- Stripe, payment, database, and reconciliation operations: none were performed.

## Test results

| Command | Result |
|---|---:|
| `flutter test --no-pub test/settlement_decision_test.dart` | 12 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/checkout_repository_test.dart` | 32 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/multi_payment_checkout_test.dart` | 8 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/split_checkout_draft_widget_test.dart` | 4 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/stripe_return_test.dart` | 11 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/hosted_checkout_widget_test.dart` | 2 passed, 0 failed, 0 skipped |
| `flutter test --no-pub test/stripe_return_web_route_test.dart` | 1 passed, 0 failed, 0 skipped |
| `flutter analyze --no-pub` | Passed, no issues found |
| `flutter test --no-pub` | 450 passed, 0 failed, 1 skipped |
| `git diff --check` | Passed |

The one full-suite skip is the web-only API environment test, which is skipped by its platform guard on the native test host. Chrome was available and the following command was attempted:

`flutter test --no-pub --platform=chrome test/stripe_return_web_route_test.dart`

The browser host started, then reported `Iframe JS Execution Stalled` with an unhandled browser-side exception. The command was stopped after the diagnostic. This is a browser-harness execution failure, not a passing Chrome verification. The same route test passed on the native Flutter test platform.

## Remaining limitations

- The actual browser-hosted route test remains unverified because the Flutter Chrome runner stalled inside its test iframe.
- The second-leg API contract and SQL protections were source-inspected, while this task's automated lifecycle test uses mocked HTTP. No live backend, SQL Server, or Stripe Test Mode interaction was attempted.
- No actual Stripe payment was initiated, and no manual checkout flow was started.

## Exact files extended or created

- `lib/models/settlement_decision.dart`
- `lib/data/repositories/checkout_repository.dart`
- `lib/screens/checkout/stripe_return_screen.dart`
- `test/settlement_decision_test.dart`
- `test/checkout_repository_test.dart`
- `test/hosted_checkout_widget_test.dart`
- `GEARIX_SPLIT_PAYMENT_FINAL_REMEDIATION_REPORT.md`

No production backend source, database, migration, User Secrets, Stripe configuration, or running service was modified.
