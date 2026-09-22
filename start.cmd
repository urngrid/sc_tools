@echo off
if not exist "%~dp0.godot\extension_list.cfg" (
  "%~dp0tools\godot\Godot_v4.6.2-stable_win64_console.exe" --headless --editor --path "%~dp0." --import --quit
  if errorlevel 1 exit /b 1
)
start "" "%~dp0tools\godot\Godot_v4.6.2-stable_win64.exe" --path "%~dp0."
