[CmdletBinding()]
param(
    [string]$Model = "big-pickle",
    [string]$ProjectDir,
    [int]$Port = 8787,
    [string]$PermissionMode,
    [string]$ProxyRepoUrl = "https://github.com/cucoleadan/opencode-cowork-proxy.git",
    [string]$ProxyDir,
    [switch]$NoInstall,
    [switch]$NoKillOldProxy
)

$ErrorActionPreference = "Stop"

function Write-Info { param([string]$Message) Write-Host "[INFO] $Message" -ForegroundColor Cyan }
function Write-Ok { param([string]$Message) Write-Host "[OK] $Message" -ForegroundColor Green }
function Write-Warn { param([string]$Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }

function Get-RepoRoot {
    $scriptDir = Split-Path -Parent $PSCommandPath
    return (Split-Path -Parent $scriptDir)
}

function Test-CommandExists {
    param([string]$Command)
    return [bool](Get-Command $Command -ErrorAction SilentlyContinue)
}

function Read-TextFileSafe {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return "" }
    return ((Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue) -as [string]).Trim()
}

function Ensure-Directory {
    param([string]$Path)
    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path | Out-Null }
}

function Get-ApiKey {
    param([string]$KeyFile)

    $key = Read-TextFileSafe $KeyFile
    $missing = [string]::IsNullOrWhiteSpace($key) -or $key -match "PASTE_" -or $key -match "YOUR_" -or $key -match "sk-your"

    if (-not $missing) { return $key }

    Write-Warn "OpenCode Zen API key is missing."
    Write-Host "Key file: $KeyFile" -ForegroundColor Yellow
    $secure = Read-Host "Paste your OpenCode Zen API key" -AsSecureString

    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)

    if ([string]::IsNullOrWhiteSpace($plain)) { throw "No API key provided." }

    Ensure-Directory (Split-Path -Parent $KeyFile)
    Set-Content -LiteralPath $KeyFile -Value $plain -Encoding UTF8
    Write-Ok "Saved API key for next time."
    return $plain.Trim()
}

function Resolve-ProjectDir {
    param([string]$ProjectDirParam, [string]$ProjectFile)

    if (-not [string]::IsNullOrWhiteSpace($ProjectDirParam)) {
        return (Resolve-Path -LiteralPath $ProjectDirParam).Path
    }

    $saved = Read-TextFileSafe $ProjectFile
    $missing = [string]::IsNullOrWhiteSpace($saved) -or $saved -match "PASTE_" -or -not (Test-Path $saved)

    if (-not $missing) {
        return (Resolve-Path -LiteralPath $saved).Path
    }

    Write-Warn "Project path is missing or invalid."
    Write-Host "Project path file: $ProjectFile" -ForegroundColor Yellow
    $entered = Read-Host "Paste your project folder path"

    if ([string]::IsNullOrWhiteSpace($entered) -or -not (Test-Path $entered)) {
        throw "Invalid project folder path."
    }

    Ensure-Directory (Split-Path -Parent $ProjectFile)
    Set-Content -LiteralPath $ProjectFile -Value $entered -Encoding UTF8

    Write-Ok "Saved project path for next time."
    return (Resolve-Path -LiteralPath $entered).Path
}

function Stop-ProcessOnPort {
    param([int]$PortToStop)

    Write-Info "Checking for old local proxy on port ${PortToStop}..."

    $processIds = @()

    try {
        $connections = Get-NetTCPConnection -LocalPort $PortToStop -ErrorAction SilentlyContinue |
            Where-Object { $_.State -eq "Listen" -or $_.State -eq "Established" }
        if ($connections) {
            $processIds += $connections | Select-Object -ExpandProperty OwningProcess
        }
    } catch {}

    if (-not $processIds -or $processIds.Count -eq 0) {
        try {
            $netstatLines = netstat -ano | Select-String "LISTENING" | Select-String ":$PortToStop\s"
            foreach ($line in $netstatLines) {
                if ($line.Line -match "\s+(\d+)\s*$") { $processIds += [int]$Matches[1] }
            }
        } catch {}
    }

    $processIds = $processIds | Where-Object { $_ -and $_ -ne 0 -and $_ -ne $PID } | Sort-Object -Unique

    if (-not $processIds -or $processIds.Count -eq 0) {
        Write-Ok "No old proxy found on port ${PortToStop}."
        return
    }

    foreach ($processId in $processIds) {
        try {
            $proc = Get-Process -Id $processId -ErrorAction SilentlyContinue
            if ($proc) {
                Write-Warn "Stopping old proxy process on port ${PortToStop}: PID $processId ($($proc.ProcessName))"
                Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
            }
        } catch {
            Write-Warn "Could not stop PID ${processId}: $($_.Exception.Message)"
        }
    }

    Start-Sleep -Seconds 1
}

function Wait-ForPort {
    param([int]$PortToCheck, [int]$TimeoutSeconds = 45)

    Write-Info "Waiting for local proxy on http://127.0.0.1:${PortToCheck} ..."

    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)

    while ((Get-Date) -lt $deadline) {
        try {
            $client = New-Object System.Net.Sockets.TcpClient
            $iar = $client.BeginConnect("127.0.0.1", $PortToCheck, $null, $null)
            $success = $iar.AsyncWaitHandle.WaitOne(1000, $false)

            if ($success -and $client.Connected) {
                $client.EndConnect($iar)
                $client.Close()
                Write-Ok "Proxy is listening on port ${PortToCheck}."
                return $true
            }

            $client.Close()
        } catch {
            Start-Sleep -Milliseconds 500
        }
    }

    return $false
}

