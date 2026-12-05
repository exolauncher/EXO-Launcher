#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ReleaseDirectory,
    [Parameter(Mandatory=$true)][string]$ResultDirectory
)
$ErrorActionPreference='Stop'
$release=[IO.Path]::GetFullPath($ReleaseDirectory)
$result=[IO.Path]::GetFullPath($ResultDirectory)
if ([IO.Directory]::Exists($result)) { throw 'Use a new result directory for these isolated fixtures.' }
[void][IO.Directory]::CreateDirectory($result)
$utf8=[Text.UTF8Encoding]::new($false)
$fixture=Join-Path $result 'Console profile with spaces & parentheses (QA)'
$compat=Join-Path $fixture 'EXO-Launcher\Compatibility'
foreach ($part in @('Tools','EXO-Runtime','EXO-Launcher\Warm','EXO-Launcher\Compatibility','EXO-Launcher\profiles')) {
    [void][IO.Directory]::CreateDirectory((Join-Path $fixture $part))
}
function Put([string]$Path,[string]$Value) { [IO.File]::WriteAllText($Path,$Value,$utf8) }
function Hash([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Assert([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Backups([string]$Path) { @(Get-ChildItem -LiteralPath ([IO.Path]::GetDirectoryName($Path)) -File | Where-Object { $_.Name.StartsWith([IO.Path]::GetFileName($Path)+'.before-exo-') }) }
$production=Join-Path $release 'Tools\Play-Native60.ps1'
$productionHash=Hash $production
$script=Join-Path $fixture 'Tools\Play-Native60.ps1'
[IO.File]::Copy($production,$script,$false)
$productionInputs=@{}
foreach ($name in @('Persistent-WarmCache.ps1','Run-Warm.ps1','Play-Profile.cmd','Prepare-ColdShaders.ps1','Existing-Profile.cmd')) {
    $path=Join-Path $release ('EXO-Launcher\Compatibility\'+$name)
    $productionInputs['EXO-Launcher/Compatibility/'+$name]=Hash $path
    [IO.File]::Copy($path,(Join-Path $compat $name),$false)
}
foreach ($name in @('Play-Performance.cmd','Warm Shaders.cmd')) {
    $path=Join-Path $release $name
    $productionInputs[$name]=Hash $path
    [IO.File]::Copy($path,(Join-Path $fixture $name),$false)
}
Put (Join-Path $compat 'Ensure-Ready.cmd') "@echo off`r`nexit /b 0`r`n"
$renderer=Join-Path $fixture 'EXO-Runtime\EXO-Renderer.exe'
$worker=Join-Path $fixture 'EXO-Launcher\Warm\EXO Warm Coordinator.exe'
Put $renderer 'Inert renderer identity fixture; never executed.'
$recorderSource=Join-Path $result 'ConsoleRecorder.cs'
$recorder=Join-Path $result 'ConsoleRecorder.exe'
Put $recorderSource @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Web.Script.Serialization;
internal static class ConsoleRecorder {
    static string Get(string name) { return Environment.GetEnvironmentVariable(name) ?? ""; }
    static string Value(Dictionary<string,string> values,string key) { string v; return values.TryGetValue(key,out v) ? v : ""; }
    static int Main(string[] args) {
        string file=Get("VICTORY_MENU_FILE");
        bool exists=File.Exists(file);
        string[] lines=exists ? File.ReadAllLines(file) : new string[0];
        var effective=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
        var saved=new Dictionary<string,string>(StringComparer.Ordinal);
        foreach (System.Collections.DictionaryEntry e in Environment.GetEnvironmentVariables()) effective[(string)e.Key]=(string)e.Value;
        // Independent model of the inspected run.rs precedence. These are
        // dispatch fixtures, not execution of the renderer or a GPU backend.
        foreach (string raw in lines) {
            string line=raw.Trim(); if(line.Length==0 || line.StartsWith("#")) continue;
            int equal=line.IndexOf('='); if(equal<0) continue;
            string key=line.Substring(0,equal).Trim(), value=line.Substring(equal+1).Trim();
            saved[key]=value;
            if(key.StartsWith("VICTORY_") && !key.StartsWith("VICTORY_MENU_")) {
                if(value.Length==0) effective.Remove(key); else effective[key]=value;
            }
        }
        string output=Value(saved,"VICTORY_MENU_OUTPUT");
        if(output.Length>0) effective["VICTORY_OUTPUT"]=output;
        output=Value(effective,"VICTORY_OUTPUT");
        if(output.Length>0) effective["VICTORY_MENU_OUTPUT"]=output;
        string console=Value(effective,"VICTORY_CONSOLE");
        output=Value(effective,"VICTORY_MENU_OUTPUT");
        if(output=="1280x720" || output=="1920x1080") console="series-s";
        if(output=="2560x1440" || output=="3840x2160") console="series-x";
        string fgType=Value(saved,"VICTORY_MENU_FG_TYPE").ToLowerInvariant();
        if(fgType=="fsr") { effective["VICTORY_FRAMEGEN"]="0"; effective["VICTORY_FSR_FRAMEGEN"]="1"; }
        if(fgType=="dlss") { effective["VICTORY_FRAMEGEN"]="1"; effective["VICTORY_FSR_FRAMEGEN"]=Get("VICTORY_FIDELITYFX_DIR").Length>0 ? "1" : "0"; }
        if(fgType=="auto") { effective["VICTORY_FRAMEGEN"]="1"; effective["VICTORY_FSR_FRAMEGEN"]="1"; }
        if(saved.ContainsKey("VICTORY_MENU_FRAMEGEN")) effective["VICTORY_FRAMEGEN_X"]=Value(saved,"VICTORY_MENU_FRAMEGEN");
        string fps=Value(saved,"VICTORY_MENU_FPS");
        if(fps=="0" || fps=="1000") effective["VICTORY_FRAME_INTERVAL_MS"]="0";
        if(fps=="30") effective["VICTORY_FRAME_INTERVAL_MS"]="33.333";
        if(fps=="60") effective["VICTORY_FRAME_INTERVAL_MS"]="16.667";
        if(fps=="120") effective["VICTORY_FRAME_INTERVAL_MS"]="8.333";
        var environment=new Dictionary<string,string>();
        foreach(string key in new[]{"VICTORY_MENU_FPS","VICTORY_MENU_FRAMEGEN","VICTORY_MENU_FG_TYPE","VICTORY_TITLE_FPS","VICTORY_FRAME_INTERVAL_MS","VICTORY_FRAME_INTERVAL_US","VICTORY_FRAMEGEN","VICTORY_FSR_FRAMEGEN","VICTORY_FRAMEGEN_X","VICTORY_MENU_ARGS","EXO_NATIVE60_BASE_PROFILE","EXO_NATIVE60_IN_SESSION"}) environment[key]=Get(key);
        var record=new Dictionary<string,object> {
            {"console",Get("VICTORY_CONSOLE")},{"menu_console",Get("VICTORY_MENU_CONSOLE")},
            {"selection",Get("EXO_CONSOLE_PROFILE")},{"action",Get("EXO_ACTION")},
            {"native",Get("VICTORY_NATIVE_1440P")},{"render",Get("VICTORY_RENDER_1080P")},
            {"effective_native",Value(effective,"VICTORY_NATIVE_1440P")},{"effective_render",Value(effective,"VICTORY_RENDER_1080P")},
            {"menu_output",Get("VICTORY_MENU_OUTPUT")},{"output",Get("VICTORY_OUTPUT")},
            {"effective_console_from_native_precedence",console},{"effective_fg_type",fgType},
            {"effective_fg",Value(effective,"VICTORY_FRAMEGEN")},{"effective_fsr",Value(effective,"VICTORY_FSR_FRAMEGEN")},
            {"effective_fg_x",Value(effective,"VICTORY_FRAMEGEN_X")},{"effective_interval_ms",Value(effective,"VICTORY_FRAME_INTERVAL_MS")},
            {"profile_file",file},{"exo_profile_file",Get("EXO_PROFILE_FILE")},{"profile_exists",exists},
            {"restart_command",Get("EXO_RESTART_COMMAND")},{"environment",environment},{"profile",lines},{"args",args}};
        string save=Get("EXO_TEST_SAVE_TEXT");
        if(save.Length>0) {
            // Simulate F1's atomic file replacement, then let the parent verify
            // retention and a fresh process rereading those exact bytes.
            string tmp=file+".fixture-save-"+Guid.NewGuid().ToString("N")+".tmp";
            File.WriteAllText(tmp,save,new UTF8Encoding(false));
            if(File.Exists(file)) File.Replace(tmp,file,null); else File.Move(tmp,file);
        }
        File.WriteAllText(Get("EXO_TEST_RECORD"),new JavaScriptSerializer().Serialize(record));
        int exitCode; return Int32.TryParse(Get("EXO_TEST_EXIT_CODE"),out exitCode) ? exitCode : 0;
    }
}
'@
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (![IO.File]::Exists($csc)) { $csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework\v4.0.30319\csc.exe' }
& $csc /nologo /noconfig /target:exe /r:System.dll /r:System.Web.Extensions.dll "/out:$recorder" $recorderSource
if ($LASTEXITCODE -ne 0 -or ![IO.File]::Exists($recorder)) { throw 'Console recorder compilation failed.' }
[IO.File]::Copy($recorder,$worker,$false)
Put (Join-Path $compat 'Existing-Profile.cmd') "@echo off`r`n`"%EXO_TEST_RECORDER%`" %*`r`nexit /b %errorlevel%`r`n"
function Invoke-Fixture([string]$Label,[hashtable]$Environment,[string]$Flags='', [string]$Wrapper='') {
    $record=Join-Path $result ($Label+'.json')
    $info=[Diagnostics.ProcessStartInfo]::new()
    if ($Wrapper) {
        $info.FileName=$env:ComSpec
        $info.Arguments='/d /s /c ""'+(Join-Path $fixture $Wrapper)+'""'
    } else {
        $info.FileName=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $info.Arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+$script+'" -Primary '+$Flags
    }
    $info.UseShellExecute=$false; $info.CreateNoWindow=$true; $info.RedirectStandardOutput=$true; $info.RedirectStandardError=$true
    foreach ($key in @($info.EnvironmentVariables.Keys)) { if ($key -match '^(VICTORY_|EXO_)') { $info.EnvironmentVariables.Remove($key) } }
    $info.EnvironmentVariables['EXO_TEST_RECORDER']=$recorder
    $info.EnvironmentVariables['EXO_TEST_RECORD']=$record
    foreach ($entry in $Environment.GetEnumerator()) { $info.EnvironmentVariables[$entry.Key]=$entry.Value }
    $process=[Diagnostics.Process]::Start($info)
    try {
        $outTask=$process.StandardOutput.ReadToEndAsync(); $errTask=$process.StandardError.ReadToEndAsync()
        if (!$process.WaitForExit(20000)) { $process.Kill(); throw ('Owned fixture timed out: '+$Label) }
        $output=$outTask.GetAwaiter().GetResult()+$errTask.GetAwaiter().GetResult(); $exitCode=$process.ExitCode
    } finally { $process.Dispose() }
    Put (Join-Path $result ($Label+'.log')) $output
    $seen=if ([IO.File]::Exists($record)) { [IO.File]::ReadAllText($record)|ConvertFrom-Json } else { $null }
    return @{code=$exitCode;seen=$seen;output=$output}
}
function Assert-Reached($Run,[string]$Label,[int]$Code=0) { Assert ($Run.code -eq $Code -and $null -ne $Run.seen) ($Label+': recorder was not reached with expected exit: '+$Run.output) }
function Assert-Persistent($Seen,[string]$Profile,[string]$Label) {
    Assert ($Seen.profile_file -ceq $Profile -and $Seen.exo_profile_file -ceq $Profile -and [IO.File]::Exists($Profile)) ($Label+': real persistent settings path was not used')
    Assert ($Seen.restart_command -ceq (Join-Path $fixture 'Play-Performance.cmd') -and !$Seen.environment.VICTORY_MENU_ARGS -and !$Seen.environment.EXO_NATIVE60_IN_SESSION -and !$Seen.environment.EXO_NATIVE60_BASE_PROFILE) ($Label+': restart would retain a diagnostic or temporary profile')
}
$sentinels=@('EXO-Launcher\exo-controls.txt','personal-saves\slot.sav','persistent-cache\keep.cache')
foreach ($relative in $sentinels) {
    $path=Join-Path $fixture $relative; [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)); Put $path ('Unchanged '+$relative)
}
$sentinelHashes=@{}; foreach ($relative in $sentinels) { $sentinelHashes[$relative]=Hash (Join-Path $fixture $relative) }
$cases=@(
    @{name='fresh-s';selection='series-s';lines=@();env=@{}},
    @{name='fresh-x';selection='series-x';lines=@();env=@{};fps='120';fg='3';type='dlss'},
    @{name='s-saved-high-output';selection='series-s';lines=@('VICTORY_MENU_OUTPUT=2560x1440','VICTORY_OUTPUT=3840x2160','VICTORY_NATIVE_1440P=1','VICTORY_RENDER_1080P=1');after=@('VICTORY_NATIVE_1440P=0','VICTORY_RENDER_1080P=0');env=@{}},
    @{name='x-saved-low-output';selection='series-x';lines=@('VICTORY_MENU_OUTPUT=1280x720','VICTORY_OUTPUT=1920x1080','VICTORY_NATIVE_1440P=1','VICTORY_RENDER_1080P=1');after=@('VICTORY_NATIVE_1440P=1','VICTORY_RENDER_1080P=1');env=@{}},
    @{name='s-mixed-case-inherited';selection='series-s';lines=@('VICTORY_output=3840x2160','VICTORY_menu_output=2560x1440');after=@();env=@{VICTORY_MENU_OUTPUT='3840x2160';VICTORY_OUTPUT='2560x1440';VICTORY_RENDER_1080P='1'}},
    @{name='x-mixed-case-inherited';selection='series-x';lines=@('VICTORY_output=1920x1080','VICTORY_menu_output=1280x720');after=@();env=@{VICTORY_MENU_OUTPUT='1280x720';VICTORY_OUTPUT='1920x1080';VICTORY_NATIVE_1440P='1'}},
    @{name='s-compatible-720p';selection='series-s';lines=@('VICTORY_MENU_OUTPUT=1280x720','VICTORY_OUTPUT=1920x1080');env=@{}},
    @{name='x-compatible-1440p';selection='series-x';lines=@('VICTORY_MENU_OUTPUT=2560x1440','VICTORY_OUTPUT=3840x2160');env=@{}},
    @{name='x-native-1080p';selection='series-x';lines=@('VICTORY_RENDER_1080P=1','VICTORY_NATIVE_1440P=1');env=@{VICTORY_RENDER_1080P='1'}},
    @{name='s-saved-console-conflict';selection='series-s';lines=@('VICTORY_CONSOLE=series-x','VICTORY_MENU_CONSOLE=series-x');after=@('VICTORY_CONSOLE=series-s','VICTORY_MENU_CONSOLE=series-s');env=@{}},
    @{name='x-saved-console-conflict';selection='series-x';lines=@('VICTORY_CONSOLE=series-s','VICTORY_MENU_CONSOLE=series-s');after=@('VICTORY_CONSOLE=series-x','VICTORY_MENU_CONSOLE=series-x');env=@{}},
    @{name='direct-caller-unchanged';selection='';lines=@('VICTORY_MENU_OUTPUT=1920x1080','VICTORY_NATIVE_1440P=1');env=@{VICTORY_CONSOLE='series-x';VICTORY_RENDER_1080P='1';VICTORY_TITLE_FPS='117'};fps='0';fg='2';type='auto'},
    @{name='invalid-selection';selection='series-y';lines=@();env=@{};fails=$true}
)
$runs=[Collections.Generic.List[object]]::new(); $checks=[Collections.Generic.List[object]]::new(); $failure=$null
$oldStock="# Clean package defaults. The launch profile also enforces these for Play and Warm.`nVICTORY_MENU_FPS=60`nVICTORY_MENU_FRAMEGEN=0`nVICTORY_TITLE_FPS=60`nVICTORY_FRAME_INTERVAL_MS=16.667`nVICTORY_FRAME_INTERVAL_US=16667`nVICTORY_FRAMEGEN=0`nVICTORY_FSR_FRAMEGEN=0`nVICTORY_FRAMEGEN_X=0`n"
$newStock="# Initial preferences only. Change them in F1 and save for the next launch.`n# Normal Play and Warm honor saved graphics settings and frame generation.`nVICTORY_MENU_FPS=60`nVICTORY_MENU_FRAMEGEN=0`n"
$forcedKeys=@('VICTORY_MENU_FPS','VICTORY_MENU_FRAMEGEN','VICTORY_MENU_FG_TYPE','VICTORY_TITLE_FPS','VICTORY_FRAME_INTERVAL_MS','VICTORY_FRAME_INTERVAL_US','VICTORY_FRAMEGEN','VICTORY_FSR_FRAMEGEN','VICTORY_FRAMEGEN_X')
try {
    foreach ($case in $cases) {
        $sameProfile=$null
        foreach ($warm in @($false,$true)) {
            $label=$case.name+$(if($warm){'-warm'}else{'-play'})
            $profile=Join-Path $fixture ('EXO-Launcher\profiles\'+$label+'.txt')
            $fps=if($case.fps){$case.fps}else{'30'}; $fg=if($case.fg){$case.fg}else{'2'}; $type=if($case.type){$case.type}else{'fsr'}
            $base=@('# Private user settings sentinel',('VICTORY_MENU_FPS='+$fps),('VICTORY_MENU_FRAMEGEN='+$fg),('VICTORY_MENU_FG_TYPE='+$type),'VICTORY_DLSS_MODE=quality','VICTORY_MENU_WATER_LIGHT=1','CUSTOM_USER_OPTION=keep')
            $before=(($base+$case.lines)-join "`n")+"`n"; Put $profile $before; $originalHash=Hash $profile
            $envCase=@{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE=$case.selection}
            foreach ($entry in $case.env.GetEnumerator()) { $envCase[$entry.Key]=$entry.Value }
            $run=Invoke-Fixture $label $envCase $(if($warm){'-Warm'}else{''})
            if ($case.fails) {
                Assert ($run.code -ne 0 -and $null -eq $run.seen -and (Hash $profile) -ceq $originalHash -and (Backups $profile).Count -eq 0) ($label+': invalid explicit selection changed settings or reached dispatch')
                $runs.Add([ordered]@{name=$label;passed=$true;invalid_selection_refused=$true}); continue
            }
            Assert-Reached $run $label; $seen=$run.seen; Assert-Persistent $seen $profile $label
            $after=@(if($case.ContainsKey('after')){$case.after}else{$case.lines})
            $expected=(($base+$after)-join "`n")+"`n"
            Assert ([IO.File]::ReadAllText($profile) -ceq $expected) ($label+': edits exceeded the explicit console-conflict fields')
            $backups=@(Backups $profile); $changed=$before -cne $expected
            Assert ($backups.Count -eq $(if($changed){1}else{0})) ($label+': unchanged profile rewritten or changed profile lacks backup')
            if ($changed) { Assert ((Hash $backups[0].FullName) -ceq $originalHash) ($label+': backup did not retain exact original bytes') }
            else { Assert ((Hash $profile) -ceq $originalHash) ($label+': unchanged profile bytes changed') }
            Assert ($seen.action -eq $(if($warm){'recorded'}else{'play'})) ($label+': wrong dispatch action')
            if ($case.selection) {
                Assert ($seen.console -ceq $case.selection -and $seen.menu_console -ceq $case.selection -and $seen.effective_console_from_native_precedence -ceq $case.selection) ($label+': saved output or console precedence undid the choice')
                if ($case.selection -eq 'series-s') { Assert ($seen.native -ceq '0' -and $seen.render -ceq '0' -and $seen.effective_native -cne '1' -and $seen.effective_render -cne '1') ($label+': X-only native flags survived S') }
            } else { Assert ($seen.console -ceq 'series-x' -and $seen.render -ceq '1' -and !$seen.selection) ($label+': direct caller behavior changed') }
            foreach ($key in $forcedKeys) {
                $want=if($case.env.ContainsKey($key)){$case.env[$key]}else{''}
                Assert ($seen.environment.PSObject.Properties[$key].Value -ceq $want) ($label+': normal launch forced '+$key)
            }
            Assert ($seen.effective_fg_x -ceq $fg -and $seen.effective_fg_type -ceq $type) ($label+': saved frame generation preference lost')
            Assert ($seen.profile -ccontains 'VICTORY_DLSS_MODE=quality' -and $seen.profile -ccontains 'CUSTOM_USER_OPTION=keep' -and $seen.profile -ccontains 'VICTORY_MENU_WATER_LIGHT=1') ($label+': unrelated saved setting changed')
            $joined=$seen.profile -join "`n"
            if ($null -ne $sameProfile) { Assert ($sameProfile -ceq $joined) ($label+': Play and Warm used different saved preferences') }
            $sameProfile=$joined; $identityProfile=$profile
            $runs.Add([ordered]@{name=$label;passed=$true;console=$seen.console;effective_console=$seen.effective_console_from_native_precedence;persistent_profile_used=$true;other_preferences_preserved=$true;console_adjusted=$changed;exact_backup=($backups.Count -eq 1)})
        }
    }
    # The public wrapper calls must enter normal mode too, not just direct helper calls.
    foreach ($wrapper in @('Play-Performance.cmd','Warm Shaders.cmd')) {
        $label=if($wrapper -eq 'Play-Performance.cmd'){'normal-play-wrapper'}else{'normal-warm-wrapper'}
        $profile=Join-Path $fixture ('EXO-Launcher\profiles\'+$label+'.txt')
        Put $profile "VICTORY_MENU_FPS=120`nVICTORY_MENU_FRAMEGEN=3`nVICTORY_MENU_FG_TYPE=dlss`nCUSTOM_USER_OPTION=keep`n"; $hash=Hash $profile
        $run=Invoke-Fixture $label @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-x'} '' $wrapper
        Assert-Reached $run $label; Assert-Persistent $run.seen $profile $label
        Assert ((Hash $profile) -ceq $hash -and $run.seen.effective_fg_x -ceq '3' -and $run.seen.effective_fg -ceq '1' -and $run.seen.effective_interval_ms -ceq '8.333') ($label+': public wrapper forced diagnostic settings')
        $checks.Add(@{name=$label;passed=$true})
    }
    # Explicit EXO profile wins over MENU_FILE; MENU_FILE alone is also persistent.
    $exoProfile=Join-Path $fixture 'EXO-Launcher\profiles\precedence-exo.txt'; Put $exoProfile 'CUSTOM_USER_OPTION=exo'
    $menuProfile=Join-Path $fixture 'EXO-Launcher\profiles\precedence-menu.txt'; Put $menuProfile 'CUSTOM_USER_OPTION=menu'; $menuHash=Hash $menuProfile
    $run=Invoke-Fixture 'explicit-profile-precedence' @{EXO_PROFILE_FILE=$exoProfile;VICTORY_MENU_FILE=$menuProfile}
    Assert-Reached $run 'explicit-profile-precedence'; Assert-Persistent $run.seen $exoProfile 'explicit-profile-precedence'
    Assert ((Hash $menuProfile) -ceq $menuHash) 'EXO profile selection mutated the lower-priority MENU_FILE'
    $checks.Add(@{name='explicit-profile-precedence';passed=$true})
    $run=Invoke-Fixture 'menu-file-fallback' @{VICTORY_MENU_FILE=$menuProfile}
    Assert-Reached $run 'menu-file-fallback'; Assert-Persistent $run.seen $menuProfile 'menu-file-fallback'
    $checks.Add(@{name='menu-file-fallback';passed=$true})
    $default=Join-Path $fixture 'EXO-Launcher\exo-settings.txt'
    $run=Invoke-Fixture 'default-file-created' @{}
    Assert-Reached $run 'default-file-created'; Assert-Persistent $run.seen $default 'default-file-created'
    Assert ((Hash $default) -ceq '692723399e8b85ad51da110809889927055dbf3ae74b71c28e1577c9c3b2f59d' -and [IO.File]::ReadAllText($default) -ceq $newStock) 'Fresh default is not the canonical editable seed'
    Assert ((Hash (Join-Path $release 'EXO-Launcher\exo-settings.txt')) -ceq (Hash $default)) 'Fresh package seed differs from migration/default seed'
    $checks.Add(@{name='default-file-created';passed=$true})
    # Saving while the child runs, including a nonzero child exit, must survive
    # cleanup and be reread by a new process with inherited restart variables.
    $profile=Join-Path $fixture 'EXO-Launcher\profiles\f1-persistence.txt'
    Put $profile "VICTORY_MENU_FPS=30`nVICTORY_MENU_FRAMEGEN=0`nCUSTOM_USER_OPTION=keep`n"
    $saved="VICTORY_MENU_FPS=120`nVICTORY_MENU_FRAMEGEN=3`nVICTORY_MENU_FG_TYPE=fsr`nVICTORY_MENU_WATER_LIGHT=1`nCUSTOM_USER_OPTION=keep`n"
    $run=Invoke-Fixture 'f1-atomic-save' @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-s';EXO_TEST_SAVE_TEXT=$saved}
    Assert-Reached $run 'f1-atomic-save'; Assert-Persistent $run.seen $profile 'f1-atomic-save'
    Assert ([IO.File]::ReadAllText($profile) -ceq $saved -and (Backups $profile).Count -eq 0) 'F1 atomic save did not persist'
    $checks.Add(@{name='f1-atomic-save';passed=$true})
    $stale=@{EXO_PROFILE_FILE=$profile;VICTORY_MENU_FILE=$profile;EXO_CONSOLE_PROFILE='series-s';EXO_NATIVE60_BASE_PROFILE=$menuProfile;EXO_NATIVE60_IN_SESSION='1';VICTORY_MENU_ARGS='-Primary -Target 60';VICTORY_FRAMEGEN='0';VICTORY_FSR_FRAMEGEN='0';VICTORY_FRAMEGEN_X='0';VICTORY_FRAME_INTERVAL_MS='33.333'}
    $run=Invoke-Fixture 'f1-restart-rereads' $stale '-Warm'
    Assert-Reached $run 'f1-restart-rereads'; Assert-Persistent $run.seen $profile 'f1-restart-rereads'
    Assert ($run.seen.effective_fg_x -ceq '3' -and $run.seen.effective_fsr -ceq '1' -and $run.seen.effective_fg -ceq '0' -and $run.seen.effective_interval_ms -ceq '8.333' -and [IO.File]::ReadAllText($profile) -ceq $saved) 'Restart did not reread saved FPS/FSR settings over inherited values'
    $checks.Add(@{name='f1-restart-rereads';passed=$true})
    $crashSaved=$saved.Replace('VICTORY_MENU_FPS=120','VICTORY_MENU_FPS=0').Replace('VICTORY_MENU_FG_TYPE=fsr','VICTORY_MENU_FG_TYPE=auto').Replace('VICTORY_MENU_FRAMEGEN=3','VICTORY_MENU_FRAMEGEN=2')
    $run=Invoke-Fixture 'f1-save-nonzero-exit' @{EXO_PROFILE_FILE=$profile;EXO_TEST_SAVE_TEXT=$crashSaved;EXO_TEST_EXIT_CODE='37'}
    Assert-Reached $run 'f1-save-nonzero-exit' 37; Assert-Persistent $run.seen $profile 'f1-save-nonzero-exit'
    Assert ([IO.File]::ReadAllText($profile) -ceq $crashSaved) 'Nonzero child exit discarded saved preferences'
    $checks.Add(@{name='f1-save-nonzero-exit';passed=$true})
    $run=Invoke-Fixture 'f1-relaunch-after-nonzero' @{EXO_PROFILE_FILE=$profile}
    Assert-Reached $run 'f1-relaunch-after-nonzero'
    Assert ($run.seen.effective_interval_ms -ceq '0' -and $run.seen.effective_fg_x -ceq '2' -and $run.seen.effective_fg -ceq '1' -and $run.seen.effective_fsr -ceq '1') 'Relaunch lost unlimited FPS/automatic FG settings'
    $checks.Add(@{name='f1-relaunch-after-nonzero';passed=$true})
    # Read-only probes neither normalize nor migrate an existing profile.
    foreach ($probe in @('check','status','warm-check','warm-status')) {
        foreach ($stock in @($false,$true)) {
            $label='read-only-'+$probe+$(if($stock){'-stock'}else{'-conflict'})
            $profile=Join-Path $fixture ('EXO-Launcher\profiles\'+$label+'.txt')
            Put $profile $(if($stock){$oldStock}else{"VICTORY_MENU_OUTPUT=2560x1440`nVICTORY_CONSOLE=series-x`nVICTORY_NATIVE_1440P=1`n"}); $hash=Hash $profile
            $flags=switch($probe){'check'{'-Check'}'status'{'-Status'}'warm-check'{'-Warm -Check'}'warm-status'{'-Warm -Status'}}
            $run=Invoke-Fixture $label @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-s'} $flags
            Assert-Reached $run $label
            Assert ((Hash $profile) -ceq $hash -and (Backups $profile).Count -eq 0 -and $run.seen.profile_file -ceq $profile) ($label+': probe altered persistent preferences')
            $checks.Add(@{name=$label;passed=$true})
        }
    }
    foreach ($warm in @($false,$true)) {
        $label='exact-stock-migration-'+$(if($warm){'warm'}else{'play'})
        $profile=Join-Path $fixture ('EXO-Launcher\profiles\'+$label+'.txt'); Put $profile $oldStock
        Assert ((Get-Item -LiteralPath $profile).Length -eq 277 -and (Hash $profile) -ceq '5ebabada87deb4bed0165c31290a73cd195cc3290764f5761f49525b46bec895') 'Old stock fixture fingerprint drifted'
        $run=Invoke-Fixture $label @{EXO_PROFILE_FILE=$profile} $(if($warm){'-Warm'}else{''})
        Assert-Reached $run $label; Assert-Persistent $run.seen $profile $label
        $backups=@(Backups $profile)
        Assert ((Hash $profile) -ceq '692723399e8b85ad51da110809889927055dbf3ae74b71c28e1577c9c3b2f59d' -and $backups.Count -eq 1 -and (Hash $backups[0].FullName) -ceq '5ebabada87deb4bed0165c31290a73cd195cc3290764f5761f49525b46bec895') ($label+': exact stock migration or recoverable original failed')
        $run=Invoke-Fixture ($label+'-again') @{EXO_PROFILE_FILE=$profile}
        Assert-Reached $run ($label+'-again')
        Assert ((Backups $profile).Count -eq 1 -and (Hash $profile) -ceq '692723399e8b85ad51da110809889927055dbf3ae74b71c28e1577c9c3b2f59d') ($label+': identical migrated profile was rewritten')
        $checks.Add(@{name=$label;passed=$true;repeat_byte_stable=$true})
    }
    foreach ($variant in @('edited','crlf','bom')) {
        $label='custom-legacy-'+$variant; $profile=Join-Path $fixture ('EXO-Launcher\profiles\'+$label+'.txt')
        $content=switch($variant){'edited'{$oldStock+'# user-authored override retained'+"`n"}'crlf'{$oldStock.Replace("`n","`r`n")}'bom'{([string][char]0xfeff)+$oldStock}}
        Put $profile $content; $hash=Hash $profile
        $run=Invoke-Fixture $label @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-s'}
        Assert-Reached $run $label
        Assert ((Hash $profile) -ceq $hash -and (Backups $profile).Count -eq 0) ($label+': customized legacy bytes were migrated heuristically')
        $checks.Add(@{name=$label;passed=$true})
    }
    # A console adjustment retains encoding/newlines/comments and is idempotent.
    $profile=Join-Path $fixture 'EXO-Launcher\profiles\formatted-console.txt'
    $formatted=([string][char]0xfeff)+"# Keep this comment`r`n VICTORY_CONSOLE = series-x  `r`nVICTORY_MENU_FPS=120`r`nVICTORY_MENU_FRAMEGEN=3`r`nVICTORY_MENU_FG_TYPE=dlss`r`nCUSTOM_USER_OPTION=keep"
    Put $profile $formatted; $hash=Hash $profile
    $run=Invoke-Fixture 'formatted-console-adjustment' @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-s'}
    Assert-Reached $run 'formatted-console-adjustment'
    Assert ($utf8.GetString([IO.File]::ReadAllBytes($profile)) -ceq $formatted.Replace('= series-x  ','= series-s  ')) 'Console adjustment changed BOM, CRLF, comments or unrelated text'
    $backups=@(Backups $profile); Assert ($backups.Count -eq 1 -and (Hash $backups[0].FullName) -ceq $hash) 'Formatted original backup mismatch'
    $normalizedHash=Hash $profile
    $run=Invoke-Fixture 'formatted-console-repeat' @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-s'}
    Assert-Reached $run 'formatted-console-repeat'
    Assert ((Hash $profile) -ceq $normalizedHash -and (Backups $profile).Count -eq 1) 'Identical normalized settings were rewritten'
    $checks.Add(@{name='formatted-console-adjustment';passed=$true;repeat_byte_stable=$true})
    # An explicit diagnostic remains temporary and cannot consume saved FG settings.
    $profile=Join-Path $fixture 'EXO-Launcher\profiles\explicit-diagnostic.txt'
    Put $profile "VICTORY_MENU_FPS=120`nVICTORY_MENU_FRAMEGEN=3`nVICTORY_MENU_FG_TYPE=dlss`nCUSTOM_USER_OPTION=keep`n"; $hash=Hash $profile
    $run=Invoke-Fixture 'explicit-target-diagnostic' @{EXO_PROFILE_FILE=$profile;EXO_CONSOLE_PROFILE='series-x';EXO_TEST_SAVE_TEXT=$saved} '-Target 60'
    Assert-Reached $run 'explicit-target-diagnostic'
    Assert ($run.seen.profile_file -cne $profile -and ![IO.File]::Exists($run.seen.profile_file) -and (Hash $profile) -ceq $hash -and (Backups $profile).Count -eq 0) 'Explicit diagnostic altered the saved profile or leaked its temporary file'
    Assert ($run.seen.effective_fg_x -ceq '0' -and $run.seen.effective_fg -ceq '0' -and $run.seen.effective_fsr -ceq '0' -and $run.seen.effective_interval_ms -ceq '16.667' -and $run.seen.restart_command -ceq $script -and $run.seen.environment.VICTORY_MENU_ARGS -ceq '-Primary -Target 60') 'Explicit diagnostic FPS/FG/restart isolation failed'
    $checks.Add(@{name='explicit-target-diagnostic';passed=$true})
    . (Join-Path $compat 'Persistent-WarmCache.ps1')
    # Keep identity reads inside owned fixture paths, regardless of the
    # invoking shell's game/configuration overrides; restore this process too.
    $identityEnvironment=@{}
    foreach ($entry in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
        if ($entry.Key -match '^VICTORY_') {
            $identityEnvironment[$entry.Key]=$entry.Value
            [Environment]::SetEnvironmentVariable($entry.Key,$null,'Process')
        }
    }
    $priorDirectory=[Environment]::CurrentDirectory
    try {
        [Environment]::CurrentDirectory=$fixture
        $env:VICTORY_MENU_FILE=$identityProfile
        $env:VICTORY_CONSOLE='series-s';$env:VICTORY_MENU_CONSOLE='series-s'
        $identityS=Get-EXOWarmIdentity ('a'*64) $renderer $worker $compat
        $anotherProfile=Join-Path $fixture ('EXO-Launcher\same-settings-'+[guid]::NewGuid().ToString('N')+'.txt')
        [IO.File]::Copy($env:VICTORY_MENU_FILE,$anotherProfile,$false)
        $env:VICTORY_MENU_FILE=$anotherProfile
        Assert ($identityS -ceq (Get-EXOWarmIdentity ('a'*64) $renderer $worker $compat)) 'A different settings filename changed an identical content-bound warm identity'
        $identityFilenameStable=$true
        $env:VICTORY_CONSOLE='series-x';$env:VICTORY_MENU_CONSOLE='series-x'
        $identityX=Get-EXOWarmIdentity ('a'*64) $renderer $worker $compat
        $env:VICTORY_CONSOLE='series-s';$env:VICTORY_MENU_CONSOLE='series-s'
        Assert ($identityS -cne $identityX -and $identityS -ceq (Get-EXOWarmIdentity ('a'*64) $renderer $worker $compat)) 'Warm receipt identity did not separate and restore S/X profiles'
    } finally {
        foreach ($entry in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
            if ($entry.Key -match '^VICTORY_') { [Environment]::SetEnvironmentVariable($entry.Key,$null,'Process') }
        }
        foreach ($entry in $identityEnvironment.GetEnumerator()) { [Environment]::SetEnvironmentVariable($entry.Key,$entry.Value,'Process') }
        [Environment]::CurrentDirectory=$priorDirectory
    }
    foreach ($relative in $sentinels) { Assert ((Hash (Join-Path $fixture $relative)) -ceq $sentinelHashes[$relative]) ('Personal sentinel changed: '+$relative) }
    Assert ((Hash $production) -ceq $productionHash) 'Production helper changed during the fixture'
    foreach ($entry in $productionInputs.GetEnumerator()) { Assert ((Hash (Join-Path $release $entry.Key)) -ceq $entry.Value) ('Production input changed during the fixture: '+$entry.Key) }
    Assert (@(Get-ChildItem -LiteralPath (Join-Path $fixture 'EXO-Launcher') -Recurse -File | Where-Object { $_.Name -match '\.exo-profile-.*\.tmp$|\.fixture-save-.*\.tmp$|^exo-native60-.*\.txt$' }).Count -eq 0) 'A private preparation or diagnostic file leaked'
} catch { $failure=$_.Exception.ToString() }
$summary=[ordered]@{schema=2;passed=($null -eq $failure);failure=$failure;production_script_sha256=$productionHash;production_inputs=$productionInputs;runs=@($runs);persistence_checks=@($checks);
    dispatch_cases=$runs.Count;persistence_cases=$checks.Count;warm_cache_profiles_distinct=($identityS -and $identityX -and $identityS -cne $identityX);warm_cache_filename_stable=($identityFilenameStable -eq $true);
    limits=@('Actual production launcher helper, Play/Warm wrappers and warm-identity helper with an inert recorder; no renderer, real coordinator or game was executed.',
        'The recorder independently models inspected native settings precedence and simulates atomic F1 saves; rendering, hardware FG and actual menu interaction require separate qualification.',
        'All saved source profiles, backups, controls, saves and cache sentinels were owned fixture files.')}
Put (Join-Path $result 'console-profile-qa.json') ($summary|ConvertTo-Json -Depth 7)
$summary|ConvertTo-Json -Depth 7
if ($failure) { exit 1 }
exit 0
