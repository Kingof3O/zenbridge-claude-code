[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$ConfigDir = Join-Path $Root "config"
$SecretsDir = Join-Path $Root "secrets"
$ModelsFile = Join-Path $ConfigDir "models.json"
$ModelsSourceFile = Join-Path $ConfigDir "models-source-url.txt"
$ProjectPathFile = Join-Path $ConfigDir "project-path.txt"
$PermissionFile = Join-Path $ConfigDir "permission-mode.txt"
$KeyFile = Join-Path $SecretsDir "opencode-zen-api-key.txt"

function Ensure-BaseFiles {
    if (-not (Test-Path $ConfigDir)) { New-Item -ItemType Directory -Path $ConfigDir | Out-Null }
    if (-not (Test-Path $SecretsDir)) { New-Item -ItemType Directory -Path $SecretsDir | Out-Null }

    if (-not (Test-Path $ModelsFile)) {
        @'
[
  {
    "id": "big-pickle",
    "name": "Big Pickle",
    "free": true,
    "enabled": true
  },
  {
    "id": "deepseek-v4-flash-free",
    "name": "DeepSeek V4 Flash Free",
    "free": true,
    "enabled": true
  },
  {
    "id": "mimo-v2.5-free",
    "name": "MiMo V2.5 Free",
    "free": true,
    "enabled": true
  },
  {
    "id": "minimax-m3-free",
    "name": "MiniMax M3 Free",
    "free": true,
    "enabled": true
  },
  {
    "id": "nemotron-3-super-free",
    "name": "Nemotron 3 Super Free",
    "free": true,
    "enabled": true
  }
]
'@ | Set-Content -LiteralPath $ModelsFile -Encoding UTF8
    }

    if (-not (Test-Path $ProjectPathFile)) {
        "PASTE_YOUR_PROJECT_PATH_HERE" | Set-Content -LiteralPath $ProjectPathFile -Encoding UTF8
    }

    if (-not (Test-Path $PermissionFile)) {
        "default" | Set-Content -LiteralPath $PermissionFile -Encoding UTF8
    }

    if (-not (Test-Path $KeyFile)) {
        "PASTE_YOUR_OPENCODE_ZEN_API_KEY_HERE" | Set-Content -LiteralPath $KeyFile -Encoding UTF8
    }
}

function Read-TextSafe {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return "" }
    return ((Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue) -as [string]).Trim()
}

function Read-Models {
    Ensure-BaseFiles

    try {
        $json = Get-Content -LiteralPath $ModelsFile -Raw
        $models = @($json | ConvertFrom-Json)

        $fixed = @()
        foreach ($model in $models) {
            if ([string]::IsNullOrWhiteSpace($model.id)) { continue }

            if ([string]::IsNullOrWhiteSpace($model.name)) {
                $model | Add-Member -NotePropertyName name -NotePropertyValue $model.id -Force
            }

            if ($null -eq $model.PSObject.Properties["enabled"]) {
                $model | Add-Member -NotePropertyName enabled -NotePropertyValue $true -Force
            }

            if ($null -eq $model.PSObject.Properties["free"]) {
                $model | Add-Member -NotePropertyName free -NotePropertyValue $true -Force
            }

            $fixed += $model
        }

        return @($fixed)
    } catch {
        Write-Host ""
        Write-Host "Could not read config\models.json." -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
        Write-Host ""
        Read-Host "Press Enter to continue"
        return @()
    }
}

function Save-Models {
    param([array]$Models)

    $Models |
        Select-Object id, name, free, enabled |
        ConvertTo-Json -Depth 6 |
        Set-Content -LiteralPath $ModelsFile -Encoding UTF8
}

function Show-Header {
    Clear-Host
    Write-Host "============================================================" -ForegroundColor DarkGray
    Write-Host "  Claude Code + OpenCode Zen Local Launcher" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkGray
    Write-Host ""

    Write-Host "Project path:" -ForegroundColor Yellow
    Write-Host "  $(Read-TextSafe $ProjectPathFile)"
    Write-Host ""

    Write-Host "Permission mode:" -ForegroundColor Yellow
    Write-Host "  $(Read-TextSafe $PermissionFile)"
    Write-Host ""
}

