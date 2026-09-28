@echo off
rem Windows entry point for the Makefile targets: .\make up, .\make help, ...
rem Runs scripts\make.ps1 without changing the machine-wide execution policy.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\make.ps1" %*
exit /b %ERRORLEVEL%
