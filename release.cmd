@echo off
rem Double-click to cut a release, see "Cut a playtest build" in README.md. Arguments go to tools\release.ps1.
set "ARGS=%*"
if defined ARGS goto run
choice /c WNQ /m "Release: [W]ait for open PRs first, release main [N]ow, or [Q]uit"
if errorlevel 3 exit /b 0
if errorlevel 2 set "ARGS=-NoWait"
:run
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\release.ps1" %ARGS%
pause
