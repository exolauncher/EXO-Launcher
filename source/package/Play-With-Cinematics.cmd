@echo off
setlocal EnableExtensions DisableDelayedExpansion
set "EXO_SKIP_PRERECORDED=0"
call "%~dp0Play-Performance.cmd" %*
exit /b %errorlevel%
