#Requires -Version 5.1
[CmdletBinding()]
param([switch]$BeforePlay)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$statusFile = $env:EXO_WARM_PROGRESS_FILE
$writer = $null
. (Join-Path $PSScriptRoot 'Persistent-WarmCache.ps1')
$keepWarmCache = Get-EXOKeepWarmCache
$warmIdentity = $null
$warmSelection = $null
$warmHints = $env:VICTORY_PIPELINE_HINTS_FILE

function Show-State([string]$state, [string]$message) {
    [Console]::WriteLine($message)
    if ($writer) { $writer.WriteLine('[EXO] ' + $message) }
    if (!$statusFile) { return }
    try {
        $stream = [IO.File]::Open($statusFile, [IO.FileMode]::Truncate, [IO.FileAccess]::Write,
            [IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        try {
            $bytes = $utf8.GetBytes($state + [Environment]::NewLine + $message)
            $stream.Write($bytes, 0, $bytes.Length)
        } finally { $stream.Dispose() }
    } catch [IO.IOException] {} catch [UnauthorizedAccessException] {}
}

function Invoke-Stage([ValidateSet('recorded','preview','cold')][string]$mode) {
    $arguments = @{ recorded='--warm-recorded'; preview='--exo-warm-preview'; cold='--exo-prepare-cold' }
    $stage = @{
        identity=''; verified=$false; selected=$false; progress=$false; invalid=$false; nativeError=''
        matched=0L; missing=0L; previous=0L; quarantined=0L; planned=-1L; deferred=0L
        attempted=0L; built=0L; declined=0L; failed=0L; status=''; exitCode=1
    }
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = [Environment]::SystemDirectory + '\cmd.exe'
    # Use a single environment expansion inside quotes, including for paths with % or &.
    $info.Arguments = '/d /v:off /s /c ""%EXO_PLAY_COMMAND%" ' + $arguments[$mode] + ' 2>&1"'
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $false
    $info.RedirectStandardInput = $true
    $info.RedirectStandardOutput = $true
    $process = [Diagnostics.Process]::Start($info)
    try {
        $process.StandardInput.Close()
        $display = [Diagnostics.Stopwatch]::StartNew()
        while ($null -ne ($line = $process.StandardOutput.ReadLine())) {
            if ($writer) { $writer.WriteLine($line) }
            if ($mode -eq 'cold') {
                if ($line -match '^EXO shader cache identity: ([0-9a-f]{64})\.$') {
                    $stage.identity=$Matches[1]
                } elseif ($line -match '^EXO shader cache ready: ([1-9][0-9]*) shader entries\.$') {
                    $stage.verified = $true
                    Show-State 'active' ("Translated shaders ready. {0:N0} verified cache entries." -f [long]$Matches[1])
                } elseif ($line -match '\[1/3 SHADERS\].*?([0-9.]+)%' -and $display.Elapsed.TotalSeconds -ge 1) {
                    Show-State 'active' ("Preparing the installed shaders. {0}% checked." -f $Matches[1])
                    $display.Restart()
                } elseif ($line.Trim() -and $line -notmatch '\[1/3 SHADERS\]') { [Console]::WriteLine($line) }
                continue
            }
            if ($line -match '^Error:\s*(.*)') { $stage.nativeError = $Matches[1]; continue }
            if ($line -match '^Regular Play driver/profile [0-9a-f]{16} verified by the installed worker on (.+)\.$') {
                $stage.verified = $true
            } elseif ($line -match '^Opening hints: \d+ verified locally, (\d+) ordinary recipes deferred') {
                $stage.deferred = [long]$Matches[1]
            } elseif ($line -match '^(\d+) recorded recipes matched, (\d+) missing from the recipe book; (\d+) previously built for this driver/profile, (\d+) quarantined, (\d+) to attempt on (.+)\.$') {
                $stage.selected = $true
                $stage.matched = [long]$Matches[1]; $stage.missing = [long]$Matches[2]
                $stage.previous = [long]$Matches[3]; $stage.quarantined = [long]$Matches[4]
                $stage.planned = [long]$Matches[5]
                if ($stage.matched -ne $stage.previous + $stage.quarantined + $stage.planned + $stage.deferred) { $stage.invalid = $true }
                Show-State 'active' ("{0:N0} pipelines to warm on {1}. {2:N0} already cached." -f $stage.planned, $Matches[6], $stage.previous)
            } elseif ($line -match '^Driver warm: (\d+) of (\d+) attempted, (\d+) built, (\d+) declined or unavailable, (\d+) failed\.') {
                $attempted = [long]$Matches[1]; $planned = [long]$Matches[2]
                $built = [long]$Matches[3]; $declined = [long]$Matches[4]; $failed = [long]$Matches[5]
                if (!$stage.selected -or $planned -ne $stage.planned -or $attempted -lt $stage.attempted -or
                    $attempted -gt $planned -or $attempted -ne $built + $declined + $failed -or
                    $built -lt $stage.built -or $declined -lt $stage.declined -or $failed -lt $stage.failed) { $stage.invalid = $true }
                $stage.progress = $true; $stage.attempted = $attempted
                $stage.built = $built; $stage.declined = $declined; $stage.failed = $failed
                Show-State 'active' ("Shaders {0:N0} / {1:N0}. {2:N0} built, {3:N0} unavailable, {4:N0} failed." -f $attempted, $planned, $built, $declined, $failed)
            } elseif ($line -match '\[2/3 PIPELINES\] (\d+) known, (\d+) already cached \(skipped\), (\d+) bad -> (\d+) to build') {
                $stage.selected = $true; $stage.matched = [long]$Matches[1]; $stage.previous = [long]$Matches[2]
                $stage.quarantined = [long]$Matches[3]; $stage.planned = [long]$Matches[4]
                $stage.status = 'Cache status. {0:N0} known recipes, {1:N0} cached marks, {2:N0} quarantined.' -f $stage.matched,$stage.previous,$stage.quarantined
                if ($mode -eq 'preview') { Show-State 'active' ("{0:N0} recorded preview pipelines to warm." -f $stage.planned) }
            } elseif ($mode -eq 'preview' -and $line -match '\[2/3 PIPELINES\] (\d+) built in .+? \((\d+) skipped by switches, (\d+) failed\)') {
                $reported = [long]$Matches[1]; $stage.declined = [long]$Matches[2]; $stage.failed = [long]$Matches[3]
                $stage.progress = $true; $stage.built = $reported - $stage.declined
                $stage.attempted = $reported + $stage.failed
                if (!$stage.selected -or $stage.built -lt 0 -or $stage.attempted -ne $stage.planned) { $stage.invalid = $true }
            }
        }
        $process.WaitForExit()
        $stage.exitCode = $process.ExitCode
    } finally { $process.Dispose() }
    return $stage
}

function Stage-Result($stage, [bool]$preview, [bool]$checking) {
    $out = @{ state='error'; code=1; cold=$false; message='' }
    $counts = '{0:N0} built, {1:N0} previously cached, {2:N0} declined, {3:N0} quarantined, {4:N0} missing recipes, {5:N0} failed.' -f $stage.built,$stage.previous,$stage.declined,$stage.quarantined,$stage.missing,$stage.failed
    if ($stage.exitCode -in 130,1223,-1073741510) {
        $out.state='cancelled'; $out.code=130; $out.message="Shader warmup was cancelled. $counts"
    } elseif ($stage.invalid) {
        $out.message="The worker gave inconsistent pipeline counts. $counts"
    } elseif ($checking -and $stage.exitCode -eq 0 -and !$stage.nativeError -and $stage.status) {
        $out.state='complete'; $out.code=0; $out.message=$stage.status
    } elseif (!$preview -and $stage.nativeError -match '^No recorded pipelines\b|^No recorded keys matched\b') {
        $out.state='empty'; $out.cold=$true; $out.message="No usable recorded pipeline list for this profile. $counts"
    } else {
        $finished = $stage.selected -and ($preview -or $stage.verified) -and
            ($stage.planned -eq 0 -or ($stage.progress -and $stage.attempted -eq $stage.planned))
        $solelyQuarantined = $stage.nativeError -match '^Every matched pipeline is quarantined\.' -and
            $stage.matched -gt 0 -and $stage.quarantined -eq $stage.matched -and $stage.planned -eq 0
        $solelyDeclined = $stage.nativeError -match '^No host pipeline was built for this driver/profile\.' -and
            $stage.planned -gt 0 -and $stage.declined -eq $stage.planned -and $stage.previous -eq 0
        if ($stage.failed -gt 0 -or (($stage.exitCode -ne 0 -or $stage.nativeError) -and !$solelyQuarantined -and !$solelyDeclined)) {
            $out.code=if ($stage.exitCode -ne 0) { $stage.exitCode } else { 1 }
            $out.message="Shader warmup stopped (code $($out.code)). $($stage.nativeError) $counts"
        } elseif (!$finished) {
            $out.state='unconfirmed'; $out.message="Shader warmup did not verify completion. $counts"
        } else {
            $out.state='complete'; $out.code=0
            $out.message="Recorded shader pass finished. $counts"
            if (!$stage.previous -and !$stage.built) { $out.cold=$true }
        }
    }
    return $out
}

$mutex = $null
$owned = $false
$code = 1
try {
    $checking = !$BeforePlay -and $env:EXO_WARM_JOURNAL_STATUS -eq '1'
    $preview = $false
    $cache = [IO.Path]::GetFullPath($env:VICTORY_CACHE_DIR)
    if ($checking -and ![IO.Directory]::Exists((Join-Path $cache 'pipelines'))) {
        Show-State 'complete' 'No pipeline journal exists for this cache yet.'
        exit 0
    }
    if (!$checking) {
        $release = [IO.Path]::GetFullPath($env:EXO_RELEASE)
        $renderer = [IO.Path]::GetFullPath($env:EXO_RENDERER)
        $standard = Join-Path $release 'EXO-Runtime\EXO-Renderer.exe'
        $native60 = Join-Path $release 'EXO-Native60\EXO-Runtime\EXO-Renderer.exe'
        $preview = $renderer -ieq (Join-Path $release 'EXO-Stream-Preview\EXO-Renderer.exe')
        if ($renderer -ieq $standard) { $env:VICTORY_RUNNER = Join-Path $release 'EXO-Launcher\Warm\EXO Warm Coordinator.exe' }
        elseif ($renderer -ieq $native60) { $env:VICTORY_RUNNER = Join-Path $release 'EXO-Native60\EXO-Launcher\Warm\EXO Warm Coordinator.exe' }
        elseif ($preview) { $env:VICTORY_RUNNER = $renderer }
        else { throw 'The release does not contain a shader warm worker for the selected renderer.' }
        if (![IO.File]::Exists($env:VICTORY_RUNNER)) { throw 'The matching shader worker is missing. Extract the entire Windows release.' }
        [IO.Directory]::CreateDirectory($cache) | Out-Null
        if ($BeforePlay) {
            $env:VICTORY_LOG_FILE = Join-Path $cache 'exo-preplay-worker.log'
            $env:VICTORY_DIAG_LOG_PATH = Join-Path $cache 'exo-preplay-worker-diagnostics.log'
        }
        $env:VICTORY_WARM_SHARED = '0'
        $env:VICTORY_WARM_LIBRARY_THREADS = '1'
        $env:EXO_WARM_JOURNAL_STATUS = '0'
    }
    $transcript = if (!$BeforePlay) { $env:EXO_SESSION_TRANSCRIPT } elseif ($env:EXO_PREPLAY_TRANSCRIPT) { $env:EXO_PREPLAY_TRANSCRIPT } else { Join-Path $cache 'exo-preplay-warm.log' }

    if (!$checking) {
        # Coordinators and preview can write the same journal even across installs.
        $identity = $cache.TrimEnd([IO.Path]::DirectorySeparatorChar).ToUpperInvariant()
        $hash = [Security.Cryptography.SHA256]::Create()
        try { $key = [BitConverter]::ToString($hash.ComputeHash($utf8.GetBytes($identity))).Replace('-', '') }
        finally { $hash.Dispose() }
        $mutex = [Threading.Mutex]::new($false, "Local\EXO-Shader-Cache-$key")
        try {
            $owned = $mutex.WaitOne(0)
            if (!$owned -and !$BeforePlay) {
                Show-State 'busy' 'Warm Shaders is already running for this cache. Follow progress in the first window.'
                exit 0
            }
            if (!$owned) { Show-State 'busy' 'Waiting for the shader warmup already running for this cache...' }
            while (!$owned) { $owned = $mutex.WaitOne(500) }
        } catch [Threading.AbandonedMutexException] { $owned = $true }
    }
    if ($transcript -and $transcript -ine 'nul') {
        $log = [IO.File]::Open($transcript,[IO.FileMode]::Create,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete)
        $writer = [IO.StreamWriter]::new($log,$utf8); $writer.AutoFlush=$true
    }
    if (!$checking) {
        if ($env:EXO_RECIPE_UPGRADE_DEFAULT -eq '1') {
            $migration = & (Join-Path $PSScriptRoot 'Import-LegacyRecipes.ps1')
            if ($migration) { Show-State 'active' $migration }
        }
        # A driver journal can survive deletion of the translated shaders. Validate both
        # layers independently on every launch, while holding the cache writer lock.
        $selectedWorker = $env:VICTORY_RUNNER
        $env:VICTORY_RUNNER = $env:EXO_RENDERER
        Show-State 'active' 'Checking translated shaders from the installed game...'
        try { $cold = Invoke-Stage 'cold' }
        finally { $env:VICTORY_RUNNER = $selectedWorker }
        if ($cold.exitCode -ne 0 -or !$cold.verified) {
            $code = if ($cold.exitCode -ne 0) { $cold.exitCode } else { 1 }
            Show-State 'error' ("Installed shader preparation did not finish (code $code). Check $transcript.")
            exit $code
        }
        if ($keepWarmCache -and !$preview) {
            try {
                $warmIdentity = Get-EXOWarmIdentity $cold.identity $renderer $selectedWorker $PSScriptRoot
            }
            catch { Show-State 'active' 'Checking the warm cache before it can be reused.' }
            if ($BeforePlay -and $warmIdentity -and (Test-EXOWarmReceipt $cache $warmIdentity)) {
                Show-State 'complete' 'Warm cache verified. Starting without another warmup.'
                $code = 0
                exit 0
            }
            if ($warmIdentity) {
                try { $warmSelection = Get-EXOWarmSelection $cache }
                catch { $warmSelection = $null }
            }
        }
    }
    Show-State 'active' 'Checking pipelines for the selected renderer and graphics profile...'
    $mode = if ($preview) { 'preview' } else { 'recorded' }
    $stage = Invoke-Stage $mode
    $result = Stage-Result $stage $preview $checking
    Show-State $result.state $result.message
    if (!$checking -and $result.code -eq 0 -and $stage.deferred -gt 0) {
        # Hints can temporarily displace ordinary recipes from the worker's first selection.
        # A second pass without priorities covers the entire previously used list.
        $env:VICTORY_PIPELINE_HINTS_FILE = $null
        Show-State 'active' ("Checking {0:N0} ordinary recipes deferred behind opening hints..." -f $stage.deferred)
        $stage = Invoke-Stage 'recorded'
        $result = Stage-Result $stage $false $false
        Show-State $result.state $result.message
    }
    $code = $result.code
    if (!$checking -and $result.cold) {
        # An actual previous play is needed to describe each game-specific pipeline state.
        # The completed install-local translation above is still required on this first start.
        $code = 0
        Show-State 'complete' 'Installed shaders are ready. New pipeline combinations will be recorded during gameplay.'
    }
    if (!$checking -and $keepWarmCache -and $warmIdentity -and $code -eq 0 -and !$result.cold -and
        $stage.verified -and (Test-EXOWarmCoverage $stage)) {
        try {
            # Only a verified complete pass can establish reuse. A corrupt,
            # missing, changed or partially written artifact never grants a hit.
            # The worker snapshots its recipe inputs; a simultaneous game can
            # append new ones without this launcher's warm mutex. Never label
            # those new inputs as covered by an earlier selection.
            $env:VICTORY_PIPELINE_HINTS_FILE = $warmHints
            if (!$warmSelection -or $warmIdentity -cne (Get-EXOWarmIdentity $cold.identity $renderer $selectedWorker $PSScriptRoot)) {
                throw 'Warm inputs changed while the worker was running.'
            }
            Save-EXOWarmReceipt $cache $warmIdentity $stage $warmSelection
            Show-State 'complete' ($result.message + ' Saved for later launches.')
        } catch {
            # Cache retention is optional; a completed ordinary warm remains valid.
            Show-State 'complete' ($result.message + ' The cache will be checked again next time.')
        }
    }
    if ($BeforePlay -and $code -ne 0) { Show-State 'error' "Play is paused. Check the shader warm log at $transcript and relaunch after correcting the error." }
} catch {
    Show-State 'error' ('Shader warmup could not finish. ' + $_.Exception.Message)
    $code = 1
} finally {
    if ($writer) { $writer.Dispose() }
    if ($owned) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}
exit $code
