@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not defined VICTORY_PRELOAD_JOBS set "VICTORY_PRELOAD_JOBS=1"
set "VICTORY_WARM_LIBRARY_THREADS=1"
"%VICTORY_RUNNER%" preload "%VICTORY_GAME_DIR%" --jobs %VICTORY_PRELOAD_JOBS% %*
exit /b %errorlevel%
