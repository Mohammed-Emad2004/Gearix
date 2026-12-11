[CmdletBinding()]
param([Parameter(Mandatory)][string]$ConfirmDatabaseName)
. (Join-Path $PSScriptRoot 'common.ps1')
$connection = $null
$sqlPath = $null
Push-Location $RepoRoot
try {
    if ($ConfirmDatabaseName -cne $IsolatedDatabaseName) {
        throw "Explicit confirmation must be exactly $IsolatedDatabaseName. No database operation was attempted."
    }
    Require-Net9Sdk
    $config = Get-GearixConfiguration
    # The database must already exist. Never fall back to master or create/restore it.
    $connection = Open-IsolatedDatabase $config['ConnectionStrings:CS']
    Write-Host "Verified DB_NAME() = $IsolatedDatabaseName using Windows Authentication on a local instance."
    Invoke-GearixCommand -Command dotnet -Arguments @('tool', 'restore')
    $sqlPath = [IO.Path]::GetTempFileName()
    # The design-time factory forbids database connections and never starts workers.
    Invoke-GearixCommand -Command dotnet -Arguments @('ef', 'migrations', 'script', '--idempotent',
        '--project', $InfrastructureProject, '--startup-project', $ApiProject, '--output', $sqlPath)
    $sql = Get-Content -LiteralPath $sqlPath -Raw
    if ([string]::IsNullOrWhiteSpace($sql) -or
        $sql -match '(?im)^\s*(USE\s|(?:CREATE|DROP|ALTER)\s+DATABASE\b|RESTORE\b|BACKUP\b)') {
        throw 'Refusing an empty migration script or a script that changes the database target.'
    }
    $batches = [regex]::Split($sql, '(?im)^\s*GO\s*(?:--[^\r\n]*)?\r?$')
    foreach ($batch in $batches) {
        if ([string]::IsNullOrWhiteSpace($batch)) { continue }
        Assert-DatabaseIdentity $connection
        $command = $connection.CreateCommand()
        try {
            $command.CommandText = $batch
            $command.CommandTimeout = 120
            $null = $command.ExecuteNonQuery()
        } finally { $command.Dispose() }
    }
    Assert-DatabaseIdentity $connection
    Write-Host 'PASS: existing migrations applied idempotently. No seed scripts or financial records were generated.'
    exit 0
} catch {
    # Do not include SQL exception details, which may embed configuration values.
    Write-Host "FAIL: database initialization did not complete. $($_.Exception.GetType().Name)"
    if ($_.Exception.GetBaseException() -isnot [System.Data.SqlClient.SqlException]) { Write-Host $_.Exception.Message }
    Write-Host 'Check the confirmed database name, local Windows login access and migration prerequisites. No database was deleted, restored or replaced.'
    exit 1
} finally {
    # Closing the session rolls back any still-open migration transaction.
    if ($connection) { $connection.Dispose() }
    if ($sqlPath -and (Test-Path -LiteralPath $sqlPath)) { Remove-Item -LiteralPath $sqlPath }
    Pop-Location
}
