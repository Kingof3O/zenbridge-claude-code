$Root = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
& (Join-Path $Root "scripts\Start-Claude-OpenCode-Local.ps1") -Model "minimax-m3-free"
