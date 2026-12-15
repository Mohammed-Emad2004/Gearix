# Gearix — Phase 4 Refund Foundation
## Step 1 — Pre-Implementation Audit and Safety Assessment

**Assessment date:** 2026-12-15  
**Scope:** PAY-06 read-only source, model, migration, SDK and test assessment.  
**Phase boundary:** Phase 3 remains **COMPLETE — VERIFIED — CLOSED**. Phase 2 remains **CLOSED — LOCKED — OUT OF SCOPE**. This report does not reopen either phase and does not claim PAY-06 is implemented or verified.

## 1. Executive summary

The repository contains refund-related vocabulary and a shadow-only refund calculation, but it has **no executable refund workflow**. There is no refund API, dedicated refund authorization policy, durable refund request/reservation, provider refund gateway operation, refund webhook processing, or SQL concurrency guard for refund capacity.

The current `PaymentTransaction.ProviderTransactionReference` is used as a **PaymentIntent reference** for successful charges. It must not be treated as a Stripe Charge ID. The nullable self-reference `RelatedTransactionId` is only a foreign key to another transaction; it does not constrain the target to a successful Charge from the same order, attempt, provider, or currency.

The project includes `OrderPaymentBalanceCalculator`, which can classify linked successful Refund entries in an immutable in-memory snapshot. However, the calculator is integrated in **Shadow Mode**, does not provide authoritative refund eligibility, and the persisted transaction status constraint cannot represent pending or unknown refunds. `PaymentSettlementService` deliberately sends existing Refund/reversal evidence to review. The ordinary Payment History calculation is a separate legacy projection. Consequently, the current implementation does not provide the plan's required authoritative per-charge refundable balance.

**PAY-14 is a hard dependency blocker for enabling PAY-06 execution.** The project-owner-approved Phase 3 scope explicitly left PAY-14 out of scope; it is not implemented authoritatively and must not be silently activated here. Until an appropriately authorized authoritative per-charge balance and reservation model exists, refund execution must remain disabled. The existing inbox's event whitelist also does not include Stripe refund events. Any refund-event integration must use existing mechanisms and must not alter the locked Phase 2 worker/lease/retry implementation.

This report is based on source, EF model, migrations, package metadata/XML docs and existing tests. No database was queried, no Stripe API was called, no service was contacted, and no source, test, migration, configuration, or database record was modified. Only this audit report was created.

## 2. Workspace and evidence scope

- Git branch: `main`.
- HEAD: `01f33ad9d231e2e7112b3354686a144669b95e03`.
- Initial `git status --short --untracked-files=normal`: clean.
- The requested report path did not exist before this task.
- Inspected the current checkout, not historical line-number assumptions. Source line references below refer to the files inspected in this workspace.
- No runtime database schema or Stripe account state was inspected. EF model/migration evidence is not proof of a currently deployed database's physical schema.

## 3. Current refund implementation inventory

