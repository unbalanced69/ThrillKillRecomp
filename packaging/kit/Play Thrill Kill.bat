@echo off
rem Starts the Thrill Kill you built with "Build Thrill Kill.bat".
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ThrillKill.ps1" %*
if errorlevel 1 pause
