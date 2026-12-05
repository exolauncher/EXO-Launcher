#Requires -Version 5.1
[CmdletBinding()]
param([switch]$EnsureCache, [switch]$WarmPreview)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$driverVersionSeen = $false
$shaderKeys = @(
    'ADAPTER','CONSOLE','QUAD_HELPERS','WAVE_WIDE','WATER_VOLUME_PORTALS','WAVE_DEEP_SKIPS','WAVE_OWN_BITS','WAVE_LOCAL',
    'LDS_WRITE_ONLY_OK','LDS_LAST_RESORT','WAVE_WIDE_FALLBACK','WAVE_WIDE_FALLBACK_SKIP',
    'F16_NEAREST','FILTER_3D','HELPER_OWN','FIRSTLANE_OWN','FIRST_HALF','STRICT_JOINS','UNIFORM_LOADS',
    'MESH_OUTPUT_STRICT','BVH_FENCES','BVH_BOUNDS','BVH_MISS','NAN_SCRUB','MEMORY_NEAR','MESH_LINK',
    'QUAD_DIVERGENT','THREAD_TICKET','LDS_LOOP_ATOMICS','LDS_BOUNDS','LDS_BOUNDS_EXEMPT','LDS_MESH_FREE',
    'RAW_HIGH','LOOPS_WAVE','LDS_FIRST_INIT','LDS_INIT_HOIST','HDR_CLAMP','SAMPLED_MARKS','DEFRAG',
    'SAFE_SINGLE_WAVE','CODE_TABLE_AFTER','CODE_TABLE_PRIVATE','WAVE_FOLDED','WAVE_FOLDED_ONLY','WAVE_FOLDED_SKIP',
    'WAVE_PAIR','WAVE_PAIR_NOT','PAIRED_LANES','PAIRED_FOR','MINMAX_NONZERO','MED3_CLAMP',
    'SHADER_LOOP_LIMIT','GROUP_SYNC','SHADER_OPT','EARLY_DEPTH','BVH_BUILDER','BVH_NO_HIT','PORT_CBV',
    'HOST_RDNA','RDNA_FLOAT','RAW_VIEWS'
) | ForEach-Object { 'VICTORY_' + $_ }

