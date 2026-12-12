@echo off
rem Install Kanmli (Windows preview): copies it to Program Files (Windows asks for permission),
rem registers the keyboard and adds it to your Arabic keyboards.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
