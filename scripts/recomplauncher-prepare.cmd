@echo off
rem RecompLauncher's setup step (recomplauncher.json "prepare"): builds the game
rem from the player's .cue (the first argument) without a window or questions.
rem Players without RecompLauncher use "Build Thrill Kill.bat" instead.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -RecompLauncher -Cue "%~1"
exit /b %ERRORLEVEL%
