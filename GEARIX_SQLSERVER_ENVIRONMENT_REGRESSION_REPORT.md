# Gearix SQL Server environment regression investigation

**Date:** 2026-11-12  
**Scope:** Read-only investigation. No application, SQL Server, Windows, NuGet, User Secrets, or Git configuration was changed.

## A. Executive summary

The current API returns HTTP 500 because `Microsoft.Data.SqlClient` fails while opening a connection to the local default SQL Server instance, before authentication or a product query completes. The error is `The instance of SQL Server you attempted to connect to requires encryption but this machine does not support it` (SQL error 20, state 0, class 20).

The strongest finding is an **execution-context difference**. A read-only `sqlcmd` connection to the same default instance failed with an encryption/security-package error inside the restricted execution context, but succeeded under the same Windows account and integrity level outside that context. An explicitly encrypted outside-context connection also succeeded. SQL Server is running, the `Shopify` database is online, and the machine can encrypt a SQL connection. The precise Windows resource or security restriction affecting the restricted process has not been isolated. The current ASP.NET process itself has **not** been run outside that context, so successful API access there remains unverified. The evidence does not establish that the PC restart changed SQL Server settings.

## B. Confirmed facts

- `GET http://127.0.0.1:5221/api/Product` returned HTTP 500 during this investigation. The API stayed alive. Its prior Event Log connection-closure failure had already been removed by the Development-only logging change.
- EF Core logged a failure connecting to database `Shopify` on server `.`. The inner `Microsoft.Data.SqlClient.SqlException` has error number 20, state 0, class 20. The stack reaches `TdsParser.Connect` / `SqlInternalConnectionTds.AttemptOneLogin`, then `ProductReposatory.GetAllAsync` and `ProductService.GetAllAsync`. This is connection establishment, before a successful SQL login or product query. The exact internal pre-login/TLS operation is not visible from this stack alone.
- The default `MSSQLSERVER` service and the separate `MSSQL$MSSQLSERVER01` service are running. TCP 1433 is listening. Registry mapping identifies the default instance as `MSSQL16.MSSQLSERVER`. A successful read-only query outside the restricted context identifies the server as `DESKTOP-MJL93I4`, version `16.0.1220.3`, Developer Edition (64-bit). `Shopify` exists and is `ONLINE` (compatibility level 160).
- In the default instance's inspected registry key, `ForceEncryption=0` and no certificate thumbprint is configured. A successful outside-context encrypted connection reported `encrypt_option=TRUE`, `auth_scheme=NTLM`, `net_transport=Shared memory`. An ordinary outside-context connection reported `encrypt_option=FALSE`. Thus the server accepts both observed connection modes outside the restricted context.
- The same `sqlcmd -S . -E` read-only query failed inside the restricted context with `Encryption not supported on the client` and `SSL Provider: No credentials are available in the security package`. It succeeded outside it. `sqlcmd -S . -E -N -C` also succeeded outside it with encryption enabled. Both contexts reported the same Windows user and medium integrity level; the differing sandbox restrictions are not exposed by `whoami`.
- A forced TCP/Integrated Authentication query outside the restricted context reached a different failure: `Login failed. The login is from an untrusted domain`. That does not invalidate the successful default-instance shared-memory queries and is not evidence that `Server=.` uses TCP in the working case.

## C. Git history comparison

The enclosing Gearix repository is at `3953359 feat(auth): integrate JWT authentication and Google/Facebook OAuth`. Relative to that commit, the only current outer-repository application diff is the Development logging edit in `Shopify-Backend-API/Shopify.Api/Program.cs`; a prior Event Log report is untracked. `appsettings.json`, the API project file, and the EF Core SQL Server project reference have no outer-repository diff from `3953359`. That commit already specifies `Server=.;Database=Shopify;Trusted_Connection=True;TrustServerCertificate=True`, targets `net9.0`, and references `Microsoft.EntityFrameworkCore.SqlServer` version `9.0.0`. No `appsettings.Development.json` or `Directory.Packages.props` is present.

The nested `Shopify-Backend-API` directory is also a Git repository, at `b1ff9b3`, with 118 pre-existing modified/untracked entries at the start of this investigation. Its current uncommitted API project change adds Google authentication, not a SQL package; the `Program.cs` SQL registration still calls `UseSqlServer(builder.Configuration.GetConnectionString("CS"))`. The nested history and the outer `3953359` commit are separate baselines. No Git file was restored or changed.

The November 6 backend stabilization report documents a **previously running** API process returning 50 products over HTTPS. It could not rebuild or restart that process because its DLLs were locked. The same report documents that standalone `sqlcmd` already failed with the encryption/security-package messages while the pre-existing API process worked. Therefore that `sqlcmd` error is not new evidence of a post-shutdown SQL configuration change, and the report does not prove that a newly started API with today's environment would have worked then.

## D. Current environment

