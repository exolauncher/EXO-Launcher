@echo off
setlocal EnableExtensions DisableDelayedExpansion
call "%~dp0Play-Performance.cmd" %*
exit /b %errorlevel%
