# Shared helpers for Windows PowerShell 5.1. No installations.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:RepoRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../..'))
$script:ApiProject = Join-Path $RepoRoot 'Shopify-Backend-API/Shopify.Api/Shopify.Api.csproj'
$script:InfrastructureProject = Join-Path $RepoRoot 'Shopify-Backend-API/Shopify.Infrastructure/Shopify.Infrastructure.csproj'
$script:BackendSolution = Join-Path $RepoRoot 'Shopify-Backend-API/Shopify.sln'
$script:AuthTests = Join-Path $RepoRoot 'Shopify-Backend-API/Shopify.Auth.Tests/Shopify.Auth.Tests.csproj'
$script:IsolatedDatabaseName = 'GearixCheckoutIntegrationTest'

function Require-Command([string]$Name) {
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command '$Name' is not on PATH. See docs/development/windows-setup.md."
    }
}

function Invoke-GearixCommand {
    param(
        [Parameter(Mandatory, Position = 0)][string]$Command,
        [Parameter(Position = 1)][string[]]$Arguments
    )
    Require-Command $Command
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command failed with exit code $LASTEXITCODE." }
}

function Test-Net9Sdk {
    if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) { return $false }
    $sdks = @(& dotnet --list-sdks 2>$null)
    return $LASTEXITCODE -eq 0 -and @($sdks | Where-Object { $_ -match '^9\.0\.\d+\s' }).Count -gt 0
}

function Require-Net9Sdk {
    if (-not (Test-Net9Sdk)) { throw 'Install the .NET 9 SDK normally and reopen PowerShell. A runtime alone is insufficient.' }
    $version = & dotnet --version
    if ($LASTEXITCODE -ne 0 -or $version -notmatch '^9\.0\.') {
        throw 'dotnet cannot resolve the .NET 9 SDK selected by global.json.'
    }
}

function Add-FlatConfiguration {
    param([hashtable]$Target, $Value, [string]$Prefix = '')
    if ($Value -is [System.Collections.IDictionary]) {
        foreach ($key in $Value.Keys) { Add-FlatConfiguration $Target $Value[$key] ($Prefix + $key + ':') }
    } elseif ($Value -is [pscustomobject]) {
        foreach ($property in $Value.PSObject.Properties) {
            Add-FlatConfiguration $Target $property.Value ($Prefix + $property.Name + ':')
        }
    } elseif ($Value -is [array]) {
        for ($i = 0; $i -lt $Value.Count; $i++) { Add-FlatConfiguration $Target $Value[$i] ($Prefix + $i + ':') }
    } else {
        $Target[$Prefix.TrimEnd(':')] = $Value
    }
}

function Get-GearixConfiguration {
    $config = @{}
    [xml]$project = Get-Content -LiteralPath $ApiProject -Raw
    $secretId = [string]$project.Project.PropertyGroup.UserSecretsId
    $paths = @(
        (Join-Path (Split-Path $ApiProject) 'appsettings.json'),
        (Join-Path (Split-Path $ApiProject) 'appsettings.Development.json')
    )
    if ($env:APPDATA -and $secretId) {
        $paths += Join-Path $env:APPDATA "Microsoft/UserSecrets/$secretId/secrets.json"
    }
    foreach ($path in $paths) {
        if (Test-Path -LiteralPath $path) {
            try { $json = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json }
            catch { throw "Invalid configuration JSON in $path. Contents were not displayed." }
            Add-FlatConfiguration $config $json
        }
    }
    foreach ($entry in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
        # IConfiguration treats double underscores as section separators.
        $config[([string]$entry.Key).Replace('__', ':')] = $entry.Value
    }
    return $config
}