| Area | Current evidence | Assessment |
|---|---|---|
| Domain transaction | `Shopify.Domain/Entities/PaymentTransaction.cs:3-23` has `Type`, `Status`, amount/currency, `RelatedTransactionId`, and timestamps. `PaymentAttempt.cs:44-54` defines `Charge`/`Refund` and only `Succeeded`/`Failed` transaction statuses. `Order.cs:57-65` includes `PartiallyRefunded` and `Refunded` order statuses. | Data vocabulary exists; no refund-request lifecycle. |
| Original-charge reference | `PaymentSettlementService.cs:31-38` requires a successful Charge's `ProviderTransactionReference` to equal the attempt's `ProviderPaymentIntentReference`. `StripePaymentGateway.GetPaymentIntentAsync` maps Stripe `PaymentIntent.Id` to that reference (`StripePaymentGateway.cs:136-147`). | Existing persisted charge reference is a PaymentIntent ID, not proof of a Stripe Charge ID. |
| Transaction relationship | EF mapping in `Shopify.Infrastructure/Persistence/AppDbContext.cs:117-138` defines a nullable self-FK and a `RelatedTransactionId` index (`:129-137`). It does not constrain the related row to `Type=Charge`, same order/attempt/provider/currency, or successful status. The secure-payment migration creates this FK/index (`20261204222301_AddSecurePaymentFoundation.cs:60-100, 186-188`). | Relationship existence is enforced; financial relationship semantics are application responsibilities and currently absent for an executed refund workflow. `PaymentTransaction` has no RowVersion. |
| Persisted constraints | `AppDbContext.cs:119-138` and the migration enforce amount `1..99,999,999`, uppercase three-letter currency shape, `Type IN ('Charge','Refund')`, and `Status IN ('Succeeded','Failed')`; provider/reference is unique (`:129`). | Amount and enum checks exist, but no pending/unknown status, refund-capacity reservation, actor/reason/idempotency record, or cross-row same-currency/original-charge rule exists. |
| Payment API/service | `IPaymentService` in `Shopify.Application/Services/PaymentContracts.cs:41-50` exposes create full-payment attempt, read/reconcile, history, and webhook methods only. `PaymentsController.cs:10-43` has payment-attempt/history/reconcile routes only. | No refund request or refund retrieval endpoint. |
| Gateway/provider | `IPaymentGateway` in `PaymentContracts.cs:52-61` has Checkout Session and PaymentIntent operations only. `StripePaymentGateway.cs:61-161` implements those operations; no refund creation/retrieval/list operation is called. | Provider refund workflow absent. |
| Webhook handling | `PaymentService.ProcessWebhookAsync` accepts only Checkout Session completed/expired and PaymentIntent succeeded/payment_failed/processing (`PaymentService.cs:89-90`). Other event types do not enter the inbox financial processing path. | `refund.created`, `refund.updated`, `refund.failed` are unsupported today. Integration must be scoped to PAY-06 and preserve the existing Phase 2 worker. |
| Authorization | `Program.cs:112-115` registers only `CatalogAdmin`; `Shopify.Api/Auth/CatalogAdminAuthorization.cs:8-27` authorizes the `Admin` role for catalog administration. No financial refund permission/policy was found. | Catalog administration is not appropriate refund authority. No refund-specific actor attribution exists. |
| Balance authority | `PaymentRepository.GetHistoryAsync` independently sums succeeded transaction amounts and clamps `RemainingMinor` with `Math.Max(0, total-paid)` (`PaymentRepository.cs:122-146`). `PaymentBalanceShadow` invokes the Phase 1B calculator diagnostically. `PaymentSettlementService.cs:15,24-25` is explicitly full-payment-only and routes Refund/reversal evidence to review. | No single authoritative per-charge refundable balance. PAY-14 is not satisfied for refund execution. |
| Existing refund tests | `OrderPaymentBalanceCalculatorTests.cs:97-123` tests linked successful refund arithmetic, excess refund quarantine, and required original link. `PaymentStateMachineTests.cs:21-24` and `SqlServerPaymentLifecycleTests.cs:848-855` verify a prior Refunded status is not overwritten by ordinary collection replay. | Unit projection/replay protections only; no request, authorization, provider, event, idempotency, failure recovery, or concurrent refund lifecycle tests. |

## 4. Confirmed missing capabilities

1. **Authorization/accountability:** no dedicated financial permission, no refund API, no persisted requester identity, no mandatory reason, no refund idempotency key/fingerprint, and no append-only transition/audit record.
2. **Per-charge proof:** existing charge transaction uses a PaymentIntent reference. No persisted Stripe Charge ID exists as a separately typed reference. A PaymentIntent reference alone must not be relabeled as a Charge ID.
3. **Provider validation:** no refund gateway methods or response validator; no verified original captured Charge-to-PaymentIntent association, account context, refund status, amount, currency, or provider environment path.
4. **Capacity reservation:** no durable reservation for Pending/Unknown refunds. The transaction table only supports Succeeded/Failed, so it cannot itself represent in-flight refund exposure.
5. **Concurrency:** no lock/recalculation path for refund capacity and no SQL test proving concurrent requests cannot over-refund.
6. **Refund webhooks:** Stripe refund events are excluded by the current payment event allowlist and have no correlation/finalization logic.
7. **Financial projection:** current shadow calculation only counts eligible successful refunds. It does not create an authoritative refund command decision or durable pending/unknown allocation. Existing history is a separate calculation.
8. **Review/reconciliation:** no refund-specific NeedsReview state, provider retrieval/recovery path, or rule for preserving reservations when the provider result is ambiguous.
9. **Account identity:** code rejects event `Account`/context values and current gateway uses its configured direct Stripe client, but no actual Stripe account identity or runtime account configuration was independently verified. Do not claim account ownership verification based on source alone.

