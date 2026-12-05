#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$UpdateDirectory,
    [Parameter(Mandatory=$true)][string]$BasePackage,
    [Parameter(Mandatory=$true)][string]$ResultDirectory
)

$ErrorActionPreference = 'Stop'
$update = [IO.Path]::GetFullPath($UpdateDirectory)
$baseline = [IO.Path]::GetFullPath($BasePackage)
$result = [IO.Path]::GetFullPath($ResultDirectory)
if ([IO.Directory]::Exists($result)) { throw 'Use a new result directory for these isolated fixtures.' }
[void][IO.Directory]::CreateDirectory($result)
$utf8 = [Text.UTF8Encoding]::new($false)
$manifest = [IO.File]::ReadAllText((Join-Path $update 'update-manifest.json')) | ConvertFrom-Json
$nativePaths = @('EXO-Runtime/EXO-Renderer.exe','EXO-Launcher/Warm/EXO Warm Coordinator.exe')
$nativeRows = @{}
foreach ($path in $nativePaths) {
    $records = @($manifest.files | Where-Object { $_.path -ceq $path })
    if ($records.Count -ne 1 -or !$records[0].old_sha256 -or $records[0].sha256 -ceq $records[0].old_sha256) {
        throw 'These fixtures require the accepted changed renderer/coordinator pair in the update manifest.'
    }
    $nativeRows[$path] = $records[0]
}
$runs = [Collections.Generic.List[object]]::new()
$checks = [Collections.Generic.List[string]]::new()
$timer = [Diagnostics.Stopwatch]::StartNew()

