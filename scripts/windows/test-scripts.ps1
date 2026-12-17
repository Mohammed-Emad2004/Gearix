[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'common.ps1')
$passed = 0
$failed = 0
function Check([string]$Name, [scriptblock]$Action) {
    try { & $Action; $script:passed++; Write-Host "PASS $Name" }
    catch { $script:failed++; Write-Host "FAIL $Name : $($_.Exception.Message)" }
}
function Must-Throw([scriptblock]$Action) {
    $threw = $false
    try { & $Action | Out-Null } catch { $threw = $true }
    if (-not $threw) { throw 'Expected rejection did not occur.' }
}
foreach ($path in Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1') {
    Check "PowerShell syntax: $($path.Name)" {
        $parseErrors = $null
        $tokens = $null
        $null = [Management.Automation.Language.Parser]::ParseFile($path.FullName, [ref]$tokens, [ref]$parseErrors)
        if ($parseErrors.Count) { throw ($parseErrors.Message -join '; ') }
    }
}
$safe = 'Server=.;Database=GearixCheckoutIntegrationTest;Integrated Security=True;Encrypt=True;TrustServerCertificate=True'
foreach ($server in @('.', '.\SQLEXPRESS', 'localhost', '127.0.0.1,1433')) {
    Check "Accept isolated local Windows-auth connection: $server" { $null = Get-IsolatedConnectionString ($safe.Replace('Server=.', "Server=$server")) }
}
foreach ($bad in @(
    $safe.Replace('GearixCheckoutIntegrationTest', 'Shopify'),
    $safe.Replace('GearixCheckoutIntegrationTest', 'Production'),
    $safe.Replace('GearixCheckoutIntegrationTest', 'gearixcheckoutintegrationtest'),
    $safe.Replace('Server=.', 'Server=unrelated-server'),
    $safe.Replace('Integrated Security=True', 'User Id=synthetic;Password=synthetic'),
    $safe.Replace('Encrypt=True', 'Encrypt=False'),
    ($safe + ';AttachDbFilename=synthetic.mdf'),
    ($safe + ';Failover Partner=unrelated-server'),
    ($safe + ';User Instance=True'),
    ($safe + ';Context Connection=True'),
    ''
)) {
    Check 'Reject unsafe database configuration without opening a connection' { Must-Throw { Get-IsolatedConnectionString $bad } }
}
foreach ($origin in @('http://127.0.0.1:5221', 'http://10.0.2.2:5221', 'https://api.example.test')) {
    Check "Accept origin: $origin" { $null = Assert-Origin $origin }
}
foreach ($origin in @('http://user:synthetic@localhost:5221', 'https://api.example.test/path', 'http://localhost:5221/', 'file:///synthetic', 'http://localhost:5221?token=synthetic', 'http://0.0.0.0:5221')) {
    Check 'Reject invalid or credential-bearing origin' { Must-Throw { Assert-Origin $origin } }
}
Check 'Configuration merges nested JSON, flat User Secrets keys and origin arrays' {
    $configuration = @{}
    Add-FlatConfiguration $configuration ('{"Jwt":{"SecretKey":"synthetic"},"Cors":{"AllowedOrigins":["http://localhost:5300"]}}' | ConvertFrom-Json)
    Add-FlatConfiguration $configuration ('{"Jwt:SecretKey":"synthetic-override"}' | ConvertFrom-Json)
    if ($configuration['Jwt:SecretKey'] -ne 'synthetic-override' -or $configuration['Cors:AllowedOrigins:0'] -ne 'http://localhost:5300') { throw 'Configuration precedence failed.' }
}
Check 'Native command receives every argument, including spaces' {
    function global:gearix-test-command { $global:GearixTestArguments = $args; $global:LASTEXITCODE = 0 }
    Invoke-GearixCommand -Command gearix-test-command -Arguments @('first', 'path with spaces', 'last')
    if (($global:GearixTestArguments -join '|') -ne 'first|path with spaces|last') { throw 'Arguments were lost or split.' }
    Remove-Item Function:\gearix-test-command
    Remove-Variable GearixTestArguments -Scope Global
}
Check 'Native command failure propagates' {
    function global:gearix-test-command { $global:LASTEXITCODE = 7 }
    Must-Throw { Invoke-GearixCommand -Command gearix-test-command -Arguments @('synthetic') }
    Remove-Item Function:\gearix-test-command
}
Check 'Initializer refuses a production name before checking tools or connecting' {
    $initializer = Join-Path $PSScriptRoot 'init-database.ps1'
    $output = & powershell.exe -NoProfile -File $initializer -ConfirmDatabaseName Shopify
    if ($LASTEXITCODE -ne 1 -or ($output -join ' ') -notmatch 'No database operation was attempted') {
        throw 'Initializer did not reject the wrong confirmation before any operation.'
    }
}
Write-Host "PowerShell checks: passed=$passed failed=$failed skipped=0. No database connections or Stripe requests were made."
if ($failed) { exit 1 }
exit 0
