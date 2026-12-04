#Requires -Version 5.1
[CmdletBinding()]
param([switch]$Check, [switch]$Warm, [switch]$Status, [switch]$Primary, [ValidateSet(60)][int]$Target=60)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$launcher = Join-Path $root 'EXO-Launcher'
$game = $env:EXO_GAME_DIR
if (!$game) { $game = $env:VICTORY_GAME_DIR }
if (!$game -and [IO.File]::Exists((Join-Path $launcher 'game-folder.txt'))) {
    $game = [IO.File]::ReadAllText((Join-Path $launcher 'game-folder.txt')).Trim()
}
$profile = $null
$sources = @($env:EXO_NATIVE60_BASE_PROFILE)
if ($env:EXO_NATIVE60_IN_SESSION -ne '1') { $sources += @($env:EXO_PROFILE_FILE, $env:VICTORY_MENU_FILE) }
$explicit = $sources |
    Where-Object { $_ } | Select-Object -First 1
if ($explicit) {
    if (![IO.File]::Exists($explicit)) { throw 'The selected source graphics profile could not be read.' }
    $profile = [IO.Path]::GetFullPath($explicit)
} else {
    $options = @((Join-Path $launcher 'exo-settings.txt'))
    $profile = $options | Where-Object { [IO.File]::Exists($_) } | Select-Object -First 1
}
# The private profile wins over saved raw overrides, which the renderer imports before it reads its F1 settings.
$overrides = [ordered]@{
    'VICTORY_MENU_FPS'=[string]$Target
    'VICTORY_MENU_FRAMEGEN'='0'
    'VICTORY_TITLE_FPS'=[string]$Target
    'VICTORY_FRAME_INTERVAL_MS'='16.667'
    'VICTORY_FRAME_INTERVAL_US'='16667'
    'VICTORY_FRAMEGEN'='0'
    'VICTORY_FSR_FRAMEGEN'='0'
    'VICTORY_FRAMEGEN_X'='0'
}
$lines = New-Object 'System.Collections.Generic.List[string]'
if ($profile) {
    foreach ($line in [IO.File]::ReadAllLines($profile)) {
        $equal = $line.IndexOf('=')
        if ($equal -ge 0) {
            $key = $line.Substring(0,$equal).Trim()
            if ($overrides.Contains($key) -or $key -eq 'VICTORY_MENU_FG_TYPE') { continue }
        }
        $lines.Add($line)
    }
}
foreach ($entry in $overrides.GetEnumerator()) {
    $lines.Add($entry.Key + '=' + $entry.Value)
    [Environment]::SetEnvironmentVariable($entry.Key,$entry.Value,'Process')
}
$trial = Join-Path $launcher ('exo-native60-' + [guid]::NewGuid().ToString('N') + '.txt')
$code = 1
try {
    [IO.File]::WriteAllLines($trial,$lines,[Text.UTF8Encoding]::new($false))
    if ($profile) { $env:EXO_NATIVE60_BASE_PROFILE = $profile }
    $env:EXO_NATIVE60_IN_SESSION = '1'
    $env:EXO_PROFILE_FILE = $trial
    $env:VICTORY_MENU_FILE = $trial
    $restart = 'Play-Performance.cmd'
    $env:EXO_RESTART_COMMAND = Join-Path $root $restart
    if ($profile) { Write-Output ('Copied graphics settings from ' + $profile) }
    Write-Output "Target set to $Target rendered FPS with frame generation off."
    $editionRoot = $root # The complete player package contains one stable renderer.
    $trialRenderer = Join-Path $editionRoot 'EXO-Runtime\EXO-Renderer.exe'
    $callArgs = @()
    if ($Check) { $callArgs += '--check' } elseif ($Status) { $callArgs += '--status' }
    if (![IO.File]::Exists($trialRenderer)) {
        throw 'The selected EXO renderer is missing. Extract the entire Windows release.'
    }
    $env:EXO_RENDERER = $trialRenderer
    $env:EXO_ACTION = 'play'
    $entrypoint = Join-Path $launcher 'Compatibility\Existing-Profile.cmd'
    if ($Warm) {
            $warmDir = Join-Path $editionRoot 'EXO-Launcher\Warm'
            $env:EXO_COORDINATOR = Join-Path $warmDir 'EXO Warm Coordinator.exe'
            if (![IO.File]::Exists($env:EXO_COORDINATOR)) { throw 'The selected EXO warm coordinator is missing. Extract the entire Windows release.' }
            $env:EXO_ACTION = if ($Status) { 'status' } else { 'recorded' }
            if (!$env:VICTORY_LOG_FILE) { $env:VICTORY_LOG_FILE = Join-Path $warmDir 'exo-warm.log' }
            if (!$env:VICTORY_DIAG_LOG_PATH) { $env:VICTORY_DIAG_LOG_PATH = Join-Path $warmDir 'exo-warm-diagnostics.log' }
            if (!$env:EXO_SESSION_TRANSCRIPT) { $env:EXO_SESSION_TRANSCRIPT = Join-Path $warmDir $(if ($Status) { 'exo-warm-status.log' } else { 'exo-warm-output.log' }) }
            if ($Check) { $entrypoint = $env:EXO_COORDINATOR; $callArgs = @('--check-worker') }
    }
    & $entrypoint @callArgs
    $code = $LASTEXITCODE
} finally {
    if ([IO.File]::Exists($trial)) { [IO.File]::Delete($trial) }
}
exit $code
