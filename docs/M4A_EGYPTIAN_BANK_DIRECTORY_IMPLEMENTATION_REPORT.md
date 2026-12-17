# M4a — Egyptian Bank Directory Implementation Report

**Date:** 2026-12-16
**Scope:** M4a only. No M4b/M4c, payment/refund behavior, Flutter, or runtime configuration changes.

## Summary

The additive EF Core M4a implementation is in the source tree and its generated model snapshot is consistent. The migration creates `dbo.EgyptianBankDirectory` and `dbo.EgyptianBankCardProducts`, inserts 10 bank and 10 officially documented card-product reference rows, and adds the required uniqueness, foreign-key, alternate-key, and CHECK constraints. All configured credit-limit values are limited to exact official product credit-line ranges; daily and international purchase limits are not used. The API is read-only and returns a reference-only disclaimer. All Multi-Payment option properties default to `false`.

**M4a status: PARTIALLY VERIFIED — NOT COMPLETE.** The source, Release build, unit tests, snapshot comparison, and generated SQL review passed. SQL Server migration application, persisted schema/data, and SQL constraint tests were not verified because `GEARIX_CHECKOUT_TEST_CONNECTION` was absent. The SQL integration tests were skipped by their guard; the migration was not applied.

## Implementation

- Migration: `20261215224825_AddEgyptianBankDirectory` (`AddEgyptianBankDirectory`).
- New tables: `dbo.EgyptianBankDirectory` and `dbo.EgyptianBankCardProducts`.
- Constraints: unique bank code; FK from product to bank with restrictive delete; alternate key `(Id, BankId)`; unique `(BankId, CardType, CardProductNameEn, CardNetwork)`; exact card type/network/currency checks; nonnegative and ordered credit-limit checks; no credit limits for Debit/Prepaid; source and verification timestamp required when a credit limit is populated.
- The migration's `Down()` checks for rows in both directory tables and throws before dropping anything. Seeded and later-added reference data is therefore preserved by refusing rollback.
- Seed entries: 10 banks and 10 products are encoded in EF migration seed data. Eight products retain both limits as `NULL`. BDC Mastercard Titanium has EGP 10,000–49,999 (1,000,000–4,999,900 minor units); ALEXBANK World Mastercard has EGP 250,000–3,000,000 (25,000,000–300,000,000 minor units). Both are explicitly described as published credit-line ranges, not customer available credit.
- Bank/product official source URLs are stored in the seed rows; verification timestamps are UTC `2026-12-16`. No unofficial sources were used for product names, card category, network, or published ranges.
- Read-only endpoint: `GET /api/payments/egyptian-banks`, `[AllowAnonymous]`. It returns active banks/products in deterministic order, bilingually named products, limit/source verification fields, `isReferenceOnly: true`, and a customer-declared / not independently issuer-verified disclaimer. It returns 503 before querying the repository unless both `MultiPayment:Enabled` and `MultiPayment:BankDirectoryEnabled` are true.
- `MultiPaymentOptions` contains master, bank directory, Split, SNPL, and notifications flags, all defaulting to `false`. No configuration files or runtime flags were changed.

### API response shape

```json
{
  "isReferenceOnly": true,
  "disclaimer": "Reference information only. Bank and card product are customer-declared and are not independently verified against the Stripe card issuer. Published credit limits are informational and do not represent a customer's available credit.",
  "banks": [
    {
      "id": 5,
      "bankCode": "BDC",
      "bankNameArabic": "بنك القاهرة",
      "bankNameEnglish": "Banque du Caire",
      "officialWebsiteUrl": "https://www.bdc.com.eg/",
      "displayOrder": 50,
      "lastVerifiedAtUtc": "2026-12-16T00:00:00Z",
      "cardProducts": [
        {
          "id": 5,
          "cardProductNameEn": "Mastercard Titanium Credit Card",
          "cardProductNameAr": "بطاقة ماستركارد تيتانيوم الائتمانية",
          "cardType": "Credit",
          "cardNetwork": "Mastercard",
          "publishedMinimumLimitMinor": 1000000,
          "publishedMaximumLimitMinor": 4999900,
          "currencyCode": "EGP",
          "limitNotes": "Official published credit-line range: EGP 10,000–49,999; not the customer's available credit.",
          "sourceUrl": "https://www.bdc.com.eg/bdcwebsite/ar/personal/cards/credit-cards.html",
          "lastVerifiedAtUtc": "2026-12-16T00:00:00Z"
        }
      ]
    }
  ]
}
```

