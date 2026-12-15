@echo off
setlocal
pushd "%~dp0" || exit /b 1
set "ENGINE=%~1"
if not defined ENGINE set "ENGINE=%INDIE_RACER_ENGINE%"
if not defined ENGINE set "ENGINE=%USERPROFILE%\Documents\Godot_v4.7.2-stable_win64\Godot_v4.7.2-stable_win64.exe"
if not exist "%ENGINE%" for %%G in (godot.exe godot4.exe) do if not "%%~$PATH:G"=="" set "ENGINE=%%~$PATH:G"
if not exist "%ENGINE%" (
 echo Pass the path to Godot 4.7.2 as the first argument.
 goto failed
)
echo Analysing engine recordings with Python and NumPy ...
python tools\sound_lab\analyse.py
if errorlevel 1 goto failed
if not exist ".godot\imported\internal_h5h.wav-*.sample" (
 start "" /wait "%ENGINE%" --headless --path . --import
 if errorlevel 1 goto failed
)
start "" /wait "%ENGINE%" --path . --windowed --resolution 1280x720 --log-file "%TEMP%\EngineSoundLab.log" --scene res://tools/sound_lab/lab.tscn
if errorlevel 1 goto failed
popd
exit /b 0
:failed
popd
pause
exit /b 1
