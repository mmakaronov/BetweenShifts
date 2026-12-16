@echo off
chcp 65001 > nul
setlocal enabledelayedexpansion
cd /d "%~dp0.."

set "root=%cd%\"

(
    for /f "delims=" %%F in ('dir /s /b') do (
        set "line=%%F"
        echo !line:%root%=!
    )
) > "%~dp0BetweenShifts-dialogic_paths.txt"
