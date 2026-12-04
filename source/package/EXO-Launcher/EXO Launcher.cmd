@echo off
setlocal EnableExtensions DisableDelayedExpansion
call "%~dp0..\Play-Performance.cmd" %*
exit /b %errorlevel%
