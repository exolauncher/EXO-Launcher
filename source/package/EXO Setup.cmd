@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules;%PSModulePath%"
if "%~1"=="" goto interactive
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Setup-EXO.ps1" %*
exit /b %errorlevel%
:interactive
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0Tools\Setup-EXO.ps1" -Interactive
set "EXO_RESULT=%errorlevel%"
if not "%EXO_RESULT%"=="0" pause
exit /b %EXO_RESULT%