## 5. Proposed domain and database architecture (design only)

### 5.1 Preserve immutable transaction evidence

- Preserve existing `PaymentTransaction` rows and the legacy meaning of `ProviderTransactionReference`; do not rewrite historical PaymentIntent references as Charge references.
- A successful refund should create one `PaymentTransaction` row with `Type=Refund`, provider Refund ID as its provider transaction reference, and `RelatedTransactionId` pointing to the specific original successful Charge transaction. It must retain the same order, attempt, provider, and currency as that Charge.
- Do not create a successful ledger Refund when a request is merely accepted, when a refund API returns HTTP success, or while the provider status is pending/unknown. A ledger Refund is written only after independently verified successful provider evidence.
- Resolve the original PaymentIntent to its actual captured Charge through verified provider retrieval. Validate that the Charge belongs to that PaymentIntent, is paid/captured, has the expected amount and currency, is in the expected Test environment, and belongs to the configured direct account context. Persist the verified Charge ID in the refund request's immutable provider-evidence snapshot (or a separately approved typed charge-reference field). Do not infer it from the existing transaction reference.

The installed package is `Stripe.net` **53.2.0** (`Shopify.Infrastructure/Shopify.Infrastructure.csproj:26`). Its local SDK XML documents `Stripe.RefundService.CreateAsync`, `GetAsync`, and `ListAsync`; `RefundCreateOptions` supports `Charge`, `PaymentIntent`, `Amount`, and `Metadata`; `Refund` exposes ID, ChargeId, PaymentIntentId, amount, currency, and status. This verifies SDK surface availability only, not provider behavior or account configuration.

### 5.2 Durable request and append-only audit

The remediation plan's M3 `PaymentRefundRequests` direction is appropriate as a **future migration proposal**, not something to apply in this audit. A minimal request record should persist:

- Refund request ID; original transaction ID; order/attempt/provider; amount minor and currency.
- Request status and safe diagnostic category.
- Requesting administrator ID; non-empty normalized reason; request and update timestamps.
- Client idempotency key hash and canonical request fingerprint.
- Immutable provider idempotency key and provider Refund reference when known.
- Verified original provider PaymentIntent and Charge references/evidence needed for recovery.
- Result transaction ID when final success is committed.
- RowVersion for request-state concurrency.

Use a separate append-only refund transition/audit table (or an equivalently immutable event record) for every state change: transition ID, request ID, prior/new status, actor or system source, timestamp, safe reason/category, and correlation ID. Do not store secrets, client secrets, full webhook bodies, or unnecessary customer data.

Required constraints/indexes should include unique `(Requester, ClientKeyHash)` or the plan's owner/idempotency scope, unique ProviderIdempotencyKey, filtered unique provider refund reference, FK to the original transaction, and a unique result-transaction association. Enforce positive/range-valid amount, valid currency shape/status, and `ResultTransactionId` uniqueness. A simple self-FK on `PaymentTransactions.RelatedTransactionId` is insufficient to enforce same-order/attempt/provider/currency semantics; validate under transaction and add a composite constraint only if SQL Server's model can enforce it without disrupting existing key shape.

The M3 design should start empty; no historical refund requests can be backfilled. Before enabling writes, confirm migration/model/snapshot compatibility and deployed schema in an isolated database. No migration is justified or created in this read-only task.

