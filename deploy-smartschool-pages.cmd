@echo off
REM Deploy the public marketing site (site/) to Cloudflare Pages.
REM Live host: https://smartschool.majobridge.com
REM Do NOT use this for the Flutter school app (that is mayabela).

set "NODE_DIR=C:\Program Files\nodejs"
set "NPM_DIR=%APPDATA%\npm"
set "PATH=%NODE_DIR%;%NPM_DIR%;%PATH%"

cd /d "%~dp0"

if not exist "%NODE_DIR%\node.exe" (
  echo ERROR: Node.js not found at %NODE_DIR%
  echo Install from https://nodejs.org then run again.
  pause
  exit /b 1
)

if not exist "site\index.html" (
  echo ERROR: site\index.html missing. Run this from the MayaBela repo root.
  pause
  exit /b 1
)

set "PROJECT_NAME=majobridge-smartschool"

echo.
echo === 1/2 Cloudflare login ===
echo If a browser opens, sign in to Cloudflare and approve Wrangler.
echo.
call npx --yes wrangler@4 whoami
if errorlevel 1 (
  echo.
  echo Not logged in. Opening Cloudflare login...
  call npx --yes wrangler@4 login
  if errorlevel 1 (
    echo Login failed.
    pause
    exit /b 1
  )
)

echo.
echo === 2/2 Deploy folder "site" to Pages project "%PROJECT_NAME%" ===
echo If this fails with "not authenticated", wrangler login did not stick.
echo Use Cloudflare dashboard Direct Upload instead (see site\README.md).
echo.
call npx --yes wrangler@4 pages deploy "%cd%\site" --project-name=%PROJECT_NAME% --commit-dirty=true
if errorlevel 1 (
  echo.
  echo Deploy failed.
  echo Create the project once in Cloudflare:
  echo   Workers and Pages - Create - Pages - Direct Upload
  echo   Project name: %PROJECT_NAME%
  echo Then run this script again.
  pause
  exit /b 1
)

echo.
echo ============================================================
echo  Live marketing site:
echo    https://smartschool.majobridge.com
echo    https://smartschool.majobridge.com/#about
echo  Hard-refresh: Ctrl+Shift+R
echo ============================================================
echo.
pause
exit /b 0
