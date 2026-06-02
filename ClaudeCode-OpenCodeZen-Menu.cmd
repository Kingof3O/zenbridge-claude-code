@echo off
setlocal EnableExtensions

set "ROOT=%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%ROOT%scripts\Menu.ps1"

pause
