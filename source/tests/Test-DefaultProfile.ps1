#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ReleaseRoot,
    [string]$ResultDirectory = (Join-Path $env:TEMP ('EXO-DefaultProfile-QA-'+[guid]::NewGuid().ToString('N')))
)

$ErrorActionPreference = 'Stop'
$release = [IO.Path]::GetFullPath($ReleaseRoot)
$profileCommand = Join-Path $release 'EXO-Launcher\Compatibility\Play-Profile.cmd'
if (![IO.File]::Exists($profileCommand)) { throw ('Production profile not found: '+$profileCommand) }
$profileHash = (Get-FileHash -LiteralPath $profileCommand -Algorithm SHA256).Hash.ToLowerInvariant()
$result = [IO.Path]::GetFullPath($ResultDirectory)
$game = Join-Path $result 'Synthetic game directory'
foreach ($directory in @($result,$game)) { [void][IO.Directory]::CreateDirectory($directory) }
$utf8 = [Text.UTF8Encoding]::new($false)
$childSource = Join-Path $result 'ProfileRecorder.cs'
$child = Join-Path $result 'ProfileRecorder.exe'
[IO.File]::WriteAllText($childSource,@'
using System;
using System.IO;
internal static class ProfileRecorder {
    public static int Main(string[] args) {
        File.WriteAllLines(Environment.GetEnvironmentVariable("EXO_QA_ARGV"), args);
        File.WriteAllLines(Environment.GetEnvironmentVariable("EXO_QA_FLAGS"), new string[] {
            Environment.GetEnvironmentVariable("VICTORY_NATIVE_1440P") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_RENDER_1080P") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_STREAMLINE_PRESENT") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_WATER_LIGHT") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_TITLE_FPS") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_MENU_FPS") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_FRAME_INTERVAL_MS") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_FRAMEGEN") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_FSR_FRAMEGEN") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_FRAMEGEN_X") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_MENU_FRAMEGEN") ?? "",
            Environment.GetEnvironmentVariable("VICTORY_MENU_FG_TYPE") ?? ""
        });
        Console.WriteLine("Synthetic renderer recorded the production profile arguments.");
        return 0;
    }
}
'@,$utf8)
$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (![IO.File]::Exists($compiler)) { throw 'The .NET Framework C# compiler is required for this native fixture.' }
& $compiler /nologo /target:exe ('/out:'+$child) $childSource
if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($child)) { throw 'Profile recorder compilation failed.' }

