@echo off
set "ROOT=%~dp0\..\"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%scripts\Start-Claude-OpenCode-Local.ps1" -Model "deepseek-v4-flash-free"
pause
