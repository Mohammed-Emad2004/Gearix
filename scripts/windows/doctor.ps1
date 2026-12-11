[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'common.ps1')
$missing = [Collections.Generic.List[string]]::new()
Push-Location $RepoRoot
try {
    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host "Windows: $($os.Caption), build $($os.BuildNumber); PowerShell $($PSVersionTable.PSVersion)"
    foreach ($name in @('git', 'flutter', 'dart')) {
        $command = Get-Command $name -ErrorAction SilentlyContinue
        if ($command) {
            Write-Host "FOUND $name on PATH"
            & $name --version
            if ($LASTEXITCODE -ne 0) { $missing.Add("$name is present but cannot run") }
        } else { $missing.Add("$name is not on PATH") }
    }
    if (Test-Net9Sdk) { Write-Host 'FOUND .NET 9 SDK'; Invoke-GearixCommand -Command dotnet -Arguments @('--version') }
    else { $missing.Add('.NET 9 SDK is missing (a runtime is not an SDK)') }

    $androidPaths = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT)
    if ($env:LOCALAPPDATA) { $androidPaths += Join-Path $env:LOCALAPPDATA 'Android/Sdk' }
    $androidSdk = @($androidPaths | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
    if ($androidSdk.Count -gt 0) { Write-Host "FOUND Android SDK: $($androidSdk -join ', ')" }
    else { $missing.Add('Android SDK not detected; check flutter doctor -v and Android Studio SDK settings') }

    $sqlServices = @(Get-Service -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq 'MSSQLSERVER' -or $_.Name -like 'MSSQL$*' })
    if ($sqlServices.Count -gt 0) {
        $sqlServices | Select-Object Name, Status | Format-Table | Out-Host
    } else { $missing.Add('No SQL Server Developer/Express service detected') }
    $instanceKey = 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server\Instance Names\SQL'
    if (Test-Path $instanceKey) {
        (Get-Item $instanceKey).GetValueNames() | ForEach-Object { Write-Host "Registered SQL instance: $_" }
    }
    if (Get-Command sqllocaldb -ErrorAction SilentlyContinue) { & sqllocaldb info }
    if (Test-Net9Sdk) {
        & dotnet tool run dotnet-ef --version
        if ($LASTEXITCODE -ne 0) { $missing.Add('Local EF tool is not restored; run setup.ps1') }
    } else { Write-Host 'SKIP EF tooling: .NET SDK unavailable' }
    if (Get-Command flutter -ErrorAction SilentlyContinue) {
        & flutter doctor -v
        if ($LASTEXITCODE -ne 0) { $missing.Add('flutter doctor reported toolchain issues; review its output for your target') }
    }
    Write-Host 'Optional: Python 3.12 for recommendation-service; ngrok and Stripe Sandbox configuration for payment testing.'
    if ($missing.Count -gt 0) {
        $missing | ForEach-Object { Write-Host "MISSING/NOT READY: $_" }
        exit 1
    }
    Write-Host 'PASS: prerequisites detected. Database identity and application startup are separate checks.'
    exit 0
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
finally { Pop-Location }
