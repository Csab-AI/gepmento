@echo off
chcp 65001 >nul
title Masodik rajt - antiX masolasa a pendrive-ra
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0antix_pendrivera.ps1"
pause
