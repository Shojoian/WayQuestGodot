@echo off
setlocal enabledelayedexpansion
rem Runs the WayNavi checks with your Godot and saves everything to waynavi_test_output.txt
cd /d "%~dp0"
set GODOT=D:\Godot\Godot_v4.8-dev7_win64_console.exe
set OUT=%~dp0waynavi_test_output.txt
echo ===== script compile checks ===== > "%OUT%"
for %%S in (motion_filters gps_service route_guidance campus_data map_view main) do (
  echo --- %%S.gd --- >> "%OUT%"
  "%GODOT%" --headless --path . --check-only --script res://waynavi/scripts/%%S.gd >> "%OUT%" 2>&1
  echo exit code !errorlevel! >> "%OUT%"
)
echo. >> "%OUT%"
echo ===== route tests ===== >> "%OUT%"
"%GODOT%" --headless --path . --script res://waynavi/tests/test_routes.gd >> "%OUT%" 2>&1
echo exit code %errorlevel% >> "%OUT%"
echo ===== e2e walk (real scene) ===== >> "%OUT%"
"%GODOT%" --headless --path . res://waynavi/tests/e2e_walk.tscn -- --gps=15.8960075,120.5845413 >> "%OUT%" 2>&1
echo exit code %errorlevel% >> "%OUT%"
echo ===== DONE ===== >> "%OUT%"
