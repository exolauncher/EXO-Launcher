#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(ValueFromRemainingArguments=$true)][string[]]$RendererArguments = @())

# Diagnostic wrapper only. The existing warm and Play profile remain the source
# of runtime policy; this script never repairs or removes cache/save content.
$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$started = [DateTime]::UtcNow
$session = $null
$report = $null
$transcript = $null
$mirror = $null
$consoleBytes = 0L
$consoleLimit = 8MB
$consoleTruncated = $false
$consoleRotations = 0
$warnings = [Collections.Generic.List[string]]::new()
$stage = 'preparation'
$code = 1
$launchError = ''
$runtimeStarted = $false
$memory = [Collections.Generic.List[object]]::new()
# A renderer can invoke its normal restart command with inherited environment.
# Consume only paths this wrapper explicitly marked as its own defaults; keep
# caller-selected EXO/VICTORY log overrides intact.
if ($env:EXO_DIAGNOSTIC_AUTO_LOG -and $env:VICTORY_LOG_FILE -ceq $env:EXO_DIAGNOSTIC_AUTO_LOG -and !$env:EXO_LOG_FILE) {
    $env:VICTORY_LOG_FILE = $null
}
if ($env:EXO_DIAGNOSTIC_AUTO_DETAIL -and $env:VICTORY_DIAG_LOG_PATH -ceq $env:EXO_DIAGNOSTIC_AUTO_DETAIL -and !$env:EXO_DIAGNOSTIC_LOG) {
    $env:VICTORY_DIAG_LOG_PATH = $null
}
if ($env:EXO_DIAGNOSTIC_AUTO_PREPLAY -and $env:EXO_PREPLAY_TRANSCRIPT -ceq $env:EXO_DIAGNOSTIC_AUTO_PREPLAY) {
    $env:EXO_PREPLAY_TRANSCRIPT = $null
}
$env:EXO_DIAGNOSTIC_AUTO_LOG = $null
$env:EXO_DIAGNOSTIC_AUTO_DETAIL = $null
$env:EXO_DIAGNOSTIC_AUTO_PREPLAY = $null
$originalTranscript = $env:EXO_SESSION_TRANSCRIPT

