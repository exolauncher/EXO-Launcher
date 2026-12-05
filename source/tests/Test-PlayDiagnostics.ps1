#Requires -Version 5.1
[CmdletBinding()]
param([string]$ResultDirectory = (Join-Path $env:TEMP ('EXO-PlayDiagnostics-QA-'+[guid]::NewGuid().ToString('N'))))
$ErrorActionPreference = 'Stop'
$source = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$result = [IO.Path]::GetFullPath($ResultDirectory)
[void][IO.Directory]::CreateDirectory($result)
$fixture = Join-Path $result 'Release with spaces & parentheses (QA)'
$compatibility = Join-Path $fixture 'EXO-Launcher\Compatibility'
$runtime = Join-Path $fixture 'EXO-Runtime'
$game = Join-Path $result 'Game with spaces & parentheses (QA)'
$cache = Join-Path $result 'Private cache (QA)'
$data = Join-Path $result 'Private saves (QA)'
foreach ($directory in @($compatibility,$runtime,$game,$cache,$data)) { [void][IO.Directory]::CreateDirectory($directory) }
foreach ($name in @('Existing-Profile.cmd','Play-Profile.cmd','Run-Play.ps1')) {
    [IO.File]::Copy((Join-Path $source ('package\EXO-Launcher\Compatibility\'+$name)),(Join-Path $compatibility $name),$true)
}
# Only the warm child and renderer are fixtures. The real CMD dispatch,
# production profile, diagnostic runner, pipe capture and exit paths execute.
[IO.File]::WriteAllText((Join-Path $compatibility 'Run-Warm.ps1'),@'
param([switch]$BeforePlay)
Write-Output 'fixture warm stdout'
[Console]::Error.WriteLine('fixture warm stderr')
if ($env:EXO_PREPLAY_TRANSCRIPT) {
    try { [IO.File]::WriteAllText($env:EXO_PREPLAY_TRANSCRIPT,'fixture warm transcript') } catch { }
}
exit ([int]$env:EXO_QA_WARM_CODE)
'@)
[IO.File]::WriteAllText((Join-Path $game 'game_scarlett_master.exe'),'Synthetic marker. Not executable.')
[IO.File]::WriteAllText((Join-Path $fixture 'EXO-Launcher\exo-settings.txt'),"VICTORY_MENU_FPS=60`r`nVICTORY_FRAMEGEN=0`r`n")
[IO.File]::WriteAllText((Join-Path $cache 'retain-cache.txt'),'cache sentinel')
[IO.File]::WriteAllText((Join-Path $data 'retain-save.txt'),'save sentinel')
$cacheHash = (Get-FileHash -LiteralPath (Join-Path $cache 'retain-cache.txt') -Algorithm SHA256).Hash
$saveHash = (Get-FileHash -LiteralPath (Join-Path $data 'retain-save.txt') -Algorithm SHA256).Hash
$childSource = Join-Path $result 'FixtureRenderer.cs'
$child = Join-Path $runtime 'EXO-Renderer.exe'
[IO.File]::WriteAllText($childSource,@'
using System;
using System.IO;
internal static class FixtureRenderer {
    private static void Log(string variable, string text) {
        string path = Environment.GetEnvironmentVariable(variable);
        if (String.IsNullOrEmpty(path)) return;
        try { File.WriteAllText(path, text); } catch (IOException) { } catch (UnauthorizedAccessException) { }
    }
    public static int Main(string[] args) {
        if (args.Length == 1 && args[0] == "--version") { Console.WriteLine("EXO fixture 1.2.3"); return 0; }
        Console.WriteLine("fixture renderer stdout");
        Console.Error.WriteLine("fixture renderer stderr");
        if (Environment.GetEnvironmentVariable("EXO_QA_FLOOD") == "1") {
            string line = new String('x', 1024);
            for (int i = 0; i < 9000; ++i) Console.WriteLine(line);
            Console.Error.WriteLine("fixture trailing panic after console rotation");
        }
        Log("EXO_QA_ARGUMENTS", String.Join("\n", args));
        Log("EXO_QA_ROUTING", (Environment.GetEnvironmentVariable("EXO_DIAGNOSTIC_REPORT") ?? "") + "\n" +
            (Environment.GetEnvironmentVariable("EXO_DIAGNOSTIC_POINTER") ?? ""));
        Log("EXO_QA_RENDERED", "renderer invoked");
        Log("VICTORY_LOG_FILE", "fixture renderer log");
        Log("VICTORY_DIAG_LOG_PATH", "fixture diagnostic log");
        int code;
        return Int32.TryParse(Environment.GetEnvironmentVariable("EXO_QA_EXIT_CODE"), out code) ? code : 0;
    }
}
'@)
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (![IO.File]::Exists($compiler)) { throw 'The .NET Framework C# compiler is required for this native fixture.' }
& $compiler /nologo /target:exe ('/out:'+$child) $childSource
if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($child)) { throw 'Fixture renderer compilation failed.' }
$checks = [Collections.Generic.List[string]]::new()
$runs = [Collections.Generic.List[object]]::new()

function Assert([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Run-Fixture([string]$Name,[int]$ExitCode,[int]$WarmCode=0,[hashtable]$Overrides=@{},[switch]$Check,[switch]$Arguments) {
    $run = Join-Path $result $Name
    [void][IO.Directory]::CreateDirectory($run)
    $report = Join-Path $run 'crash-report.txt'
    $marker = Join-Path $run 'renderer-called.txt'
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = [Environment]::SystemDirectory+'\cmd.exe'
    $info.Arguments = '/d /v:off /s /c ""%EXO_QA_ENTRY%"'+$(if ($Check) { ' --check' } elseif ($Arguments) { ' --fixture-value "%EXO_QA_LABEL%"' } else { '' })+' 2>&1"'
    $info.WorkingDirectory = $fixture
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    foreach ($environmentName in @($info.EnvironmentVariables.Keys)) {
        if ($environmentName -match '^(EXO_|VICTORY_)') { $info.EnvironmentVariables.Remove($environmentName) }
    }
    $values = @{
        EXO_QA_ENTRY=(Join-Path $compatibility 'Existing-Profile.cmd'); EXO_ACTION='play'; EXO_GAME_DIR=$game;
        EXO_RENDERER=$child; EXO_CACHE_DIR=$cache; EXO_DATA_DIR=$data;
        EXO_DIAGNOSTIC_REPORT=$report; EXO_DIAGNOSTICS_DIR=(Join-Path $run 'fallback reports');
        EXO_QA_EXIT_CODE=[string]$ExitCode; EXO_QA_WARM_CODE=[string]$WarmCode; EXO_QA_RENDERED=$marker;
        EXO_QA_ARGUMENTS=(Join-Path $run 'renderer-arguments.txt'); EXO_QA_LABEL='Path with spaces & parentheses (QA) 100% ! literal';
        EXO_QA_ROUTING=(Join-Path $run 'renderer-routing.txt');
        LOCALAPPDATA=(Join-Path $run 'private app data')
    }
    foreach ($entry in $Overrides.GetEnumerator()) { $values[$entry.Key] = $entry.Value }
    foreach ($entry in $values.GetEnumerator()) { $info.EnvironmentVariables[$entry.Key] = [string]$entry.Value }
    $process = [Diagnostics.Process]::Start($info)
    try {
        $outputTask = $process.StandardOutput.ReadToEndAsync()
        if (!$process.WaitForExit(30000)) {
            & (Join-Path ([Environment]::SystemDirectory) 'taskkill.exe') /PID $process.Id /T /F | Out-Null
            throw ('Fixture exceeded its 30-second deadline: '+$Name)
        }
        $output = $outputTask.GetAwaiter().GetResult()
        $observed = [int]$process.ExitCode
    } finally { $process.Dispose() }
    [IO.File]::WriteAllText((Join-Path $run 'wrapper-output.txt'),$output)
    $record = if ([IO.File]::Exists((Join-Path $run 'session.json'))) {
        [IO.File]::ReadAllText((Join-Path $run 'session.json')) | ConvertFrom-Json
    } else { $null }
    $runs.Add([ordered]@{name=$Name;exit_code=$observed;report=$report})
    return [pscustomobject]@{exit=$observed;root=$run;report=$report;record=$record;output=$output;rendered=[IO.File]::Exists($marker)}
}

$passed = $false
$failure = ''
try {
    $normal = Run-Fixture '01-normal' 0
    Assert ($normal.exit -eq 0 -and $normal.rendered -and $normal.record.runtime_started -and
        $normal.record.exit_signed -eq 0 -and $normal.record.exit_hex -ceq '0x00000000') 'Normal exit was changed or not recorded.'
    $console = [IO.File]::ReadAllText((Join-Path $normal.root 'console.log'))
    Assert ($console.Contains('fixture renderer stdout') -and $console.Contains('fixture renderer stderr') -and
        $console.Contains('fixture warm stdout') -and $console.Contains('fixture warm stderr')) 'Merged console evidence is incomplete.'
    Assert ([IO.File]::ReadAllText((Join-Path $normal.root 'renderer.log')) -ceq 'fixture renderer log') 'Runtime log was not retained.'
    Assert ([IO.File]::ReadAllText((Join-Path $normal.root 'renderer-diagnostics.log')) -ceq 'fixture diagnostic log') 'Diagnostic log was not retained.'
    Assert ([IO.File]::ReadAllText((Join-Path $normal.root 'selected-graphics-profile.txt')) -ceq
        [IO.File]::ReadAllText((Join-Path $fixture 'EXO-Launcher\exo-settings.txt'))) 'The selected graphics profile was not preserved before wrapper cleanup.'
    Assert ([IO.File]::ReadAllText((Join-Path $normal.root 'renderer-routing.txt')) -ceq "`n") 'One-launch GUI diagnostic routing leaked into the renderer restart environment.'
    $checks.Add('Real CMD/profile/PowerShell chain retains normal exit and all three Play logs with paths containing spaces, ampersand and parentheses.')

    $crash = Run-Fixture '02-access-violation-exit' -1073741819
    Assert ($crash.exit -eq -1073741819 -and $crash.rendered -and $crash.record.exit_signed -eq -1073741819 -and
        $crash.record.exit_hex -ceq '0xC0000005' -and $crash.record.classification -ceq 'runtime access violation') 'Access-violation code was lost or misclassified.'
    Assert ([IO.File]::ReadAllText($crash.report).Contains('code alone does not identify')) 'Report overstates the crash diagnosis.'
    $checks.Add('A fake native child returning 0xC0000005 preserves the signed exit through every wrapper and records the bounded classification; no real crash is induced.')

    $warmFailure = Run-Fixture '03-warm-failure' 0 17
    Assert ($warmFailure.exit -eq 17 -and !$warmFailure.rendered -and !$warmFailure.record.runtime_started -and
        $warmFailure.record.stage -ceq 'preparation') 'Preparation failure launched the renderer or lost its exit code.'
    $checks.Add('Preparation failure is reported and does not launch the renderer.')

    $external = Join-Path $result 'Explicit logs & spaces (QA)'
    [void][IO.Directory]::CreateDirectory($external)
    $overrides = @{ EXO_LOG_FILE=(Join-Path $external 'selected-renderer.log');
        EXO_DIAGNOSTIC_LOG=(Join-Path $external 'selected-diagnostics.log');
        EXO_SESSION_TRANSCRIPT=(Join-Path $external 'selected-console.log') }
    $explicit = Run-Fixture '04-explicit-log-paths' -1073741819 0 $overrides
    Assert ($explicit.exit -eq -1073741819 -and [IO.File]::ReadAllText($overrides.EXO_LOG_FILE) -ceq 'fixture renderer log' -and
        [IO.File]::ReadAllText($overrides.EXO_DIAGNOSTIC_LOG) -ceq 'fixture diagnostic log') 'Explicit runtime log locations were not preserved.'
    Assert ([IO.File]::ReadAllText((Join-Path $explicit.root 'console.log')) -ceq [IO.File]::ReadAllText($overrides.EXO_SESSION_TRANSCRIPT)) 'Explicit console transcript did not receive the same output.'
    Assert ([IO.File]::ReadAllText((Join-Path $explicit.root 'renderer.log')) -ceq 'fixture renderer log') 'Explicit runtime log was not copied into the session.'
    $checks.Add('Explicit log overrides remain active and their evidence is also preserved in the unique session.')

    $blocked = Join-Path $result 'not-a-directory'
    [IO.File]::WriteAllText($blocked,'file blocks diagnostic folder')
    $mirrorFailure = Run-Fixture '05-console-path-failure' -1073741819 0 @{EXO_SESSION_TRANSCRIPT=(Join-Path $blocked 'console.log')}
    Assert ($mirrorFailure.exit -eq -1073741819 -and $mirrorFailure.rendered -and $mirrorFailure.record.warnings.Count -gt 0) 'Console logging failure changed the renderer exit or blocked Play.'
    $checks.Add('An unwritable explicit transcript is nonfatal and is recorded as a diagnostic warning.')

    $noStorage = Run-Fixture '06-no-diagnostic-storage' -1073741819 0 @{
        EXO_DIAGNOSTIC_REPORT=(Join-Path $blocked 'crash-report.txt'); EXO_DIAGNOSTICS_DIR=$blocked;
        LOCALAPPDATA=$blocked; TEMP=$blocked; TMP=$blocked }
    Assert ($noStorage.exit -eq -1073741819 -and $noStorage.rendered) 'Diagnostic folder failure changed the actual child exit or blocked Play.'
    Assert ($noStorage.output.Contains('could not create a crash-report folder')) 'Unavailable diagnostic storage was not disclosed.'
    $checks.Add('When every diagnostic storage candidate is blocked, Play continues and the actual child exit is preserved.')

    $pointer = Join-Path $result 'fallback-report-pointer.txt'
    [IO.File]::WriteAllText($pointer,'')
    $fallback = Run-Fixture '07-report-fallback' -1073741819 0 @{
        EXO_DIAGNOSTIC_REPORT=(Join-Path $blocked 'crash-report.txt');EXO_DIAGNOSTIC_POINTER=$pointer }
    $actualReport = [IO.File]::ReadAllText($pointer)
    Assert ($fallback.exit -eq -1073741819 -and [IO.File]::Exists($actualReport) -and
        [IO.File]::ReadAllText($actualReport).Contains('runtime access violation')) 'The actual fallback report location was not returned to the GUI pointer.'
    $checks.Add('A rejected requested report path falls back without changing exit and publishes the actual report location to the unique GUI pointer.')

    $warmCrash = Run-Fixture '08-preparation-access-violation' 0 -1073741819
    Assert ($warmCrash.exit -eq -1073741819 -and !$warmCrash.rendered -and
        $warmCrash.record.classification -ceq 'preparation access violation') 'A warm-stage access violation was incorrectly called a runtime crash.'
    $checks.Add('Preparation access violation retains the native code and is distinguished from the gameplay process.')

    $tail = Run-Fixture '09-console-tail' -1073741819 0 @{EXO_QA_FLOOD='1'}
    Assert ($tail.exit -eq -1073741819 -and $tail.record.console_rotations -gt 0 -and
        [IO.File]::ReadAllText((Join-Path $tail.root 'console.log')).Contains('fixture trailing panic after console rotation')) 'Bounded console capture lost the final failure evidence.'
    Assert (([IO.FileInfo]::new((Join-Path $tail.root 'console.log'))).Length -le 8MB -and
        ([IO.FileInfo]::new((Join-Path $tail.root 'console.previous.log'))).Length -le 8MB) 'Session console rotation exceeded its bounds.'
    $checks.Add('More than 8 MiB of native output rotates bounded session logs while preserving the final error line.')

    $arguments = Run-Fixture '10-forwarded-arguments' 0 0 @{} -Arguments
    $argv = [IO.File]::ReadAllLines((Join-Path $arguments.root 'renderer-arguments.txt'))
    Assert ($arguments.exit -eq 0 -and $argv[$argv.Length-2] -ceq '--fixture-value' -and
        $argv[$argv.Length-1] -ceq 'Path with spaces & parentheses (QA) 100% ! literal') 'Renderer argument forwarding changed a quoted value.'
    $checks.Add('Direct CMD arguments survive the PowerShell boundary and retain spaces, ampersand, parentheses, percent and exclamation characters.')

    $check = Run-Fixture '11-readiness-check' 0 0 @{} -Check
    Assert ($check.exit -eq 0 -and !$check.rendered -and !$check.record -and $check.output.Contains('1.2.3')) 'Existing --check behavior changed.'
    $checks.Add('The direct CMD --check path remains a version check without warming or launching gameplay.')

    $restart = Run-Fixture '12-inherited-restart' 0 0 @{
        VICTORY_LOG_FILE=(Join-Path $normal.root 'renderer.log'); EXO_DIAGNOSTIC_AUTO_LOG=(Join-Path $normal.root 'renderer.log');
        VICTORY_DIAG_LOG_PATH=(Join-Path $normal.root 'renderer-diagnostics.log'); EXO_DIAGNOSTIC_AUTO_DETAIL=(Join-Path $normal.root 'renderer-diagnostics.log');
        EXO_PREPLAY_TRANSCRIPT=(Join-Path $normal.root 'warm.log'); EXO_DIAGNOSTIC_AUTO_PREPLAY=(Join-Path $normal.root 'warm.log') }
    Assert ($restart.exit -eq 0 -and $restart.record.renderer_log -ceq (Join-Path $restart.root 'renderer.log') -and
        $restart.record.diagnostic_log -ceq (Join-Path $restart.root 'renderer-diagnostics.log')) 'Inherited restart reused the prior automatically chosen runtime log paths.'
    $checks.Add('A simulated in-game restart replaces only inherited diagnostic defaults and selects a fresh session while explicit log overrides remain supported.')

    Assert ((Get-FileHash -LiteralPath (Join-Path $cache 'retain-cache.txt') -Algorithm SHA256).Hash -ceq $cacheHash -and
        (Get-FileHash -LiteralPath (Join-Path $data 'retain-save.txt') -Algorithm SHA256).Hash -ceq $saveHash) 'A save or cache sentinel was changed.'
    $checks.Add('All fixture cache/save sentinels remain byte-identical.')
    $passed = $true
} catch { $failure = $_.Exception.ToString() }
$summary = [ordered]@{passed=$passed;failure=$failure;checks=$checks.ToArray();runs=$runs.ToArray();
    real_game_launched=$false;real_gpu_warmup=$false;real_access_violation_induced=$false;
    scope='Production CMD, profile and Play diagnostic wrapper with a compiled fake native renderer and small warm child fixture.'}
[IO.File]::WriteAllText((Join-Path $result 'play-diagnostics-qa.json'),($summary | ConvertTo-Json -Depth 6))
Write-Output ('Diagnostic checks passed: '+$checks.Count+'; result: '+$result)
if (!$passed) { throw $failure }
