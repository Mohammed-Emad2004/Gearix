# Gearix Live API and Reservation Worker Safety Report

## Summary

**Operator intervention is required. Do not proceed with shared-database SNPL E2E testing while this API remains connected.** PID 29056 is a running Gearix API process. SQL Server reports two sessions owned by its host process ID, both connected to `GearixCheckoutIntegrationTest`. `OrderReservationExpirationService` is registered unconditionally and immediately enters its loop on startup. No existing configuration option selectively disables that worker while keeping the API endpoints available.

This investigation was read-only. The process was not started, stopped, restarted, or debugged. No SQL write, payment, webhook retry, refund, or email operation was performed.

## Process and listener

- PID: `29056`
- Process: `Shopify.Api.exe`
- Executable: `C:\Users\yamim\Gearix\Shopify-Backend-API\Shopify.Api\bin\Debug\net9.0\Shopify.Api.exe`
- Started: `2026-12-17 19:57:21` local system time
- Parent PID: `6836`, `dotnet.exe`
- Listener: `127.0.0.1:5221`
- Command line: executable path only. No arguments were present and no credentials were exposed.
- Process was responsive at inspection time.

## Effective database target

Read-only SQL Server DMV query showed two user sessions with `host_process_id = 29056`. Both had database name `GearixCheckoutIntegrationTest`, login `AmirMohamed\yamim`, host `AMIRMOHAMED`, and SqlClient program name. This directly associates the running API process with the shared test database.

The API project's User Secrets connection string key was absent during this inspection, so the exact configuration source for the process connection could not be identified. The SQL sessions provide direct evidence of the database currently used by this process. No connection-string credential was retrieved or printed.

## Worker startup and execution evidence

`Program.cs` registers `OrderReservationExpirationService` using `AddHostedService` without a configuration guard. Its `ExecuteAsync` starts a reservation-expiration cycle immediately, then waits on a 30-second periodic timer. The service resolves `IOrderCheckoutRepository` and calls `ExpireDueOrdersAsync` on every cycle. It can expire eligible pending reservations and restore product stock within repository transactions.

The process start time and worker registration establish that the worker is expected to start with the host. SQL Server shows the API process has connected to the shared database. No structured application log file or matching Windows Application event record was found in the inspected locations. Therefore, the exact number and outcomes of expiration cycles cannot be established from retained evidence. The source behavior makes at least one immediate cycle expected, but no per-cycle execution claim is made without logs.

Other registered workers include payment reconciliation, webhook retry, refund reconciliation, and payment notification delivery. Payment/webhook workers are gated by payment options. Refund reconciliation exits when refund schema readiness is false. Notification delivery is conditionally registered from MultiPayment, SNPL, notification, payment, and schema flags. These do not disable reservation expiration.

## Protected records: current state and comparison

The current read-only state matched the previously documented values available in the workspace reports:

| Order | Current state | Plan and reservation |
|---|---|---|
| 4375 | Expired, PartiallyPaid | Split plan `Defaulted`; reservation timestamp `2026-12-17 09:23:47.6354020` |
| 4376 | Confirmed, Paid | Split plan `Completed`; reservation timestamp `2026-12-17 11:19:46.9590415` |
| 4377 | PendingPayment, PartiallyPaid | SNPL plan `Active`; reservation timestamp `2026-12-17 12:18:30.1191887` |

Associated plan IDs, installment IDs and states, attempt IDs and states, and transaction IDs/amounts/references matched the previous database inspection recorded in the workspace. All seven historical `NeedsReview` webhook IDs remained `NeedsReview`, with the existing diagnostics `AttemptNotFound`, `CorrelationMismatch`, and `RefundEvidenceUncorrelated`. Their processing-attempt count remained 1, with no processed timestamp or retry timestamp.

No relevant audit-history table or retained worker log was found to prove that these records were never changed and later restored. The current state agrees with the previous recorded baseline, but the evidence does not establish a continuous no-change history. Historical inventory quantity snapshots were not available in the inspected reports, so an exact before/after inventory comparison cannot be made.

## Selective worker controls

No existing configuration key gates `OrderReservationExpirationService`. `Payments:Enabled`, `Payments:SchemaReady`, refund settings, and MultiPayment notification flags do not control it.

Smallest safe implementation change: bind an explicit reservation-expiration worker option and conditionally register `OrderReservationExpirationService` only when that option is enabled. Keep the default behavior explicit and documented for normal deployments. For a shared-database API session, set the option off while retaining controllers and payment endpoints. Add tests proving the disabled host does not register/start the worker and the enabled host runs its bounded expiration cycle. Add repository-level tests proving test-run ownership filtering before any worker is permitted to run against a shared database. This change was not implemented under the read-only instruction.

## Safety decision

The running process is **not safe to leave running for the proposed SNPL E2E test** because it is connected to the shared database and its unconditional expiration worker may process reservations. It is not possible from this read-only investigation to establish that every future worker pass is isolated from protected historical records.

**Recommended next action:** operator intervention is required to stop or isolate PID 29056, after reviewing its ownership and operational context. Then implement and verify a selective expiration-worker control before any API run against the shared database. Do not continue SNPL E2E testing until that control and protected-record safeguards are independently verified.

## Limitations

- No worker log proved exact cycle count or affected row count.
- No historical inventory snapshot or comprehensive audit history was available.
- The API's connection-string configuration source could not be determined because its User Secrets connection string is missing, though the live SQL sessions identify its effective database.
- No process action or database modification was performed.
