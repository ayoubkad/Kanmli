@echo off
rem Uninstall Kanmli. What it learned from you stays in %LOCALAPPDATA%\Kanmli.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1"
