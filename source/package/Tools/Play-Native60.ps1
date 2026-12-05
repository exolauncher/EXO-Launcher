#Requires -Version 5.1
[CmdletBinding()]
param([switch]$Check, [switch]$Warm, [switch]$Status, [switch]$Primary, [ValidateSet(0,60)][int]$Target=0)
$ErrorActionPreference = 'Stop'
# The historical filename remains for existing callers. Normal launches use
# the real F1 file. Only an explicit -Target 60 is a disposable no-FG diagnostic.
$diagnostic = $Target -eq 60
$readOnlyProbe = $Check -or $Status
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$launcher = Join-Path $root 'EXO-Launcher'
$utf8 = [Text.UTF8Encoding]::new($false,$true)
$initialProfile = "# Initial preferences only. Change them in F1 and save for the next launch.`n# Normal Play and Warm honor saved graphics settings and frame generation.`nVICTORY_MENU_FPS=60`nVICTORY_MENU_FRAMEGEN=0`n"
$oldStockHash = '5ebabada87deb4bed0165c31290a73cd195cc3290764f5761f49525b46bec895'
function Hash-Bytes([byte[]]$Bytes) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() }
    finally { $hash.Dispose() }
}
function Conflicts-WithConsole([string]$Value) {
    if ($selectedConsole -eq 'series-s') { return $Value -in @('2560x1440','3840x2160') }
    if ($selectedConsole -eq 'series-x') { return $Value -in @('1280x720','1920x1080') }
    return $false
}
function Console-ProfileText([string]$Text) {
    if (!$selectedConsole) { return $Text }
    # Keep every unaffected byte, including comments, unknown keys, BOM and
    # newline style. Only this explicit console choice can adjust these fields.
    $bom = ''
    if ($Text.StartsWith([string][char]0xfeff,[StringComparison]::Ordinal)) { $bom=[string][char]0xfeff; $Text=$Text.Substring(1) }
    $parts = [Collections.Generic.List[string]]::new()
    foreach ($part in [regex]::Split($Text,'(?<=\n)')) {
        $line = $part.TrimEnd([char[]]@("`r","`n"))
        $ending = $part.Substring($line.Length)
        $equal = $line.IndexOf('=')
        if ($equal -ge 0 -and !$line.TrimStart().StartsWith('#')) {
            $key = $line.Substring(0,$equal).Trim()
            $rawValue = $line.Substring($equal+1)
            $value = $rawValue.Trim()
            if ($key -in @('VICTORY_MENU_OUTPUT','VICTORY_OUTPUT') -and (Conflicts-WithConsole $value)) { continue }
            $replacement = $null
            if ($key -in @('VICTORY_CONSOLE','VICTORY_MENU_CONSOLE') -and $value -cne $selectedConsole) { $replacement=$selectedConsole }
            if ($selectedConsole -eq 'series-s' -and $key -in @('VICTORY_NATIVE_1440P','VICTORY_RENDER_1080P') -and $value -eq '1') { $replacement='0' }
            if ($null -ne $replacement) {
                $leading = [regex]::Match($rawValue,'^\s*').Value
                $trailing = [regex]::Match($rawValue,'\s*$').Value
                $line = $line.Substring(0,$equal+1)+$leading+$replacement+$trailing
            }
        }
        $parts.Add($line+$ending)
    }
    return $bom+[string]::Join('',$parts)
}
function Save-PersistentProfile([string]$Path,[byte[]]$Original,[byte[]]$Updated,[bool]$Existed) {
    if ($Existed -and (Hash-Bytes $Original) -ceq (Hash-Bytes $Updated)) { return $null }
    $temporary = $Path+'.exo-profile-'+[guid]::NewGuid().ToString('N')+'.tmp'
    $backup = if ($Existed) { $Path+'.before-exo-'+[guid]::NewGuid().ToString('N')+'.bak' } else { $null }
    try {
        $stream = [IO.File]::Open($temporary,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($Updated,0,$Updated.Length); $stream.Flush($true) }
        finally { $stream.Dispose() }
        if ($Existed) {
            if (![IO.File]::Exists($Path) -or (Hash-Bytes ([IO.File]::ReadAllBytes($Path))) -cne (Hash-Bytes $Original)) {
                throw 'The graphics settings changed during launch preparation. Start again to use the current settings.'
            }
            # Replace creates an exact recoverable copy of the previous file.
            # A failure never falls back to truncating or deleting that file.
            [IO.File]::Replace($temporary,$Path,$backup)
        } else { [IO.File]::Move($temporary,$Path) }
        return $backup
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}
$selectedConsole = $env:EXO_CONSOLE_PROFILE
if ($selectedConsole -and $selectedConsole -cnotin @('series-s','series-x')) { throw 'Choose Xbox Series S or Xbox Series X in EXO Launcher.' }
$sources = @($env:EXO_PROFILE_FILE,$env:VICTORY_MENU_FILE)
if ($diagnostic) {
    $sources = @($env:EXO_NATIVE60_BASE_PROFILE)
    if ($env:EXO_NATIVE60_IN_SESSION -ne '1') { $sources += @($env:EXO_PROFILE_FILE,$env:VICTORY_MENU_FILE) }
}
$explicit = $sources | Where-Object { $_ } | Select-Object -First 1
$profile = if ($explicit) { [IO.Path]::GetFullPath($explicit) } else { Join-Path $launcher 'exo-settings.txt' }
if ($explicit -and ![IO.File]::Exists($profile)) { throw 'The selected graphics profile could not be read.' }
$existed = [IO.File]::Exists($profile)
[byte[]]$original = if ($existed) { [IO.File]::ReadAllBytes($profile) } else { @() }
$text = if ($existed) { $utf8.GetString($original) } else { $initialProfile }
$migrateStock = !$diagnostic -and $existed -and $original.Length -eq 277 -and (Hash-Bytes $original) -ceq $oldStockHash
if ($migrateStock) { $text=$initialProfile }
$normalized = Console-ProfileText $text
$consoleAdjusted = $normalized -cne $text
$trialRenderer = Join-Path $root 'EXO-Runtime\EXO-Renderer.exe'
if (![IO.File]::Exists($trialRenderer)) { throw 'The selected EXO renderer is missing. Extract the entire Windows release.' }
if ($Warm) {
    $warmDir = Join-Path $launcher 'Warm'
    $coordinator = Join-Path $warmDir 'EXO Warm Coordinator.exe'
    if (![IO.File]::Exists($coordinator)) { throw 'The selected EXO warm coordinator is missing. Extract the entire Windows release.' }
}
if ($selectedConsole) {
    $env:VICTORY_CONSOLE = $selectedConsole
    $env:VICTORY_MENU_CONSOLE = $selectedConsole
    if ($selectedConsole -eq 'series-s') {
        $env:VICTORY_NATIVE_1440P='0'
        $env:VICTORY_RENDER_1080P='0'
    }
    foreach ($key in @('VICTORY_MENU_OUTPUT','VICTORY_OUTPUT')) {
        if (Conflicts-WithConsole ([Environment]::GetEnvironmentVariable($key,'Process'))) {
            [Environment]::SetEnvironmentVariable($key,$null,'Process')
            $consoleAdjusted=$true
        }
    }
}
$temporaryProfile = $null
$code = 1
try {
    if ($diagnostic) {
        $overrides = [ordered]@{
            'VICTORY_MENU_FPS'='60';'VICTORY_MENU_FRAMEGEN'='0';'VICTORY_TITLE_FPS'='60'
            'VICTORY_FRAME_INTERVAL_MS'='16.667';'VICTORY_FRAME_INTERVAL_US'='16667'
            'VICTORY_FRAMEGEN'='0';'VICTORY_FSR_FRAMEGEN'='0';'VICTORY_FRAMEGEN_X'='0'
        }
        $lines = [Collections.Generic.List[string]]::new()
        foreach ($line in [regex]::Split($normalized,'\r?\n')) {
            $equal=$line.IndexOf('=')
            if ($equal -ge 0) {
                $key=$line.Substring(0,$equal).Trim()
                if ($overrides.Contains($key) -or $key -eq 'VICTORY_MENU_FG_TYPE') { continue }
            }
            $lines.Add($line)
        }
        foreach ($entry in $overrides.GetEnumerator()) {
            $lines.Add($entry.Key+'='+$entry.Value)
            [Environment]::SetEnvironmentVariable($entry.Key,$entry.Value,'Process')
        }
        $temporaryProfile=Join-Path $launcher ('exo-native60-'+[guid]::NewGuid().ToString('N')+'.txt')
        [IO.File]::WriteAllLines($temporaryProfile,$lines,$utf8)
        if ($existed) { $env:EXO_NATIVE60_BASE_PROFILE=$profile } else { $env:EXO_NATIVE60_BASE_PROFILE=$null }
        $env:EXO_NATIVE60_IN_SESSION='1'
        $env:EXO_PROFILE_FILE=$temporaryProfile
        $env:VICTORY_MENU_FILE=$temporaryProfile
        $env:EXO_RESTART_COMMAND=$PSCommandPath
        $env:VICTORY_MENU_ARGS='-Primary -Target 60'
        Write-Output 'Diagnostic only: 60 rendered FPS target with frame generation off. F1 edits in this private profile are discarded.'
    } else {
        if (!$readOnlyProbe) {
            $backup=Save-PersistentProfile $profile $original ($utf8.GetBytes($normalized)) $existed
            if ($backup) { Write-Output ('Previous graphics settings backed up to '+$backup) }
            if ($migrateStock) { Write-Output 'Original stock diagnostic overrides replaced with editable F1 preferences.' }
        }
        $env:EXO_PROFILE_FILE=$profile
        $env:VICTORY_MENU_FILE=$profile
        $env:EXO_NATIVE60_BASE_PROFILE=$null
        $env:EXO_NATIVE60_IN_SESSION=$null
        $env:EXO_RESTART_COMMAND=Join-Path $root 'Play-Performance.cmd'
        $env:VICTORY_MENU_ARGS=$null
        Write-Output ('Graphics settings: '+$profile)
        if ($consoleAdjusted) {
            if ($readOnlyProbe) { Write-Output 'Conflicting console settings will be adjusted with a backup on Play or Warm. This check keeps the saved file unchanged.' }
            else { Write-Output 'Conflicting output/native-mode settings now match the selected console. Other F1 preferences are preserved.' }
        }
    }
    if ($selectedConsole) {
        Write-Output ($(if ($selectedConsole -eq 'series-x') { 'Xbox Series X' } else { 'Xbox Series S' })+' profile selected for this launch.')
    }
    $callArgs=@()
    if ($Check) { $callArgs+='--check' } elseif ($Status) { $callArgs+='--status' }
    $env:EXO_RENDERER=$trialRenderer
    $env:EXO_ACTION='play'
    $entrypoint=Join-Path $launcher 'Compatibility\Existing-Profile.cmd'
    if ($Warm) {
        $env:EXO_COORDINATOR=$coordinator
        $env:EXO_ACTION=if ($Status) { 'status' } else { 'recorded' }
        if (!$env:VICTORY_LOG_FILE) { $env:VICTORY_LOG_FILE=Join-Path $warmDir 'exo-warm.log' }
        if (!$env:VICTORY_DIAG_LOG_PATH) { $env:VICTORY_DIAG_LOG_PATH=Join-Path $warmDir 'exo-warm-diagnostics.log' }
        if (!$env:EXO_SESSION_TRANSCRIPT) { $env:EXO_SESSION_TRANSCRIPT=Join-Path $warmDir $(if ($Status) { 'exo-warm-status.log' } else { 'exo-warm-output.log' }) }
        if ($Check) { $entrypoint=$coordinator; $callArgs=@('--check-worker') }
    }
    & $entrypoint @callArgs
    $code=$LASTEXITCODE
} finally {
    if ($temporaryProfile -and [IO.File]::Exists($temporaryProfile)) { [IO.File]::Delete($temporaryProfile) }
}
exit $code
