@echo off
rem Starts the Knoflook Pond server for development: like start_server.bat, but the server also
rem accepts the game's Shift+E shortcut at signposts (travel without the level). Never use this
rem for a server other people play on.
set KP_DEV_UNLOCKS=1
call "%~dp0start_server.bat"