function Show-ModelTable {
    param([array]$Models)

    $enabledModels = @($Models | Where-Object { $_.enabled -eq $true })

    Write-Host "Models:" -ForegroundColor Yellow

    if ($enabledModels.Count -eq 0) {
        Write-Host "  No enabled models. Add or enable a model first." -ForegroundColor Red
        return @()
    }

    for ($i = 0; $i -lt $enabledModels.Count; $i++) {
        $model = $enabledModels[$i]
        $freeLabel = ""
        if ($model.free -eq $true) { $freeLabel = " [free]" }
        "{0,3}. {1,-32} {2}{3}" -f ($i + 1), $model.name, $model.id, $freeLabel | Write-Host
    }

    return $enabledModels
}

function Start-SelectedModel {
    param([string]$ModelId)

    Clear-Host
    Write-Host "============================================================" -ForegroundColor DarkGray
    Write-Host "  Starting Claude Code with OpenCode Zen" -ForegroundColor Cyan
    Write-Host "============================================================" -ForegroundColor DarkGray
    Write-Host ""
    Write-Host "Model: $ModelId" -ForegroundColor Yellow
    Write-Host ""

    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root "scripts\Start-Claude-OpenCode-Local.ps1") -Model $ModelId

    Write-Host ""
    Write-Host "Claude Code exited." -ForegroundColor Yellow
    Read-Host "Press Enter to return to menu"
}

function Change-ProjectPath {
    Show-Header
    Write-Host "Change saved project path" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Current:"
    Write-Host "  $(Read-TextSafe $ProjectPathFile)"
    Write-Host ""
    $value = Read-Host "New project path"

    if ([string]::IsNullOrWhiteSpace($value)) { return }

    $value | Set-Content -LiteralPath $ProjectPathFile -Encoding UTF8
    Write-Host ""
    Write-Host "Saved." -ForegroundColor Green
    Read-Host "Press Enter to continue"
}

function Change-ApiKey {
    Show-Header
    Write-Host "Change saved OpenCode Zen API key" -ForegroundColor Cyan
    Write-Host ""
    $value = Read-Host "Paste API key"

    if ([string]::IsNullOrWhiteSpace($value)) { return }

    $value | Set-Content -LiteralPath $KeyFile -Encoding UTF8
    Write-Host ""
    Write-Host "Saved." -ForegroundColor Green
    Read-Host "Press Enter to continue"
}

function Change-PermissionMode {
    while ($true) {
        Show-Header
        Write-Host "Change Claude Code permission mode" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "1. default            Normal prompts"
        Write-Host "2. auto               Claude Code auto mode"
        Write-Host "3. bypassPermissions  Full auto-accept; trusted projects only"
        Write-Host "0. Back"
        Write-Host ""
        $choice = Read-Host "Select"

        switch ($choice) {
            "1" { "default" | Set-Content -LiteralPath $PermissionFile -Encoding UTF8; return }
            "2" { "auto" | Set-Content -LiteralPath $PermissionFile -Encoding UTF8; return }
            "3" { "bypassPermissions" | Set-Content -LiteralPath $PermissionFile -Encoding UTF8; return }
            "0" { return }
        }
    }
}

function Add-Model {
    $models = Read-Models

    Show-Header
    Write-Host "Add custom model" -ForegroundColor Cyan
    Write-Host ""

    $name = Read-Host "Display name"
    if ([string]::IsNullOrWhiteSpace($name)) { return }

    $id = Read-Host "Model ID, for example kimi-k2-free"
    if ([string]::IsNullOrWhiteSpace($id)) { return }

    if ($models.id -contains $id) {
        Write-Host ""
        Write-Host "Model already exists: $id" -ForegroundColor Yellow
        Read-Host "Press Enter to continue"
        return
    }

    $freeInput = Read-Host "Is it free? y/n [y]"
    $isFree = $true
    if ($freeInput -match "^(n|no)$") { $isFree = $false }

    $newModel = [PSCustomObject]@{
        id = $id.Trim()
        name = $name.Trim()
        free = $isFree
        enabled = $true
    }

    $models += $newModel
    Save-Models -Models $models

    Write-Host ""
    Write-Host "Added model: $($newModel.name) ($($newModel.id))" -ForegroundColor Green
    Read-Host "Press Enter to continue"
}

