@echo off
setlocal EnableExtensions DisableDelayedExpansion
call "%~dp0Warm Shaders.cmd" %*
exit /b %errorlevel%
