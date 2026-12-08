@echo off
rem Goddess of Heaven (Tenkai no Megami) v1.3 - English patch installer.
rem
rem   Install English Patch.bat              install (unpacks Game.rgss3a, keeps the patch files,
rem                                          moves the archive aside as Game.rgss3a.original)
rem   Install English Patch.bat uninstall    put the original archive back
rem
rem -ExecutionPolicy Bypass applies to this one PowerShell process only.

setlocal
set ACTION=
if /I "%~1"=="uninstall" set ACTION=-Uninstall

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-english-patch.ps1" %ACTION%
if errorlevel 1 (
  echo.
  echo   Something went wrong - read the message above.
)
echo.
pause
