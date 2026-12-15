@echo off
setlocal
rem Looks for Godot next to this folder, one and two levels up, in "..\..\Between shifts", then in PATH.
set "HERE=%~dp0"
set "GODOT="
for %%D in ("%HERE%." "%HERE%.." "%HERE%..\.." "%HERE%..\..\Between shifts") do (
  for %%F in ("%%~D\Godot*.exe") do if not defined GODOT set "GODOT=%%~fF"
)
if not defined GODOT (
  where godot >nul 2>nul && set "GODOT=godot"
)
if not defined GODOT (
  echo Godot 4.7.2 not found. Put Godot_v4.7.2-stable_win64.exe next to this folder.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%HERE%." res://tests/art_check.tscn
