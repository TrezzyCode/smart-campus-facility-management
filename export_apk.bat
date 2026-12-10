@echo off
setlocal EnableExtensions
set "EXPORT_ARGS=%*"
if defined EXPORT_ARGS set "EXPORT_ARGS=%EXPORT_ARGS:--no-pause=-NoPause%"
set "EXPORT_NO_PAUSE="
for %%A in (%EXPORT_ARGS%) do if /I "%%~A"=="-NoPause" set "EXPORT_NO_PAUSE=1"
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\export_apk.ps1" -BatchLauncher %EXPORT_ARGS%
set "EXPORT_RESULT=%ERRORLEVEL%"
if not defined EXPORT_NO_PAUSE (
  echo.
  echo Press any key to close...
  pause >nul
)
exit /b %EXPORT_RESULT%