## 6. Authorization model

- Introduce a dedicated policy such as `FinancialRefund`; it must not be satisfied by `CatalogAdmin` or the generic `Admin` role alone.
- Bind the policy to an explicit financial permission/role grant, provisioned through the existing Identity authorization mechanism with a separately reviewed assignment path. No permission is granted by this report.
- Authorize every request and read against the requested order/original charge and record the authenticated administrator's stable user ID as `RequestedBy`.
- Require a non-empty reason, length limits, normalization, and a controlled safe reason category if the business needs reporting. Preserve the submitted reason as audit data subject to retention/access policy.
- Authenticate and authorize before revealing whether a charge or refund request exists. Never return provider secrets or full sensitive provider payloads.
- Decide before implementation whether high-value refunds require a second approver. This report does not impose a threshold because none is established in current policy.

## 7. Refund state machine and evidence rules

Suggested request states (not existing code):

`Requested → Reserved → Dispatching → Pending | Unknown → Succeeded | Failed | Canceled | NeedsReview`

- `Requested/Reserved/Dispatching/Pending/Unknown/NeedsReview` continue reserving the requested amount against the original Charge. `NeedsReview` must remain reserved until an authorized, evidence-backed resolution.
- `Succeeded` is final only after retrieving/verifying the Stripe Refund object or consuming a valid correlated signed refund event and confirming provider identity, refund ID, Charge ID, PaymentIntent ID, amount, currency, status, environment and direct-account context. Then atomically insert the successful Refund transaction and mark the request succeeded.
- `Failed` or `Canceled` releases the reservation only after definitive provider retrieval or a valid, fully correlated provider event proves that terminal outcome. Timeout, missing event, HTTP response, local cancellation request, retry count, or absent reference is not proof.
- Conflicting references, amounts/currency, account context, duplicate provider IDs with different ownership, negative refundable capacity, or ledger/request disagreement goes to `NeedsReview`; no successful financial transaction is written.
- Preserve existing `Refunded`/`PartiallyRefunded` order state against ordinary payment observations. Compute order state from authoritative ledger evidence; never let a stale payment success silently undo a refund.
- Refund processing must not restore inventory automatically. Fulfillment/inventory consequences require an explicit commerce policy and must not be coupled implicitly to a provider refund event.

## 8. Refund balance and over-refund safety

For each verified captured original Charge, calculate with checked integer minor units:

`AvailableRefundMinor = OriginalCapturedMinor - SuccessfulRefundsMinor - ReservedPendingRefundsMinor - UnknownRefundsMinor`

Before accepting a new request require: the original Charge is eligible and uniquely bound to this order/attempt/provider/currency; verified captured amount is positive and matches local financial evidence; all local refund transactions and nonterminal requests are correctly linked; provider-retrieved external refunds are included or an explicit policy proves all refunds are exclusively Gearix-managed; the resulting capacity is nonnegative; and requested amount is positive and no greater than the available amount. Any unknown allocation, provider lookup failure, stale evidence or discrepancy fails closed.

An HTTP 200/2xx from create is an acknowledgement, not settlement proof. A pending or ambiguous result reserves capacity. External Stripe Dashboard refunds must be discovered/reconciled before granting more capacity; if the system cannot enumerate and correlate them safely, refund initiation remains unavailable.

## 9. Concurrency and SQL transaction strategy

1. Retrieve/verify candidate provider evidence outside SQL locks; never hold SQL locks during network I/O.
2. Begin a short SQL Server `Serializable` transaction. Acquire locks consistently in this order: Order row, original PaymentTransaction (Charge) row, then the relevant refund-request range/rows using the appropriate unique/indexed predicates and `UPDLOCK, HOLDLOCK`.
3. Reload and revalidate order, attempt and original charge under the locks. Recompute successful + pending + unknown reservations for that Charge from authoritative records. Check idempotency fingerprint and reject key reuse with changed requester/order/charge/amount/currency/reason semantics.
4. Insert/commit the durable request reservation and audit transition before contacting Stripe. This serializes competing Gearix requests and prevents two requests from both consuming the same available balance.
5. Call Stripe outside the SQL transaction using the immutable provider idempotency key, exact persisted request parameters and verified charge/payment references.
6. Persist only the observed provider result with compare-and-set/RowVersion checks. Later retrieval or signed webhook finalization must again lock the same order and original Charge, verify the request is still in a finalizable state, and atomically write the transition plus successful ledger entry. A stale worker cannot finalize a replaced request state.
7. Unique constraints on provider refund identity and successful result transaction provide a final duplicate barrier. Any partial SQL failure rolls back request/ledger/order updates together.

