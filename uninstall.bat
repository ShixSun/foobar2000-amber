@echo off
REM ------------------------------------------------------------
REM  Amber theme uninstaller - double-click entry point.
REM  Restores the configuration backed up by install.ps1.
REM  Keep this file ASCII-only (see install.bat for why).
REM ------------------------------------------------------------
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
set RC=%ERRORLEVEL%
echo.
if not "%RC%"=="0" echo Uninstall did not complete. See the message above.
pause
exit /b %RC%
