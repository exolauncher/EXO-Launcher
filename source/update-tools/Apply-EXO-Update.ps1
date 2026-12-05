#Requires -Version 5.1
[CmdletBinding()]
param([Parameter(Position=0)][string]$LauncherDirectory)

$ErrorActionPreference = 'Stop'
$utf8 = [Text.UTF8Encoding]::new($false)
$mutex = $null
$owned = $false
$operation = $null
$receipt = $null
$applied = [Collections.Generic.List[object]]::new()
$createdDirectories = [Collections.Generic.List[string]]::new()
$exitCode = 1
# Reviewed build identities only. Null targets deliberately refuse this
# candidate before folder selection, backup creation or product mutation.
$nativePairIdentityJson = @'
[
  {
    "path": "EXO-Runtime/EXO-Renderer.exe",
    "old_bytes": 16140800,
    "old_sha256": "d3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3",
    "bytes": 16146944,
    "sha256": "dc716c28f126acd1baaa4739a6e3a9e78c846885d7c7119a57b224254995a5c9"
  },
  {
    "path": "EXO-Launcher/Warm/EXO Warm Coordinator.exe",
    "old_bytes": 4123136,
    "old_sha256": "a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8",
    "bytes": 4112896,
    "sha256": "20b0b9bf4dea82ad55505c7ec5d51e3e92486aad803867e7117b273076fe3de7"
  }
]
'@