| Area | Evidence |
|---|---|
| .NET | Selected SDK `10.0.303`; installed SDK `9.0.321`; x64 host; app targets `net9.0`; installed .NET and ASP.NET Core 9 runtime `9.0.23`. The November 6 report listed .NET 9 runtime `9.0.22`. No causal link to this patch change was established. |
| SQL Server | Default instance `MSSQL16.MSSQLSERVER`, version `16.0.1220.3`, Developer Edition, running; `Shopify` online. Separate named instance also running. Historical SQL build/edition is not recorded. |
| Resolved packages | `Microsoft.EntityFrameworkCore.SqlServer 9.0.0`, `Microsoft.Data.SqlClient 5.1.6`, `Microsoft.Data.SqlClient.SNI.runtime 5.1.1` in current restore assets. No evidence of a different previously resolved SqlClient version. |
| Windows | Registry reports display version `25H2`, build `26200.9711`, x64. Earlier Windows build and policy state are unavailable. |
| TLS | Explicit SCHANNEL TLS 1.2 Client key has `Enabled=1`, `DisabledByDefault=0`. `Get-TlsCipherSuite` listed 28 suites, including TLS 1.2 and TLS 1.3 suites. No matching Schannel System events appeared for the last two days. Successful encrypted SQL connection outside the restricted context is stronger evidence of working current TLS than registry state alone. |
| Certificates | Default SQL instance registry has no configured certificate thumbprint. The local-machine personal store contains two currently unexpired certificates with private keys, but neither is proven to be the SQL Server certificate. SQL ERRORLOG access was denied, so SQL startup certificate selection could not be inspected. Certificate validity is not established as the failure cause. |

## E. Sanitized connection configuration and provenance

| Property | Effective source/value supported by inspection |
|---|---|
| Connection key | `ConnectionStrings:CS` from `Shopify.Api/appsettings.json` |
| Server | `.` (local default SQL instance) |
| Database | `Shopify` |
| Authentication | Windows Integrated (`Trusted_Connection=True`) |
| Encrypt | Not explicitly set. The locally installed SqlClient 5.1.6 XML documentation states the version 5.x default is `Mandatory`; this is the effective client default, not a literal appsettings entry. |
| TrustServerCertificate | Explicitly `True`; this does not turn encryption off. |

`appsettings.Development.json` is absent. The API's User Secrets file exists, but its only top-level key is `Jwt:SecretKey`; it has no connection-string override. The inspected process, user, and machine environment scopes contained no `ConnectionStrings__CS`, `SQLCONNSTR_CS`, `SQLAZURECONNSTR_CS`, `CUSTOMCONNSTR_CS`, or equivalent inspected override. The HTTP launch profile sets Development and the listen URL, not a SQL connection string. No custom configuration provider or connection-string rewrite was found in `Program.cs`. Because the API process environment cannot be read directly with the available permissions, a hidden process-only override cannot be excluded absolutely; it is unsupported by the known launch command and inspected sources. No credential value was disclosed.

## F. Exception localization

The observable chain is `GET /api/Product` → product service/repository → EF Core query enumeration → SQL connection open → `Microsoft.Data.SqlClient.TdsParser.Connect` → SqlException 20/0/20. It fails before SQL authentication completes and before the product query returns data. The exception text refers to encryption support, but the direct outside-context encrypted connection demonstrates that this machine and SQL instance can negotiate encryption. The current API's failure therefore must not be interpreted as proof that SQL Force Encryption, a certificate, or Windows TLS settings changed. The exact restricted-context mechanism remains unverified.

## G. Ranked explanations

1. **Restricted execution context affecting SQL connection/cryptographic resources — strong evidence.** Same account and server, repeatable `sqlcmd` failure inside the restricted context and success outside; encrypted success outside. The exact denied resource is unknown. The current API was started in the failing context.
2. **Different provenance of the previously successful API process — strong historical caveat.** November 6 tests reused an already-running HTTPS API and could not restart it. Its launch token, loaded SqlClient binaries, and exact runtime state were not captured. This explains why that result cannot prove a fresh process would succeed today.
3. **SQL/Windows TLS or certificate configuration changed after restart — weak evidence.** No historical snapshot exists. Current Force Encryption is off, TLS cipher suites exist, and an encrypted connection succeeds outside the restricted context. SQL ERRORLOG was inaccessible.
4. **Effective connection-string or SqlClient dependency change — weak evidence.** Relevant outer Git files did not change; current User Secrets/environment checks found no SQL override; current versions were identified. Historical resolved binaries are unavailable. The .NET 9 patch level differs, but no test isolates it as a cause.
5. **Event Log masking an older SQL failure — possible, not proven.** The prior Event Log issue hid application exceptions in the recent restricted run. The older successful API read demonstrates that process did not have this product-query failure at the time, but it was not restarted for comparison.

## H. Previous successful state and uncertainty

The November 6 report supports that a live API process returned HTTP 200 with 50 actual products and Python loaded that catalog. It does not identify a fresh-start SQL connection under today's execution context. There is no before/after snapshot of SQL registry, certificate binding, Windows policy, or the exact API process environment. A causal claim that the PC shutdown changed SQL Server or TLS would be unsupported.

## I. Minimum recommended corrective action — not applied

First, coordinate a normal stop of the **known current API process**, then launch the existing Development profile from a normal, unrestricted local PowerShell or Visual Studio session under the intended user. Retest `GET /api/Product` and record the status and count. This changes **process execution context only**; it does not require application code, local connection configuration, SQL Server settings, Windows TLS policy, or NuGet changes. Do not run a duplicate process on port 5221.

If that normal-context API still fails, capture its complete SqlClient exception and inspect the SQL ERRORLOG through an authorized administrator read-only session. At that point compare the normal-context API's effective configuration and loaded SqlClient version. Do not weaken encryption or change `TrustServerCertificate` based solely on the current restricted-context error.

## J. Next action and safety record

Approval would be needed before this agent stops or restarts the existing API process; no such action was taken here. The user can perform the recommended normal-context restart and provide the resulting Product API status, or authorize a coordinated operational test. No database writes, migrations, service restarts, certificate edits, package changes, source changes, or Git history/index operations were performed during this investigation. This report is the only file created.
