@echo off
REM ------------------------------------------------------------
REM  Amber theme installer - double-click entry point.
REM  All logic and all localized messages live in install.ps1.
REM  Keep this file ASCII-only: cmd.exe reads it in the OEM
REM  codepage, so non-ASCII text here would render as mojibake.
REM ------------------------------------------------------------
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
set RC=%ERRORLEVEL%
echo.
if not "%RC%"=="0" echo Installation did not complete. See the message above.
pause
exit /b %RC%
