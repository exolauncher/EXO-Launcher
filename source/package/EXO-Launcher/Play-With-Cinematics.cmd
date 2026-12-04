@echo off
setlocal EnableExtensions DisableDelayedExpansion
call "%~dp0..\Play-With-Cinematics.cmd" %*
exit /b %errorlevel%
