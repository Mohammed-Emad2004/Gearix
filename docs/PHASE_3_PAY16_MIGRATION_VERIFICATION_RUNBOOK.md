# Gearix — Phase 3 PAY-16 Migration Verification Runbook

**Purpose:** Safely verify and, by the project owner manually, apply `20261214213414_AddPaymentTimestampEvidence` only to `GearixCheckoutIntegrationTest`, then verify persisted timestamp semantics and prepare runtime checks.

**Current disposition:** Migration application is **NOT VERIFIED**. The migration is **READY FOR MANUAL EXECUTION** only after the preflight gates in this runbook pass. No database was connected to, queried, or modified while preparing this document.

## 1. Preflight findings

| Item | Status | Evidence |
|---|---|---|
| Migration source reviewed | **VERIFIED** | `Shopify.Infrastructure/Migrations/20261214213414_AddPaymentTimestampEvidence.cs` adds `ProviderCollectedAtUtc` and `ProviderCreatedAtUtc` as nullable SQL Server `datetime2` columns to `PaymentTransactions`. It has no default, data update, or backfill. |
| `Down()` reviewed | **VERIFIED** | `Down()` drops only these two columns. It is destructive to any evidence later written into them. Do not use it as routine rollback. |
| EF entity/model reviewed | **VERIFIED** | `Shopify.Domain/Entities/PaymentTransaction.cs` declares both fields as `DateTime?`. `AppDbContext` uses convention mapping; the model snapshot records both as nullable `datetime2`. |
| Migration chain in source | **VERIFIED** | Source contains InitialCreate → AddOrderCheckoutFoundation → AddSecurePaymentFoundation → AddWebhookCorrelationMetadata → AddPaymentTimestampEvidence. The intended predecessor is `20261214184256_AddWebhookCorrelationMetadata`. |
| Existing SQL schema | **NOT VERIFIED** | No SQL connection was made. Source cannot prove the deployed schema or detect manual schema drift. |
| Current SQL Server/database identity | **NOT VERIFIED** | `GEARIX_CHECKOUT_TEST_CONNECTION` is absent in this shell. The previously documented SQL host was `AmirMohamed`, but it was not independently contacted or confirmed in this task. |
| Current `__EFMigrationsHistory` | **NOT VERIFIED** | No database history was queried. Do not assume the target migration is pending. |
| Working tree | **VERIFIED / PRESERVED** | Branch `main`, HEAD `23385c824980c5a765c3c01e423861eea4933a50`. The workspace already contained many modified and untracked Phase 1/2/3 files before this task. They were preserved; no destructive Git operation was used. |

### Migration behavior and risks

- `Up()` adds two nullable columns without a default. Existing rows should receive `NULL`; there is no timestamp inference or historical backfill.
- `Down()` removes both columns and therefore destroys values written after the migration. A rollback must not execute `Down()` after application data has been stored. Prefer a forward corrective migration if a defect is found.
- The migration assumes `dbo.PaymentTransactions` exists and the predecessor migration is present. If either column already exists while the migration ID is absent, stop for schema-drift review; do not apply the generated script blindly.
- During the `ALTER TABLE`, SQL Server may acquire schema-modification locks. Run during an approved quiet window with no payment writes in flight. No payments or webhooks are needed for these checks.

## 2. Manual PowerShell preflight

Run from the Gearix project root in a PowerShell session. These commands use Windows Integrated Authentication and do not display a connection string or credentials.

```powershell
$ServerInstance = 'AmirMohamed' # Previously documented local SQL host; verify this is still the intended instance.
$ExpectedMachine = $env:COMPUTERNAME
$DatabaseName = 'GearixCheckoutIntegrationTest'
$PreviousMigration = '20261214184256_AddWebhookCorrelationMetadata'
$TargetMigration = '20261214213414_AddPaymentTimestampEvidence'

Get-Command sqlcmd -ErrorAction Stop | Out-Null
```

### 2.1 Verify exact server, database, and online state

```powershell
$identitySql = @"
SET NOCOUNT ON;
IF DB_NAME() <> N'$DatabaseName'
    THROW 51020, 'Connected to an unexpected database.', 1;
IF UPPER(CONVERT(nvarchar(128), SERVERPROPERTY('MachineName'))) <> UPPER(N'$ExpectedMachine')
    THROW 51021, 'Connected to an unexpected SQL Server host.', 1;
IF CONVERT(nvarchar(60), DATABASEPROPERTYEX(DB_NAME(), 'Status')) <> N'ONLINE'
    THROW 51022, 'Target database is not online.', 1;
SELECT
    @@SERVERNAME AS SqlServerName,
    CONVERT(nvarchar(128), SERVERPROPERTY('MachineName')) AS MachineName,
    CONVERT(nvarchar(128), SERVERPROPERTY('InstanceName')) AS InstanceName,
    DB_NAME() AS DatabaseName,
    DATABASEPROPERTYEX(DB_NAME(), 'Status') AS DatabaseStatus;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $identitySql
if ($LASTEXITCODE -ne 0) { throw 'Identity preflight failed; stop without generating or applying a migration.' }
```

