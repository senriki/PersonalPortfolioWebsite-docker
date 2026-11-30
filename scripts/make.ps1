<#
.SYNOPSIS
    Windows equivalent of the Makefile. Same targets, same behaviour.

.DESCRIPTION
    Run it through make.cmd in the project root, which bypasses the default
    PowerShell execution policy:

        .\make help
        .\make up

    Works in Windows PowerShell 5.1 and PowerShell 7+. Needs Docker Desktop
    (docker compose v2); `pull` needs git and `prod-check` needs curl.exe
    (bundled with Windows 10 1803+).
#>
param(
    [Parameter(Position = 0)]
    [string]$Target = 'help',
    # Only used by prod-mode: app | forefront | unpaid
    [Parameter(Position = 1)]
    [string]$Mode
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Prod = @('compose', '-f', 'compose.yaml', '-f', 'compose.prod.yaml')
$NullDevice = if ($env:OS -eq 'Windows_NT') { 'NUL' } else { '/dev/null' }

$Targets = [ordered]@{
    'help'        = 'Show available commands'
    'init'        = 'Create .env and data folders (first run)'
    'up'          = 'Build (if needed) and start the app on APP_PORT'
    'down'        = 'Stop all containers (app, dev, prod nginx)'
    'logs'        = 'Follow app logs'
    'build'       = 'Rebuild the app image'
    'rebuild'     = 'Rebuild without cache and restart'
    'dev'         = 'Run hot-reload dev mode (foreground) on DEV_PORT'
    'dev-compile' = 'Recompile Java in the running dev container (devtools restarts)'
    'test'        = 'Run the Maven test suite in a throwaway dev container'
    'shell'       = 'Shell into the running app container'
    'pull'        = 'Update the app repo in apps/ (fast-forward only)'
    'reset-db'    = 'Delete the local SQLite DB (uploads are kept)'
    'prod'        = 'Prod-like stack: nginx TLS + headers -> app (https://PROD_DOMAIN:PROD_HTTPS_PORT)'
    'prod-down'   = 'Stop the prod-like stack'
    'prod-logs'   = 'Follow nginx + app logs of the prod-like stack'
    'prod-mode'   = 'Switch prod-like nginx: .\make prod-mode app|forefront|unpaid'
    'prod-check'  = 'Smoke-test the prod-like stack (redirect, TLS, headers, health)'
}

# Run a native command and stop with its exit code if it fails
# (Windows PowerShell does not do this on its own).
function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

# Minimal .env reader: KEY=VALUE lines, optional surrounding quotes.
function Get-DotEnv {
    $vars = @{}
    if (-not (Test-Path '.env')) { return $vars }
    foreach ($line in Get-Content '.env') {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
            $vars[$Matches[1]] = $Matches[2].Trim('"', "'")
        }
    }
    return $vars
}

function Get-EnvValue {
    param([hashtable]$Vars, [string]$Name, [string]$Default)
    if ($Vars.ContainsKey($Name) -and $Vars[$Name]) { return $Vars[$Name] }
    return $Default
}

function Invoke-Init {
    if (-not (Test-Path '.env')) {
        # HOST_UID/HOST_GID stay at the 1000 default: Docker Desktop does not
        # map Windows users to Linux UIDs.
        Copy-Item '.env.example' '.env'
        Write-Host 'Created .env - edit the seed credentials'
    }
    New-Item -ItemType Directory -Force -Path 'data/database', 'data/uploads', 'data/cv' | Out-Null
}

function Show-Help {
    foreach ($name in $Targets.Keys) {
        Write-Host ('  {0,-12} {1}' -f $name, $Targets[$name])
    }
}

if (-not $Targets.Contains($Target)) {
    Write-Host "Unknown target '$Target'. Available:"
    Show-Help
    exit 2
}

