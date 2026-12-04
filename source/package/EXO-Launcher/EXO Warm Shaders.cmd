@echo off
setlocal EnableExtensions DisableDelayedExpansion
call "%~dp0..\Warm Shaders.cmd" %*
exit /b %errorlevel%
