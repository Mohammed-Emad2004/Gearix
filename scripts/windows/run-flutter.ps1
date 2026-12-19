[CmdletBinding()]
param(
    [string]$DeviceId,
    [string]$ApiBaseUrl,
    [int]$WebPort = 5300,
    [string]$DartDefineFile
)
. (Join-Path $PSScriptRoot 'common.ps1')
Push-Location $RepoRoot
try {
    Require-Command flutter
    & flutter doctor -v
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Diagnostics reported issues; review the requirements for the selected target.' }
    Invoke-GearixCommand -Command flutter -Arguments @('pub', 'get', '--enforce-lockfile')
    $deviceJson = & flutter devices --machine
    if ($LASTEXITCODE -ne 0) { throw 'Cannot list Flutter devices.' }
    $devices = @((($deviceJson -join "`n") | ConvertFrom-Json))
    if (-not $DeviceId) {
        $devices | Select-Object id, name, targetPlatform, emulator | Format-Table | Out-Host
        $DeviceId = Read-Host 'Enter the device id from the list'
    }
    $device = @($devices | Where-Object { $_.id -eq $DeviceId })
    if ($device.Count -ne 1 -and $DeviceId -ne 'web-server') { throw 'Select one available device id, or web-server.' }
    if ($DeviceId -eq 'windows' -and -not (Test-Path (Join-Path $RepoRoot 'windows'))) {
        throw 'This repository has no Windows desktop runner. Use Android or Web; see docs/development/windows-setup.md.'
    }
    $isAndroid = $device.Count -eq 1 -and $device[0].targetPlatform -like 'android*'
    if (-not $ApiBaseUrl) {
        $ApiBaseUrl = 'http://127.0.0.1:5221'
        if ($isAndroid -and $device[0].emulator) { $ApiBaseUrl = 'http://10.0.2.2:5221' }
    }
    $apiUri = Assert-Origin $ApiBaseUrl
    if ($apiUri.Scheme -eq 'http' -and $apiUri.Host -notin @('127.0.0.1', 'localhost', '::1', '10.0.2.2')) {
        throw 'HTTP is allowed only for local development hosts. Use adb reverse or a trusted HTTPS origin for a physical device.'
    }
    if ($isAndroid -and -not $device[0].emulator -and $apiUri.Host -in @('127.0.0.1', 'localhost')) {
        Write-Host "Physical Android: first run adb -s $DeviceId reverse tcp:$($apiUri.Port) tcp:$($apiUri.Port) in another terminal."
    }
    $arguments = @('run', '--debug', '--no-pub', '-d', $DeviceId, "--dart-define=API_BASE_URL=$ApiBaseUrl")
    if ($DeviceId -in @('chrome', 'edge', 'web-server')) {
        if ($WebPort -lt 1 -or $WebPort -gt 65535) { throw 'WebPort must be from 1 to 65535.' }
        $arguments += @('--web-hostname=localhost', "--web-port=$WebPort")
        Write-Host "Configure Cors:AllowedOrigins:0=http://localhost:$WebPort in backend User Secrets before starting the backend."
    }
    if ($DartDefineFile) {
        if (-not (Test-Path -LiteralPath $DartDefineFile)) { throw 'Dart define file does not exist.' }
        $arguments += "--dart-define-from-file=$([IO.Path]::GetFullPath($DartDefineFile))"
    }
    Invoke-GearixCommand -Command flutter -Arguments $arguments
    exit 0
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
finally { Pop-Location }
