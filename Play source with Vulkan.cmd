@echo off
setlocal
set "OVAL_RACER_ENGINE=%~1"
if not defined OVAL_RACER_ENGINE set "OVAL_RACER_ENGINE=%USERPROFILE%\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if not exist "%OVAL_RACER_ENGINE%" (
    echo Godot executable not found. Pass the path to Godot as the first argument.
    pause
    exit /b 1
)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\start_game_diagnostics.ps1" -GamePath "%OVAL_RACER_ENGINE%" -SourceProject -Vulkan
if errorlevel 1 pause
