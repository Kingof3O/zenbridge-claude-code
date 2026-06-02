@echo off
set "ROOT=%~dp0\..\"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%scripts\Start-Claude-OpenCode-Local.ps1" -Model "minimax-m3-free"
pause