function Add-Warning([string]$Message) {
    if (!$warnings.Contains($Message)) { $warnings.Add($Message) }
}
function Open-Log([string]$Path) {
    if (!$Path -or $Path -ieq 'nul') { return $null }
    try {
        $stream = [IO.File]::Open($Path,[IO.FileMode]::Create,[IO.FileAccess]::Write,
            [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        $writer = [IO.StreamWriter]::new($stream,$utf8)
        $writer.AutoFlush = $true
        return $writer
    } catch { Add-Warning ('Could not write log: '+$Path); return $null }
}
function Start-Session([string]$Path) {
    try {
        $full = [IO.Path]::GetFullPath($Path)
        if ([IO.Path]::GetFileName($full) -cne 'crash-report.txt') { return $false }
        $directory = [IO.Path]::GetDirectoryName($full)
        [void][IO.Directory]::CreateDirectory($directory)
        [IO.File]::WriteAllText($full,"EXO launch report`r`nStarted UTC: $($started.ToString('o'))`r`nLaunch in progress.`r`n",$utf8)
        $script:session = $directory
        $script:report = $full
        return $true
    } catch { return $false }
}
function Write-Transcript([string]$Line,[bool]$Display) {
    if ($Display) { [Console]::WriteLine($Line) }
    # An explicit caller-requested transcript retains its original full-capture
    # behavior. The default session log retains the newest two 8 MiB segments.
    if ($mirror) {
        try { $mirror.WriteLine($Line) }
        catch {
            try { $mirror.Dispose() } catch { }
            $script:mirror = $null
            Add-Warning 'Console logging stopped: explicit transcript'
        }
    }
    if (!$transcript) { return }
    if ($utf8.GetByteCount($Line) -gt $consoleLimit) {
        $Line = '[EXO] Oversized line; final characters follow: '+$Line.Substring([math]::Max(0,$Line.Length-2097152))
        $script:consoleTruncated = $true
    }
    $lineBytes = $utf8.GetByteCount($Line) + 2
    if ($consoleBytes + $lineBytes -gt $consoleLimit) {
        try {
            $transcript.Dispose()
            $script:transcript = $null
            $current = Join-Path $session 'console.log'
            $previous = Join-Path $session 'console.previous.log'
            if ([IO.File]::Exists($previous)) { [IO.File]::Delete($previous) }
            [IO.File]::Move($current,$previous)
            $script:transcript = Open-Log $current
            $script:consoleBytes = 0L
            $script:consoleRotations++
            $script:consoleTruncated = $true
        } catch { Add-Warning 'Console rotation failed; subsequent session output could not be saved.' }
    }
    if ($transcript) {
        try { $transcript.WriteLine($Line); $script:consoleBytes += $lineBytes }
        catch {
            try { $transcript.Dispose() } catch { }
            $script:transcript = $null
            Add-Warning 'Console logging stopped: session transcript'
        }
    }
}
function Invoke-LoggedCommand([string]$Command,[bool]$Display) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = [Environment]::SystemDirectory+'\cmd.exe'
    $info.Arguments = '/d /v:off /s /c "'+$Command+' 2>&1"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $false
    $info.RedirectStandardOutput = $true
    # stderr is merged in cmd, so one reader drains both streams without the
    # stdout/stderr deadlock possible with sequential redirected-pipe readers.
    $process = [Diagnostics.Process]::Start($info)
    try {
        while ($null -ne ($line = $process.StandardOutput.ReadLine())) {
            Write-Transcript $line $Display
        }
        $process.WaitForExit()
        return [int]$process.ExitCode
    } finally { $process.Dispose() }
}
function Copy-LogTail([string]$Source,[string]$Name) {
    if (!$session -or !$Source -or $Source -ieq 'nul') { return }
    $destination = Join-Path $session $Name
    try {
        if ([IO.Path]::GetFullPath($Source) -ieq $destination -or ![IO.File]::Exists($Source)) { return }
        $sourceStream = [IO.File]::Open($Source,[IO.FileMode]::Open,[IO.FileAccess]::Read,
            [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        try {
            $output = [IO.File]::Open($destination,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::Read)
            try {
                if ($sourceStream.Length -gt 4MB) {
                    [void]$sourceStream.Seek(-4MB,[IO.SeekOrigin]::End)
                    Add-Warning ($Name+' contains only the final 4 MiB of the explicitly selected log.')
                }
                $sourceStream.CopyTo($output)
            } finally { $output.Dispose() }
        } finally { $sourceStream.Dispose() }
    } catch { Add-Warning ('Could not preserve log: '+$Source) }
}
function Get-Drivers {
    $result = [Collections.Generic.List[object]]::new()
    try {
        $directx = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\DirectX')
        if ($directx) {
            try {
                foreach ($name in ($directx.GetSubKeyNames() | Select-Object -First 16)) {
                    $key = $directx.OpenSubKey($name)
                    if (!$key) { continue }
                    try {
                        $version = $key.GetValue('DriverVersion')
                        if ($null -ne $version) {
                            $result.Add([ordered]@{description=[string]$key.GetValue('Description');
                                vendor=[string]$key.GetValue('VendorId');device=[string]$key.GetValue('DeviceId');
                                driver_version=[string]$version;umd_version=[string]$key.GetValue('UMDVersion')})
                        }
                    } finally { $key.Dispose() }
                }
            } finally { $directx.Dispose() }
        }
    } catch { Add-Warning 'Display-driver metadata could not be read.' }
    return ,$result.ToArray()
}
function Record-Memory([string]$Phase) {
    try {
        if (-not ('Exo.PlayDiagnostics.Memory' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace Exo.PlayDiagnostics {
    public static class Memory {
        [StructLayout(LayoutKind.Sequential)]
        public struct Status {
            public uint Length, Load;
            public ulong TotalPhysical, AvailablePhysical, CommitLimit, AvailableCommit;
            public ulong TotalVirtual, AvailableVirtual, ExtendedVirtual;
        }
        [DllImport("kernel32.dll", SetLastError=true)]
        private static extern bool GlobalMemoryStatusEx(ref Status value);
        public static Status Read() {
            Status value = new Status();
            value.Length = (uint)Marshal.SizeOf(typeof(Status));
            if (!GlobalMemoryStatusEx(ref value)) throw new System.ComponentModel.Win32Exception(Marshal.GetLastWin32Error());
            return value;
        }
    }
}
'@
        }
        $value = [Exo.PlayDiagnostics.Memory]::Read()
        $memory.Add([ordered]@{phase=$Phase;utc=[DateTime]::UtcNow.ToString('o');
            physical_total_bytes=$value.TotalPhysical;physical_available_bytes=$value.AvailablePhysical;
            reported_commit_limit_bytes=$value.CommitLimit;available_commit_bytes=$value.AvailableCommit;
            memory_load_percent=$value.Load})
    } catch { Add-Warning 'Memory snapshots were unavailable; diagnostic collection did not block Play.' }
}
function Save-Report {
    if (!$report) { return }
    $unsigned = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$code),0)
    $hex = '0x'+$unsigned.ToString('X8')
    $classification = if ($code -eq 0) { 'normal exit' }
        elseif ($unsigned -eq 3221225477L) { if ($stage -eq 'runtime') { 'runtime access violation' } else { 'preparation access violation' } }
        elseif ($code -in 130,1223 -or $unsigned -eq 3221225786L) { 'cancelled' }
        else { 'launch or runtime failure' }
    # Deliberately scoped: never collect the complete process environment.
    $settings = [ordered]@{}
    foreach ($name in @('EXO_KEEP_WARM_CACHE','EXO_SKIP_PRERECORDED','VICTORY_CONSOLE',
        'VICTORY_MENU_FILE','VICTORY_CACHE_DIR','VICTORY_DATA_DIR','VICTORY_ADAPTER',
        'VICTORY_COMMIT_FLOOR_MB','VICTORY_SKIP_BINK','VICTORY_FRAMEGEN','VICTORY_FSR_FRAMEGEN',
        'VICTORY_STREAMLINE_PRESENT')) {
        $value = [Environment]::GetEnvironmentVariable($name,'Process')
        if ($null -ne $value) { $settings[$name] = $value }
    }
    $rendererVersion = ''
    try { $rendererVersion = [Diagnostics.FileVersionInfo]::GetVersionInfo($env:EXO_RENDERER).FileVersion }
    catch { Add-Warning 'Renderer file-version metadata could not be read.' }
    $drivers = Get-Drivers
    $record = [ordered]@{schema=1;started_utc=$started.ToString('o');ended_utc=[DateTime]::UtcNow.ToString('o');
        stage=$stage;runtime_started=$runtimeStarted;exit_signed=[int]$code;exit_hex=$hex;classification=$classification;
        package=$env:EXO_RELEASE;game=$env:VICTORY_GAME_DIR;renderer=$env:EXO_RENDERER;renderer_file_version=$rendererVersion;
        selected_or_inherited_settings=$settings;drivers=$drivers;renderer_log=$env:VICTORY_LOG_FILE;
        diagnostic_log=$env:VICTORY_DIAG_LOG_PATH;console_truncated=$consoleTruncated;console_rotations=$consoleRotations;
        memory_snapshots=$memory.ToArray();graphics_profile_snapshot=$(if ([IO.File]::Exists((Join-Path $session 'selected-graphics-profile.txt'))) { Join-Path $session 'selected-graphics-profile.txt' } else { $null });
        launch_error=$launchError;warnings=$warnings.ToArray()}
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add('EXO launch report')
    $lines.Add('Started UTC: '+$record.started_utc)
    $lines.Add('Ended UTC: '+$record.ended_utc)
    $lines.Add('Stage: '+$stage)
    $lines.Add('Runtime started: '+$runtimeStarted)
    $lines.Add('Exit: '+$code+' ('+$hex+')')
    $lines.Add('Result: '+$classification)
    if ($unsigned -eq 3221225477L) {
        $lines.Add('The process accessed an invalid memory address. This code alone does not identify the faulty component or prove a cache, driver, RAM, or installation problem.')
    }
    if ($launchError) { $lines.Add('Launch error: '+$launchError) }
    $lines.Add('')
    $lines.Add('Package: '+$env:EXO_RELEASE)
    $lines.Add('Game folder: '+$env:VICTORY_GAME_DIR)
    $lines.Add('Renderer: '+$env:EXO_RENDERER)
    $lines.Add('Renderer file version: '+$rendererVersion)
    $lines.Add('Renderer log: '+$env:VICTORY_LOG_FILE)
    $lines.Add('Diagnostic log: '+$env:VICTORY_DIAG_LOG_PATH)
    $lines.Add('Session files: '+$session)
    $lines.Add('')
    $lines.Add('Selected or inherited launch settings (the child profile applies additional defaults):')
    foreach ($item in $settings.GetEnumerator()) { $lines.Add($item.Key+'='+$item.Value) }
    foreach ($driver in $drivers) {
        $lines.Add('Display driver: '+$driver.description+' | vendor '+$driver.vendor+' | device '+$driver.device+' | version '+$driver.driver_version+' | UMD '+$driver.umd_version)
    }
    foreach ($sample in $memory) {
        $lines.Add('Memory '+$sample.phase+' UTC '+$sample.utc+': available physical '+$sample.physical_available_bytes+
            ' bytes; available commit '+$sample.available_commit_bytes+' bytes; reported commit limit '+$sample.reported_commit_limit_bytes+' bytes.')
    }
    if ($memory.Count) { $lines.Add('These are boundary snapshots, not the peak or minimum during gameplay. They do not establish the cause of an access violation.') }
    foreach ($warning in $warnings) { $lines.Add('Diagnostic note: '+$warning) }
    if ($consoleTruncated) { $lines.Add('Console capture is bounded. Read console.previous.log followed by console.log for the retained final output. Rotations: '+$consoleRotations) }
    $lines.Add('')
    $lines.Add('No game saves or prepared cache were reset by diagnostic collection.')
    [IO.File]::WriteAllText((Join-Path $session 'session.json'),($record | ConvertTo-Json -Depth 5),$utf8)
    [IO.File]::WriteAllLines($report,$lines,$utf8)
}

try {
    if ($env:EXO_DIAGNOSTIC_REPORT) { [void](Start-Session $env:EXO_DIAGNOSTIC_REPORT) }
    if (!$session) {
        $id = $started.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N')
        $roots = @($env:EXO_DIAGNOSTICS_DIR)
        if ($env:LOCALAPPDATA) { $roots += Join-Path $env:LOCALAPPDATA 'EXO Launcher\Diagnostics' }
        try { $roots += Join-Path ([IO.Path]::GetTempPath()) 'EXO Launcher\Diagnostics' } catch { }
        foreach ($directory in $roots) {
            try {
                if ($directory -and (Start-Session (Join-Path (Join-Path $directory $id) 'crash-report.txt'))) { break }
            } catch { Add-Warning 'A diagnostic folder path was unavailable.' }
        }
    }
    if ($session) {
        if ($env:EXO_DIAGNOSTIC_POINTER) {
            try {
                # The GUI owns a unique, existing pointer. Never recreate it
                # after that GUI has closed and removed its temporary file.
                $pointerStream = [IO.File]::Open($env:EXO_DIAGNOSTIC_POINTER,[IO.FileMode]::Truncate,
                    [IO.FileAccess]::Write,[IO.FileShare]::Read)
                try { $pointerBytes=$utf8.GetBytes($report); $pointerStream.Write($pointerBytes,0,$pointerBytes.Length) }
                finally { $pointerStream.Dispose() }
            } catch { Add-Warning 'The launcher could not be notified of the report location.' }
        }
        $transcript = Open-Log (Join-Path $session 'console.log')
        if (!$env:EXO_PREPLAY_TRANSCRIPT) {
            $env:EXO_PREPLAY_TRANSCRIPT = Join-Path $session 'warm.log'
            $env:EXO_DIAGNOSTIC_AUTO_PREPLAY = $env:EXO_PREPLAY_TRANSCRIPT
        }
    } else {
        Add-Warning 'A persistent session directory could not be created.'
        [Console]::Error.WriteLine('EXO could not create a crash-report folder. The game launch will continue.')
    }
    # GUI routing identifies this one launch, never a later inherited restart.
    $env:EXO_DIAGNOSTIC_REPORT = $null
    $env:EXO_DIAGNOSTIC_POINTER = $null
    try {
        if ($originalTranscript -and $originalTranscript -ine 'nul' -and
            (!$session -or [IO.Path]::GetFullPath($originalTranscript) -ine (Join-Path $session 'console.log'))) {
            $mirror = Open-Log $originalTranscript
        }
    } catch { Add-Warning 'The explicitly selected console log path was unavailable.' }
    $fallback = if ($session) { $session } else { $env:EXO_RUN_DIR }
    if (!$env:VICTORY_LOG_FILE) {
        $env:VICTORY_LOG_FILE = Join-Path $fallback $(if ($session) { 'renderer.log' } else { 'exo-renderer.log' })
        $env:EXO_DIAGNOSTIC_AUTO_LOG = $env:VICTORY_LOG_FILE
    }
    if (!$env:VICTORY_DIAG_LOG_PATH) {
        $env:VICTORY_DIAG_LOG_PATH = Join-Path $fallback $(if ($session) { 'renderer-diagnostics.log' } else { 'exo-diagnostics.log' })
        $env:EXO_DIAGNOSTIC_AUTO_DETAIL = $env:VICTORY_DIAG_LOG_PATH
    }
    $env:EXO_DIAGNOSTIC_WARM_SCRIPT = Join-Path $PSScriptRoot 'Run-Warm.ps1'
    Record-Memory 'before_preparation'
    Write-Transcript '[EXO] Checking shader preparation.' $true
    $code = Invoke-LoggedCommand '"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "%EXO_DIAGNOSTIC_WARM_SCRIPT%" -BeforePlay' $true
    if ($code -eq 0) {
        $stage = 'runtime'
        $arguments = [Collections.Generic.List[string]]::new()
        for ($i=0;$i -lt $RendererArguments.Count;$i++) {
            $name = 'EXO_DIAGNOSTIC_ARG_'+$i
            [Environment]::SetEnvironmentVariable($name,$RendererArguments[$i],'Process')
            $arguments.Add('"%'+$name+'%"')
        }
        Write-Transcript '[EXO] Starting renderer.' $true
        Record-Memory 'before_runtime'
        $runtimeStarted = $true
        $code = Invoke-LoggedCommand ('"%EXO_PLAY_COMMAND%" '+[string]::Join(' ',$arguments)) (!$session)
    }
} catch {
    $launchError = $_.Exception.Message
    $code = 1
    [Console]::Error.WriteLine('EXO could not start or observe Play: '+$launchError)
} finally {
    Record-Memory 'after_child_exit'
    foreach ($writer in @($transcript,$mirror)) { if ($writer) { try { $writer.Dispose() } catch { } } }
    Copy-LogTail $env:VICTORY_LOG_FILE 'renderer.log'
    Copy-LogTail $env:VICTORY_DIAG_LOG_PATH 'renderer-diagnostics.log'
    Copy-LogTail $env:EXO_PREPLAY_TRANSCRIPT 'warm.log'
    Copy-LogTail $env:VICTORY_MENU_FILE 'selected-graphics-profile.txt'
    try { Save-Report }
    catch { [Console]::Error.WriteLine('EXO could not finish the crash report: '+$_.Exception.Message) }
    if ($code -ne 0) {
        $unsigned = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$code),0)
        [Console]::Error.WriteLine('EXO Play stopped with code '+$code+' (0x'+$unsigned.ToString('X8')+').')
        if ($report -and [IO.File]::Exists($report)) { [Console]::Error.WriteLine('Crash report: '+$report) }
    }
}
exit $code
