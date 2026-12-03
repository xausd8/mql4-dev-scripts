@echo off
rem Double-click: pick the AI reply txt and a destination folder, restore files.
set "DIR=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%DIR%split-mql4.ps1"
echo.
pause