function Get-IsolatedConnectionString {
    param([string]$ConnectionString)
    if ([string]::IsNullOrWhiteSpace($ConnectionString)) { throw 'ConnectionStrings:CS is missing.' }
    # System.Data.SqlClient.SqlConnectionStringBuilder on Windows PowerShell/.NET 9
    # does not expose ContextConnection as a CLR property. Parse generic keywords first
    # so the existing context-connection prohibition remains explicit and provider-safe.
    try {
        $raw = [System.Data.Common.DbConnectionStringBuilder]::new()
        $raw.ConnectionString = $ConnectionString
        if ($raw.ContainsKey('Context Connection')) {
            throw 'Context connections are not allowed for local Gearix database operations.'
        }
        $cs = [System.Data.SqlClient.SqlConnectionStringBuilder]::new($ConnectionString)
    }
    catch { throw 'The database connection string is invalid. Contents were not displayed.' }
    if ($cs.InitialCatalog -cne $IsolatedDatabaseName) {
        throw "Refusing database access: Initial Catalog must be exactly $IsolatedDatabaseName."
    }
    if (-not $cs.IntegratedSecurity -or -not $cs.Encrypt -or $cs.AttachDBFilename -or $cs.UserID -or $cs.Password -or
        $cs.FailoverPartner -or $cs.UserInstance) {
        throw 'Local database access requires Windows Authentication, Encrypt=True, and no attached file, failover partner, user/context connection or SQL credentials.'
    }
    $serverHost = ($cs.DataSource -replace '^(?i:tcp:|np:)', '' -split '[\\,]')[0]
    $localHosts = @('.', '(local)', 'localhost', '127.0.0.1', '[::1]', $env:COMPUTERNAME)
    if (-not $serverHost -or $serverHost -notin $localHosts) {
        throw 'Only a local SQL Server instance is allowed by the Windows development scripts.'
    }
    $cs['Connect Timeout'] = 5
    return $cs.ConnectionString
}

function Assert-DatabaseIdentity {
    param([System.Data.SqlClient.SqlConnection]$Connection)
    $command = $Connection.CreateCommand()
    try {
        $command.CommandText = 'SELECT DB_NAME();'
        $command.CommandTimeout = 5
        if ([string]$command.ExecuteScalar() -cne $IsolatedDatabaseName) {
            throw 'Database identity check failed. No application operation is permitted.'
        }
    } finally { $command.Dispose() }
}

function Open-IsolatedDatabase {
    param([string]$ConnectionString)
    $validated = Get-IsolatedConnectionString $ConnectionString
    $connection = [System.Data.SqlClient.SqlConnection]::new($validated)
    try {
        $connection.Open()
        Assert-DatabaseIdentity $connection
        return $connection
    } catch {
        $connection.Dispose()
        throw "Cannot verify the existing local $IsolatedDatabaseName database. Check the instance, database existence and Windows login permissions. No database was created or modified."
    }
}

function Assert-DevelopmentConfiguration {
    param([hashtable]$Configuration, [switch]$RequireSecrets)
    $null = Get-IsolatedConnectionString $Configuration['ConnectionStrings:CS']
    $jwt = [string]$Configuration['Jwt:SecretKey']
    if ([string]::IsNullOrWhiteSpace($jwt) -or [Text.Encoding]::UTF8.GetByteCount($jwt) -lt 32) {
        if ($RequireSecrets) { throw 'Configure Jwt:SecretKey with at least 32 random bytes in User Secrets. The value was not displayed.' }
        Write-Warning 'Jwt:SecretKey is not ready. Configure User Secrets before starting the backend.'
    }
    if ([string]$Configuration['Payments:Enabled'] -ieq 'true') {
        Write-Warning 'Payments are enabled in local configuration. Complete Sandbox account and webhook verification before running the backend.'
    }
}

function Assert-Origin {
    param([string]$Value, [switch]$AllowWildcardBinding)
    $uri = $null
    if (-not [Uri]::TryCreate($Value, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -notin @('http', 'https') -or $uri.UserInfo -or $uri.Query -or $uri.Fragment -or
        $uri.AbsolutePath -ne '/' -or $Value.EndsWith('/')) {
        throw 'Supply an HTTP(S) origin without credentials, path, query, fragment or trailing slash.'
    }
    if (-not $AllowWildcardBinding -and $uri.Host -eq '0.0.0.0') { throw '0.0.0.0 is a listening address, not a client API URL.' }
    return $uri
}
