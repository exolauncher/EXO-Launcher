@echo off
setlocal EnableExtensions DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply-EXO-Update.ps1" %*
set "EXO_UPDATE_RESULT=%errorlevel%"
if "%~1"=="" pause
exit /b %EXO_UPDATE_RESULT%