function Hash([string]$Path) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}
function Check-LocalPath([string]$Path) {
    try { $attributes = [IO.File]::GetAttributes($Path) }
    catch [IO.FileNotFoundException] { return }
    catch [IO.DirectoryNotFoundException] { return }
    if (!($attributes -band [IO.FileAttributes]::ReparsePoint)) { return }
    if (-not ('Exo.Update.CloudPath' -as [type])) {
        # Same Cloud Files classification as the existing Setup helper. Locally
        # available OneDrive content is supported; links and recall are not.
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace Exo.Update {
    public static class CloudPath {
        [StructLayout(LayoutKind.Sequential)]
        private struct AttributeTag { public uint Attributes; public uint Tag; }
        [DllImport("kernel32.dll", EntryPoint="CreateFileW", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern SafeFileHandle Open(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError=true)]
        private static extern bool GetFileInformationByHandleEx(SafeFileHandle file, int infoClass, out AttributeTag info, uint size);
        public static int Classify(uint tag, uint attributes) {
            const uint cloud = 0x9000001A, cloudVariantMask = 0x0000F000;
            const uint offlineOrRecall = 0x00001000 | 0x00040000 | 0x00400000;
            if ((tag & ~cloudVariantMask) != cloud) return 0;
            return (attributes & offlineOrRecall) == 0 ? 1 : 2;
        }
        public static int Inspect(string path) {
            using (SafeFileHandle file = Open(path, 0x80, 7, IntPtr.Zero, 3, 0x02000000 | 0x00200000 | 0x00100000, IntPtr.Zero)) {
                if (file.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
                AttributeTag info;
                if (!GetFileInformationByHandleEx(file, 9, out info, 8)) throw new Win32Exception(Marshal.GetLastWin32Error());
                return Classify(info.Tag, info.Attributes);
            }
        }
    }
}
'@
    }
    switch ([Exo.Update.CloudPath]::Inspect($Path)) {
        0 { throw ('A junction, symbolic link or unsupported redirected path occupies '+$Path+'. No update was applied.') }
        2 { throw ('A local copy is required for '+$Path+'. In OneDrive choose Always keep on this device and wait for completion, then retry.') }
    }
}
function Check-Ancestors([string]$Path) {
    $full = [IO.Path]::GetFullPath($Path)
    $anchor = [IO.Path]::GetPathRoot($full)
    $current = $anchor
    Check-LocalPath $current
    foreach ($part in $full.Substring($anchor.Length).Split('\')) {
        if (!$part) { continue }
        $current = [IO.Path]::Combine($current,$part)
        Check-LocalPath $current
    }
}
function Safe-Path([string]$Root,[string]$Relative) {
    if (!$Relative -or [IO.Path]::IsPathRooted($Relative) -or $Relative.Contains('\') -or $Relative.Contains(':')) {
        throw 'Invalid path in the EXO update inventory.'
    }
    $path = [IO.Path]::GetFullPath($Root).TrimEnd('\')
    Check-Ancestors $path
    foreach ($part in $Relative.Split('/')) {
        if (!$part -or $part -in '.','..' -or $part.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) { throw 'Invalid path in the EXO update inventory.' }
        $path = [IO.Path]::Combine($path,$part)
        Check-LocalPath $path
    }
    return $path
}
function Check-Record($Record) {
    if (!$Record.path -or $Record.sha256 -cnotmatch '^[0-9a-f]{64}$' -or [long]$Record.bytes -lt 1) { throw 'The update inventory contains an invalid file record.' }
}
function Reviewed-NativePair {
    # Windows PowerShell 5.1 emits the decoded JSON array as one pipeline object.
    # Direct assignment retains that array; @(... pipeline ...) would nest it.
    $pair = $nativePairIdentityJson | ConvertFrom-Json
    $paths = @('EXO-Runtime/EXO-Renderer.exe','EXO-Launcher/Warm/EXO Warm Coordinator.exe')
    if ($pair -isnot [Array] -or $pair.Count -ne $paths.Count) { throw 'The installer is missing its reviewed native pair.' }
    foreach ($record in $pair) {
        if ($record -isnot [Management.Automation.PSCustomObject]) { throw 'The reviewed native pair must contain two object records.' }
    }
    foreach ($path in $paths) {
        $matching = @($pair | Where-Object { $_.path -ceq $path })
        if ($matching.Count -ne 1) { throw 'The installer has an invalid reviewed native pair.' }
        $item = $matching[0]
        if ($item.sha256 -isnot [string] -or $item.sha256 -cnotmatch '^[0-9a-f]{64}$' -or
            $null -eq $item.bytes -or [long]$item.bytes -lt 1) {
            throw ('Reviewed native-pair identity is UNSET: '+$path+'. This candidate cannot be applied.')
        }
        if ($item.sha256 -ceq $item.old_sha256) { throw 'The reviewed update must identify two changed native products.' }
    }
    return $pair
}
function Assert-NativePairInventory($Manifest,$Pair) {
    foreach ($native in $Pair) {
        $records = @($Manifest.files | Where-Object { $_.path -ceq $native.path })
        if ($records.Count -ne 1) { throw 'The update must contain the complete reviewed renderer/coordinator pair.' }
        $item = $records[0]
        if ($item.sha256 -cne $native.sha256 -or $item.old_sha256 -cne $native.old_sha256 -or
            $null -eq $item.bytes -or $null -eq $item.old_bytes -or
            [long]$item.bytes -ne [long]$native.bytes -or [long]$item.old_bytes -ne [long]$native.old_bytes) {
            throw ('An update native identity differs from the reviewed build: '+$native.path)
        }
    }
}
function Matches([string]$Path,$Record) {
    return [IO.File]::Exists($Path) -and ([IO.FileInfo]::new($Path)).Length -eq [long]$Record.bytes -and (Hash $Path) -ceq $Record.sha256
}
function Allowed-Update([string]$Relative) {
    if ($Relative -in @('EXO Launcher.exe','Play-Performance.cmd','Warm Shaders.cmd','Components/manifest.json','PACKAGE-MANIFEST.json','SHA256SUMS.txt','release.json',
        'README.md','README-INSTALL.txt','README-PERSISTENT-CACHE.md','README-CRASH-REPORTS.md','SOURCE-README.md','RELEASE-NOTES.md','THIRD-PARTY-NOTICES.txt',
        'EXO-Runtime/EXO-Renderer.exe','EXO-Launcher/Warm/EXO Warm Coordinator.exe')) { return $true }
    return $Relative -cmatch '^EXO-Launcher/Compatibility/[A-Za-z0-9-]+\.(cmd|ps1)$' -or
        $Relative -cmatch '^Tools/[A-Za-z0-9-]+\.ps1$'
}
function Assert-Closed([string]$Target) {
    $prefix = $Target.TrimEnd('\')+'\'
    foreach ($name in @('EXO','EXO Launcher','EXO-Renderer','EXO Warm Coordinator')) {
        foreach ($process in [Diagnostics.Process]::GetProcessesByName($name)) {
            try {
                try { $path = $process.MainModule.FileName }
                catch { if (!$process.HasExited) { throw ('Cannot verify the folder used by running EXO process '+$process.Id+'. Close that process and retry.') }; continue }
                if ($path -and $path.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)) {
                    throw ('Close EXO Launcher, the renderer and shader warmup for this folder before updating. Running process: '+$name+' ('+$process.Id+').')
                }
            } finally { $process.Dispose() }
        }
    }
    # Preparation can be between native worker processes while its PowerShell
    # wrapper remains active. Check only command lines naming this target's
    # production launcher scripts, not arbitrary shells on the computer.
    $scriptPattern = [regex]::Escape($prefix)+'(?:EXO-Launcher\\Compatibility\\(?:Existing-Profile\.cmd|Play-Profile\.cmd|Run-Warm\.ps1|Run-Play\.ps1|Prepare-ColdShaders\.ps1)|Tools\\Play-Native60\.ps1|Play-Performance\.cmd|EXO Launcher\.cmd|EXO Warm Shaders\.cmd|Warm Shaders\.cmd)'
    $shells = Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe' OR Name='cmd.exe'" -OperationTimeoutSec 5
    foreach ($shell in $shells) {
        if ($shell.ProcessId -eq $PID) { continue }
        if ($shell.CommandLine -and $shell.CommandLine -match $scriptPattern) {
            throw ('Close the active EXO launch/preparation command for this folder before updating (process '+$shell.ProcessId+').')
        }
    }
}
function Ensure-Parent([string]$Path) {
    $parent = [IO.Path]::GetDirectoryName($Path)
    if (![IO.Directory]::Exists($parent)) { [void][IO.Directory]::CreateDirectory($parent); $createdDirectories.Add($parent) }
}
function Store-Receipt([string]$Status,[string]$Message) {
    if (!$operation) { return }
    $receipt.status = $Status
    $receipt.message = $Message
    $receipt.ended_utc = [DateTime]::UtcNow.ToString('o')
    [IO.File]::WriteAllText((Join-Path $operation 'update-receipt.json'),($receipt | ConvertTo-Json -Depth 6),$utf8)
}

try {
    $nativePair = @(Reviewed-NativePair)
    $manifestPath = Join-Path $PSScriptRoot 'update-manifest.json'
    if (![IO.File]::Exists($manifestPath) -or ([IO.FileInfo]::new($manifestPath)).Length -gt 1MB) { throw 'The complete EXO update folder is required.' }
    $manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
    if ($manifest.schema -ne 1 -or $manifest.base_version -cne '2026.12.04.6' -or $manifest.target_version -cne '2026.12.05.1' -or
        @($manifest.files).Count -lt 1 -or @($manifest.files).Count -gt 64 -or @($manifest.prerequisites).Count -lt 3) { throw 'Unsupported EXO update inventory.' }
    Assert-NativePairInventory $manifest $nativePair
    $payloadRoot = Join-Path $PSScriptRoot 'payload'
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($item in $manifest.files) {
        Check-Record $item
        if (!(Allowed-Update $item.path) -or !$seen.Add([string]$item.path)) { throw 'The update contains a protected or duplicate destination.' }
        if ($null -ne $item.old_sha256 -and ($item.old_sha256 -cnotmatch '^[0-9a-f]{64}$' -or [long]$item.old_bytes -lt 1)) { throw 'The update has an invalid base identity.' }
        if (!(Matches (Safe-Path $payloadRoot $item.path) $item)) { throw ('Update payload verification failed: '+$item.path) }
    }
    foreach ($item in $manifest.prerequisites) { Check-Record $item }
    foreach ($required in @(
        @('EXO.exe','4fc367b0f909a4cce9f0931af49a3002b218d22d75b3e6526e7de60787a20fed',6144),
        @('EXO-Runtime/EXO-Renderer.exe','d3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3',16140800),
        @('EXO-Launcher/Warm/EXO Warm Coordinator.exe','a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8',4123136))) {
        $requiredRecords = @($manifest.prerequisites | Where-Object { $_.path -ceq $required[0] })
        if ($requiredRecords.Count -ne 1 -or $requiredRecords[0].sha256 -cne $required[1] -or
            [long]$requiredRecords[0].bytes -ne $required[2]) { throw 'The update is missing a required accepted product identity.' }
        $native = @($nativePair | Where-Object { $_.path -ceq $required[0] })
        if ($native.Count -and ($native[0].old_sha256 -cne $required[1] -or [long]$native[0].old_bytes -ne $required[2])) {
            throw 'The reviewed native pair differs from the accepted 1.0.3 base.'
        }
    }
    if (!$LauncherDirectory) {
        Add-Type -AssemblyName System.Windows.Forms
        $picker = [Windows.Forms.FolderBrowserDialog]::new()
        try {
            $picker.Description = 'Select the EXO Launcher folder containing EXO.exe.'
            $picker.ShowNewFolderButton = $false
            if ($picker.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { Write-Output 'EXO update cancelled. No files changed.'; exit 1223 }
            $LauncherDirectory = $picker.SelectedPath
        } finally { $picker.Dispose() }
    }
    $target = [IO.Path]::GetFullPath($LauncherDirectory).TrimEnd('\')
    if (![IO.File]::Exists((Join-Path $target 'EXO.exe')) -and [IO.File]::Exists((Join-Path $target 'EXOLauncher\EXO.exe'))) { $target = Join-Path $target 'EXOLauncher' }
    if (![IO.Directory]::Exists($target)) { throw 'The selected launcher folder does not exist.' }
    Check-Ancestors $target
    $lockHash = [Security.Cryptography.SHA256]::Create()
    try { $lockKey=[BitConverter]::ToString($lockHash.ComputeHash($utf8.GetBytes($target.ToUpperInvariant()))).Replace('-','') }
    finally { $lockHash.Dispose() }
    $mutex = [Threading.Mutex]::new($false,'Local\EXO-Update-'+$lockKey)
    try { $owned = $mutex.WaitOne(0) } catch [Threading.AbandonedMutexException] { $owned=$true }
    if (!$owned) { throw 'Another EXO updater is already using this folder.' }
    Assert-Closed $target
    foreach ($item in $manifest.prerequisites) {
        $path = Safe-Path $target $item.path
        $replacement = @($manifest.files | Where-Object { $_.path -ceq $item.path })
        if (!(Matches $path $item) -and !($replacement.Count -eq 1 -and (Matches $path $replacement[0]))) {
            throw ('This folder does not match the required 1.0.3/1.0.4 product/support base: '+$item.path+'. No files changed.')
        }
    }
    $changes = [Collections.Generic.List[object]]::new()
    foreach ($item in ($manifest.files | Sort-Object path)) {
        $path = Safe-Path $target $item.path
        if (Matches $path $item) { continue }
        $exists = [IO.File]::Exists($path)
        if ([IO.Directory]::Exists($path)) { throw ('A directory occupies an update file: '+$item.path) }
        if ($null -eq $item.old_sha256) {
            if ($exists) { throw ('An unexpected file occupies a new update path: '+$item.path+'. No files changed.') }
        } else {
            $old = @{bytes=[long]$item.old_bytes;sha256=[string]$item.old_sha256}
            if (!(Matches $path $old)) { throw ('Modified or unsupported base file: '+$item.path+'. No files changed.') }
        }
        $changes.Add([pscustomobject]@{item=$item;destination=$path;existed=$exists;prior_sha256=$(if($exists){Hash $path}else{$null})})
    }
    if (!$changes.Count) { Write-Output 'This folder already contains the exact EXO 1.0.4 update. No files changed.'; exit 0 }
    $parent = [IO.Path]::GetDirectoryName($target)
    if (!$parent) { throw 'Choose a launcher folder below the drive root.' }
    $operation = Join-Path (Join-Path $parent 'EXO-Update-Backups') ([DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N'))
    Check-Ancestors $operation
    [void][IO.Directory]::CreateDirectory($operation)
    $stageRoot = Join-Path $operation 'staged'
    $backupRoot = Join-Path $operation 'previous'
    [void][IO.Directory]::CreateDirectory($stageRoot)
    [void][IO.Directory]::CreateDirectory($backupRoot)
    # All staged bytes and every required backup are complete before the first
    # product file is replaced. The original backup files remain untouched.
    foreach ($change in $changes) {
        $stage = Safe-Path $stageRoot $change.item.path
        Ensure-Parent $stage
        [IO.File]::Copy((Safe-Path $payloadRoot $change.item.path),$stage,$false)
        if (!(Matches $stage $change.item)) { throw 'Staged update verification failed.' }
        if ($change.existed) {
            $backup = Safe-Path $backupRoot $change.item.path
            Ensure-Parent $backup
            [IO.File]::Copy($change.destination,$backup,$false)
            if ((Hash $backup) -cne $change.prior_sha256) { throw 'A launcher file changed while its backup was being made.' }
        }
    }
    $receipt = [ordered]@{schema=1;target=$target;base_version=$manifest.base_version;target_version=$manifest.target_version;
        started_utc=[DateTime]::UtcNow.ToString('o');ended_utc=$null;status='prepared';message='';
        files=@($changes | ForEach-Object { [ordered]@{path=$_.item.path;existed=$_.existed;prior_sha256=$_.prior_sha256;updated_sha256=$_.item.sha256} })}
    Store-Receipt 'prepared' 'All payload files staged and backups verified; product files have not been changed.'
    Assert-Closed $target
    foreach ($change in $changes) {
        if ($change.existed) {
            if (![IO.File]::Exists($change.destination) -or (Hash $change.destination) -cne $change.prior_sha256) { throw 'The selected launcher changed before the update. No product files were replaced.' }
        } elseif ([IO.File]::Exists($change.destination) -or [IO.Directory]::Exists($change.destination)) { throw 'A new update destination became occupied.' }
    }
    foreach ($change in $changes) {
        $stage = Safe-Path $stageRoot $change.item.path
        [void](Safe-Path $target $change.item.path)
        Ensure-Parent $change.destination
        # ReplaceFile can fail after changing a destination. Journal the
        # attempted operation first so even a missing old destination is restored.
        $applied.Add($change)
        if ($change.existed) { [IO.File]::Replace($stage,$change.destination,[System.Management.Automation.Language.NullString]::Value) }
        else { [IO.File]::Move($stage,$change.destination) }
        if (!(Matches $change.destination $change.item)) { throw ('Installed file verification failed: '+$change.item.path) }
    }
    Store-Receipt 'complete' 'All selected update files verified, including the reviewed renderer/coordinator pair. Personal settings, saves, cache, entry and all other runtime components were preserved.'
    Write-Output ('EXO 1.0.4 update applied. Previous files are preserved at '+$operation)
    Write-Output ('Qualification status: '+$manifest.qualification_status)
    $exitCode = 0
} catch {
    $failure = $_.Exception.Message
    $rollbackProblems = [Collections.Generic.List[string]]::new()
    for ($i=$applied.Count-1;$i -ge 0;$i--) {
        $change = $applied[$i]
        try {
            [void](Safe-Path $target $change.item.path)
            if ($change.existed -and [IO.File]::Exists($change.destination) -and (Hash $change.destination) -ceq $change.prior_sha256) { continue }
            if (!$change.existed -and ![IO.File]::Exists($change.destination)) { continue }
            if ([IO.File]::Exists($change.destination) -and (Hash $change.destination) -cne $change.item.sha256) {
                throw 'The file changed after installation; it was left intact for review.'
            }
            if ($change.existed) {
                $backup = Safe-Path (Join-Path $operation 'previous') $change.item.path
                if ((Hash $backup) -cne $change.prior_sha256) { throw 'The preserved backup failed verification.' }
                $restore = Join-Path $operation ('restore-'+[guid]::NewGuid().ToString('N')+'.part')
                [IO.File]::Copy($backup,$restore,$false)
                if ([IO.File]::Exists($change.destination)) { [IO.File]::Replace($restore,$change.destination,[System.Management.Automation.Language.NullString]::Value) }
                else { [IO.File]::Move($restore,$change.destination) }
                if ((Hash $change.destination) -cne $change.prior_sha256) { throw 'Restored file verification failed.' }
            } elseif ([IO.File]::Exists($change.destination)) { [IO.File]::Delete($change.destination) }
        } catch { $rollbackProblems.Add($change.item.path+': '+$_.Exception.Message) }
    }
    for ($i=$createdDirectories.Count-1;$i -ge 0;$i--) {
        $directory = $createdDirectories[$i]
        if ($target -and $directory.StartsWith($target.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) {
            try { [IO.Directory]::Delete($directory,$false) } catch [IO.IOException] { } catch [UnauthorizedAccessException] { }
        }
    }
    if ($operation -and $receipt) {
        try { Store-Receipt $(if($rollbackProblems.Count){'rollback-incomplete'}else{'rolled-back'}) ($failure+' '+($rollbackProblems -join ' ')) } catch { }
    }
    [Console]::Error.WriteLine('EXO update stopped: '+$failure)
    if ($applied.Count -and !$rollbackProblems.Count) { [Console]::Error.WriteLine('All replaced product files were restored from verified backups.') }
    foreach ($problem in $rollbackProblems) { [Console]::Error.WriteLine('Rollback needs review: '+$problem) }
    if ($operation) { [Console]::Error.WriteLine('Update records and previous files: '+$operation) }
} finally {
    if ($owned) { $mutex.ReleaseMutex() }
    if ($mutex) { $mutex.Dispose() }
}
exit $exitCode