function Assert([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
$cases = @(
    @{name='01-fresh'; overrides=@{}; console='series-s'; native='0'; render=''; present='1'; water='1'},
    @{name='02-explicit-series-x'; overrides=@{VICTORY_CONSOLE='series-x'}; console='series-x'; native='0'; render=''; present='1'; water='1'},
    @{name='03-explicit-series-s'; overrides=@{VICTORY_CONSOLE='series-s'}; console='series-s'; native='0'; render=''; present='1'; water='1'},
    @{name='04-inherited-native-1440p'; overrides=@{VICTORY_NATIVE_1440P='1'}; console='series-x'; native='1'; render=''; present='1'; water='1'},
    @{name='05-inherited-render-1080p'; overrides=@{VICTORY_RENDER_1080P='1'}; console='series-x'; native='0'; render='1'; present='1'; water='1'},
    @{name='06-explicit-present-off'; overrides=@{VICTORY_STREAMLINE_PRESENT='0'}; console='series-s'; native='0'; render=''; present='0'; water='1'},
    @{name='07-explicit-present-on'; overrides=@{VICTORY_STREAMLINE_PRESENT='1'}; console='series-s'; native='0'; render=''; present='1'; water='1'},
    @{name='08-explicit-water-off'; overrides=@{VICTORY_WATER_LIGHT='0'}; console='series-s'; native='0'; render=''; present='1'; water='0'},
    @{name='09-explicit-water-on'; overrides=@{VICTORY_WATER_LIGHT='1'}; console='series-s'; native='0'; render=''; present='1'; water='1'},
    @{name='10-menu-fps-120'; overrides=@{VICTORY_MENU_FPS='120'}; menu_fps='120'},
    @{name='11-explicit-advanced-title-fps'; overrides=@{VICTORY_TITLE_FPS='30';VICTORY_MENU_FPS='120';VICTORY_FRAME_INTERVAL_MS='8.333'}; title_fps='30';menu_fps='120';interval='8.333'},
    @{name='12-player-fsr-frame-generation'; overrides=@{VICTORY_FRAMEGEN='0';VICTORY_FSR_FRAMEGEN='1';VICTORY_FRAMEGEN_X='2';VICTORY_MENU_FRAMEGEN='2';VICTORY_MENU_FG_TYPE='fsr'}; fg='0';fsr='1';multiplier='2';menu_fg='2';fg_type='fsr'},
    @{name='13-player-dlss-frame-generation'; overrides=@{VICTORY_FRAMEGEN='1';VICTORY_FSR_FRAMEGEN='0';VICTORY_FRAMEGEN_X='2';VICTORY_MENU_FRAMEGEN='2';VICTORY_MENU_FG_TYPE='dlss'}; fg='1';fsr='0';multiplier='2';menu_fg='2';fg_type='dlss'},
    @{name='14-player-frame-generation-off'; overrides=@{VICTORY_FRAMEGEN='0';VICTORY_FSR_FRAMEGEN='0';VICTORY_FRAMEGEN_X='0';VICTORY_MENU_FRAMEGEN='0';VICTORY_MENU_FG_TYPE='auto'};fg='0';fsr='0';multiplier='0';menu_fg='0';fg_type='auto'},
    @{name='15-player-auto-frame-generation'; overrides=@{VICTORY_FRAMEGEN='1';VICTORY_FSR_FRAMEGEN='1';VICTORY_FRAMEGEN_X='2';VICTORY_MENU_FRAMEGEN='2';VICTORY_MENU_FG_TYPE='auto'};fg='1';fsr='1';multiplier='2';menu_fg='2';fg_type='auto'},
    @{name='16-menu-fps-unlimited'; overrides=@{VICTORY_MENU_FPS='0';VICTORY_FRAME_INTERVAL_MS='0'};menu_fps='0';interval='0'}
)
$defaults=@{console='series-s';native='0';render='';present='1';water='1';title_fps='';menu_fps='';interval='0';fg='0';fsr='1';multiplier='0';menu_fg='';fg_type=''}
foreach ($case in $cases) {
    foreach ($key in $defaults.Keys) { if (!$case.ContainsKey($key)) { $case[$key]=$defaults[$key] } }
}
$runs = [Collections.Generic.List[object]]::new()
$passed = $false
$failure = ''
try {
    foreach ($case in $cases) {
        $run = Join-Path $result $case.name
        [void][IO.Directory]::CreateDirectory($run)
        $argsFile = Join-Path $run 'arguments.txt'
        $flagsFile = Join-Path $run 'flags.txt'
        # Remove only our own prior evidence, so rerunning cannot pass on stale output.
        foreach ($file in @($argsFile,$flagsFile)) { if ([IO.File]::Exists($file)) { [IO.File]::Delete($file) } }
        $info = [Diagnostics.ProcessStartInfo]::new()
        $info.FileName = [Environment]::SystemDirectory+'\cmd.exe'
        $info.Arguments = '/d /v:off /s /c ""%EXO_QA_PROFILE_ENTRY%" 2>&1"'
        $info.WorkingDirectory = $result
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        foreach ($name in @($info.EnvironmentVariables.Keys)) {
            if ($name -match '^(EXO_|VICTORY_)') { $info.EnvironmentVariables.Remove($name) }
        }
        $values = @{
            EXO_QA_PROFILE_ENTRY=$profileCommand; EXO_QA_ARGV=$argsFile; EXO_QA_FLAGS=$flagsFile;
            EXO_RELEASE=$release; VICTORY_RUNNER=$child; VICTORY_GAME_DIR=$game;
            VICTORY_CACHE_DIR=(Join-Path $run 'unused cache');
            VICTORY_MENU_FILE=(Join-Path $release 'EXO-Launcher\exo-settings.txt');
            VICTORY_LOG_FILE=(Join-Path $run 'unused-renderer.log');
            VICTORY_DIAG_LOG_PATH=(Join-Path $run 'unused-diagnostic.log')
        }
        foreach ($entry in $case.overrides.GetEnumerator()) { $values[$entry.Key] = $entry.Value }
        foreach ($entry in $values.GetEnumerator()) { $info.EnvironmentVariables[$entry.Key] = [string]$entry.Value }
        $process = [Diagnostics.Process]::Start($info)
        try {
            $outputTask = $process.StandardOutput.ReadToEndAsync()
            if (!$process.WaitForExit(10000)) {
                & (Join-Path ([Environment]::SystemDirectory) 'taskkill.exe') /PID $process.Id /T /F | Out-Null
                throw ('Synthetic profile fixture exceeded 10 seconds: '+$case.name)
            }
            $output = $outputTask.GetAwaiter().GetResult()
            $code = [int]$process.ExitCode
        } finally { $process.Dispose() }
        [IO.File]::WriteAllText((Join-Path $run 'wrapper-output.txt'),$output,$utf8)
        Assert ($code -eq 0) ($case.name+': production profile returned '+$code)
        Assert ([IO.File]::Exists($argsFile) -and [IO.File]::Exists($flagsFile)) ($case.name+': synthetic renderer was not called')
        $argv = [IO.File]::ReadAllLines($argsFile)
        $flags = [IO.File]::ReadAllLines($flagsFile)
        Assert ($argv.Length -eq 5 -and $argv[0] -ceq 'run' -and
            $argv[1] -ceq (Join-Path $game 'game_scarlett_master.exe') -and
            $argv[2] -ceq '--console' -and $argv[3] -ceq $case.console -and $argv[4] -ceq '--execute') ($case.name+': unexpected native arguments: '+[string]::Join(' | ',$argv))
        Assert ($flags.Length -eq 12 -and $flags[0] -ceq $case.native -and $flags[1] -ceq $case.render) ($case.name+': explicit render flags changed: '+[string]::Join(' | ',$flags))
        Assert ($flags[2] -ceq $case.present) ($case.name+': unexpected Streamline presentation setting: '+$flags[2])
        Assert ($flags[3] -ceq $case.water) ($case.name+': unexpected water lighting setting: '+$flags[3])
        Assert ($flags[4] -ceq $case.title_fps -and $flags[5] -ceq $case.menu_fps -and $flags[6] -ceq $case.interval) ($case.name+': frame-rate preferences were overridden: '+[string]::Join(' | ',$flags))
        Assert ($flags[7] -ceq $case.fg -and $flags[8] -ceq $case.fsr -and $flags[9] -ceq $case.multiplier -and $flags[10] -ceq $case.menu_fg -and $flags[11] -ceq $case.fg_type) ($case.name+': frame-generation preferences were overridden: '+[string]::Join(' | ',$flags))
        $runs.Add([ordered]@{name=$case.name;passed=$true;console=$argv[3];
            native_1440p=$flags[0];render_1080p=$flags[1];streamline_present=$flags[2];water_light=$flags[3];
            title_fps=$flags[4];menu_fps=$flags[5];frame_interval_ms=$flags[6];framegen=$flags[7];fsr_framegen=$flags[8];
            framegen_multiplier=$flags[9];menu_framegen=$flags[10];fg_type=$flags[11];arguments=$argv})
        Write-Output ('PASS '+$case.name+': '+$argv[3]+', Streamline present='+$flags[2]+', Water light='+$flags[3])
    }
    Assert (((Get-FileHash -LiteralPath $profileCommand -Algorithm SHA256).Hash.ToLowerInvariant()) -ceq $profileHash) 'The production profile changed during the fixture.'
    $passed = $true
} catch { $failure = $_.Exception.ToString() }

# Manual native source review, separate from this sixteen-case execution:
# apps/victory/src/run.rs:479-495 applies saved MENU_OUTPUT; :571-576 selects
# Series S for 720p/1080p and Series X for 1440p/2160p after the CMD console.
# :300-307 documents the title's Series S output as 1920x1080.
# run.rs::apply_menu_settings imports saved non-menu overrides after CMD defaults,
# including an explicit VICTORY_WATER_LIGHT=0. That native path is unchanged.
# This recorder deliberately does not parse or simulate the native F1 settings.
$summary = [ordered]@{
    passed=$passed;failure=$failure;profile=$profileCommand;profile_sha256=$profileHash;runs=$runs.ToArray();
    real_game_launched=$false;real_gpu_warmup=$false;native_f1_parser_executed=$false;
    scope='Sixteen native CMD launches of production Play-Profile.cmd using a compiled argument/environment recorder; water defaults, explicit overrides, unmasked FPS preferences and player FSR/DLSS/auto/off frame-generation choices are asserted. No GPU-generated frames are exercised.';
    manual_native_source_review=@{
        source='apps/victory/src/run.rs';reviewed_utc_date='2026-12-05';
        finding='Saved MENU_OUTPUT overrides the CLI console: 720p/1080p select Series S; 1440p/2160p select Series X. Series S title output is 1920x1080.';
        method='Manual inspection of lines 300-307, 479-495 and 571-576; not asserted by the synthetic renderer.'
    }
}
[IO.File]::WriteAllText((Join-Path $result 'default-profile-qa.json'),($summary | ConvertTo-Json -Depth 6),$utf8)
Write-Output ('Default profile cases passed: '+$runs.Count+'/'+$cases.Count+'; result: '+$result)
if (!$passed) { throw $failure }