function Hash-Bytes([byte[]]$bytes) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($bytes)).Replace('-','').ToLowerInvariant() }
    finally { $hash.Dispose() }
}
function Hash-File([string]$path) {
    $hash = [Security.Cryptography.SHA256]::Create()
    $f = [IO.File]::OpenRead($path)
    try { return [BitConverter]::ToString($hash.ComputeHash($f)).Replace('-','').ToLowerInvariant() }
    finally { $f.Dispose(); $hash.Dispose() }
}
function Store([string]$path, [string]$content) {
    $temporary = $path + '.' + [guid]::NewGuid().ToString('N') + '.part'
    try {
        [IO.File]::WriteAllText($temporary, $content, $utf8)
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary,$path,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($temporary,$path) }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}
function Import-ShaderSettings {
    if (!$env:VICTORY_MENU_FILE -or ![IO.File]::Exists($env:VICTORY_MENU_FILE) -or (Test-Path Env:VICTORY_BENCH_WORLD_S)) { return }
    foreach ($raw in [IO.File]::ReadLines($env:VICTORY_MENU_FILE)) {
        $line = $raw.Trim()
        if ($line.StartsWith('#')) { continue }
        $equal = $line.IndexOf('=')
        if ($equal -lt 0) { continue }
        $key = $line.Substring(0,$equal).Trim()
        if ($shaderKeys -cnotcontains $key) { continue }
        $value = $line.Substring($equal + 1).Trim()
        [Environment]::SetEnvironmentVariable($key, $(if ($value) { $value } else { $null }), 'Process')
    }
}
function Input-Identity([string]$game,[string]$cache) {
    $rows = [Collections.Generic.List[string]]::new()
    $dirs = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $dirs.Push([IO.DirectoryInfo]::new($game))
    $ignored = @('.ttpf','.png','.jpg','.jpeg','.dds','.bik','.bk2','.wem','.bnk','.xml','.pri','.config','.alignmentchunk','.txt','.log','.cmd','.bat','.ps1')
    while ($dirs.Count) {
        $dir = $dirs.Pop()
        foreach ($it in $dir.EnumerateFileSystemInfos()) {
            if (($it.Attributes -band [IO.FileAttributes]::Directory) -ne 0) {
                if ($it.FullName -ieq $cache) { continue }
                if (($it.Attributes -band [IO.FileAttributes]::ReparsePoint) -and (Get-Item -LiteralPath $it.FullName -Force).LinkType -in 'Junction','SymbolicLink') { continue }
                $dirs.Push($it)
            } elseif ($it.Extension -in $ignored -or $it.Length -gt 2147483648) {
                continue
            } else {
                $rows.Add($it.FullName.Substring($game.Length) + '|' + $it.Length + '|' + $it.LastWriteTimeUtc.Ticks)
            }
        }
    }
    $rows.Sort([StringComparer]::OrdinalIgnoreCase)
    return Hash-Bytes ($utf8.GetBytes([string]::Join("`n",$rows)))
}
function Drivers {
    $values = @()
    $dx = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\DirectX')
    if ($dx) {
        try {
            foreach ($name in $dx.GetSubKeyNames()) {
                $key = $dx.OpenSubKey($name)
                if (!$key) { continue }
                try {
                    $version = $key.GetValue('DriverVersion')
                    if ($null -ne $version) { $script:driverVersionSeen = $true; $values += [string]::Join('|',@($key.GetValue('Description'),$key.GetValue('VendorId'),$key.GetValue('DeviceId'),$version,$key.GetValue('UMDVersion'))) }
                } finally { $key.Dispose() }
            }
        } finally { $dx.Dispose() }
    }
    $displays = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('HARDWARE\DEVICEMAP\VIDEO')
    if ($displays) {
        try { foreach ($name in $displays.GetValueNames()) { $values += $name + '=' + $displays.GetValue($name) } }
        finally { $displays.Dispose() }
    }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        foreach ($screen in [Windows.Forms.Screen]::AllScreens) {
            $values += 'screen='+$screen.DeviceName+'|'+$screen.Primary
        }
    } catch { }
    return ($values | Sort-Object -Unique) -join "`n"
}
function Run-Native([string]$arguments) {
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $renderer
    $info.Arguments = $arguments
    $info.WorkingDirectory = $game
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.RedirectStandardOutput = $true
    $info.RedirectStandardInput = $true
    $proc = [Diagnostics.Process]::Start($info)
    try {
        $proc.StandardInput.Close()
        while ($null -ne ($line=$proc.StandardOutput.ReadLine())) {
            if ($line -match '100\.0%\s*\|\s*(\d+) in cache \(new (\d+), cached (\d+), skipped/unsupported (\d+)\)') {
                $script:total=[long]$Matches[1]; $script:built=[long]$Matches[2]; $script:hits=[long]$Matches[3]; $script:unsupported=[long]$Matches[4]
            } elseif ($line -match '^\s*(\d+)\s+(.+?)\s+\(e\.g\. [a-fA-F0-9]{16}\)\s*$') {
                $reason=$Matches[2]
                $number=[long]$Matches[1]
                if ($reason -match '( is not supported|malformed shader: no DXIL part)$') {
                    $script:knownSkips += $number
                } else {
                    $script:compilerErrors.Add($reason)
                }
            }
            [Console]::WriteLine($line)
        }
        $proc.WaitForExit()
        return $proc.ExitCode
    } finally { $proc.Dispose() }
}
function Shards([string]$path) {
    if (![IO.Directory]::Exists($path)) { return }
    foreach ($dir in ([IO.DirectoryInfo]::new($path)).EnumerateDirectories()) {
        if ($dir.Name -match '^[0-9a-f]{2}$') { $dir }
    }
}
function Recorded-Cache([string]$shaderDir,[string]$manifest,[string]$index) {
    if (![IO.File]::Exists($manifest) -or ![IO.File]::Exists($index)) { return 0 }
    try {
        $m = [IO.File]::ReadAllText($manifest) | ConvertFrom-Json
        if ($m.schema -ne 1 -or $m.identity -ne $fingerprint -or [long]$m.translated -lt 1 -or [long]$m.stored -lt [long]$m.translated -or !$m.shards) { return 0 }
        $changed = @{}
        foreach ($shard in $m.shards.PSObject.Properties) {
            if ($shard.Name -notmatch '^[0-9a-f]{2}$') { return 0 }
            $d = [IO.DirectoryInfo]::new([IO.Path]::Combine($shaderDir,$shard.Name))
            if (!$d.Exists) { return 0 }
            if ($d.LastWriteTimeUtc.Ticks -ne [long]$shard.Value) { $changed[$shard.Name]=$d.LastWriteTimeUtc.Ticks }
        }
        if ($changed.Count) {
            if ((Hash-File $index) -ne $m.index_sha256) { return 0 }
            $records = [IO.File]::OpenText($index)
            try {
                while ($null -ne ($line=$records.ReadLine())) {
                    if ($line -notmatch '^([a-f0-9]{2})([a-f0-9]{62}) ([0-9]+)$') { return 0 }
                    $prefix = $Matches[1]
                    if (!$changed.ContainsKey($prefix)) { continue }
                    $file = [IO.FileInfo]::new([IO.Path]::Combine($shaderDir,$prefix,$Matches[2]))
                    if (!$file.Exists -or $file.Length -ne [long]$Matches[3]) { return 0 }
                }
            } finally { $records.Dispose() }
            foreach ($prefix in $changed.Keys) { $m.shards.$prefix=$changed[$prefix] }
            Store $manifest ($m | ConvertTo-Json -Depth 4 -Compress)
        }
        if ([long]$m.unsupported -gt 0) { [Console]::WriteLine("The translator skipped $($m.unsupported) unsupported shader inputs.") }
        return [long]$m.translated
    } catch {
        [Console]::WriteLine('Revalidating an incomplete shader cache receipt.')
        return 0
    }
}
try {
    $renderer = [IO.Path]::GetFullPath($env:EXO_RENDERER)
    $game = [IO.Path]::GetFullPath($env:VICTORY_GAME_DIR).TrimEnd('\')
    if ($game -match '^\w:$') { $game += '\' }
    $cache = [IO.Path]::GetFullPath($env:VICTORY_CACHE_DIR)
    if (![IO.File]::Exists($renderer) -or ![IO.File]::Exists([IO.Path]::Combine($game,'game_scarlett_master.exe'))) { throw 'Choose a complete game installation and restore the selected EXO renderer.' }
    Import-ShaderSettings
    $jobs = [math]::Min(4,[math]::Max(1,[Environment]::ProcessorCount - 1))
    $requestedJobs = 0
    if ([int]::TryParse($env:VICTORY_PRELOAD_JOBS,[ref]$requestedJobs) -and $requestedJobs -gt 0) { $jobs=$requestedJobs }
    $compilerErrors=[Collections.Generic.List[string]]::new()
    $knownSkips=0L
    if ($WarmPreview) { exit (Run-Native "warm --used --jobs $jobs") }
    $driver = Drivers
    $switches = foreach ($key in $shaderKeys) {
        $val=[Environment]::GetEnvironmentVariable($key,'Process')
        if ($null -ne $val) { $key+'='+$val }
    }
    $tools = @()
    $companions = @([IO.Path]::Combine([IO.Path]::GetDirectoryName($renderer),'D3D12','D3D12Core.dll'),$env:VICTORY_DXIL)
    if ($env:VICTORY_DXC) {
        if ([IO.Directory]::Exists($env:VICTORY_DXC)) { $companions += [IO.Path]::Combine($env:VICTORY_DXC,'dxcompiler.dll') }
        else { $companions += $env:VICTORY_DXC }
    }
    foreach ($companion in $companions) {
        if ($companion -and [IO.File]::Exists($companion)) {
            $info = [IO.FileInfo]::new($companion)
            $tools += $info.Name+'|'+$info.Length+'|'+[Diagnostics.FileVersionInfo]::GetVersionInfo($companion).FileVersion
        }
    }
    $identity = @('EXO offline shader scan 1',$game.ToUpperInvariant(),(Hash-File $renderer),(Input-Identity $game $cache),$driver,($switches -join "`n"),($tools -join "`n"))
    $fingerprint = Hash-Bytes ($utf8.GetBytes([string]::Join("`n",$identity)))
    $meta = [IO.Path]::Combine($cache,'exo-prewarm')
    [void][IO.Directory]::CreateDirectory($meta)
    $manifest=[IO.Path]::Combine($meta,$fingerprint+'.json')
    $index=[IO.Path]::Combine($meta,$fingerprint+'.list')
    $shaderDir=[IO.Path]::Combine($cache,'shaders')
    $prior = if ($driver) { Recorded-Cache $shaderDir $manifest $index } else { 0 }
    # The launcher may reuse only a receipt tied to actual driver-version evidence.
    if ($driverVersionSeen) { [Console]::WriteLine("EXO shader cache identity: $fingerprint.") }
    if ($prior -gt 0) { [Console]::WriteLine("EXO shader cache ready: $prior shader entries."); exit 0 }
    [Console]::WriteLine('Preparing shaders from the installed game. Cached translations will be reused.')
    $total=0L; $built=0L; $hits=0L; $unsupported=0L
    $code=Run-Native ('shaders "' + [IO.Path]::Combine($game,'.') + '" --jobs '+$jobs)
    if ($code -ne 0) { throw "The shader translator exited with code $code." }
    if ($total -lt 1 -or $total -ne $built+$hits) { throw 'The translator did not confirm any usable shaders from this installation.' }
    if ($compilerErrors.Count -or $knownSkips -ne $unsupported) {
        throw "The shader translator reported an unresolved error. $($compilerErrors -join ', ')"
    }
    $entries=[Collections.Generic.List[string]]::new()
    $stamps=[ordered]@{}
    foreach ($d in (Shards $shaderDir)) {
        $readHeader=$false
        foreach ($f in $d.EnumerateFiles()) {
            if ($f.Name -notmatch '^[0-9a-f]{62}$' -or $f.Length -lt 16) { continue }
            if (!$readHeader) {
                $s=$f.OpenRead()
                try { $hdr=[byte[]]::new(4); if ($s.Read($hdr,0,4) -ne 4 -or [Text.Encoding]::ASCII.GetString($hdr) -cne 'VSH1') { continue } }
                finally { $s.Dispose() }
                $readHeader=$true
            }
            $entries.Add($d.Name+$f.Name+' '+$f.Length)
        }
        if ($readHeader) { $stamps[$d.Name]=$d.LastWriteTimeUtc.Ticks }
    }
    if ($entries.Count -lt $total) { throw "EXO verified only $($entries.Count) files for $total shader translations." }
    $entries.Sort([StringComparer]::Ordinal)
    Store $index ([string]::Join("`n",$entries)+"`n")
    $receipt=[ordered]@{schema=1;identity=$fingerprint;translated=$total;compiled=$built;cached=$hits;unsupported=$unsupported;stored=$entries.Count;index_sha256=(Hash-File $index);shards=$stamps}
    Store $manifest ($receipt | ConvertTo-Json -Depth 4 -Compress)
    if ($unsupported) { [Console]::WriteLine("The translator skipped $unsupported unsupported shader inputs.") }
    [Console]::WriteLine("EXO shader cache ready: $total shader entries.")
    exit 0
} catch {
    [Console]::Error.WriteLine('Shader preparation failed. '+$_.Exception.Message)
    exit 1
}

