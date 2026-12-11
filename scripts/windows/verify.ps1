[CmdletBinding()]
param([switch]$RunSqlIntegrationTests, [string]$ConfirmDatabaseName)
. (Join-Path $PSScriptRoot 'common.ps1')
$results = [Collections.Generic.List[object]]::new()
$oldSql = [Environment]::GetEnvironmentVariable('GEARIX_CHECKOUT_TEST_CONNECTION', 'Process')
$oldPayments = [Environment]::GetEnvironmentVariable('Payments__Enabled', 'Process')
$runId = [DateTime]::UtcNow.ToString('yyyyMMddTHHmmss') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$outputDir = Join-Path $RepoRoot ".artifacts/windows-verification/$runId"

function Invoke-Check([string]$Name, [scriptblock]$Action) {
    try {
        & $Action | Out-Host
        $results.Add([pscustomobject]@{ Check = $Name; Result = 'Passed'; Detail = '' })
    } catch {
        $results.Add([pscustomobject]@{ Check = $Name; Result = 'Failed'; Detail = $_.Exception.Message })
    }
}
function Skip-Check([string]$Name, [string]$Reason) {
    $results.Add([pscustomobject]@{ Check = $Name; Result = 'Skipped'; Detail = $Reason })
}

Push-Location $RepoRoot
try {
    New-Item -ItemType Directory -Path $outputDir -Force | Out-Null
    # Default verification cannot execute SQL tests even if a parent shell enabled them.
    [Environment]::SetEnvironmentVariable('GEARIX_CHECKOUT_TEST_CONNECTION', $null, 'Process')
    $env:Payments__Enabled = 'false'
    Invoke-Check 'Git integrity' { Invoke-GearixCommand -Command git -Arguments @('fsck', '--no-progress') }
    Invoke-Check 'Configuration shape' { Assert-DevelopmentConfiguration (Get-GearixConfiguration) }
    if (Test-Net9Sdk) {
        Invoke-Check '.NET restore' {
            Require-Net9Sdk
            Invoke-GearixCommand -Command dotnet -Arguments @('restore', $BackendSolution)
            Invoke-GearixCommand -Command dotnet -Arguments @('restore', $AuthTests)
            Invoke-GearixCommand -Command dotnet -Arguments @('tool', 'restore')
        }
        Invoke-Check 'Backend Release build' { Invoke-GearixCommand -Command dotnet -Arguments @('build', $BackendSolution, '-c', 'Release', '--no-restore') }
        if ($RunSqlIntegrationTests) {
            Invoke-Check 'SQL integration preflight' {
                if ($ConfirmDatabaseName -cne $IsolatedDatabaseName) { throw 'SQL tests require the exact isolated database name confirmation.' }
                if ([string]::IsNullOrWhiteSpace($oldSql)) { throw 'Explicitly set GEARIX_CHECKOUT_TEST_CONNECTION before requesting SQL integration tests.' }
                $connection = Open-IsolatedDatabase $oldSql
                $connection.Dispose()
                $env:GEARIX_CHECKOUT_TEST_CONNECTION = Get-IsolatedConnectionString $oldSql
            }
        }
        Invoke-Check 'Authentication, checkout, Stripe and SQL test report' {
            Invoke-GearixCommand -Command dotnet -Arguments @('test', $AuthTests, '-c', 'Release', '--no-restore',
                '--logger', 'trx;LogFileName=auth.trx', '--results-directory', $outputDir)
        }
        Invoke-Check 'Recommendation mapping unit tests' {
            $project = Join-Path $RepoRoot 'Shopify-Backend-API/Shopify.Recommendation.Tests/Shopify.Recommendation.Tests.csproj'
            Invoke-GearixCommand -Command dotnet -Arguments @('test', $project, '-c', 'Release', '--no-restore',
                '--logger', 'trx;LogFileName=recommendations.trx', '--results-directory', $outputDir)
        }
        Invoke-Check 'EF migration discovery (offline)' {
            Invoke-GearixCommand -Command dotnet -Arguments @('ef', 'migrations', 'list', '--no-connect', '--project', $InfrastructureProject, '--startup-project', $ApiProject)
        }
        Invoke-Check 'EF pending model changes (offline)' {
            Invoke-GearixCommand -Command dotnet -Arguments @('ef', 'migrations', 'has-pending-model-changes', '--project', $InfrastructureProject, '--startup-project', $ApiProject)
        }
    } else {
        $results.Add([pscustomobject]@{ Check = '.NET 9 SDK'; Result = 'Failed'; Detail = 'Install the normal .NET 9 SDK; no temporary SDK path is used.' })
        foreach ($name in @('.NET restore', 'Backend Release build', 'Backend tests', 'EF migration discovery', 'EF pending model changes')) {
            Skip-Check $name '.NET 9 SDK unavailable; no tests executed'
        }
        if ($RunSqlIntegrationTests) { Skip-Check 'SQL integration preflight' '.NET 9 SDK unavailable; no SQL access attempted' }
    }
    if (Get-Command flutter -ErrorAction SilentlyContinue) {
        Invoke-Check 'Flutter locked restore' { Invoke-GearixCommand -Command flutter -Arguments @('pub', 'get', '--enforce-lockfile') }
        Invoke-Check 'Flutter analysis' { Invoke-GearixCommand -Command flutter -Arguments @('analyze', '--no-pub') }
        Invoke-Check 'Flutter tests' {
            # The test runner emits JSON; never call a skipped or failed test passed.
            $flutterLog = Join-Path $outputDir 'flutter-tests.jsonl'
            & flutter test --no-pub --machine > $flutterLog
            if ($LASTEXITCODE -ne 0) { throw "Flutter tests failed; see $flutterLog" }
        }
    } else {
        foreach ($name in @('Flutter restore', 'Flutter analysis', 'Flutter tests')) { Skip-Check $name 'Flutter is not on PATH' }
    }
    $results | Format-Table -AutoSize -Wrap | Out-Host
    # Counters come from actual reports, not source-code test counts.
    foreach ($trx in Get-ChildItem -LiteralPath $outputDir -Filter '*.trx') {
        [xml]$report = Get-Content -LiteralPath $trx.FullName -Raw
        $counts = $report.TestRun.ResultSummary.Counters
        $notRun = [int]$counts.total - [int]$counts.executed
        Write-Host "$($trx.Name): passed=$($counts.passed), failed=$($counts.failed), skipped/not-executed=$notRun"
    }
    $flutterReport = Join-Path $outputDir 'flutter-tests.jsonl'
    if (Test-Path -LiteralPath $flutterReport) {
        $flutterCounts = @{ Passed = 0; Failed = 0; Skipped = 0 }
        foreach ($line in Get-Content -LiteralPath $flutterReport) {
            try { $event = $line | ConvertFrom-Json } catch { continue }
            if ($event.PSObject.Properties['type'] -and $event.type -eq 'testDone') {
                if ($event.PSObject.Properties['skipped'] -and $event.skipped) { $flutterCounts.Skipped++ }
                elseif ($event.result -eq 'success') { $flutterCounts.Passed++ }
                else { $flutterCounts.Failed++ }
            }
        }
        Write-Host "Flutter completed-test events: passed=$($flutterCounts.Passed), failed=$($flutterCounts.Failed), skipped=$($flutterCounts.Skipped). See JSONL for loading errors or incomplete tests."
    }
    $results | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $outputDir 'checks.json') -Encoding UTF8
    Write-Host 'Verification did not start the API, contact Stripe, create Checkout Sessions, or apply migrations.'
    Write-Host "Reports: $outputDir"
    if (@($results | Where-Object Result -eq 'Failed').Count -gt 0) { exit 1 }
    exit 0
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
finally {
    [Environment]::SetEnvironmentVariable('GEARIX_CHECKOUT_TEST_CONNECTION', $oldSql, 'Process')
    [Environment]::SetEnvironmentVariable('Payments__Enabled', $oldPayments, 'Process')
    Pop-Location
}
