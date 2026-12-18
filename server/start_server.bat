@echo off
rem Starts the Knoflook Pond server. Double-click this file.
rem The first time it installs the server packages (needs internet, takes a minute).
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js was not found. Install it from https://nodejs.org and try again.
  pause
  exit /b 1
)

if not exist node_modules (
  echo Installing server packages - first time only...
  call npm.cmd install
  if errorlevel 1 (
    echo Installing failed. Scroll up to see why.
    pause
    exit /b 1
  )
)

echo Starting the server. Close this window or press Ctrl+C to stop it.
call npm.cmd start
pause
