@echo off
setlocal EnableExtensions
set "EXPORT_ARGS=%*"
set "EXPORT_ARGS=%EXPORT_ARGS:--no-pause=-NoPause%"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\export_apk.ps1" %EXPORT_ARGS%
exit /b %ERRORLEVEL%
