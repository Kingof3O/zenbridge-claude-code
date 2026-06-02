[CmdletBinding()]
param([int]$Port = 8787)

$ErrorActionPreference = "Continue"

function Write-Info { param([string]$Message) Write-Host "[INFO] $Message" -ForegroundColor Cyan }
function Write-Ok { param([string]$Message) Write-Host "[OK] $Message" -ForegroundColor Green }
function Write-Warn { param([string]$Message) Write-Host "[WARN] $Message" -ForegroundColor Yellow }

Write-Info "Looking for processes using port ${Port}..."

$processIds = @()

try {
    $connections = Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue |
        Where-Object { $_.State -eq "Listen" -or $_.State -eq "Established" }

    if ($connections) {
        $processIds += $connections | Select-Object -ExpandProperty OwningProcess
    }
} catch {}

if (-not $processIds -or $processIds.Count -eq 0) {
    try {
        $netstatLines = netstat -ano | Select-String "LISTENING" | Select-String ":$Port\s"
        foreach ($line in $netstatLines) {
            if ($line.Line -match "\s+(\d+)\s*$") {
                $processIds += [int]$Matches[1]
            }
        }
    } catch {}
}

$processIds = $processIds | Where-Object { $_ -and $_ -ne 0 -and $_ -ne $PID } | Sort-Object -Unique

if (-not $processIds -or $processIds.Count -eq 0) {
    Write-Ok "No process found on port ${Port}."
    exit 0
}

foreach ($processId in $processIds) {
    try {
        $proc = Get-Process -Id $processId -ErrorAction SilentlyContinue
        if ($proc) {
            Write-Warn "Stopping PID $processId ($($proc.ProcessName)) on port ${Port}..."
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Write-Warn "Could not stop PID ${processId}: $($_.Exception.Message)"
    }
}

Write-Ok "Done."