This design prevents over-allocation among Gearix requests. It does not, by itself, serialize an external Dashboard refund. Provider-side listing/retrieval and fail-closed reconciliation are required to detect external refunds; Stripe remains the final arbiter of provider capacity.

## 10. Stripe integration design

- Use the verified direct-account Stripe client and reject connected-account/context evidence unless a separately reviewed future design explicitly supports it. Runtime account identity remains unverified; deployment must establish which account the configured Test key represents without printing secrets.
- For an original Charge, retrieve the PaymentIntent and resolve/verify its associated Charge (for this full-payment card flow, inspect the actual latest/associated charge and prove the relationship). Validate captured amount, amount received, currency, PaymentIntent, Charge, order/attempt metadata when available, `livemode=false`, and account context. Do not assume a PI reference is a Charge ID.
- Prefer the explicit Charge ID as the immutable allocation target and provider refund reference context, while maintaining the PaymentIntent relationship. Stripe's SDK accepts Charge or PaymentIntent on `RefundCreateOptions`; exact API parameter choice must be tested with fake HTTP/provider fixtures before any separately authorized Test Mode operation.
- Create with exact amount/currency and metadata containing an opaque internal refund request ID, and use a stable persisted idempotency key. Bind the key to an immutable fingerprint. A changed request must never reuse that key.
- On uncertain creation response, do not release the reservation or make an unrelated new refund request. Recover via the stored Refund ID, provider list/retrieval by the verified original Charge/Intent plus metadata, and the same immutable idempotency parameters only under a specifically reviewed provider recovery rule. Ambiguity remains reserved/NeedsReview.
- Retrieve refund by ID before declaring success. Validate `Refund.Id`, `ChargeId`, `PaymentIntentId`, amount, currency, status and mode against the reserved request and original Charge.
- Extend only the existing supported-event path as separately authorized PAY-06 work for `refund.created`, `refund.updated`, and `refund.failed`; preserve signature verification, durable inbox/idempotency, existing worker behavior, and unsupported-event safety. Event receipt alone never settles a refund. Duplicate/out-of-order events must converge by retrieving current provider Refund state and applying idempotently.
- Do not act on `charge.refunded` as an independent second refund amount when the corresponding Refund objects/events already account for the amounts; avoid double counting.

Stripe's current documentation lists `refund.created`, `refund.updated`, and `refund.failed` event types ([Stripe event types](https://docs.stripe.com/api/events/types)); Refund creation can identify a Charge or PaymentIntent ([Create a refund](https://docs.stripe.com/api/refunds/create)); and a Refund object exposes its status and references ([Refund object](https://docs.stripe.com/api/refunds/object)). This supports the proposed evidence model only; no Stripe request was performed. The installed SDK's local XML surface was inspected independently of these docs.

## 11. PAY-14 dependency assessment

**Finding: PAY-14 is not currently a sufficient authoritative prerequisite for PAY-06.**

- `OrderPaymentBalanceCalculator` supports calculation of linked successful refund entries and excess-refund quarantine (`OrderPaymentBalanceCalculator.cs:141-155`), but it is invoked through Shadow Mode and does not authorize writes.
- The persisted `PaymentTransactions` status check supports only `Succeeded`/`Failed`; pending and unknown refund exposure needs a durable request/allocation record.
- `PaymentSettlementService` is explicitly full-payment-only and routes any Refund/reversed order to `RequiresReview` (`PaymentSettlementService.cs:15,24-25`).
- `PaymentRepository.GetHistoryAsync` uses a separate legacy order-level sum and clamps negative remaining (`PaymentRepository.cs:142-146`). It is not a per-charge available-refund decision.

