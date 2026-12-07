@echo off
setlocal
set "GODOT=%~dp0.local\godot\Godot_v4.7-stable_win64.exe"
if not exist "%GODOT%" (
  echo [ERROR] The project-local Godot editor is missing from .local\godot.
  pause
  exit /b 1
)
call "%~dp0tools\local_environment.cmd"
"%GODOT%" --editor --path "%~dp0godot" %*
exit /b %errorlevel%
