@echo off
rem Xenogears HD FMV: double-click to make the HD movies (see README.md / README.fr.md).
rem Options can follow the name, for example: Convert-Movies.cmd -GameDir "D:\Games\XenogearsHD" -Only 1:13
setlocal
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Convert-Movies.ps1" %*
echo.
pause
