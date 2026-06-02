$Root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
& (Join-Path $Root "scripts\Start-Claude-OpenCode-Local.ps1") -Model "mimo-v2.5-free"