Therefore, PAY-14 remains out of scope and must not be silently activated. The smallest safe prerequisite is a separately approved step to define and verify an authoritative immutable financial snapshot/refund-capacity projection **for per-charge decisions**, including pending/unknown allocations and existing external refunds, while preserving the owner's PAY-14 scope decision until explicit authorization. Until then, no refund API, provider call, or refund financial transition may be enabled.

## 12. Test plan for a later authorized implementation

No tests were run in this audit. The following are future test requirements, not results.

### Unit tests (mocks/fakes)

- `RefundCapacity_ReservesSuccessfulPendingAndUnknownAmounts`: original 100, successful 30, pending 20, unknown 0; available 50, allow 50, reject 51.
- `RefundCapacity_UnknownEvidenceOrNegativeBalanceFailsClosed`: unknown provider response, negative balance, malformed/missing capture evidence, over-refund, or conflicting references prevents dispatch.
- `RefundRequiresEligibleOriginalCapturedCharge`: reject Failed/uncaptured charge, PI-only misrepresented as Charge, wrong attempt/order/provider/currency, live evidence, wrong account context.
- `RefundStateMachine_OnlyVerifiedTerminalEvidenceReleasesReservation`: pending/unknown/review hold capacity; only verified failed/canceled release; success writes once.
- `RefundIdempotency_SameKeySameFingerprintReusesRequest`: same key/same fingerprint returns same request; changed amount/charge/currency/reason under same key conflicts.
- `RefundProviderResult_RequiresExactIdChargeIntentAmountCurrencyModeAndAccount`: fake gateway mismatch matrix; HTTP success alone never creates Succeeded ledger row.
- `RefundTransitionHistory_IsAppendOnlyAndRedacted`: each state transition records actor/system source and safe category without secrets/personal data.

### SQL Server integration tests (isolated disposable DB only)

- `SqlServerRefundRequest_BindsRequestToCapturedChargeAndWritesOnlyOnVerifiedSuccess`.
- `SqlServerRefundCapacity_ConcurrentRequestsCannotExceedCapturedCharge`: two independent contexts/connections request 70 against captured 100; one reservation succeeds and the competing request is rejected/recomputed; total successful + reserved never exceeds 100.
- `SqlServerRefundLockOrder_IsOrderThenOriginalCharge`: inspect SQL/lock behavior and test competing checkout/payment/review paths for deadlocks.
- `SqlServerRefundUnknownResult_RetainsCapacityAcrossWorkerRestart`.
- `SqlServerRefundFailure_RollsBackTransitionAndLedgerAtomically`.
- `SqlServerRefundDuplicateProviderEvent_CreatesOneRefundTransaction` and distinct event IDs for one Refund converge to one transaction.
- `SqlServerRefundRejectsCrossOrderOrCurrencyRelatedTransaction`.
- `SqlServerRefundRequest_SameIdempotencyKeyCannotChangeFingerprint`.
- Compare before/after row counts and fingerprints; cleanup only unique test-owned records in `finally`. Do not use the production DB or a shared DB without positive isolation verification.

### Security/contract tests

- Anonymous, customer, CatalogAdmin-only, and non-financial Admin are denied; only the separately granted refund permission can submit/read authorized requests.
- Actor ID and non-empty reason persist; client cannot impersonate requester.
- Owner/order/charge isolation; no cross-order refund or transaction enumeration.
- Signed event raw-body verification, bad signature rejection, duplicate receipt idempotency, unsupported event safety, and no settlement from event receipt alone.
- API response exposes only safe refund status/amount/currency and opaque IDs; no secret, Checkout URL, card data, or raw provider payload.
- Verify refunds never automatically adjust inventory or invoke a new payment.

## 13. Exact implementation sequence (after separate authorization)

