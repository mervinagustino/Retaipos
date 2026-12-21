@echo off
setlocal EnableExtensions
set "REPO=mervinagustino/retail-pos-apk-builder"
set "WORK_DIR=%USERPROFILE%\RetailPOSCloudBuild"

echo ============================================================
echo Retail POS - cloud APK build (no local emulator/Android SDK)
echo ============================================================

where gh >nul 2>nul
if errorlevel 1 (
  echo ERROR: GitHub CLI (gh) is not installed.
  echo Install GitHub CLI, then run: gh auth login
  goto :fail
)
where git >nul 2>nul
if errorlevel 1 (
  echo ERROR: Git for Windows is not installed.
  goto :fail
)

gh auth status >nul 2>nul
if errorlevel 1 (
  echo First-time setup: sign in to your GitHub account.
  gh auth login
  if errorlevel 1 goto :fail
)

if not exist "%WORK_DIR%\.git" (
  echo Downloading the private project for the first time...
  gh repo clone %REPO% "%WORK_DIR%"
  if errorlevel 1 goto :fail
) else (
  echo Updating the local source copy...
  git -C "%WORK_DIR%" pull --ff-only origin main
  if errorlevel 1 goto :fail
)

set "FLAVOR=owner"
echo.
echo Available APKs: owner, admin, customer, all
set /p "FLAVOR=Choose flavor [owner]: "
if not defined FLAVOR set "FLAVOR=owner"

where py >nul 2>nul
if not errorlevel 1 (
  py -3 "%WORK_DIR%\trigger_download_apk.py" --repo %REPO% --flavor "%FLAVOR%"
  if errorlevel 1 goto :fail
  goto :success
)
where python >nul 2>nul
if errorlevel 1 (
  echo ERROR: Python 3 is not installed or is not on PATH.
  goto :fail
)
python "%WORK_DIR%\trigger_download_apk.py" --repo %REPO% --flavor "%FLAVOR%"
if errorlevel 1 goto :fail

:success
echo.
echo APK was downloaded under your Downloads\RetailPOS_APKs folder.
echo This sideload APK uses debug signing. It is for testing, not Play Store release.
pause
exit /b 0

:fail
echo.
echo FAILED. Check the message above and verify GitHub access and internet connection.
pause
exit /b 1
