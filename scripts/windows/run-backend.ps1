[CmdletBinding()]
param([string]$Urls = 'http://127.0.0.1:5221')
. (Join-Path $PSScriptRoot 'common.ps1')
$oldEnvironment = [Environment]::GetEnvironmentVariable('ASPNETCORE_ENVIRONMENT', 'Process')
$oldDotnetEnvironment = [Environment]::GetEnvironmentVariable('DOTNET_ENVIRONMENT', 'Process')
Push-Location $RepoRoot
try {
    Require-Net9Sdk
    foreach ($url in $Urls.Split(';')) { $null = Assert-Origin $url -AllowWildcardBinding }
    $config = Get-GearixConfiguration
    Assert-DevelopmentConfiguration $config -RequireSecrets
    $connection = Open-IsolatedDatabase $config['ConnectionStrings:CS']
    $connection.Dispose()
    $env:ASPNETCORE_ENVIRONMENT = 'Development'
    $env:DOTNET_ENVIRONMENT = 'Development'
    Write-Host "Starting Gearix in Development. Requested URLs: $Urls"
    Write-Host 'Kestrel reports the actual bound URLs in its "Now listening on" output.'
    Invoke-GearixCommand -Command dotnet -Arguments @('run', '--project', $ApiProject, '--no-launch-profile', '--', '--urls', $Urls)
    exit 0
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
finally {
    [Environment]::SetEnvironmentVariable('ASPNETCORE_ENVIRONMENT', $oldEnvironment, 'Process')
    [Environment]::SetEnvironmentVariable('DOTNET_ENVIRONMENT', $oldDotnetEnvironment, 'Process')
    Pop-Location
}
