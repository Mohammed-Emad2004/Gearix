[CmdletBinding()]
param([switch]$IncludeRecommendations)
. (Join-Path $PSScriptRoot 'common.ps1')
$failed = $false
Push-Location $RepoRoot
try {
    foreach ($step in @('Flutter', 'Backend', 'Configuration')) {
        try {
            switch ($step) {
                'Flutter' {
                    Invoke-GearixCommand -Command flutter -Arguments @('pub', 'get', '--enforce-lockfile')
                }
                'Backend' {
                    Require-Net9Sdk
                    Invoke-GearixCommand -Command dotnet -Arguments @('tool', 'restore')
                    Invoke-GearixCommand -Command dotnet -Arguments @('restore', $BackendSolution)
                    # Retain the explicit restore for callers using this project directly.
                    Invoke-GearixCommand -Command dotnet -Arguments @('restore', $AuthTests)
                }
                'Configuration' { Assert-DevelopmentConfiguration (Get-GearixConfiguration) }
            }
            Write-Host "PASS: $step setup"
        } catch { $failed = $true; Write-Host "FAIL: $step setup - $($_.Exception.Message)" }
    }
    if ($IncludeRecommendations) {
        try {
            $service = Join-Path $RepoRoot 'Shopify-Backend-API/recommendation-service'
            $python = Join-Path $service '.venv/Scripts/python.exe'
            if (-not (Test-Path -LiteralPath $python)) {
                Require-Command py
                Invoke-GearixCommand -Command py -Arguments @('-3.12', '-m', 'venv', (Join-Path $service '.venv'))
            }
            Invoke-GearixCommand -Command $python -Arguments @('-m', 'pip', 'install', '-r', (Join-Path $service 'requirements.txt'), '-r', (Join-Path $service 'requirements-dev.txt'))
            Write-Host 'PASS: recommendation dependencies. Configure .env manually if needed.'
        } catch { $failed = $true; Write-Host "FAIL: recommendation setup - $($_.Exception.Message)" }
    }
    Write-Host 'No User Secrets, local settings, databases or SDK installations were changed by setup.'
    if ($failed) { exit 1 }
    exit 0
} finally { Pop-Location }
