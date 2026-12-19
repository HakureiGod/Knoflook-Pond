@echo off
rem Lets a phone on the same Wi-Fi play the web version of Knoflook Pond. Double-click this file.
rem Export the web version in Godot first: Project > Export > Web > Export Project.
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js was not found. Install it from https://nodejs.org and try again.
  pause
  exit /b 1
)

if not exist builds\web mkdir builds\web
node tools\play_on_phone.mjs
pause
