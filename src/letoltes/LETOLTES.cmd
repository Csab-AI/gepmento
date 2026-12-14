@echo off
rem Gepmento - letoltes a pendrive-ra. A munkat a letoltes.ps1 vegzi (szoveges fajl, Jegyzettombben megnezheted).
chcp 65001 >nul
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0letoltes.ps1"
echo.
echo Az ablakot barmelyik billentyuvel bezarhatod.
pause >nul
