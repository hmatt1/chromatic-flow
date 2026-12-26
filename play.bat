@echo off
rem Starts the game on Windows with every level open. A double click is enough.
set LOVE=%~dp0..\love\install\love.exe
if not exist "%LOVE%" set LOVE=C:\Program Files\LOVE\love.exe
start "" "%LOVE%" "%~dp0." --all
