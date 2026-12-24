@echo off
rem Double-click to build (the first time takes a few minutes) and open Mossfall Tools.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\mossfall-tools\build.ps1" -Run
if errorlevel 1 pause
