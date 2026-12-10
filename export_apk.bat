@echo off
setlocal EnableExtensions
set "PROJECT_DIR=%~dp0app"
set "FLUTTER_COMMAND=%UNISERVE_FLUTTER_BAT%"
if not defined FLUTTER_COMMAND for /f "delims=" %%F in ('where flutter.bat 2^>nul') do if not defined FLUTTER_COMMAND set "FLUTTER_COMMAND=%%F"
if not defined FLUTTER_COMMAND (
  echo Flutter was not found. Add Flutter bin to PATH or set UNISERVE_FLUTTER_BAT.
  exit /b 1
)
if not exist "%PROJECT_DIR%\config\app_config.local.json" (
  echo Copy app\config\app_config.example.json to app_config.local.json and configure your own Supabase project.
  exit /b 2
)
pushd "%PROJECT_DIR%" || exit /b 3
call "%FLUTTER_COMMAND%" pub get
if errorlevel 1 goto :failed
call "%FLUTTER_COMMAND%" build apk --release --dart-define-from-file=config/app_config.local.json
if errorlevel 1 goto :failed
echo APK: %PROJECT_DIR%\build\app\outputs\flutter-apk\app-release.apk
popd
exit /b 0
:failed
set "RESULT=%ERRORLEVEL%"
popd
exit /b %RESULT%
