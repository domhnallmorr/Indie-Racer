@echo off
setlocal
set "SHOWROOM_ENGINE=%~1"
if not defined SHOWROOM_ENGINE set "SHOWROOM_ENGINE=%INDIE_RACER_ENGINE%"
set "SHOWROOM_DEFAULT=%USERPROFILE%\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if not defined SHOWROOM_ENGINE if exist "%SHOWROOM_DEFAULT%" set "SHOWROOM_ENGINE=%SHOWROOM_DEFAULT%"
if not defined SHOWROOM_ENGINE for %%G in (godot.exe godot4.exe) do if not defined SHOWROOM_ENGINE set "SHOWROOM_ENGINE=%%~$PATH:G"
if not exist "%SHOWROOM_ENGINE%" (
    echo Godot 4.7.2 was not found. Pass the full path to Godot as the first argument.
    pause
    exit /b 1
)

pushd "%~dp0" || exit /b 1
set "SHOWROOM_IMPORT="
for %%R in (
    open_wheel.glb-*.scn
    dallara_nose.glb-*.scn
    dallara_2001_nose.glb-*.scn
    g_force_2001.glb-*.scn
    rims_2001.glb-*.scn
    tcam_shroud.glb-*.scn
    rear_wing_2001.glb-*.scn
    tyre_firestone.png-*.ctex
    helio_castroneves_2001.png-*.ctex
    penske_68_nose_badge.png-*.ctex
    tony_stewart_2001.png-*.ctex
) do if not exist ".godot\imported\%%R" set "SHOWROOM_IMPORT=1"
if defined SHOWROOM_IMPORT (
    echo Importing Godot project assets. This can take a few minutes on first launch.
    start "" /wait "%SHOWROOM_ENGINE%" --headless --path . --import
    if errorlevel 1 goto failed
)

start "" /wait "%SHOWROOM_ENGINE%" --path . --windowed --resolution 1280x720 --audio-driver Dummy --log-file "%TEMP%\Indie Racer Chassis Showroom.log" --scene res://tools/showroom/chassis_showroom.tscn -- --chassis-showroom
if errorlevel 1 goto failed
popd
exit /b 0

:failed
popd
echo The chassis showroom could not start.
pause
exit /b 1
