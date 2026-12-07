@echo off
rem Launch the game itself; pass --editor to open the project editor instead.
rem Keep this file ASCII-only so cmd.exe can parse it with any Windows codepage.
setlocal enabledelayedexpansion
set "GODOT=%GODOT_BIN%"
if defined GODOT (
  if exist "%GODOT%" goto :run
  set "GODOT="
)

for %%P in (
  "%~dp0.local\godot\Godot_v4.7-stable_win64_console.exe"
  "%~dp0.local\godot\Godot_v4.7-stable_win64.exe"
  "E:\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64_console.exe"
  "E:\Godot_v4.7-stable_win64.exe\Godot_v4.7-stable_win64.exe"
  "D:\Godot\Godot_v4.7-stable_win64.exe"
  "C:\Godot\Godot_v4.7-stable_win64.exe"
) do (
  if exist %%P if not defined GODOT set "GODOT=%%~P"
)
if not defined GODOT for /f "delims=" %%W in ('where godot 2^>nul') do (
  if not defined GODOT set "GODOT=%%W"
)
if not defined GODOT (
  echo [ERROR] Godot 4.7 not found.
  echo Place the portable editor in .local\godot, or set GODOT_BIN.
  pause
  exit /b 1
)

:run
for %%P in ("%GODOT%") do set "GODOT_PARENT=%%~dpP"
for %%P in ("%~dp0.local\godot") do set "LOCAL_GODOT_DIR=%%~fP"
if /i "%GODOT_PARENT%"=="%LOCAL_GODOT_DIR%\" call "%~dp0tools\local_environment.cmd"
cd /d "%~dp0godot"
echo Launching game with: "%GODOT%"
"%GODOT%" --path . %*
exit /b %errorlevel%
