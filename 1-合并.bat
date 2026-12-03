@echo off
rem Double-click: pick a folder, merge all code files into one UTF-8 txt.
set "DIR=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%DIR%merge-mql4.ps1"
echo.
pause