Manually confirm the returned SQL instance is the intended local instance. If `MachineName`, instance, database, or status is unexpected, stop. Do not substitute another database.

### 2.2 Inspect applied migration IDs

```powershell
$historySql = @"
SET NOCOUNT ON;
IF OBJECT_ID(N'dbo.__EFMigrationsHistory', N'U') IS NULL
BEGIN
    SELECT N'MISSING' AS HistoryTable, CAST(NULL AS nvarchar(150)) AS MigrationId;
    RETURN;
END;
SELECT N'PRESENT' AS HistoryTable, MigrationId
FROM dbo.__EFMigrationsHistory
ORDER BY MigrationId;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $historySql
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect migration history; stop.' }
```

Decision gate:

- If target ID `20261214213414_AddPaymentTimestampEvidence` is present, do **not** apply it. Continue with schema verification only.
- If target ID is absent, require `20261214184256_AddWebhookCorrelationMetadata` to be present and the history table to exist. Otherwise stop; this runbook does not upgrade missing predecessors.
- If target ID is present but either target column is absent or malformed, stop for schema-drift investigation.

### 2.3 Inspect existing columns before any application

```powershell
$schemaSql = @"
SET NOCOUNT ON;
SELECT c.name, t.name AS SqlType, c.scale, c.is_nullable,
       dc.name AS DefaultConstraint
FROM sys.columns AS c
JOIN sys.types AS t ON t.user_type_id = c.user_type_id
LEFT JOIN sys.default_constraints AS dc ON dc.object_id = c.default_object_id
WHERE c.object_id = OBJECT_ID(N'dbo.PaymentTransactions')
  AND c.name IN (N'ProviderCreatedAtUtc', N'ProviderCollectedAtUtc')
ORDER BY c.name;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $schemaSql
if ($LASTEXITCODE -ne 0) { throw 'Schema inspection failed; stop.' }
```

If target migration is absent, the safe expected result is zero rows. If one or both columns already exist, do not apply; compare their type/nullability and investigate whether they were added manually or by another deployment.

## 3. Generate and inspect the SQL script

Only proceed if the previous migration is applied and both target columns are absent. Script generation is source/design-time work; it does not apply changes.

```powershell
$ScriptPath = Join-Path $env:TEMP 'Gearix_AddPaymentTimestampEvidence.sql'
dotnet ef migrations script $PreviousMigration $TargetMigration `
  --project .\Shopify-Backend-API\Shopify.Infrastructure\Shopify.Infrastructure.csproj `
  --startup-project .\Shopify-Backend-API\Shopify.Api\Shopify.Api.csproj `
  --context AppDbContext `
  --output $ScriptPath
if ($LASTEXITCODE -ne 0) { throw 'EF script generation failed; do not apply anything.' }

$SqlText = Get-Content -LiteralPath $ScriptPath -Raw
Get-Content -LiteralPath $ScriptPath
if ($SqlText -notmatch 'ProviderCollectedAtUtc' -or $SqlText -notmatch 'ProviderCreatedAtUtc') {
    throw 'Generated SQL does not contain both expected timestamp columns.'
}
if ($SqlText -match '(?im)^\s*(DROP\s+(TABLE|COLUMN)|DELETE\s|UPDATE\s|TRUNCATE\s)') {
    throw 'Generated SQL contains an unexpected destructive or data-changing statement; do not apply.'
}
```

Review the SQL manually. It should only add the two nullable columns and record this migration in `__EFMigrationsHistory`, with transaction handling. It must not contain a backfill, default value, `DROP`, `UPDATE`, `DELETE`, `TRUNCATE`, or unrelated schema changes. If it does, stop.

## 4. Capture the existing-record baseline

Run this query immediately before application and save its output for comparison. It does not return customer fields or payment references.

```powershell
$baselineSql = @"
SET NOCOUNT ON;
SELECT COUNT_BIG(*) AS RowCount,
       COALESCE(SUM(CONVERT(decimal(38,0), AmountMinor)), 0) AS AmountMinorSum,
       MIN(Id) AS MinimumTransactionId,
       MAX(Id) AS MaximumTransactionId,
       CHECKSUM_AGG(BINARY_CHECKSUM(Id, OrderId, PaymentAttemptId, Provider, Type, Status,
           AmountMinor, CurrencyCode, ProviderTransactionAtUtc, VerifiedAtUtc, RelatedTransactionId)) AS LegacyRowsChecksum
FROM dbo.PaymentTransactions;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $baselineSql
if ($LASTEXITCODE -ne 0) { throw 'Could not capture a baseline; stop.' }
```