function Remove-Model {
    $models = Read-Models

    while ($true) {
        Show-Header
        Write-Host "Remove model" -ForegroundColor Cyan
        Write-Host ""

        for ($i = 0; $i -lt $models.Count; $i++) {
            "{0,3}. {1,-32} {2}" -f ($i + 1), $models[$i].name, $models[$i].id | Write-Host
        }

        Write-Host "  0. Back"
        Write-Host ""
        $choice = Read-Host "Select model to remove"

        if ($choice -eq "0") { return }

        $index = 0
        if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $models.Count) {
            $selected = $models[$index - 1]
            $confirm = Read-Host "Remove '$($selected.name)'? y/n"
            if ($confirm -match "^(y|yes)$") {
                $models = @($models | Where-Object { $_.id -ne $selected.id })
                Save-Models -Models $models
                Write-Host ""
                Write-Host "Removed." -ForegroundColor Green
                Read-Host "Press Enter to continue"
            }
            return
        }
    }
}

function Toggle-Model {
    $models = Read-Models

    while ($true) {
        Show-Header
        Write-Host "Enable / disable model" -ForegroundColor Cyan
        Write-Host ""

        for ($i = 0; $i -lt $models.Count; $i++) {
            $state = "disabled"
            if ($models[$i].enabled -eq $true) { $state = "enabled" }
            "{0,3}. {1,-32} {2,-32} [{3}]" -f ($i + 1), $models[$i].name, $models[$i].id, $state | Write-Host
        }

        Write-Host "  0. Back"
        Write-Host ""
        $choice = Read-Host "Select model"

        if ($choice -eq "0") { return }

        $index = 0
        if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $models.Count) {
            $models[$index - 1].enabled = -not [bool]$models[$index - 1].enabled
            Save-Models -Models $models
            return
        }
    }
}

function Update-ModelsFromGitHub {
    Show-Header
    Write-Host "Update models from GitHub/raw URL" -ForegroundColor Cyan
    Write-Host ""

    $url = Read-TextSafe $ModelsSourceFile
    if ([string]::IsNullOrWhiteSpace($url) -or $url -match "PASTE_") {
        Write-Host "No model source URL saved." -ForegroundColor Yellow
        Write-Host ""
        $url = Read-Host "Paste raw models.json URL"
        if ([string]::IsNullOrWhiteSpace($url)) { return }
        $url | Set-Content -LiteralPath $ModelsSourceFile -Encoding UTF8
    } else {
        Write-Host "Current source:"
        Write-Host "  $url"
        Write-Host ""
        $change = Read-Host "Use this URL? y/n [y]"
        if ($change -match "^(n|no)$") {
            $url = Read-Host "Paste new raw models.json URL"
            if ([string]::IsNullOrWhiteSpace($url)) { return }
            $url | Set-Content -LiteralPath $ModelsSourceFile -Encoding UTF8
        }
    }

    try {
        Write-Host ""
        Write-Host "Downloading models..." -ForegroundColor Cyan
        $downloaded = Invoke-RestMethod -Uri $url -Method Get -TimeoutSec 30
        $items = @($downloaded)

        if ($items.Count -eq 0) {
            throw "Downloaded model list is empty."
        }

        $normalized = @()
        foreach ($item in $items) {
            if ([string]::IsNullOrWhiteSpace($item.id)) { continue }
            $normalized += [PSCustomObject]@{
                id = [string]$item.id
                name = if ([string]::IsNullOrWhiteSpace($item.name)) { [string]$item.id } else { [string]$item.name }
                free = if ($null -eq $item.free) { $true } else { [bool]$item.free }
                enabled = if ($null -eq $item.enabled) { $true } else { [bool]$item.enabled }
            }
        }

        if ($normalized.Count -eq 0) {
            throw "No valid models found in downloaded JSON."
        }

        Save-Models -Models $normalized

        Write-Host ""
        Write-Host "Updated models.json with $($normalized.Count) models." -ForegroundColor Green
    } catch {
        Write-Host ""
        Write-Host "Could not update models." -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
    }

    Read-Host "Press Enter to continue"
}

