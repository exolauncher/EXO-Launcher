@echo off
setlocal EnableExtensions DisableDelayedExpansion
if /i "%~1"=="--check" goto check
call "%~dp0EXO-Launcher\Compatibility\Ensure-Ready.cmd"
if errorlevel 1 exit /b %errorlevel%
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Play-Native60.ps1" -Primary -Target 60
exit /b %errorlevel%
:check
call "%~dp0EXO-Launcher\Compatibility\Ensure-Ready.cmd" --check
if errorlevel 1 exit /b %errorlevel%
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0Tools\Play-Native60.ps1" -Primary -Target 60 -Check
exit /b %errorlevel%