1. Resolve the PAY-14 dependency gate without changing its out-of-scope status absent explicit approval; define the authoritative per-charge refundable amount and unknown-state contract first.
2. Approve the financial permission/role and administrator reason/audit policy.
3. Agree on the verified original Charge resolution and direct Stripe account identity contract; preserve existing PaymentIntent-reference history.
4. Design and review the M3 refund-request/reservation/audit schema and indexes. Do not apply a migration before approval and isolated-schema validation.
5. Implement domain request/state transitions and idempotency; do not yet call Stripe until capacity and authorization tests pass.
6. Implement repository reservation under order/charge locks with SQL Server concurrency/rollback tests.
7. Implement fake-testable Stripe refund create/retrieve/list adapters with strict reference, account, amount, currency and mode validation.
8. Integrate only refund events through existing signed inbox path; do not alter the locked Phase 2 worker/lease/retry design.
9. Implement atomic finalization and payment-history projection from verified refund ledger evidence.
10. Run focused unit, isolated SQL concurrency, webhook/security and regression tests; record actual results. Only a separately approved later task may enable any Test Mode refund operation. Live remains prohibited.

## 14. Blockers and decisions requiring owner review

1. **PAY-14 blocker:** authoritative refund capacity is absent, and PAY-14 is explicitly out of scope. Refund execution cannot be enabled until the owner separately resolves this dependency.
2. **Refund event integration:** current allowlist excludes refund events. Any minimal PAY-06 extension must preserve—not reopen or modify—the Phase 2 worker implementation. Confirm the scope boundary before implementation if event handling would require touching locked worker code.
3. **Original Charge identity:** approve a provider evidence contract that resolves a PaymentIntent to the captured Charge and persists the verified Charge ID without reinterpreting historical `ProviderTransactionReference` values.
4. **Schema:** the existing schema has no durable refund request/reservation/audit lifecycle and cannot express pending/unknown transaction statuses. The M3 request/audit tables are a likely additive migration; determine exact columns/FKs/indexes after PAY-14 and authorization decisions. No migration was created or applied.
5. **Provider account context:** current code rejects contextual/connected-account webhook evidence, but the configured Stripe account identity is not independently verified. Establish expected direct account identity and Test Mode key/account pairing using a safe, secret-redacted process before any future provider operation.
6. **External refunds:** decide how to discover/administer refunds initiated outside Gearix. If complete provider refund enumeration is unavailable or fails, capacity must remain unavailable rather than assume the local ledger is complete.
7. **Business effects:** define how a successful refund affects fulfillment/cancellation/customer notification. Inventory restoration must remain a separate explicit policy and must not happen automatically as a side effect of the refund.
8. **Approval policy:** decide whether high-value refunds need second-person approval and establish reason taxonomy/retention limits. The current source defines neither.

## 15. Final assessment

- **PAY-06 current implementation:** **NOT IMPLEMENTED**; only transaction vocabulary and shadow calculation exist.
- **Refund execution readiness:** **BLOCKED** by absent authoritative PAY-14 per-charge capacity, absent durable pending/unknown reservations, missing dedicated authorization/audit, missing Charge-ID evidence, and unsupported refund events.
- **Schema compatibility:** EF model/migrations confirm current constraints described above; the actual deployed database schema was **NOT VERIFIED** because this audit did not connect to any database.
- **Stripe SDK:** local package evidence confirms Stripe.net 53.2.0 and refund API types/methods; no provider/API behavior or account identity was tested.
- **Tests:** no tests run; the existing refund calculator tests are not refund workflow/concurrency proof.
- **Changes:** only `docs/PHASE_4_REFUND_FOUNDATION_PRE_IMPLEMENTATION_AUDIT.md` was created. No source, tests, migration, configuration, database, Stripe, or running service was changed or contacted.
- **Decision:** stop at the pre-implementation audit. Review and resolve the blockers/decisions above before separately authorizing PAY-06 implementation. Phase 2 and Phase 3 remain closed under their existing project-owner decisions.