The count, sum, ID bounds, and SQL Server checksum are a practical before/after check, not a cryptographic proof. The migration itself contains no data statements. Keep a normal approved database recovery point before applying production-like schema changes, even though this target is intended to be a local test database.

## 5. Manual application procedure — developer executes only

Do not run this step from the audit session. Apply only after all identity, history, schema, generated-script, and baseline gates pass. Ensure no payment writes are in flight.

```powershell
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -i $ScriptPath
if ($LASTEXITCODE -ne 0) { throw 'Migration script failed. Preserve output and investigate; do not run Down() automatically.' }
```

This command targets the verified database explicitly with Integrated Authentication. Do not use a generic `dotnet ef database update` command that takes its target from ambient application configuration.

## 6. Post-application SQL verification

### 6.1 Verify migration history

```powershell
$historyCheckSql = @"
SET NOCOUNT ON;
IF (SELECT COUNT(*) FROM dbo.__EFMigrationsHistory
    WHERE MigrationId = N'$TargetMigration') <> 1
    THROW 51023, 'Target migration is not recorded exactly once.', 1;
SELECT MigrationId, ProductVersion
FROM dbo.__EFMigrationsHistory
WHERE MigrationId = N'$TargetMigration';
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $historyCheckSql
if ($LASTEXITCODE -ne 0) { throw 'Migration history verification failed.' }
```

### 6.2 Verify SQL types, nullability, and no defaults

```powershell
$columnCheckSql = @"
SET NOCOUNT ON;
SELECT c.name, t.name AS SqlType, c.scale, c.is_nullable,
       CASE WHEN dc.object_id IS NULL THEN 0 ELSE 1 END AS HasDefaultConstraint
FROM sys.columns AS c
JOIN sys.types AS t ON t.user_type_id = c.user_type_id
LEFT JOIN sys.default_constraints AS dc ON dc.object_id = c.default_object_id
WHERE c.object_id = OBJECT_ID(N'dbo.PaymentTransactions')
  AND c.name IN (N'ProviderCreatedAtUtc', N'ProviderCollectedAtUtc')
ORDER BY c.name;
IF (SELECT COUNT(*) FROM sys.columns
    WHERE object_id = OBJECT_ID(N'dbo.PaymentTransactions')
      AND name IN (N'ProviderCreatedAtUtc', N'ProviderCollectedAtUtc')
      AND system_type_id = TYPE_ID(N'datetime2') AND is_nullable = 1) <> 2
    THROW 51024, 'Expected nullable datetime2 timestamp columns were not found.', 1;
IF EXISTS (SELECT 1 FROM sys.columns c
    LEFT JOIN sys.default_constraints dc ON dc.object_id = c.default_object_id
    WHERE c.object_id = OBJECT_ID(N'dbo.PaymentTransactions')
      AND c.name IN (N'ProviderCreatedAtUtc', N'ProviderCollectedAtUtc')
      AND dc.object_id IS NOT NULL)
    THROW 51025, 'Unexpected timestamp default constraint.', 1;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $columnCheckSql
if ($LASTEXITCODE -ne 0) { throw 'Column verification failed.' }
```

### 6.3 Confirm existing records were not backfilled or otherwise altered

Run the baseline query from section 4 again and compare every field. Immediately after this migration, and before any new application write, both new evidence columns should be null for all pre-existing rows:

```powershell
$existingEvidenceSql = @"
SET NOCOUNT ON;
SELECT COUNT_BIG(*) AS RowCount,
       SUM(CASE WHEN ProviderCreatedAtUtc IS NOT NULL THEN CONVERT(bigint, 1) ELSE 0 END) AS RowsWithCreatedEvidence,
       SUM(CASE WHEN ProviderCollectedAtUtc IS NOT NULL THEN CONVERT(bigint, 1) ELSE 0 END) AS RowsWithCollectedEvidence
FROM dbo.PaymentTransactions;
"@
& sqlcmd -S $ServerInstance -d $DatabaseName -E -C -b -Q $existingEvidenceSql
if ($LASTEXITCODE -ne 0) { throw 'Existing-row evidence verification failed.' }
```

At this point `RowsWithCreatedEvidence` and `RowsWithCollectedEvidence` should be zero for the pre-existing rows. If other application activity has written transactions since the baseline, identify those rows by timestamps/IDs and account for them; do not modify them.

## 7. Persistence tests

Source changes added the following checks:

