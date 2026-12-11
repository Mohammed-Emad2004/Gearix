[CmdletBinding()]
param()
. (Join-Path $PSScriptRoot 'common.ps1')
$service = Join-Path $RepoRoot 'Shopify-Backend-API/recommendation-service'
Push-Location $service
try {
    $python = Join-Path $service '.venv/Scripts/python.exe'
    if (-not (Test-Path -LiteralPath $python)) { throw 'Run setup.ps1 -IncludeRecommendations with Python 3.12 installed first.' }
    Invoke-GearixCommand -Command $python -Arguments @('-m', 'uvicorn', 'app.main:app', '--host', '127.0.0.1', '--port', '8000')
    exit 0
} catch { Write-Error $_ -ErrorAction Continue; exit 1 }
finally { Pop-Location }
