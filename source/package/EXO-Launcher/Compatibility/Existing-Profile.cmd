@echo off
setlocal EnableExtensions DisableDelayedExpansion
if not defined EXO_ACTION exit /b 2
for %%I in ("%~dp0..\..") do set "EXO_RELEASE=%%~fI"
if not exist "%EXO_RENDERER%" (
    echo EXO Renderer is missing. See README.md. 1>&2
    exit /b 2
)
if defined EXO_GAME_DIR set "VICTORY_GAME_DIR=%EXO_GAME_DIR%"
if not defined VICTORY_GAME_DIR if exist "%EXO_RELEASE%\EXO-Launcher\game-folder.txt" set /p "VICTORY_GAME_DIR="<"%EXO_RELEASE%\EXO-Launcher\game-folder.txt"
if not defined VICTORY_GAME_DIR if exist "%EXO_RELEASE%\Game\" for %%I in ("%EXO_RELEASE%\Game") do set "VICTORY_GAME_DIR=%%~fI"
if not defined VICTORY_GAME_DIR if exist "%EXO_RELEASE%\..\Game\" for %%I in ("%EXO_RELEASE%\..\Game") do set "VICTORY_GAME_DIR=%%~fI"
if not defined VICTORY_GAME_DIR (
    echo Set EXO_GAME_DIR or put the absolute game folder path on one line in game-folder.txt beside EXO Launcher.exe. 1>&2
    exit /b 2
)
for %%I in ("%VICTORY_GAME_DIR%") do set "VICTORY_GAME_DIR=%%~fI"
if not exist "%VICTORY_GAME_DIR%\" (
    echo EXO game directory was not found. 1>&2
    exit /b 2
)
set "EXO_PLAY_COMMAND=%~dp0Play-Profile.cmd"
set "EXO_FULL_WARM=%~dp0Full-Warm.cmd"
set "EXO_INSTALLED_LAUNCHER_DIR=%EXO_RELEASE%\EXO-Launcher"
set "EXO_BCPACK_TABLE="
if exist "%EXO_RELEASE%\EXO-Runtime\EXO-BCPack-v1.bin" set "EXO_BCPACK_TABLE=%EXO_RELEASE%\EXO-Runtime\EXO-BCPack-v1.bin"
set "VICTORY_STREAMLINE_DIR=%EXO_RELEASE%\Components\Streamline"
set "VICTORY_FIDELITYFX_DIR=%EXO_RELEASE%\Components\FidelityFX"
set "VICTORY_DXC=%EXO_RELEASE%\Components\DXC"
set "VICTORY_DXIL=%EXO_RELEASE%\Components\DXC\dxil.dll"
if not exist "%VICTORY_GAME_DIR%\game_scarlett_master.exe" (
    echo EXO could not find the game executable in the selected game folder. 1>&2
    exit /b 2
)
if defined EXO_PROFILE_FILE set "VICTORY_MENU_FILE=%EXO_PROFILE_FILE%"
if not defined VICTORY_MENU_FILE set "VICTORY_MENU_FILE=%EXO_RELEASE%\EXO-Launcher\exo-settings.txt"
if defined EXO_CONTROLS_FILE set "VICTORY_CONTROLS_FILE=%EXO_CONTROLS_FILE%"
if not defined VICTORY_CONTROLS_FILE set "VICTORY_CONTROLS_FILE=%EXO_RELEASE%\EXO-Launcher\exo-controls.txt"
set "EXO_RECIPE_UPGRADE_DEFAULT="
if defined EXO_CACHE_DIR set "VICTORY_CACHE_DIR=%EXO_CACHE_DIR%"
if not defined VICTORY_CACHE_DIR if exist "%EXO_RELEASE%\EXO-Launcher\cache-folder.txt" set /p "VICTORY_CACHE_DIR="<"%EXO_RELEASE%\EXO-Launcher\cache-folder.txt"
if not defined VICTORY_CACHE_DIR set "EXO_RECIPE_UPGRADE_DEFAULT=1"
if defined EXO_DATA_DIR set "VICTORY_DATA_DIR=%EXO_DATA_DIR%"
if not defined VICTORY_CACHE_DIR set "VICTORY_CACHE_DIR=%LOCALAPPDATA%\FuzeEXO\cache"
if not defined VICTORY_BCPACK_CACHE_DIR set "VICTORY_BCPACK_CACHE_DIR=%VICTORY_CACHE_DIR%\bcpack-cache"
if not defined VICTORY_DATA_DIR if exist "%LOCALAPPDATA%\VIctory\data\" set "VICTORY_DATA_DIR=%LOCALAPPDATA%\VIctory\data"
if not defined VICTORY_DATA_DIR set "VICTORY_DATA_DIR=%LOCALAPPDATA%\FuzeEXO\data"
if not defined VICTORY_HOME set "VICTORY_HOME=%LOCALAPPDATA%\FuzeEXO"
if defined EXO_CONFIG set "VICTORY_CONFIG=%EXO_CONFIG%"
if defined EXO_SKIP_PRERECORDED set "VICTORY_SKIP_BINK=%EXO_SKIP_PRERECORDED%"
if defined EXO_RESTART_COMMAND set "VICTORY_MENU_PLAY=%EXO_RESTART_COMMAND%"
if defined EXO_COMMIT_FLOOR_MB set "VICTORY_COMMIT_FLOOR_MB=%EXO_COMMIT_FLOOR_MB%"
if not defined VICTORY_COMMIT_FLOOR_MB set "VICTORY_COMMIT_FLOOR_MB=1536"
if defined EXO_MEMORY_REPORT set "VICTORY_PROCESS_MEMORY=%EXO_MEMORY_REPORT%"
if not defined VICTORY_PROCESS_MEMORY set "VICTORY_PROCESS_MEMORY=0"
if defined EXO_PIPELINE_WORKERS set "VICTORY_PIPELINE_WORKERS=%EXO_PIPELINE_WORKERS%"
if defined EXO_STORAGE_WORKERS set "VICTORY_DSTORAGE_WORKERS=%EXO_STORAGE_WORKERS%"
if defined EXO_HINTS_FILE set "VICTORY_PIPELINE_HINTS_FILE=%EXO_HINTS_FILE%"
if defined EXO_LOG_FILE set "VICTORY_LOG_FILE=%EXO_LOG_FILE%"
if defined EXO_DIAGNOSTIC_LOG set "VICTORY_DIAG_LOG_PATH=%EXO_DIAGNOSTIC_LOG%"
set "VICTORY_RUNNER=%EXO_RENDERER%"
for %%I in ("%EXO_RENDERER%") do set "EXO_RUN_DIR=%%~dpI"
if /i "%EXO_ACTION%"=="play" goto play
if /i "%EXO_ACTION%"=="legacy" goto legacy
if not exist "%EXO_COORDINATOR%" (
    echo EXO Warm Coordinator is missing. See README.md. 1>&2
    exit /b 2
)
set "VICTORY_RUNNER=%EXO_COORDINATOR%"
set "VICTORY_WARM_SHARED=0"
set "VICTORY_WARM_LIBRARY_THREADS=1"
set "EXO_WARM_JOURNAL_STATUS=0"
if /i "%EXO_ACTION%"=="status" set "EXO_WARM_JOURNAL_STATUS=1"
if not defined VICTORY_LOG_FILE set "VICTORY_LOG_FILE=%EXO_RELEASE%\EXO-Launcher\Warm\exo-warm.log"
if not defined VICTORY_DIAG_LOG_PATH set "VICTORY_DIAG_LOG_PATH=%EXO_RELEASE%\EXO-Launcher\Warm\exo-warm-diagnostics.log"
if not defined EXO_SESSION_TRANSCRIPT if /i "%EXO_ACTION%"=="status" set "EXO_SESSION_TRANSCRIPT=%EXO_RELEASE%\EXO-Launcher\Warm\exo-warm-status.log"
if not defined EXO_SESSION_TRANSCRIPT set "EXO_SESSION_TRANSCRIPT=%EXO_RELEASE%\EXO-Launcher\Warm\exo-warm-output.log"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0Run-Warm.ps1"
exit /b %errorlevel%
:play
if /i "%~1"=="--check" goto check
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%~dp0Run-Warm.ps1" -BeforePlay
set "EXO_WARM_RESULT=%errorlevel%"
if not "%EXO_WARM_RESULT%"=="0" exit /b %EXO_WARM_RESULT%
if not defined VICTORY_LOG_FILE set "VICTORY_LOG_FILE=%EXO_RUN_DIR%exo-renderer.log"
if not defined VICTORY_DIAG_LOG_PATH set "VICTORY_DIAG_LOG_PATH=%EXO_RUN_DIR%exo-diagnostics.log"
if not defined EXO_SESSION_TRANSCRIPT set "EXO_SESSION_TRANSCRIPT=nul"
echo Starting EXO Renderer.
call "%EXO_PLAY_COMMAND%" %* >"%EXO_SESSION_TRANSCRIPT%" 2>&1
set "EXO_RESULT=%errorlevel%"
if not "%EXO_RESULT%"=="0" echo EXO Renderer exited with code %EXO_RESULT%. Check the renderer diagnostics. 1>&2
exit /b %EXO_RESULT%
:legacy
if not defined EXO_SESSION_TRANSCRIPT set "EXO_SESSION_TRANSCRIPT=%EXO_RELEASE%\EXO-Launcher\Warm\exo-full-warm.log"
echo Starting the installed full warm operation.
call "%EXO_FULL_WARM%" %* <nul >"%EXO_SESSION_TRANSCRIPT%" 2>&1
set "EXO_RESULT=%errorlevel%"
if not "%EXO_RESULT%"=="0" echo EXO Warm exited with code %EXO_RESULT%. 1>&2
exit /b %EXO_RESULT%
:check
echo EXO renderer "%EXO_RENDERER%"
echo EXO game folder "%VICTORY_GAME_DIR%"
echo EXO installed profile folder "%EXO_INSTALLED_LAUNCHER_DIR%"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -Command "$v=(& $env:EXO_RENDERER --version); if($LASTEXITCODE -ne 0){exit $LASTEXITCODE}; $n=[regex]::Match(($v -join ' '),'\d+\.\d+\.\d+'); if(-not $n.Success){exit 3}; Write-Output ('EXO Renderer version '+$n.Value)"
exit /b %errorlevel%