function Try-FetchModelsFromOpenCode {
    Show-Header
    Write-Host "Experimental: fetch models from OpenCode Zen API" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "This depends on provider/API behavior and may fail."
    Write-Host "If it fails, keep using manual add/remove or GitHub raw update."
    Write-Host ""

    $apiKey = Read-TextSafe $KeyFile
    if ([string]::IsNullOrWhiteSpace($apiKey) -or $apiKey -match "PASTE_") {
        $apiKey = Read-Host "Paste OpenCode Zen API key"
        if ([string]::IsNullOrWhiteSpace($apiKey)) { return }
    }

    $url = "https://opencode.ai/zen/v1/models"

    try {
        $headers = @{ Authorization = "Bearer $apiKey" }
        $response = Invoke-RestMethod -Uri $url -Headers $headers -Method Get -TimeoutSec 30

        $rawModels = @()

        if ($response.data) {
            $rawModels = @($response.data)
        } elseif ($response.models) {
            $rawModels = @($response.models)
        } elseif ($response -is [array]) {
            $rawModels = @($response)
        }

        if ($rawModels.Count -eq 0) {
            throw "No model array found in API response."
        }

        $normalized = @()
        foreach ($model in $rawModels) {
            $id = $model.id
            if ([string]::IsNullOrWhiteSpace($id)) { $id = $model.name }
            if ([string]::IsNullOrWhiteSpace($id)) { continue }

            $name = $model.name
            if ([string]::IsNullOrWhiteSpace($name)) { $name = $id }

            $isFree = $false
            $text = "$id $name"
            if ($text -match "free") { $isFree = $true }

            $normalized += [PSCustomObject]@{
                id = [string]$id
                name = [string]$name
                free = $isFree
                enabled = $true
            }
        }

        if ($normalized.Count -eq 0) {
            throw "No valid models found."
        }

        Save-Models -Models $normalized

        Write-Host ""
        Write-Host "Fetched and saved $($normalized.Count) models." -ForegroundColor Green
    } catch {
        Write-Host ""
        Write-Host "Fetch failed." -ForegroundColor Red
        Write-Host $_.Exception.Message -ForegroundColor Red
        Write-Host ""
        Write-Host "This is optional. Manual model management still works." -ForegroundColor Yellow
    }

    Read-Host "Press Enter to continue"
}

function Stop-Proxy {
    Show-Header
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Root "scripts\Stop-OpenCodeProxy.ps1")
    Read-Host "Press Enter to continue"
}

function Show-Settings {
    Show-Header
    Write-Host "Current settings" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Models file:"
    Write-Host "  $ModelsFile"
    Write-Host ""
    Write-Host "API key file:"
    Write-Host "  $KeyFile"
    Write-Host ""
    Write-Host "Model update source:"
    $source = Read-TextSafe $ModelsSourceFile
    if ([string]::IsNullOrWhiteSpace($source)) { $source = "(not set)" }
    Write-Host "  $source"
    Write-Host ""
    Read-Host "Press Enter to continue"
}

Ensure-BaseFiles

while ($true) {
    $models = Read-Models
    Show-Header
    $enabledModels = Show-ModelTable -Models $models

    Write-Host ""
    Write-Host "Tools:" -ForegroundColor Yellow
    Write-Host "  A. Add custom model"
    Write-Host "  R. Remove model"
    Write-Host "  E. Enable/disable model"
    Write-Host "  U. Update models from GitHub/raw URL"
    Write-Host "  F. Try fetch models from OpenCode Zen API"
    Write-Host "  P. Change project path"
    Write-Host "  K. Change API key"
    Write-Host "  M. Change permission mode"
    Write-Host "  S. Stop local proxy"
    Write-Host "  I. Show current settings"
    Write-Host "  0. Exit"
    Write-Host ""

    $choice = Read-Host "Select model number or tool"

    if ($choice -eq "0") { break }

    $index = 0
    if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $enabledModels.Count) {
        Start-SelectedModel -ModelId $enabledModels[$index - 1].id
        continue
    }

    switch ($choice.ToUpperInvariant()) {
        "A" { Add-Model }
        "R" { Remove-Model }
        "E" { Toggle-Model }
        "U" { Update-ModelsFromGitHub }
        "F" { Try-FetchModelsFromOpenCode }
        "P" { Change-ProjectPath }
        "K" { Change-ApiKey }
        "M" { Change-PermissionMode }
        "S" { Stop-Proxy }
        "I" { Show-Settings }
    }
}
