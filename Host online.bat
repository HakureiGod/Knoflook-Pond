@echo off
rem Hosts Knoflook Pond for everyone on the internet (the website, and friends anywhere).
rem Needs Tailscale installed and signed in: https://tailscale.com/download
rem Double-click this file. Close the window to stop hosting.
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js was not found. Install it from https://nodejs.org and try again.
  pause
  exit /b 1
)

node tools\host_online.mjs
pause
