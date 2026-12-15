@echo off
chcp 65001 > nul
cd /d "%~dp0.."
dir /s /b > "%~dp0BetweenShifts-dialogic_paths.txt"
