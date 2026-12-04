# Optional reuse of a completed warm pass. This is never a claim that the
# driver retains its private cache forever. The renderer still validates its
# application pipeline library and each pipeline description when loading.
# Functions only: dot-sourcing this file does not launch or warm anything.

function Get-EXOKeepWarmCache {
    $value = [Environment]::GetEnvironmentVariable('EXO_KEEP_WARM_CACHE','Process')
    if ($null -ne $value) { return $value -ceq '1' }
    try {
        $file = Join-Path $env:LOCALAPPDATA 'EXO Launcher\keep-warm-cache.txt'
        return [IO.File]::Exists($file) -and ([IO.FileInfo]::new($file)).Length -le 16 -and
            [IO.File]::ReadAllText($file).Trim() -ceq '1'
    } catch { return $false }
}

function Get-EXOWarmHash([byte[]]$Bytes) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($Bytes)).Replace('-','').ToLowerInvariant() }
    finally { $hash.Dispose() }
}

function Get-EXOWarmFile([string]$Path, [bool]$Required, [bool]$SetOfLines = $false) {
    $file = [IO.FileInfo]::new([IO.Path]::GetFullPath($Path))
    if (!$file.Exists) {
        if ($Required) { throw 'A retained cache file is missing.' }
        return [pscustomobject]@{path=$file.FullName;present=$false;bytes=0L;sha256='';ticks=0L}
    }
    if (($file.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'A retained cache file is redirected.' }
    if ($Required -and $file.Length -eq 0) { throw 'A retained cache file is empty.' }
    $length=$file.Length; $ticks=$file.LastWriteTimeUtc.Ticks
    # Read sharing prevents an in-place writer or replacement during this hash.
    $stream=[IO.File]::Open($file.FullName,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::Read)
    try {
        if ($SetOfLines) {
            if ($length -gt 16777216) { throw 'The retained pipeline list exceeds its bounded reader.' }
            $reader=[IO.StreamReader]::new($stream,[Text.UTF8Encoding]::new($false,$true),$false,4096,$true)
            try {
                $lines=[Collections.Generic.SortedSet[string]]::new([StringComparer]::Ordinal)
                # Match Rust str::lines: LF or CRLF terminates a line, but a
                # standalone CR and UTF-8 BOM remain content. .NET ReadLine
                # would silently normalize invalid keys into valid ones.
                $parts=$reader.ReadToEnd().Split([char]10)
                for ($i=0;$i -lt $parts.Length;$i++) {
                    $line=$parts[$i]
                    if ($i -lt $parts.Length-1 -and $line.EndsWith("`r")) { $line=$line.Substring(0,$line.Length-1) }
                    if ($line.Length -gt 0) { [void]$lines.Add($line) }
                }
                $bytes=[Text.Encoding]::UTF8.GetBytes([string]::Join("`n",[string[]]$lines))
                $digest=Get-EXOWarmHash $bytes
                $contentLength=$bytes.Length
            } finally { $reader.Dispose() }
        } else {
            $hash=[Security.Cryptography.SHA256]::Create()
            try { $digest=[BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
            finally { $hash.Dispose() }
            $contentLength=$length
        }
    } finally { $stream.Dispose() }
    $file.Refresh()
    if (!$file.Exists -or $file.Length -ne $length -or $file.LastWriteTimeUtc.Ticks -ne $ticks) {
        throw 'The retained cache changed while it was checked.'
    }
    return [pscustomobject]@{path=$file.FullName;present=$true;bytes=[long]$contentLength;sha256=$digest;ticks=$ticks;diskBytes=$length}
}

function Get-EXOWarmIdentity([string]$ColdIdentity, [string]$Renderer, [string]$Worker, [string]$Compatibility) {
    if ($ColdIdentity -cnotmatch '^[0-9a-f]{64}$') { throw 'The installed shader check did not provide a compatible identity.' }
    $rows=[Collections.Generic.List[string]]::new()
    $rows.Add('EXO persistent warm receipt 1')
    $rows.Add('cold='+$ColdIdentity)
    $rows.Add('windows='+[Environment]::OSVersion.Version.ToString())
    foreach ($pair in @(@('renderer',$Renderer),@('worker',$Worker))) {
        $file=Get-EXOWarmFile $pair[1] $true
        $rows.Add($pair[0]+'='+$file.path.ToUpperInvariant()+'|'+$file.sha256)
    }
    foreach ($name in @('Persistent-WarmCache.ps1','Run-Warm.ps1','Play-Profile.cmd','Prepare-ColdShaders.ps1','Existing-Profile.cmd')) {
        $file=Get-EXOWarmFile (Join-Path $Compatibility $name) $true
        $rows.Add('script='+$name+'|'+$file.sha256)
    }
    $runtimeFiles=@((Join-Path ([IO.Path]::GetDirectoryName($Renderer)) 'D3D12\D3D12Core.dll'),
        (Join-Path ([Environment]::SystemDirectory) 'd3d12.dll'),(Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'))
    if ($env:VICTORY_DXC) {
        $runtimeFiles+=if ([IO.Directory]::Exists($env:VICTORY_DXC)) { Join-Path $env:VICTORY_DXC 'dxcompiler.dll' } else { $env:VICTORY_DXC }
    }
    if ($env:VICTORY_DXIL) { $runtimeFiles+=$env:VICTORY_DXIL }
    foreach ($runtimeFile in $runtimeFiles) {
        $file=Get-EXOWarmFile $runtimeFile $false
        $rows.Add('runtime='+$file.path.ToUpperInvariant()+'|'+$file.present+'|'+$file.sha256)
    }
    # A per-launch profile has a new filename; bind its bytes instead. All
    # incoming renderer switches remain covered, including unknown overrides.
    $excluded=@('VICTORY_MENU_FILE','VICTORY_LOG_FILE','VICTORY_DIAG_LOG_PATH')
    $environment=[Environment]::GetEnvironmentVariables('Process')
    $switches=[Collections.Generic.SortedDictionary[string,string]]::new([StringComparer]::Ordinal)
    foreach ($entry in $environment.GetEnumerator()) {
        $name=([string]$entry.Key).ToUpperInvariant()
        if ($name -cmatch '^VICTORY_' -and $name -cnotin $excluded) { $switches[$name]=[string]$entry.Value }
    }
    foreach ($entry in $switches.GetEnumerator()) { $rows.Add($entry.Key+'='+$entry.Value) }
    foreach ($pair in @(@('profile',$env:VICTORY_MENU_FILE),@('hints',$env:VICTORY_PIPELINE_HINTS_FILE),@('config',$env:VICTORY_CONFIG))) {
        if ($pair[1]) {
            $file=Get-EXOWarmFile $pair[1] $true
            $rows.Add($pair[0]+'='+$file.sha256)
        } else { $rows.Add($pair[0]+'=unset') }
    }
    # The native commands can read their default configuration in the working
    # directory or game directory. A missing optional file is part of identity.
    foreach ($directory in @([Environment]::CurrentDirectory,$env:VICTORY_GAME_DIR)) {
        if ($directory) {
            $file=Get-EXOWarmFile (Join-Path $directory 'victory.toml') $false
            $rows.Add('default-config='+$file.path.ToUpperInvariant()+'|'+$file.present+'|'+$file.sha256)
        }
    }
    return Get-EXOWarmHash ([Text.Encoding]::UTF8.GetBytes([string]::Join("`n",$rows)))
}

function Get-EXOWarmArtifacts([string]$Cache) {
    $pipelines=Join-Path $Cache 'pipelines'
    $library=if ($env:VICTORY_LIBRARY_DIR) { [IO.Path]::GetFullPath($env:VICTORY_LIBRARY_DIR) } else { $pipelines }
    if ([IO.File]::Exists((Join-Path $library 'host-pipelines.next'))) { throw 'A newer pipeline cache is waiting to be installed by the renderer.' }
    $spec=@(
        @('library',(Join-Path $library 'host-pipelines.bin'),$true,$false),
        @('recipes',(Join-Path $pipelines 'known-pipelines.bin'),$true,$false),
        @('shaders',(Join-Path $pipelines 'known-shaders.bin'),$true,$false),
        @('used',(Join-Path $pipelines 'early-pipelines.txt'),$true,$true),
        @('done',(Join-Path $pipelines 'warm-done.txt'),$true,$true),
        @('samplers',(Join-Path $pipelines 'static-samplers.txt'),$false,$false),
        @('quarantine',(Join-Path $pipelines 'warm-bad.txt'),$false,$true)
    )
    $observed=[Collections.Generic.List[object]]::new()
    $result=[Collections.Generic.List[object]]::new()
    foreach ($row in $spec) {
        $file=Get-EXOWarmFile $row[1] $row[2] $row[3]
        $observed.Add($file)
        $result.Add([pscustomobject]@{name=$row[0];present=$file.present;bytes=$file.bytes;sha256=$file.sha256})
    }
    foreach ($file in $observed) {
        $now=[IO.FileInfo]::new($file.path)
        if ($now.Exists -ne $file.present -or ($now.Exists -and
            ($now.Length -ne $file.diskBytes -or $now.LastWriteTimeUtc.Ticks -ne $file.ticks))) {
            throw 'The retained cache changed during validation.'
        }
    }
    return ,$result.ToArray()
}

function Get-EXOWarmReceiptPath([string]$Cache,[string]$Identity) {
    if ($Identity -cnotmatch '^[0-9a-f]{64}$') { throw 'Invalid retained warm identity.' }
    return Join-Path (Join-Path $Cache 'exo-prewarm') ('warm-'+$Identity+'.json')
}

function Get-EXOWarmSelection([string]$Cache) {
    $artifacts=[Collections.Generic.List[object]]::new()
    foreach ($item in @(@('recipes','known-pipelines.bin',$false),@('shaders','known-shaders.bin',$false),@('used','early-pipelines.txt',$true),@('samplers','static-samplers.txt',$false))) {
        $file=Get-EXOWarmFile (Join-Path (Join-Path $Cache 'pipelines') $item[1]) $false $item[2]
        $artifacts.Add([pscustomobject]@{name=$item[0];present=$file.present;bytes=$file.bytes;sha256=$file.sha256})
    }
    return Get-EXOWarmSelectionHash $artifacts.ToArray()
}

function Get-EXOWarmSelectionHash($Artifacts) {
    $rows=[Collections.Generic.List[string]]::new()
    foreach ($name in @('recipes','shaders','used','samplers')) {
        $matching=@($Artifacts | Where-Object { $_.name -ceq $name })
        if ($matching.Count -ne 1) { throw 'The retained warm input inventory is incomplete.' }
        $file=$matching[0]
        $rows.Add($name+'|'+$file.present+'|'+$file.bytes+'|'+$file.sha256)
    }
    return Get-EXOWarmHash ([Text.Encoding]::UTF8.GetBytes([string]::Join("`n",$rows)))
}

function Test-EXOWarmCoverage($Coverage) {
    if ($null -eq $Coverage) { return $false }
    foreach ($name in @('matched','missing','previous','quarantined','planned','deferred','attempted','built','declined','failed')) {
        $value=$Coverage.$name
        if ($null -eq $value -or $value -is [bool] -or $value -is [string] -or $value -lt 0 -or $value -ne [long]$value) { return $false }
    }
    return $Coverage.failed -eq 0 -and $Coverage.deferred -eq 0 -and
        $Coverage.matched -eq ($Coverage.previous+$Coverage.quarantined+$Coverage.planned) -and
        $Coverage.attempted -eq $Coverage.planned -and
        $Coverage.attempted -eq ($Coverage.built+$Coverage.declined) -and
        ($Coverage.previous+$Coverage.built) -gt 0
}

function Test-EXOWarmReceipt([string]$Cache,[string]$Identity) {
    try {
        $path=Get-EXOWarmReceiptPath $Cache $Identity
        $file=[IO.FileInfo]::new($path)
        if (!$file.Exists -or $file.Length -gt 65536 -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
        $receipt=[IO.File]::ReadAllText($path) | ConvertFrom-Json
        if ($receipt.schema -ne 1 -or $receipt.identity -cne $Identity -or $receipt.complete -isnot [bool] -or $receipt.complete -ne $true -or
            $receipt.scope -cne 'verified-available-recipes' -or
            $receipt.artifacts.Count -ne 7 -or !(Test-EXOWarmCoverage $receipt.coverage)) { return $false }
        $actual=Get-EXOWarmArtifacts $Cache
        for ($i=0;$i -lt $actual.Length;$i++) {
            $a=$actual[$i]; $b=$receipt.artifacts[$i]
            if ($a.name -cne $b.name -or $a.present -ne $b.present -or $a.bytes -ne $b.bytes -or $a.sha256 -cne $b.sha256) { return $false }
        }
        return $true
    } catch { return $false }
}

function Save-EXOWarmReceipt([string]$Cache,[string]$Identity,$Coverage,[string]$ExpectedSelection) {
    if (!(Test-EXOWarmCoverage $Coverage)) { throw 'The available pipeline pass was not completely verified.' }
    if ($ExpectedSelection -cnotmatch '^[0-9a-f]{64}$') { throw 'The worker has no verified input snapshot.' }
    $path=Get-EXOWarmReceiptPath $Cache $Identity
    $artifacts=Get-EXOWarmArtifacts $Cache
    # Associate coverage with the exact artifact snapshot being saved. Checking
    # only before this hashing could seal inputs appended after that check.
    if ($ExpectedSelection -cne (Get-EXOWarmSelectionHash $artifacts)) {
        throw 'Warm inputs changed while the worker was running.'
    }
    # Missing recipe keys cannot be repaired by repeating an unchanged worker.
    # Preserve the gap; any change to the full book or used list invalidates it.
    $counts=[ordered]@{}
    foreach ($name in @('matched','missing','previous','quarantined','planned','deferred','attempted','built','declined','failed')) {
        $counts[$name]=[long]$Coverage.$name
    }
    $value=[ordered]@{schema=1;identity=$Identity;complete=$true;scope='verified-available-recipes';coverage=$counts;
        created_utc=[DateTime]::UtcNow.ToString('o');artifacts=$artifacts}
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    $temporary=$path+'.'+[guid]::NewGuid().ToString('N')+'.part'
    try {
        [IO.File]::WriteAllText($temporary,($value | ConvertTo-Json -Depth 5 -Compress),[Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($path)) { [IO.File]::Replace($temporary,$path,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($temporary,$path) }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}