function Assert([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Hash([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Snapshot([string]$Root) {
    return @((Get-ChildItem -LiteralPath $Root -File -Recurse | Sort-Object FullName) | ForEach-Object {
        $_.FullName.Substring($Root.Length+1).Replace('\','/')+' '+(Hash $_.FullName)
    }) -join "`n"
}
function New-Fixture([string]$Case) {
    $target = Join-Path (Join-Path $result $Case) 'EXO Launcher with spaces & parentheses (QA)'
    [void][IO.Directory]::CreateDirectory($target)
    $paths = @(@($manifest.prerequisites | ForEach-Object {$_.path}) +
        @($manifest.files | Where-Object {$null -ne $_.old_sha256} | ForEach-Object {$_.path}) | Sort-Object -Unique)
    foreach ($relative in $paths) {
        $destination = Join-Path $target $relative
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
        [IO.File]::Copy((Join-Path $baseline $relative),$destination,$false)
    }
    # Real baseline identity/support files are copied but none are executed.
    # Arbitrary personal/unlisted bytes must survive every updater path.
    foreach ($relative in @('EXO-Launcher/exo-settings.txt','EXO-Launcher/exo-controls.txt',
        'EXO-Launcher/game-folder.txt','EXO-Launcher/offline-setup.ok','EXO-Runtime/unlisted-driver.dll',
        'personal-saves/slot-one.sav','persistent-cache/keep.cache')) {
        $destination = Join-Path $target $relative
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
        [IO.File]::WriteAllText($destination,('Private fixture bytes: '+$relative),$utf8)
    }
    return $target
}
function Run-Update([string]$Case,[string]$Target,[string]$Bundle=$update) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = [Environment]::SystemDirectory+'\cmd.exe'
    $info.Arguments = '/d /v:off /s /c ""%EXO_QA_UPDATE_ENTRY%" -LauncherDirectory "%EXO_QA_UPDATE_TARGET%" 2>&1"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.WorkingDirectory = $result
    $info.EnvironmentVariables['EXO_QA_UPDATE_ENTRY'] = Join-Path $Bundle 'Apply-EXO-Update.cmd'
    $info.EnvironmentVariables['EXO_QA_UPDATE_TARGET'] = $Target
    $process = [Diagnostics.Process]::Start($info)
    try {
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        if (!$process.WaitForExit(45000)) {
            & ([Environment]::SystemDirectory+'\taskkill.exe') /PID $process.Id /T /F | Out-Null
            throw ('Owned updater fixture timed out: '+$Case)
        }
        $output = $outputTask.GetAwaiter().GetResult()
        $code = $process.ExitCode
    } finally { $process.Dispose() }
    [IO.File]::WriteAllText((Join-Path $result ($Case+'.log')),$output,$utf8)
    $run = [pscustomobject]@{case=$Case;exit_code=$code;target=$Target;output=$output}
    $runs.Add($run)
    return $run
}
function Backups([string]$Target) {
    $container = Join-Path ([IO.Path]::GetDirectoryName($Target)) 'EXO-Update-Backups'
    if (![IO.Directory]::Exists($container)) { return @() }
    return @(Get-ChildItem -LiteralPath $container -Directory)
}
function Check-Backups([string]$Target,[string]$Status) {
    $operations = @(Backups $Target)
    Assert ($operations.Count -eq 1) 'Expected exactly one owned backup operation.'
    $receipt = [IO.File]::ReadAllText((Join-Path $operations[0].FullName 'update-receipt.json')) | ConvertFrom-Json
    Assert ($receipt.status -ceq $Status) ('Unexpected backup status: '+$receipt.status)
    foreach ($item in ($manifest.files | Where-Object {$null -ne $_.old_sha256})) {
        $previous = Join-Path (Join-Path $operations[0].FullName 'previous') $item.path
        Assert ([IO.File]::Exists($previous) -and (Hash $previous) -ceq $item.old_sha256) ('Missing or changed original backup: '+$item.path)
    }
}

$failure = $null
try {
    $target = New-Fixture 'success'
    $protectedBefore = @{}
    $changed = @($manifest.files | ForEach-Object {$_.path})
    foreach ($file in (Get-ChildItem -LiteralPath $target -File -Recurse)) {
        $relative = $file.FullName.Substring($target.Length+1).Replace('\','/')
        if ($relative -notin $changed) { $protectedBefore[$relative] = Hash $file.FullName }
    }
    $run = Run-Update 'success' $target
    Assert ($run.exit_code -eq 0) ('Successful update failed: '+$run.output)
    foreach ($item in $manifest.files) {
        Assert ((Hash (Join-Path $target $item.path)) -ceq $item.sha256) ('Incorrect installed payload: '+$item.path)
    }
    foreach ($item in $protectedBefore.GetEnumerator()) {
        Assert ((Hash (Join-Path $target $item.Key)) -ceq $item.Value) ('Protected/unlisted file was changed: '+$item.Key)
    }
    Check-Backups $target 'complete'
    $checks.Add('Real CMD entry installs the exact reviewed native pair and support payloads; all original backups verify and personal/other-runtime/unlisted files retain identical bytes.')

    $before = Snapshot $target
    $run = Run-Update 'idempotence' $target
    Assert ($run.exit_code -eq 0 -and $run.output -match 'already contains the exact') ('Idempotent update failed: '+$run.output)
    Assert ((Snapshot $target) -ceq $before) 'An already-updated target was modified.'
    Assert (@(Backups $target).Count -eq 1) 'An idempotent run created another backup operation.'
    $checks.Add('Already-applied 1.0.4 is accepted without file changes or another backup.')

    $target = New-Fixture 'modified-base'
    [IO.File]::AppendAllText((Join-Path $target 'EXO-Launcher/Compatibility/Play-Profile.cmd'),"`r`nREM private modification`r`n",$utf8)
    $before = Snapshot $target
    $run = Run-Update 'modified-base' $target
    Assert ($run.exit_code -ne 0 -and $run.output -match 'required 1.0.3/1.0.4 product/support base|Modified or unsupported base') ('Modified base was not refused: '+$run.output)
    Assert ((Snapshot $target) -ceq $before) 'Refusing a modified base changed target files.'
    Assert (@(Backups $target).Count -eq 0) 'Modified base refusal created an operation.'
    $checks.Add('A locally modified support file is refused before backup or product-file mutation.')

    foreach ($nativeCase in @(
        @('modified-renderer','EXO-Runtime/EXO-Renderer.exe'),
        @('modified-coordinator','EXO-Launcher/Warm/EXO Warm Coordinator.exe'))) {
        $case = $nativeCase[0]
        $relative = $nativeCase[1]
        $target = New-Fixture $case
        [IO.File]::AppendAllText((Join-Path $target $relative),'modified native fixture bytes',$utf8)
        $before = Snapshot $target
        $run = Run-Update $case $target
        Assert ($run.exit_code -ne 0 -and $run.output -match 'required 1.0.3/1.0.4 product/support base|Modified or unsupported base') ('Modified native base was not refused: '+$run.output)
        Assert ((Snapshot $target) -ceq $before) ('Native-base refusal changed target files: '+$relative)
        Assert (@(Backups $target).Count -eq 0) ('Native-base refusal created an operation: '+$relative)
        $checks.Add('A modified '+$relative+' is refused before backup or product-file mutation.')
    }

    $target = New-Fixture 'rollback'
    $before = Snapshot $target
    $lock = [IO.File]::Open((Join-Path $target 'release.json'),[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try { $run = Run-Update 'rollback' $target }
    finally { $lock.Dispose() }
    Assert ($run.exit_code -ne 0 -and $run.output -match 'All replaced product files were restored') ('Expected locked-file rollback did not occur: '+$run.output)
    Assert ((Snapshot $target) -ceq $before) 'Rollback failed to restore all original target bytes and file paths.'
    foreach ($relative in $nativePaths) {
        Assert ((Hash (Join-Path $target $relative)) -ceq $nativeRows[$relative].old_sha256) ('Rollback did not restore the original native product: '+$relative)
    }
    Check-Backups $target 'rolled-back'
    $checks.Add('An ordinary Windows sharing violation at a late metadata replacement restores both original native products and earlier support files, removes new files and retains verified backups.')

    $target = New-Fixture 'corrupt-payload'
    $corrupt = Join-Path $result 'corrupt update bundle'
    Copy-Item -LiteralPath $update -Destination $corrupt -Recurse
    [IO.File]::AppendAllText((Join-Path $corrupt 'payload/EXO-Runtime/EXO-Renderer.exe'),'corrupted native fixture payload',$utf8)
    $before = Snapshot $target
    $run = Run-Update 'corrupt-payload' $target $corrupt
    Assert ($run.exit_code -ne 0 -and $run.output -match 'payload verification failed') ('Corrupt payload was not refused: '+$run.output)
    Assert ((Snapshot $target) -ceq $before) 'Corrupt-payload refusal changed target files.'
    Assert (@(Backups $target).Count -eq 0) 'Corrupt payload refusal created an operation.'
    $checks.Add('A corrupt renderer payload is refused before any target-file mutation or backup operation.')

    $target = New-Fixture 'ancestor-junction/real'
    $realParent = [IO.Path]::GetDirectoryName($target)
    $junction = Join-Path ([IO.Path]::GetDirectoryName($realParent)) 'redirected ancestor'
    [void](New-Item -ItemType Junction -Path $junction -Target $realParent)
    $aliased = Join-Path $junction ([IO.Path]::GetFileName($target))
    $before = Snapshot $target
    try { $run = Run-Update 'ancestor-junction' $aliased }
    finally {
        # Remove only the owned junction entry, never recurse into its target.
        if ([IO.File]::GetAttributes($junction) -band [IO.FileAttributes]::ReparsePoint) { [IO.Directory]::Delete($junction,$false) }
    }
    Assert ($run.exit_code -ne 0 -and $run.output -match 'junction, symbolic link or unsupported redirected') ('Ancestor junction was not refused: '+$run.output)
    Assert ((Snapshot $target) -ceq $before) 'Junction refusal changed physical target files.'
    Assert (@(Backups $target).Count -eq 0) 'Junction refusal created an operation.'
    $checks.Add('A junction above the target is refused after native CloudPath helper compilation, with its physical target unchanged.')

    $target = New-Fixture 'active-wrapper'
    $namedScript = Join-Path $target 'EXO-Launcher\Compatibility\Run-Warm.ps1'
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    # This idle process names the production path as data; it never invokes it.
    $info.Arguments = '-NoLogo -NoProfile -Command "& { param([string]$ScriptName) Start-Sleep -Seconds 60 } '''+$namedScript.Replace("'","''")+'''"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $wrapper = [Diagnostics.Process]::Start($info)
    try {
        Assert (!$wrapper.WaitForExit(300)) 'The owned idle wrapper exited prematurely.'
        $before = Snapshot $target
        $run = Run-Update 'active-wrapper' $target
        Assert ($run.exit_code -ne 0 -and $run.output -match 'active EXO launch/preparation command') ('Idle target-named wrapper was not refused: '+$run.output)
        Assert ((Snapshot $target) -ceq $before) 'Active-wrapper refusal changed target files.'
        Assert (@(Backups $target).Count -eq 0) 'Active-wrapper refusal created an operation.'
    } finally { if (!$wrapper.HasExited) { $wrapper.Kill(); [void]$wrapper.WaitForExit(3000) }; $wrapper.Dispose() }
    $checks.Add('An idle PowerShell process naming the target Run-Warm script is refused even when no native worker exists.')
} catch { $failure = $_.Exception.ToString() }
$timer.Stop()
$summary = [ordered]@{
    schema=1;passed=($null -eq $failure);checks=@($checks);check_count=$checks.Count;
    elapsed_seconds=[math]::Round($timer.Elapsed.TotalSeconds,2);failure=$failure;
    installer_sha256=(Hash (Join-Path $update 'Apply-EXO-Update.ps1'));
    manifest_sha256=(Hash (Join-Path $update 'update-manifest.json'));
    native_pair=@($nativePaths | ForEach-Object { $nativeRows[$_] });
    runs=@($runs);limits=@(
        'No game, renderer, coordinator or actual installed launcher was executed or modified.',
        'Native pair bytes are tested as updater payloads; coordinator worker-binding and gameplay qualification are separate checks.',
        'Locked-file rollback tests an ordinary sharing violation, not rare partial ReplaceFile error1176/1177 or power loss.',
        'The folder-picker interaction and a full update to locally available OneDrive files are not exercised by these fixtures.',
        'Process detection covers EXO native names and absolute production script paths; arbitrary custom relative shell commands are outside this fixture.'
    )
}
[IO.File]::WriteAllText((Join-Path $result 'update-qa.json'),($summary | ConvertTo-Json -Depth 6),$utf8)
$summary | ConvertTo-Json -Depth 6
if ($failure) { exit 1 }
exit 0
