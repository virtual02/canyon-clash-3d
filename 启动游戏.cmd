@echo off
chcp 65001 >nul
rem 《峡谷争锋 3D Canyon Clash 3D》一键启动：用 Godot 4.8 打开本工程并进入 3D 主菜单 → 3D 对局
setlocal
set "PROJ=%~dp0."
set "GODOT="

rem 1) 优先用工程内 tools\godot 目录（如果放了便携版）
if exist "%PROJ%\tools\godot\Godot_v4.8-stable_win64.exe" set "GODOT=%PROJ%\tools\godot\Godot_v4.8-stable_win64.exe"
if exist "%PROJ%\tools\godot\Godot.exe" set "GODOT=%PROJ%\tools\godot\Godot.exe"

rem 2) WinGet 安装位置
if not defined GODOT for /f "delims=" %%i in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_*\Godot_v4.8-stable_win64.exe" 2^>nul') do set "GODOT=%%i"

rem 3) PATH 里的 godot
if not defined GODOT for /f "delims=" %%i in ('where godot 2^>nul') do set "GODOT=%%i"

if not defined GODOT (
  echo 未找到 Godot 4.8。请安装 Godot 4.8，或把 Godot_v4.8-stable_win64.exe 放到 tools\godot\ 目录后重试。
  pause
  exit /b 1
)

start "" "%GODOT%" --path "%PROJ%"
exit /b 0