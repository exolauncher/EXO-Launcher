@echo off
setlocal EnableExtensions DisableDelayedExpansion
if /i "%~1"=="--check" goto check
call "%~dp0EXO-Launcher\Compatibility\Ensure-Ready.cmd"
if errorlevel 1 exit /b %errorlevel%
if /i "%~1"=="--status" goto status
if not "%~1"=="" (
    echo Use Warm Shaders.cmd with no argument, --status, or --check. 1>&2
    exit /b 2
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Play-Native60.ps1" -Primary -Target 60 -Warm
exit /b %errorlevel%
:status
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0Tools\Play-Native60.ps1" -Primary -Target 60 -Warm -Status
exit /b %errorlevel%
:check
call "%~dp0EXO-Launcher\Compatibility\Ensure-Ready.cmd" --check
if errorlevel 1 exit /b %errorlevel%
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0Tools\Play-Native60.ps1" -Primary -Target 60 -Warm -Check
exit /b %errorlevel%