The example illustrates the DTO naming/shape, not a live API response. The enabled HTTP route was not run against SQL Server.

## Official reference sources

The following official pages/PDFs support the seeded identity and product data:

| Bank / product | Official source |
|---|---|
| National Bank of Egypt — Visa Classic credit card | [NBE card fees and products PDF](https://www.nbe.com.eg/AssetsManager/15465a4f-afc3-4867-b021-1925a52631f8.pdf) |
| Banque Misr — Classic Visa credit card | [Banque Misr Visa cards](https://banquemisr.com/en/Home/Pages/Banque-Misr-Visa-cards?sc_lang=en) |
| CIB — SHARE Visa credit card | [CIB SHARE card](https://www.cibeg.com/en/personal/cards/credit/cib-share) |
| QNB Egypt — Visa Signature credit card | [QNB Visa Signature](https://www.qnb.com.eg/sites/qnb/qnbegypt/page/en/ensignaturecreditcard.html) |
| Banque du Caire — Mastercard Titanium credit card and credit line | [BDC credit cards](https://www.bdc.com.eg/bdcwebsite/ar/personal/cards/credit-cards.html) |
| ALEXBANK — World Mastercard credit card and credit line | [ALEXBANK World card](https://www.alexbank.com/en/retail/cards/world-credit-card.html) |
| AAIB — Visa Gold credit card | [AAIB Visa Gold](https://aaib.com/cards/credit-card/visa-gold) |
| HSBC Egypt — Premier Mastercard credit card | [HSBC Egypt credit-card products](https://www.hsbc.com.eg/credit-cards/products/) |
| ADIB Egypt — Classic Cash Back Mastercard | [ADIB Egypt cards](https://adib.eg/personal-banking/adib-cards) |
| FABMISR — World Elite Mastercard credit card | [FABMISR credit cards](https://www.fabmisr.com.eg/en/personal-banking/credit-cards) |

The bank identity and official website fields point to each bank's own domain. Published numeric values are used only for the BDC and ALEXBANK products above. No purchase, cash-withdrawal, or foreign-currency usage limit is represented as a credit limit.

## Generated SQL review

Reviewable idempotent SQL was generated from M3 through M4a at:

`%TEMP%\Gearix_M4a_AddEgyptianBankDirectory.sql`

The reviewed script is 11,046 bytes. Static inspection found:

- 0 `DROP` statements and no `UPDATE`, `DELETE`, or `TRUNCATE` statements in the forward script.
- Parent bank table creation precedes card products; the product FK is created with its table.
- Seed inserts occur after both table definitions; the two unique indexes are created after inserts.
- All DDL, seed inserts, indexes, and migration-history insertion are within the generated transaction. The idempotent script guards each migration operation using the migration history.
- The expected migration ID and EF product version are inserted into `__EFMigrationsHistory`.
- SQL Server CHECK expressions use supported `COLLATE`, `LEN`, and `LTRIM/RTRIM` syntax.

A separate rollback script was generated at `%TEMP%\Gearix_M4a_AddEgyptianBankDirectory_Down_review.sql`. Both `THROW` guards precede the two table drops. It drops only the two M4a tables and removes the migration-history row only after those guards. This rollback script was inspected, not executed.

## Tests and build

Release build:

```powershell
dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release
```

Result: **PASS**, 0 warnings, 0 errors (final incremental build).

Focused M4a and migration-model tests:

```powershell
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~EgyptianBankDirectoryTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~SqlServerEgyptianBankDirectoryTests|FullyQualifiedName~SqlServerMigrationVerificationTests" --logger "console;verbosity=normal"
```

Result: **5 passed, 0 failed, 3 skipped**. Passed: feature-flag closure, response contract/disclaimer, active parent/product ordering, EF schema/seed metadata, and current-model versus migration-snapshot equality. Skipped: M4a persisted migration/seed check, SQL constraint/rollback-fixture check, and SQL migration/schema verification. The SQL fixture is designed to use the existing `SqlTestDatabase.RunPrefix` and a transaction rollback; all three SQL tests require the isolated SQL connection variable.

Focused payment/refund/webhook/admin regression tests:

```powershell
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~PaymentStateMachineTests|FullyQualifiedName~StripePaymentReferenceTests|FullyQualifiedName~PaymentWebhookRetryPolicyTests|FullyQualifiedName~RefundServiceRecoveryTests|FullyQualifiedName~RefundPolicyTests|FullyQualifiedName~RefundMetricsTests|FullyQualifiedName~RefundAuthorizationTests|FullyQualifiedName~ExternalRefundDiscoveryTests|FullyQualifiedName~ApiSecurityTests|FullyQualifiedName~AdminDashboardAndAuditAccountTests" --logger "console;verbosity=minimal"
```

Result: **49 passed, 0 failed, 10 skipped**. The skipped cases were SQL Server integration tests guarded by the missing connection variable. No payment, refund, webhook, or inventory operation was performed.

## SQL verification queries

No SQL query was executed in this session. The following read-only queries are included for the post-migration verification step and must be run only after positively validating the isolated target database:

```sql
SELECT DB_NAME() AS DatabaseName;

SELECT MigrationId, ProductVersion
FROM dbo.__EFMigrationsHistory
WHERE MigrationId = N'20261215224825_AddEgyptianBankDirectory';

SELECT t.name AS TableName, c.name AS ColumnName, ty.name AS SqlType,
       c.max_length AS MaxLengthBytes, c.is_nullable AS IsNullable
FROM sys.tables AS t
JOIN sys.columns AS c ON c.object_id = t.object_id
JOIN sys.types AS ty ON ty.user_type_id = c.user_type_id
WHERE t.schema_id = SCHEMA_ID(N'dbo')
  AND t.name IN (N'EgyptianBankDirectory', N'EgyptianBankCardProducts')
ORDER BY t.name, c.column_id;

SELECT COUNT(*) AS BankCount FROM dbo.EgyptianBankDirectory;
SELECT COUNT(*) AS ProductCount FROM dbo.EgyptianBankCardProducts;
SELECT COUNT(*) AS PublishedCreditLimitCount
FROM dbo.EgyptianBankCardProducts
WHERE PublishedMinimumLimitMinor IS NOT NULL OR PublishedMaximumLimitMinor IS NOT NULL;

SELECT name FROM sys.key_constraints
WHERE name = N'AK_EgyptianBankCardProducts_Id_BankId';
SELECT name FROM sys.foreign_keys
WHERE name = N'FK_EgyptianBankCardProducts_EgyptianBankDirectory_BankId';
SELECT name FROM sys.check_constraints
WHERE parent_object_id = OBJECT_ID(N'dbo.EgyptianBankCardProducts');
```

Expected seeded counts are 10 banks, 10 products, and 2 products with officially documented credit-line ranges. These values have not yet been observed in SQL Server.

## Safety and remaining work

- No database connection was opened: `GEARIX_CHECKOUT_TEST_CONNECTION` was unset, so the repository's database identity guard could not be satisfied. No migration was applied, no SQL records were changed, and the SQL tests were not executed.
- The API endpoint was verified through isolated controller/repository tests only; live HTTP/database behavior remains **NOT VERIFIED**. Configuration files contain no Multi-Payment section and no `MultiPayment*` process environment keys were present in the current shell. No flag was enabled.
- Existing single payment/refund/webhook/admin unit regressions passed as noted; their SQL integration portions remain skipped.
- No Stripe API calls, real payments/refunds, service restarts, or Flutter changes occurred.
- Pre-existing workspace state was preserved; the only pre-existing working-tree item at start was the untracked architecture plan. No Phase 2 or Phase 3 files were touched.

## Files created and modified

Modified:

- `Shopify-Backend-API/Shopify.Api/Program.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerMigrationVerificationTests.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/AppDbContextModelSnapshot.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Persistence/AppDbContext.cs`

Created:

- `Shopify-Backend-API/Shopify.Api/Controllers/EgyptianBankDirectoryController.cs`
- `Shopify-Backend-API/Shopify.Application/Services/EgyptianBankDirectoryContracts.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/EgyptianBankDirectoryTests.cs`
- `Shopify-Backend-API/Shopify.Auth.Tests/SqlServerEgyptianBankDirectoryTests.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/EgyptianBankCardProduct.cs`
- `Shopify-Backend-API/Shopify.Domain/Entities/EgyptianBankDirectoryEntry.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215224825_AddEgyptianBankDirectory.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Migrations/20261215224825_AddEgyptianBankDirectory.Designer.cs`
- `Shopify-Backend-API/Shopify.Infrastructure/Services/EgyptianBankDirectoryRepository.cs`
- `docs/M4A_EGYPTIAN_BANK_DIRECTORY_IMPLEMENTATION_REPORT.md`

The pre-existing untracked `docs/MULTI_PAYMENT_ARCHITECTURE_AND_IMPLEMENTATION_PLAN.md` was preserved and not modified by this task.

**Next required step:** provide the isolated-test connection through the existing `GEARIX_CHECKOUT_TEST_CONNECTION` guard, verify it resolves to the local `GearixCheckoutIntegrationTest` database, then apply only M4a and run the skipped SQL migration/schema/constraint tests. Until that is done, do not mark M4a complete or enable any Multi-Payment flag.

## Operational verification addendum — 2026-12-16

This addendum supersedes the earlier “not yet verified / next required step” statements above for database migration and SQL verification. Those statements describe the prior preflight state only.

### Database identity and migration

- The effective local API configuration supplied the SQL test connection in the current PowerShell process only; no persistent environment/configuration file was changed. Connection-string contents and the Windows login name are intentionally omitted.
- The repository connection requirements were checked: exact catalog `GearixCheckoutIntegrationTest`, local server `.`, Windows Integrated Authentication, encryption and trusted local certificate enabled, and no SQL credentials, attached database, user instance, failover partner, or context connection. The repository `SqlTestDatabase` guard was exercised by the SQL tests below.
- Read-only identity check returned server `AmirMohamed`, database `GearixCheckoutIntegrationTest`. Before application, migration history ended at `20261215065536_AddRefundFoundationM3`; M4a was absent and neither M4a table existed.
- Reviewed `%TEMP%\Gearix_M4a_AddEgyptianBankDirectory.sql` (11,046 bytes), generated for M4a only. Review confirmed no destructive DDL, no UPDATE/DELETE/TRUNCATE, and no references to existing financial tables. It creates the two directory tables, constraints/indexes, seed rows, and the M4a history row in a transaction.
- Applied only `20261215224825_AddEgyptianBankDirectory` using the reviewed script. No later migration was applied.
- The migration history now records `20261215224825_AddEgyptianBankDirectory` with EF product version `9.0.0`.

### Persisted SQL verification

Read-only SQL Server inspection confirmed:

- Both `dbo.EgyptianBankDirectory` and `dbo.EgyptianBankCardProducts` exist.
- 10 banks and 10 products are present; bank codes are unique; there are no orphan products.
- Exactly 2 products have published limit ranges and 8 products retain both limit fields as `NULL`.
- The published ranges match the seeded values: BDC 1,000,000–4,999,900 minor units; ALEX 25,000,000–300,000,000 minor units. Both have source URLs and verification timestamps. No populated limit lacks either.
- The bank-code unique index, product alternate key `(Id, BankId)`, bank foreign key, and all 6 required product CHECK constraints exist.
- Product limit columns are nullable `bigint`; source and verification fields are nullable; date verification fields use `datetime2`. The reported `sys.columns.max_length` is in bytes (so `nvarchar(120)` appears as 240, etc.).
- No `GEARIXIT%` test bank fixture remains. The SQL constraint test used a transaction and rolled it back.
- Before/after counts match for existing data: Orders 6, PaymentAttempts 6, PaymentTransactions 4, PaymentWebhookEvents 21, Products 50. The M4a script does not target these tables. No historical financial or inventory rows were modified.

### Tests and build executed

Focused M4a, model snapshot and migration verification command:

```powershell
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~EgyptianBankDirectoryTests|FullyQualifiedName~CheckoutModelSnapshotTests|FullyQualifiedName~SqlServerEgyptianBankDirectoryTests|FullyQualifiedName~SqlServerMigrationVerificationTests" --logger "console;verbosity=normal"
```

Result: **8 passed, 0 failed, 0 skipped**. Both `SqlServerEgyptianBankDirectoryTests` ran against SQL Server, and `SqlServerMigrationVerificationTests.RecordedMigrationsHaveExpectedSchemaAndRollbackGuards` passed.

Payment/refund/webhook/Admin regression command:

```powershell
dotnet test .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-build --no-restore -c Release --filter "FullyQualifiedName~PaymentStateMachineTests|FullyQualifiedName~StripePaymentReferenceTests|FullyQualifiedName~PaymentWebhookRetryPolicyTests|FullyQualifiedName~RefundServiceRecoveryTests|FullyQualifiedName~RefundPolicyTests|FullyQualifiedName~RefundMetricsTests|FullyQualifiedName~RefundAuthorizationTests|FullyQualifiedName~ExternalRefundDiscoveryTests|FullyQualifiedName~ApiSecurityTests|FullyQualifiedName~AdminDashboardAndAuditAccountTests" --logger "console;verbosity=minimal"
```

Result: **59 passed, 0 failed, 0 skipped**.

Release build command:

```powershell
dotnet build .\Shopify-Backend-API\Shopify.Auth.Tests\Shopify.Auth.Tests.csproj --no-restore -c Release
```

Result: **succeeded, 0 warnings, 0 errors**. `git diff --check` passed.

### API, flags, and operational scope

- Controller/repository API contract tests passed: bilingual DTO mapping, deterministic ordering, `isReferenceOnly`, disclaimer, unpublished `NULL` limits, and independent master/directory flag gating. The repository test confirms inactive parents/products are excluded.
- All five effective Multi-Payment flags (`Enabled`, `BankDirectoryEnabled`, `SplitEnabled`, `SnplEnabled`, `NotificationsEnabled`) are absent from effective configuration and therefore remain at their default `false`. No flag was enabled.
- No live HTTP request was made to the directory endpoint. HTTP/database runtime behavior is therefore **NOT VERIFIED**; the API behavior above is verified by isolated controller/repository tests and SQL persistence tests. No service was restarted or terminated.
- Flutter was not modified. M4b and M4c were not started. No Stripe call, payment/refund operation, or production database access occurred.

### Final M4a status

**M4a SQL migration, persisted schema/seed data, SQL integration tests, migration verification, and relevant payment/refund regressions: VERIFIED.** The endpoint's live HTTP behavior remains **NOT VERIFIED** because the feature flags are intentionally disabled and no running service was restarted. This does not enable Split Payment, SNPL, or any Multi-Payment feature.