Push-Location $Root
try {
    switch ($Target) {
        'help' { Show-Help }
        'init' { Invoke-Init }
        'up' {
            Invoke-Init
            Invoke-Native docker @('compose', 'up', '-d', '--build', '--remove-orphans', 'app')
        }
        'down'        { Invoke-Native docker ($Prod + @('--profile', 'dev', 'down')) }
        'logs'        { Invoke-Native docker @('compose', 'logs', '-f', 'app') }
        'build'       { Invoke-Native docker @('compose', 'build', 'app') }
        'rebuild' {
            Invoke-Native docker @('compose', 'build', '--no-cache', 'app')
            Invoke-Native docker @('compose', 'up', '-d', 'app')
        }
        'dev' {
            Invoke-Init
            Invoke-Native docker @('compose', '--profile', 'dev', 'up', '--build', 'dev')
        }
        'dev-compile' { Invoke-Native docker @('compose', 'exec', 'dev', 'mvn', '-B', '-ntp', '-q', 'compile') }
        'test' {
            Invoke-Init
            Invoke-Native docker @('compose', '--profile', 'dev', 'run', '--rm', '--no-deps', 'dev', 'mvn', '-B', '-ntp', 'test')
        }
        'shell'       { Invoke-Native docker @('compose', 'exec', 'app', 'sh') }
        'pull'        { Invoke-Native git @('-C', 'apps', 'pull', '--ff-only') }
        'reset-db' {
            Invoke-Native docker ($Prod + @('--profile', 'dev', 'down'))
            Remove-Item -Force -ErrorAction SilentlyContinue 'data/database/portfolio.db', 'data/database/portfolio.db-*'
        }
        'prod' {
            Invoke-Init
            Invoke-Native docker ($Prod + @('up', '-d', '--build', '--remove-orphans'))
            $e = Get-DotEnv
            $domain = Get-EnvValue $e 'PROD_DOMAIN' 'porto.localhost'
            $https = Get-EnvValue $e 'PROD_HTTPS_PORT' '8443'
            Write-Host "https://${domain}:${https}  (self-signed cert)"
        }
        'prod-down'   { Invoke-Native docker ($Prod + @('down')) }
        'prod-logs'   { Invoke-Native docker ($Prod + @('logs', '-f', 'nginx', 'app')) }
        'prod-mode' {
            if ($Mode -notin @('app', 'forefront', 'unpaid')) {
                Write-Host 'Usage: .\make prod-mode app|forefront|unpaid'
                exit 2
            }
            Invoke-Native docker ($Prod + @('exec', 'nginx', 'portfolio-site-mode', $Mode))
        }
        'prod-check' {
            $e = Get-DotEnv
            $H = Get-EnvValue $e 'PROD_DOMAIN' 'porto.localhost'
            $S = Get-EnvValue $e 'PROD_HTTPS_PORT' '8443'
            $P = Get-EnvValue $e 'PROD_HTTP_PORT' '8088'
            # curl.exe, not the `curl` alias of Invoke-WebRequest in Windows PowerShell.
            Write-Host '--- http -> https redirect'
            curl.exe -s -o $NullDevice -w '%{http_code} %{redirect_url}\n' --resolve "${H}:${P}:127.0.0.1" "http://${H}:${P}/"
            Write-Host '--- https home (expect HTTP 1.1: HTTP/2 is off, like the VPS)'
            curl.exe -sk -o $NullDevice -w '%{http_code} %{http_version}\n' --resolve "${H}:${S}:127.0.0.1" "https://${H}:${S}/"
            Write-Host '--- health'
            curl.exe -sk --resolve "${H}:${S}:127.0.0.1" "https://${H}:${S}/actuator/health"
            Write-Host ''
            Write-Host '--- headers'
            curl.exe -skI --resolve "${H}:${S}:127.0.0.1" "https://${H}:${S}/cmsmgmnt/sign-in" |
                Select-String -Pattern 'strict-transport|content-security|x-frame|set-cookie' |
                ForEach-Object { $_.Line }
            Write-Host '--- app port 8080 must NOT be published'
            # Relax the error preference here so "no such container" on stderr is not fatal.
            $published = & { $ErrorActionPreference = 'Continue'; docker port personal-porto-app-1 2>$null }
            if ($published) { Write-Host 'PUBLISHED (not prod-like)' } else { Write-Host 'not published (ok)' }
        }
    }
}
finally {
    Pop-Location
}