function Ensure-ProxyRepo {
    param([string]$RepoUrl, [string]$RepoDir, [bool]$SkipInstall)

    if (-not (Test-Path $RepoDir)) {
        Write-Info "Cloning proxy repo..."
        git clone $RepoUrl $RepoDir
    } else {
        Write-Ok "Proxy repo already exists: $RepoDir"
    }

    if (-not $SkipInstall) {
        Push-Location $RepoDir
        try {
            Write-Info "Installing proxy dependencies with npm install..."
            npm install
        } finally {
            Pop-Location
        }
    }
}

function Start-LocalProxy {
    param([string]$RepoDir, [int]$ProxyPort)

    $escapedRepo = $RepoDir -replace "'", "''"
    $proxyCommand = @"
`$Host.UI.RawUI.WindowTitle = 'OpenCode Zen Local Proxy - port $ProxyPort'
Set-Location -LiteralPath '$escapedRepo'
npx wrangler dev --port $ProxyPort
"@

    Write-Info "Starting local proxy in a new PowerShell window..."
    Start-Process -FilePath "powershell.exe" -ArgumentList @(
        "-NoExit",
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-Command",
        $proxyCommand
    ) | Out-Null
}

$RepoRoot = Get-RepoRoot
$ConfigDir = Join-Path $RepoRoot "config"
$SecretsDir = Join-Path $RepoRoot "secrets"

$ProjectFile = Join-Path $ConfigDir "project-path.txt"
$ProxyDirFile = Join-Path $ConfigDir "proxy-dir.txt"
$PermissionFile = Join-Path $ConfigDir "permission-mode.txt"
$KeyFile = Join-Path $SecretsDir "opencode-zen-api-key.txt"

Ensure-Directory $ConfigDir
Ensure-Directory $SecretsDir

if (-not (Test-CommandExists "git")) { throw "Git was not found in PATH. Install Git for Windows and reopen the terminal." }
if (-not (Test-CommandExists "npm")) { throw "Node.js/npm was not found in PATH. Install Node.js LTS and reopen the terminal." }
if (-not (Test-CommandExists "claude")) { throw "Claude Code CLI was not found. Install it with: npm install -g @anthropic-ai/claude-code" }

if ([string]::IsNullOrWhiteSpace($ProxyDir)) {
    $savedProxyDir = Read-TextFileSafe $ProxyDirFile
    if (-not [string]::IsNullOrWhiteSpace($savedProxyDir) -and $savedProxyDir -notmatch "PASTE_") {
        $ProxyDir = [Environment]::ExpandEnvironmentVariables($savedProxyDir)
    } else {
        $ProxyDir = Join-Path $env:USERPROFILE "opencode-cowork-proxy"
    }
}

if ([string]::IsNullOrWhiteSpace($PermissionMode)) {
    $savedPermission = Read-TextFileSafe $PermissionFile
    if ([string]::IsNullOrWhiteSpace($savedPermission) -or $savedPermission -match "PASTE_") {
        $PermissionMode = "default"
    } else {
        $PermissionMode = $savedPermission
    }
}

$PermissionMode = $PermissionMode.Trim()

if ($PermissionMode -notin @("default", "auto", "bypassPermissions")) {
    Write-Warn "Unknown permission mode '$PermissionMode'. Falling back to default."
    $PermissionMode = "default"
}

$ResolvedProjectDir = Resolve-ProjectDir -ProjectDirParam $ProjectDir -ProjectFile $ProjectFile
$ApiKey = Get-ApiKey -KeyFile $KeyFile

Write-Host ""
Write-Host "============================================================" -ForegroundColor DarkGray
Write-Host "  Starting Claude Code with OpenCode Zen" -ForegroundColor Cyan
Write-Host "============================================================" -ForegroundColor DarkGray
Write-Host ""
Write-Host "Model:          $Model" -ForegroundColor Yellow
Write-Host "Project:        $ResolvedProjectDir" -ForegroundColor Yellow
Write-Host "Proxy port:     $Port" -ForegroundColor Yellow
Write-Host "Permission:     $PermissionMode" -ForegroundColor Yellow
Write-Host ""

if (-not $NoKillOldProxy) {
    Stop-ProcessOnPort -PortToStop $Port
}

Ensure-ProxyRepo -RepoUrl $ProxyRepoUrl -RepoDir $ProxyDir -SkipInstall:$NoInstall
Start-LocalProxy -RepoDir $ProxyDir -ProxyPort $Port

if (-not (Wait-ForPort -PortToCheck $Port -TimeoutSeconds 45)) {
    throw "Proxy did not start on port $Port. Check the proxy PowerShell window for errors."
}

$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:$Port/zen/$Model"
$env:ANTHROPIC_AUTH_TOKEN = $ApiKey
$env:ANTHROPIC_API_KEY = ""
$env:ANTHROPIC_MODEL = "claude-sonnet-4-5-20250514"

Set-Location -LiteralPath $ResolvedProjectDir

Write-Host ""
Write-Ok "Claude Code will use:"
Write-Host "  $env:ANTHROPIC_BASE_URL" -ForegroundColor Green
Write-Host ""
Write-Info "Launching Claude Code inside project folder..."
Write-Host ""

$claudeArgs = @()

if ($PermissionMode -ne "default") {
    $claudeArgs += @("--permission-mode", $PermissionMode)
}

& claude @claudeArgs
