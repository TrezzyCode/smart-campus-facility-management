@echo off
setlocal EnableExtensions
title UniServe APK Export

set "NO_PAUSE="
if /I "%~1"=="--no-pause" set "NO_PAUSE=1"

set "PROJECT_DIR=%~dp0app"
set "FLUTTER_BAT=C:\Users\danie\develop\flutter_windows_3.47.9-stable\flutter\bin\flutter.bat"
set "FLUTTER_SDK=C:/Users/danie/develop/flutter_windows_3.47.9-stable/flutter"
set "APK_PATH=%PROJECT_DIR%\build\app\outputs\flutter-apk\app-release.apk"

for /f "delims=" %%I in ('whoami') do set "CURRENT_USER=%%I"
echo Current Windows account: %CURRENT_USER%
echo.

echo %CURRENT_USER% | findstr /I /C:"CodexSandbox" >nul
if not errorlevel 1 (
  echo [ERROR] This script is running inside the Codex sandbox.
  echo Close this window, then double-click export_apk.bat from File Explorer.
  call :finish 10
  exit /b 10
)

if not exist "%PROJECT_DIR%\pubspec.yaml" (
  echo [ERROR] Flutter project not found:
  echo %PROJECT_DIR%
  call :finish 11
  exit /b 11
)

if not exist "%PROJECT_DIR%\config\app_config.local.json" (
  echo [ERROR] Supabase configuration is missing:
  echo %PROJECT_DIR%\config\app_config.local.json
  call :finish 12
  exit /b 12
)

if not exist "%FLUTTER_BAT%" (
  echo [ERROR] Flutter was not found:
  echo %FLUTTER_BAT%
  call :finish 13
  exit /b 13
)

set "ANDROID_USER_HOME=%USERPROFILE%\.android"
set "ANDROID_PREFS_ROOT=%USERPROFILE%"
set "JAVA_TOOL_OPTIONS=-Duser.home=%USERPROFILE%"
set "GRADLE_USER_HOME=%LOCALAPPDATA%\UniServe\gradle"
set "GIT_CONFIG_COUNT=1"
set "GIT_CONFIG_KEY_0=safe.directory"
set "GIT_CONFIG_VALUE_0=%FLUTTER_SDK%"

call :prepare_gradle_cache "%GRADLE_USER_HOME%"
if errorlevel 1 (
  echo [WARN] LocalAppData Gradle cache is not writable.
  echo [WARN] Switching to the current user's temporary folder.
  set "GRADLE_USER_HOME=%TEMP%\UniServe-gradle-cache"
  call :prepare_gradle_cache "%TEMP%\UniServe-gradle-cache"
)
if errorlevel 1 (
  echo [ERROR] Could not create a writable private Gradle cache.
  echo Tried:
  echo   %LOCALAPPDATA%\UniServe\gradle
  echo   %TEMP%\UniServe-gradle-cache
  call :finish 16
  exit /b 16
)
echo Gradle cache: %GRADLE_USER_HOME%
echo.

pushd "%PROJECT_DIR%" || (
  echo [ERROR] Could not open the project directory.
  call :finish 14
  exit /b 14
)

echo [1/3] Cleaning previous build...
call "%FLUTTER_BAT%" clean
if errorlevel 1 goto :build_failed

echo.
echo [2/3] Restoring Flutter packages...
call "%FLUTTER_BAT%" pub get
if errorlevel 1 goto :build_failed

echo.
echo [3/3] Building release APK...
call "%FLUTTER_BAT%" build apk --release --dart-define-from-file="config/app_config.local.json"
if errorlevel 1 goto :build_failed

if not exist "%APK_PATH%" (
  echo [ERROR] Flutter reported success, but the APK was not found.
  popd
  call :finish 15
  exit /b 15
)

popd
echo.
echo ============================================================
echo APK export completed successfully.
echo %APK_PATH%
echo ============================================================
start "" explorer.exe /select,"%APK_PATH%"
call :finish 0
exit /b 0

:build_failed
set "BUILD_EXIT=%ERRORLEVEL%"
popd
echo.
echo ============================================================
echo [ERROR] APK export failed with exit code %BUILD_EXIT%.
echo Review the Flutter or Gradle error shown above.
echo ============================================================
call :finish %BUILD_EXIT%
exit /b %BUILD_EXIT%

:finish
if not defined NO_PAUSE (
  echo.
  pause
)
exit /b %~1

:prepare_gradle_cache
set "CACHE_CANDIDATE=%~1"
if not exist "%CACHE_CANDIDATE%\" mkdir "%CACHE_CANDIDATE%" >nul 2>&1
if not exist "%CACHE_CANDIDATE%\" exit /b 1
copy /y NUL "%CACHE_CANDIDATE%\.uniserve-write-test" >nul 2>&1
if errorlevel 1 exit /b 1
del /q "%CACHE_CANDIDATE%\.uniserve-write-test" >nul 2>&1
exit /b 0
