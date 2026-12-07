@echo off
rem Called from a launcher with SETLOCAL; changes affect only its child processes.
for %%R in ("%~dp0..") do set "SPRING_HAVEN_PROJECT_ROOT=%%~fR"
set "APPDATA=%SPRING_HAVEN_PROJECT_ROOT%\.local\state\roaming"
set "LOCALAPPDATA=%SPRING_HAVEN_PROJECT_ROOT%\.local\state\local"
set "TEMP=%SPRING_HAVEN_PROJECT_ROOT%\.local\tmp"
set "TMP=%TEMP%"
set "UV_CACHE_DIR=%SPRING_HAVEN_PROJECT_ROOT%\.local\cache\uv"
set "UV_PYTHON_INSTALL_DIR=%SPRING_HAVEN_PROJECT_ROOT%\.local\python"
set "PIP_CACHE_DIR=%SPRING_HAVEN_PROJECT_ROOT%\.local\cache\pip"
for %%D in ("%APPDATA%" "%LOCALAPPDATA%" "%TEMP%") do (
  if not exist "%%~D" mkdir "%%~D"
)
exit /b 0