| Test | Expected proof | Current execution status |
|---|---|---|
| `SqlServerMigrationVerificationTests.RecordedMigrationsHaveExpectedSchemaAndRollbackGuards` | Expected migration chain includes this migration; both columns are SQL `datetime2 NULL`; generated Down script drops columns only and no table. | **NOT RUN against SQL Server**; skipped because `GEARIX_CHECKOUT_TEST_CONNECTION` is absent. |
| `SqlServerPaymentTimestampPersistenceTests.NullableProviderTimestampsRoundTripIndependentlyAndLegacyRowsRemainReadable` | Real EF/SQL round trip: distinct created and collected values stay distinct; created-only remains collected `NULL`; both-null stays both-null; a legacy-shaped record with only established required timestamps remains readable. Uses unique fixture owner/reference values and targeted `finally` cleanup. | **NOT RUN against SQL Server**; skipped because the connection variable is absent. |
| `StripePaymentTimestampTests.K3_DistinctClocks_PaymentIntentCreationDoesNotBecomeCollectionTime` | Fake local HTTP provider response maps `PaymentIntent.Created` only to `ProviderCreatedAtUtc`; `ProviderCollectedAtUtc` and generic provider-updated time remain null. No network call. | **PASS** in the Phase 3 implementation verification (focused backend suite included this test). |

After migration and the identity checks succeed, run the two SQL tests using an ephemeral, process-scoped variable. It must contain a Windows Integrated Authentication connection and must pass `SqlTestDatabase.ValidateConnection`; do not print it:

```powershell
$env:GEARIX_CHECKOUT_TEST_CONNECTION = "Server=$ServerInstance;Initial Catalog=$DatabaseName;Integrated Security=True;Encrypt=True;TrustServerCertificate=True"
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release --filter "FullyQualifiedName~SqlServerPaymentTimestampPersistenceTests|FullyQualifiedName~SqlServerMigrationVerificationTests" --logger "console;verbosity=normal"
Remove-Item Env:GEARIX_CHECKOUT_TEST_CONNECTION
```

The test fixture cleanup is limited to the unique test-owned order, attempt, transaction, and associated rows. If `dotnet test` fails before `finally` cleanup completes, use the exact `gearix-it-...-timestamps-...` owner prefix and captured unique test identifiers to inspect only those owned rows; never delete by broad status/date or truncate a table.

## 8. Runtime verification checklist after DB confirmation

Perform only after the migration is recorded and the nullable columns are verified. No runtime verification or service restart was performed for this runbook.

1. **Build:** run the Backend Release build from the current source; record commit, output path, build result, and timestamp.
2. **Startup/deployment:** verify the already approved development API process is serving the intended Release output and configured development environment. Do not restart a running service without separate authorization.
3. **Database connectivity:** verify the API targets `GearixCheckoutIntegrationTest` and can read the migration history and timestamp columns. Do not print connection settings or secrets.
4. **Payment history contract:** use an authorized read-only payment-history request for an existing test record. Confirm transaction serialization includes `providerCreatedAtUtc` and `providerCollectedAtUtc`; values may independently be null. Never treat `providerCreatedAtUtc` or `verifiedAtUtc` as collection time.
5. **Unknown collection:** verify an existing record without provider-confirmed collection evidence returns `providerCollectedAtUtc: null`; do not create a payment, webhook, or fixture through the running API to force this state.
6. **Flutter checkout recovery:** use isolated Flutter tests or an approved existing test account. Confirm owner/fingerprint checks preserve another account's draft and cart; no browser storage clearing or live paid return simulation.
7. **Flutter return flow:** confirm the UI preserves checkout state for pending, review, network failure, and mismatched owner/session results. It must not infer collection from a redirect or a creation timestamp.
8. **Test Mode boundary:** verify only Test Mode identifiers/configuration are used. Do not call Stripe or initiate a payment.
9. **Data integrity:** compare pre/post transaction counts and the recorded baseline. No historical values should be backfilled or rewritten.

## 9. Execution evidence and stop conditions

- **Build:** `dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release` — **PASS**, 0 warnings and 0 errors.
- **Migration/persistence test discovery:** filtered test command — **2 skipped**, 0 executed, because `GEARIX_CHECKOUT_TEST_CONNECTION` is absent. This is not SQL persistence proof.
- **Git:** `git diff --check` — **PASS**; only the existing CRLF advisory for `test/hosted_checkout_widget_test.dart` appeared.
- **Database identity/history/schema:** **NOT VERIFIED**; no connection was made.
- **Migration application:** **NOT PERFORMED**.
- **Runtime:** **NOT VERIFIED**; no services were started, stopped, restarted, or queried.
- **Stripe:** no API call or payment operation was made.

Stop and ask for investigation before applying if the server identity is unexpected, the predecessor is absent, target history and schema disagree, either column exists with an unexpected type/nullability/default, generated SQL contains changes beyond the two nullable columns and history insert, or pre/post existing-row fingerprints differ.

**Next owner action:** execute the identity/history/schema preflight and send the sanitized outputs (server/instance/database identity, applied migration IDs, column metadata, and baseline summary). Do not send a connection string. Only after those outputs confirm the target should the manual SQL script be reviewed and applied.
