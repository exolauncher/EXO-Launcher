@echo off
setlocal EnableExtensions DisableDelayedExpansion
for %%I in ("%~dp0..\..") do set "EXO_RELEASE=%%~fI"
set "EXO_PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
"%EXO_PS%" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%EXO_RELEASE%\Tools\Setup-EXO.ps1" -CheckReady
if not errorlevel 1 exit /b 0
if /i "%~1"=="--check" goto noninteractive
call "%EXO_RELEASE%\EXO Setup.cmd"
exit /b %errorlevel%
:noninteractive
"%EXO_PS%" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%EXO_RELEASE%\Tools\Setup-EXO.ps1"
exit /b %errorlevel%
