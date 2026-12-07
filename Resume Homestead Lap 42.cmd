@echo off
setlocal
set "OVAL_RACER_ENGINE=%~1"
if not defined OVAL_RACER_ENGINE set "OVAL_RACER_ENGINE=%USERPROFILE%\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if not exist "%OVAL_RACER_ENGINE%" (
    echo Godot executable not found. Pass the path to Godot as the first argument.
    pause
    exit /b 1
)
"%OVAL_RACER_ENGINE%" --path "%~dp0." --rendering-method mobile --rendering-driver vulkan --script res://tools/homestead_resume.gd
if errorlevel 1 pause
