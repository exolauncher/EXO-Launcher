#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Candidate,[Parameter(Mandatory=$true)][string]$Output)
$ErrorActionPreference='Stop'
$Candidate=[IO.Path]::GetFullPath($Candidate)
$Output=[IO.Path]::GetFullPath($Output)
[void][IO.Directory]::CreateDirectory($Output)
$fixture=Join-Path $Output ('EXO-CacheQA-'+[guid]::NewGuid().ToString('N'))
$checks=[Collections.Generic.List[string]]::new()
$saved=@{}
foreach ($item in [Environment]::GetEnvironmentVariables('Process').GetEnumerator()) {
    if ($item.Key -match '^(EXO_|VICTORY_)' -or $item.Key -eq 'LOCALAPPDATA') { $saved[$item.Key]=$item.Value }
}
function Require([bool]$Condition,[string]$Message) { if (!$Condition) { throw $Message } }
function Put([string]$Path,[string]$Value) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    [IO.File]::WriteAllText($Path,$Value,[Text.UTF8Encoding]::new($false))
}
function Calls([string]$Stage) {
    if (![IO.File]::Exists($env:EXO_TEST_CALLS)) { return 0 }
    return @([IO.File]::ReadAllLines($env:EXO_TEST_CALLS)|Where-Object { $_ -ceq $Stage }).Count
}
function Invoke-Actual([bool]$Before=$true,[int]$Expected=0) {
    $script:callNumber++
    $stdout=Join-Path $Output ('case-'+$script:callNumber+'.log')
    $stderr=Join-Path $Output ('case-'+$script:callNumber+'.err')
    $arguments='-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "'+(Join-Path $compat 'Run-Warm.ps1')+'"'
    if ($Before) { $arguments+=' -BeforePlay' }
    $info=[Diagnostics.ProcessStartInfo]::new((Join-Path $PSHOME 'powershell.exe'),$arguments)
    $info.WorkingDirectory=$fixture
    $info.UseShellExecute=$false
    $info.CreateNoWindow=$true
    $info.RedirectStandardOutput=$true
    $info.RedirectStandardError=$true
    $p=[Diagnostics.Process]::Start($info)
    try {
        $out=$p.StandardOutput.ReadToEndAsync(); $err=$p.StandardError.ReadToEndAsync()
        if (!$p.WaitForExit(60000)) { $p.Kill(); throw 'The owned cache-test process exceeded its deadline.' }
        [IO.File]::WriteAllText($stdout,$out.GetAwaiter().GetResult())
        [IO.File]::WriteAllText($stderr,$err.GetAwaiter().GetResult())
        Require ($p.ExitCode -eq $Expected) ('Unexpected exit '+$p.ExitCode+' in '+$stdout+'; '+[IO.File]::ReadAllText($stderr))
        return [IO.File]::ReadAllText($stdout)
    } finally { $p.Dispose() }
}
$callNumber=0
$success=$false
try {
    foreach ($key in @([Environment]::GetEnvironmentVariables('Process').Keys)) {
        if ($key -match '^(EXO_|VICTORY_)') { [Environment]::SetEnvironmentVariable($key,$null,'Process') }
    }
    $compat=Join-Path $fixture 'EXO-Launcher\Compatibility'
    [void][IO.Directory]::CreateDirectory($compat)
    Copy-Item -LiteralPath (Join-Path $Candidate 'package\EXO-Launcher\Compatibility') -Destination (Join-Path $fixture 'EXO-Launcher') -Recurse -Force
    # Inputs are inert text files. This test never launches a renderer, compiler,
    # coordinator, driver or game; only the production script and a CMD fixture.
    $env:EXO_RELEASE=$fixture
    $env:EXO_RENDERER=Join-Path $fixture 'EXO-Runtime\EXO-Renderer.exe'
    $worker=Join-Path $fixture 'EXO-Launcher\Warm\EXO Warm Coordinator.exe'
    Put $env:EXO_RENDERER 'inert renderer version 1'
    Put $worker 'inert coordinator version 1'
    $env:LOCALAPPDATA=Join-Path $fixture 'user-state'
    [void][IO.Directory]::CreateDirectory($env:LOCALAPPDATA)
    $env:VICTORY_GAME_DIR=Join-Path $fixture 'game'
    [void][IO.Directory]::CreateDirectory($env:VICTORY_GAME_DIR)
    $env:VICTORY_CACHE_DIR=Join-Path $fixture 'cache'
    $env:VICTORY_MENU_FILE=Join-Path $fixture 'profile.txt'
    Put $env:VICTORY_MENU_FILE "VICTORY_MENU_FRAMEGEN=0`nVICTORY_MENU_FPS=60`n"
    $env:EXO_TEST_CALLS=Join-Path $fixture 'calls.txt'
    $env:EXO_TEST_COLD_ID=('a'*64)
    $env:EXO_TEST_COLD_FAIL='0'
    $env:EXO_TEST_NO_ID='0'
    $env:EXO_TEST_FAIL='0'
    $env:EXO_TEST_EMPTY='0'
    $env:EXO_TEST_MISSING='0'
    $env:EXO_TEST_MUTATE='0'
    $env:EXO_PLAY_COMMAND=Join-Path $fixture 'fixture-stage.cmd'
    Put $env:EXO_PLAY_COMMAND @'
@echo off
if /i "%~1"=="--exo-prepare-cold" goto cold
>>"%EXO_TEST_CALLS%" echo recorded
if "%EXO_TEST_MUTATE%"=="1" >>"%VICTORY_CACHE_DIR%\pipelines\known-pipelines.bin" echo new recipe during warm
if "%EXO_TEST_EMPTY%"=="1" (
    echo Error: No recorded pipelines in fixture.
    exit /b 1
)
echo Regular Play driver/profile abcdef1234567890 verified by the installed worker on Fixture GPU.
echo 3 recorded recipes matched, %EXO_TEST_MISSING% missing from the recipe book; 3 previously built for this driver/profile, 0 quarantined, 0 to attempt on Fixture GPU.
exit /b %EXO_TEST_FAIL%
:cold
>>"%EXO_TEST_CALLS%" echo cold
if "%EXO_TEST_COLD_FAIL%"=="1" exit /b 7
if not "%EXO_TEST_NO_ID%"=="1" echo EXO shader cache identity: %EXO_TEST_COLD_ID%.
echo EXO shader cache ready: 3 shader entries.
exit /b 0
'@
    $pipes=Join-Path $env:VICTORY_CACHE_DIR 'pipelines'
    Put (Join-Path $pipes 'host-pipelines.bin') 'inert library content 1'
    Put (Join-Path $pipes 'known-pipelines.bin') 'inert recipe content 1'
    Put (Join-Path $pipes 'known-shaders.bin') 'inert shader book 1'
    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`n"+('2'*32)+"`n")
    Put (Join-Path $pipes 'warm-done.txt') ('abcdef1234567890 '+('1'*32)+"`n"+'abcdef1234567890 '+('2'*32)+"`n")
    Put (Join-Path $pipes 'warm-bad.txt') ''
    Put (Join-Path $pipes 'static-samplers.txt') 'sampler order 1'
    . (Join-Path $compat 'Persistent-WarmCache.ps1')

    Require (!(Get-EXOKeepWarmCache)) 'The preference must default off.'
    Put (Join-Path $env:LOCALAPPDATA 'EXO Launcher\keep-warm-cache.txt') '1'
    Require (Get-EXOKeepWarmCache) 'CMD launch did not read the saved preference.'
    $env:EXO_KEEP_WARM_CACHE='0'
    Require (!(Get-EXOKeepWarmCache)) 'Explicit off did not override the saved preference.'
    $env:EXO_KEEP_WARM_CACHE='corrupt'
    Require (!(Get-EXOKeepWarmCache)) 'An invalid override enabled reuse.'
    $env:EXO_KEEP_WARM_CACHE='1'
    $checks.Add('Preference defaults off; saved CLI preference works; explicit off and malformed override do not enable reuse.')

    $text=Invoke-Actual
    Require ((Calls 'cold') -eq 1 -and (Calls 'recorded') -eq 1 -and $text.Contains('Saved for later launches.')) 'First use did not execute and save a verified warm pass.'
    $text=Invoke-Actual
    Require ((Calls 'cold') -eq 2 -and (Calls 'recorded') -eq 1 -and $text.Contains('Starting without another warmup.')) 'An unchanged cache did not skip the recorded worker.'
    $checks.Add('First use warms and seals; repeat Play validates translations but starts no recorded worker.')

    $text=Invoke-Actual $false
    Require ((Calls 'recorded') -eq 2 -and !$text.Contains('Starting without another warmup.')) 'Manual Warm reused the shortcut.'
    $env:EXO_KEEP_WARM_CACHE='0'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 3) 'Disabled preference changed ordinary preplay behavior.'
    $env:EXO_KEEP_WARM_CACHE='1'
    $checks.Add('Manual Warm always checks; disabled preference retains the ordinary preplay path.')

    Put (Join-Path $pipes 'early-pipelines.txt') (('2'*32)+"`n"+('1'*32)+"`n"+('2'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 3) 'A set-equivalent early list caused another warmup.'
    $checks.Add('Reordered or duplicate early keys preserve reuse, avoiding a new warmup from journal ordering alone.')

    $recipe=Join-Path $pipes 'known-pipelines.bin'
    $stamp=[IO.File]::GetLastWriteTimeUtc($recipe)
    Put $recipe 'inert recipe content 2'
    [IO.File]::SetLastWriteTimeUtc($recipe,$stamp)
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 4) 'Changed bytes with the same length and timestamp were not detected.'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 4) 'The replacement verified cache could not be reused.'
    $checks.Add('Same-size/timestamp content changes invalidate; a successful replacement warm can be reused.')

    $env:VICTORY_SHADER_OPT='changed'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 5) 'A renderer switch change did not invalidate.'
    $env:EXO_TEST_COLD_ID=('b'*64)
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 6) 'A game/driver/cold-shader identity change did not invalidate.'
    Put $env:VICTORY_MENU_FILE "VICTORY_MENU_FRAMEGEN=0`nVICTORY_MENU_FPS=60`nVICTORY_MENU_UPSCALE=balanced`n"
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 7) 'Graphics profile bytes did not invalidate.'
    Put $env:EXO_RENDERER 'inert renderer version 2'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 8) 'Renderer bytes did not invalidate.'
    $checks.Add('Renderer switches, cold game/driver identity, profile and renderer changes invalidate independently.')

    $meta=Join-Path $env:VICTORY_CACHE_DIR 'exo-prewarm'
    Get-ChildItem -LiteralPath $meta -Filter 'warm-*.json' | ForEach-Object { Put $_.FullName '{broken' }
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 9) 'Corrupt receipt granted a cache hit.'
    $checks.Add('Malformed retained receipts fail closed to the ordinary warm path.')

    $library=Join-Path $pipes 'host-pipelines.bin'
    [IO.File]::Delete($library)
    $null=Invoke-Actual
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 11) 'A deleted library was accepted or incomplete retention was sealed.'
    Put $library 'inert library content 2'
    $null=Invoke-Actual
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 12) 'Restored retained files failed to establish a reusable complete receipt.'
    $checks.Add('Missing library forces recheck and cannot seal a hit; restoring it permits a verified receipt.')

    $env:EXO_TEST_COLD_FAIL='1'
    $null=Invoke-Actual $true 7
    Require ((Calls 'recorded') -eq 12) 'A failed translation check reached the pipeline shortcut or warm stage.'
    $env:EXO_TEST_COLD_FAIL='0'
    $env:EXO_TEST_NO_ID='1'
    $null=Invoke-Actual
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 14) 'Unavailable driver identity permitted reuse.'
    $env:EXO_TEST_NO_ID='0'
    $checks.Add('Cold validation failure blocks Play; unavailable driver evidence always follows ordinary warming.')

    $env:EXO_TEST_COLD_ID=('c'*64)
    $env:EXO_TEST_FAIL='6'
    $null=Invoke-Actual $true 6
    $null=Invoke-Actual $true 6
    Require ((Calls 'recorded') -eq 16) 'A failed warm wrote a reusable success receipt.'
    $env:EXO_TEST_FAIL='0'
    $env:EXO_TEST_EMPTY='1'
    $null=Invoke-Actual
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 18) 'An empty first-play recipe list wrote a reusable receipt.'
    $env:EXO_TEST_EMPTY='0'
    $checks.Add('Failed warm and first-play empty recipe results never grant a future shortcut.')

    $env:EXO_TEST_COLD_ID=('d'*64)
    $env:EXO_TEST_MISSING='309'
    $text=Invoke-Actual
    Require ((Calls 'recorded') -eq 19 -and $text.Contains('309 missing recipes') -and $text.Contains('Saved for later launches.')) 'Unchanged unavailable recipes prevented verified available coverage from being retained.'
    $text=Invoke-Actual
    Require ((Calls 'recorded') -eq 19 -and $text.Contains('Starting without another warmup.')) 'A fully verified available subset could not be reused.'
    Put $recipe 'inert recipe content 3 with a formerly missing recipe'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 20) 'Adding a recipe did not invalidate the available-subset receipt.'
    $checks.Add('Missing recipe coverage is recorded honestly; an unchanged verified available subset reuses, and new recipe content invalidates.')

    [Environment]::SetEnvironmentVariable('VICTORY_SHADER_OPT',$null,'Process')
    [Environment]::SetEnvironmentVariable('viCTory_ShaDeR_Opt','mixed-case-value','Process')
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 21) 'A mixed-case Windows environment override escaped identity binding.'
    [Environment]::SetEnvironmentVariable('viCTory_ShaDeR_Opt',$null,'Process')
    [Environment]::SetEnvironmentVariable('VICTORY_SHADER_OPT','mixed-case-value','Process')
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 21) 'Equivalent Windows environment key casing caused a new warmup.'
    $checks.Add('Mixed-case Windows environment overrides are bound and equivalent key casing is canonicalized.')

    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`n"+('2'*32)+"`n"+('3'*32)+" `n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 22) 'The altered recipe request list was not rechecked.'
    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`n"+('2'*32)+"`n"+('3'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 23) 'Correcting a whitespace-invalid key into a valid new request did not invalidate.'
    $checks.Add('Whitespace is preserved exactly: correcting an invalid recipe key invalidates the prior receipt.')

    Put (Join-Path $pipes 'early-pipelines.txt') (([string][char]0xfeff)+('1'*32)+"`n"+('2'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 24) 'The BOM-bearing request list was not rechecked.'
    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`n"+('2'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 25) 'Removing a BOM to make a valid first key did not invalidate.'
    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`r"+('2'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 26) 'The standalone-CR request list was not rechecked.'
    Put (Join-Path $pipes 'early-pipelines.txt') (('1'*32)+"`n"+('2'*32)+"`n")
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 27) 'Changing a standalone CR into an LF to create valid keys did not invalidate.'
    $checks.Add('UTF-8 BOM and standalone CR remain native key data; correcting either into valid requests invalidates.')

    $env:EXO_TEST_COLD_ID=('e'*64)
    $env:EXO_TEST_MUTATE='1'
    $text=Invoke-Actual
    Require ((Calls 'recorded') -eq 28 -and !$text.Contains('Saved for later launches.')) 'New recipe input created during selection was falsely marked covered.'
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 29) 'Concurrent recipe growth left a reusable receipt.'
    $env:EXO_TEST_MUTATE='0'
    $text=Invoke-Actual
    $null=Invoke-Actual
    Require ((Calls 'recorded') -eq 30 -and $text.Contains('Saved for later launches.')) 'Stable inputs could not establish a receipt after concurrent growth ended.'
    $checks.Add('Warm input snapshots must agree before/after selection; concurrent recipe additions cannot be falsely marked covered.')

    $beforeSeal=Get-EXOWarmSelection $env:VICTORY_CACHE_DIR
    Require ($beforeSeal -ceq (Get-EXOWarmSelection $env:VICTORY_CACHE_DIR)) 'The fixture input changed before the final-seal race check.'
    [IO.File]::AppendAllText($recipe,' recipe appended after final check')
    $coverage=[pscustomobject]@{matched=3L;missing=309L;previous=3L;quarantined=0L;planned=0L;deferred=0L;attempted=0L;built=0L;declined=0L;failed=0L}
    $rejected=$false
    try { Save-EXOWarmReceipt $env:VICTORY_CACHE_DIR ('f'*64) $coverage $beforeSeal }
    catch { $rejected=$true }
    Require ($rejected -and ![IO.File]::Exists((Get-EXOWarmReceiptPath $env:VICTORY_CACHE_DIR ('f'*64)))) 'The receipt writer sealed newly appended inputs after an earlier successful final check.'
    $checks.Add('The receipt writer binds coverage to its own captured artifacts, closing the final-check-to-seal input race.')

    $success=$true
} catch {
    $failure=$_.Exception.ToString()
    throw
} finally {
    $result=[ordered]@{schema=1;success=$success;checks=$checks.ToArray();fixture=$fixture;production_script_runs=$callNumber;renderer_executed=$false;game_executed=$false;failure=$failure}
    [IO.File]::WriteAllText((Join-Path $Output 'persistent-cache-tests.json'),($result|ConvertTo-Json -Depth 5),[Text.UTF8Encoding]::new($false))
    foreach ($key in @([Environment]::GetEnvironmentVariables('Process').Keys)) {
        if ($key -match '^(EXO_|VICTORY_)' -or $key -eq 'LOCALAPPDATA') { [Environment]::SetEnvironmentVariable($key,$null,'Process') }
    }
    foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key,$saved[$key],'Process') }
}
Write-Output ('PASS: '+$checks.Count+' cache behavior groups; '+$callNumber+' production-script fixture runs.')
