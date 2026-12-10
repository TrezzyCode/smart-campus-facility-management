@echo off
setlocal EnableExtensions
powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\windows_setup.ps1" %*
set "SETUP_RESULT=%ERRORLEVEL%"
if "%~1"=="" (
  echo.
  echo Press any key to close...
  pause >nul
)
exit /b %SETUP_RESULT%
