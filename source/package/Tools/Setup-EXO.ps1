#Requires -Version 5.1
[CmdletBinding()]
param([string]$GameDirectory,[string]$ProfileDirectory,[switch]$Interactive,[switch]$CheckReady)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$manifestFile = Join-Path $root 'Components\manifest.json'
$selection = Join-Path $root 'EXO-Launcher\game-folder.txt'
$stamp = Join-Path $root 'EXO-Launcher\offline-setup.sha256'
$utf8 = New-Object Text.UTF8Encoding($false)
$codecName = 'EXO-BCPack-v1.bin'
$codecLength = 77982
$codecSHA = '1f1d4760419202bb5672f0c428ce51e456b5d08fbaec8f371d043fd94e01c36b'

function HashFile([string]$Path) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::OpenRead($Path)
    try { return [BitConverter]::ToString($algorithm.ComputeHash($stream)).Replace('-','').ToLowerInvariant() }
    finally { $stream.Dispose(); $algorithm.Dispose() }
}
function CheckReparsePoint([string]$Path,[string]$Relative) {
    if (-not ('Exo.Setup.CloudPath' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace Exo.Setup {
    public static class CloudPath {
        [StructLayout(LayoutKind.Sequential)]
        private struct AttributeTag { public uint Attributes; public uint Tag; }
        [DllImport("kernel32.dll", EntryPoint="CreateFileW", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern SafeFileHandle Open(string path, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError=true)]
        private static extern bool GetFileInformationByHandleEx(SafeFileHandle file, int infoClass, out AttributeTag info, uint size);

        // 0: an unsupported reparse tag, 1: locally available Cloud Files content, 2: data recall required.
        public static int Classify(uint tag, uint attributes) {
            const uint cloud = 0x9000001A, cloudVariantMask = 0x0000F000;
            const uint offlineOrRecall = 0x00001000 | 0x00040000 | 0x00400000;
            if ((tag & ~cloudVariantMask) != cloud) return 0;
            return (attributes & offlineOrRecall) == 0 ? 1 : 2;
        }
        public static int Inspect(string path) {
            // Open the entry itself for metadata, without following links or recalling cloud data.
            const uint attributes = 0x80, sharing = 7, existing = 3;
            const uint flags = 0x02000000 | 0x00200000 | 0x00100000;
            using (SafeFileHandle file = Open(path, attributes, sharing, IntPtr.Zero, existing, flags, IntPtr.Zero)) {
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
    switch ([Exo.Setup.CloudPath]::Inspect($Path)) {
        0 { throw "A link or unsupported reparse point occupies the EXO package path $Relative." }
        2 { throw "EXO needs a local copy of $Relative. In OneDrive choose Always keep on this device and wait for the download to finish, or extract the complete offline ZIP to a local folder." }
    }
}
function PackageFile([string]$Base,[string]$Relative) {
    if (-not $Relative -or [IO.Path]::IsPathRooted($Relative)) { throw 'Invalid relative file path in the EXO package.' }
    $loc = $Base
    foreach ($part in $Relative.Replace('/','\').Split('\')) {
        if (-not $part -or $part -in '.','..' -or $part.IndexOfAny([IO.Path]::GetInvalidFileNameChars()) -ge 0) {
            throw 'Invalid relative file path in the EXO package.'
        }
        $loc = [IO.Path]::Combine($loc,$part)
        if ([IO.File]::Exists($loc) -or [IO.Directory]::Exists($loc)) {
            if ([IO.File]::GetAttributes($loc) -band [IO.FileAttributes]::ReparsePoint) { CheckReparsePoint $loc $Relative }
        }
    }
    return $loc
}
function CorrectFile([string]$Path,[long]$Length,[string]$SHA,[bool]$Quick) {
    if (-not [IO.File]::Exists($Path) -or [IO.FileInfo]::new($Path).Length -ne $Length) { return $false }
    if ($Quick) { return $true }
    return (HashFile $Path) -eq $SHA
}
function StoreFile([string]$Path,[byte[]]$Data,[string]$SHA) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path))
    $temporary = $Path+'.'+[Guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::WriteAllBytes($temporary,$Data)
        if ($SHA -and (HashFile $temporary) -ne $SHA) { throw 'The staged EXO component failed verification.' }
        if ([IO.File]::Exists($Path)) {
            if ((HashFile $temporary) -eq (HashFile $Path)) { return }
            [IO.File]::Replace($temporary,$Path,$Path+'.previous.'+[Guid]::NewGuid().ToString('N'))
        } else {
            try { [IO.File]::Move($temporary,$Path) }
            catch [IO.IOException] {
                if (-not [IO.File]::Exists($Path) -or (HashFile $Path) -ne (HashFile $temporary)) { throw }
            }
        }
    } finally { if ([IO.File]::Exists($temporary)) { [IO.File]::Delete($temporary) } }
}
function GameFolder([string]$Path) {
    if (-not $Path) { return }
    if ([IO.Path]::GetFileName($Path) -eq 'game_scarlett_master.exe' -and [IO.File]::Exists($Path)) { $Path = [IO.Path]::GetDirectoryName($Path) }
    if ([IO.File]::Exists([IO.Path]::Combine($Path,'game_scarlett_master.exe'))) { return [IO.Path]::GetFullPath($Path) }
}
function SelectedGame {
    if ($GameDirectory) {
        $game = GameFolder $GameDirectory
        if (-not $game) { throw 'Choose your complete game installation folder.' }
        return $game
    }
    $locations = @($env:EXO_GAME_DIR,$env:VICTORY_GAME_DIR)
    if ([IO.File]::Exists($selection) -and [IO.FileInfo]::new($selection).Length -le 32768) { $locations += [IO.File]::ReadAllText($selection).Trim() }
    $parent = [IO.Path]::GetDirectoryName($root)
    $locations += @($root,([IO.Path]::Combine($root,'Game')),$parent,([IO.Path]::Combine($parent,'Game')))
    foreach ($candidate in $locations) { $game = GameFolder $candidate; if ($game) { return $game } }
    if ($Interactive -and -not $CheckReady) {
        Add-Type -AssemblyName System.Windows.Forms
        $dialog = New-Object Windows.Forms.FolderBrowserDialog
        try {
            $dialog.Description = 'Choose your complete game installation folder.'
            $dialog.ShowNewFolderButton = $false
            if ($dialog.ShowDialog() -ne [Windows.Forms.DialogResult]::OK) { throw 'EXO setup was cancelled.' }
            $game = GameFolder $dialog.SelectedPath
            if ($game) { return $game }
        } finally { $dialog.Dispose() }
    }
    throw 'Select your complete game installation folder in EXO Setup, or pass -GameDirectory.'
}
try {
    $manifestFile = PackageFile $root 'Components/manifest.json'
    $selection = PackageFile $root 'EXO-Launcher/game-folder.txt'
    $stamp = PackageFile $root 'EXO-Launcher/offline-setup.sha256'
    $manifest = [IO.File]::ReadAllText($manifestFile) | ConvertFrom-Json
    if ($manifest.schema -ne 3) { throw 'This EXO installer requires the matching offline Windows ZIP.' }
    $manifestHash = HashFile $manifestFile
    $game = SelectedGame
    if ($CheckReady) {
        if (-not [IO.File]::Exists($stamp) -or [IO.File]::ReadAllText($stamp).Trim() -ne $manifestHash) { exit 1 }
        if (-not [IO.File]::Exists($selection) -or [IO.File]::ReadAllText($selection).Trim() -ne $game) { exit 1 }
    }
    $regular = @($manifest.components | Where-Object { $_.edition -eq 'stable' -and $_.file -eq 'EXO-Runtime/EXO-Renderer.exe' })
    $extra = @($manifest.components | Where-Object { $_.edition -eq 'native60' })
    if ($regular.Count -ne 1 -or $extra.Count -gt 1 -or -not $manifest.coordinator -or ($manifest.optionalCoordinator -and $extra.Count -ne 1)) {
        throw 'This EXO component manifest is incomplete.'
    }
    if (@($manifest.redistributables).Count -lt 1 -or -not $manifest.redistributables[0].file) { throw 'This EXO package is missing its offline runtime inventory.' }
    $cacheSupport = @($manifest.launcherFiles | Where-Object { $_.file -ceq 'EXO-Launcher/Compatibility/Persistent-WarmCache.ps1' })
    if ($cacheSupport.Count -ne 1) { throw 'This EXO package is missing its warm-cache support inventory. Extract the entire matching Windows ZIP.' }
    $parts = @($manifest.components) + @($manifest.coordinator) + @($manifest.redistributables) + @($manifest.launcherFiles)
    if ($manifest.optionalCoordinator) { $parts += $manifest.optionalCoordinator }
    foreach ($part in $parts) {
        if ($part.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or [long]$part.bytes -lt 1) { throw "Invalid EXO integrity record for $($part.file)." }
        $installed = PackageFile $root $part.file
        if (-not (CorrectFile $installed $part.bytes $part.sha256 $CheckReady.IsPresent)) {
            throw "EXO found a damaged or missing bundled file: $($part.file). Extract the entire offline Windows ZIP into a fresh folder."
        }
    }
    $mode = $manifest.decoder.mode
    if ($mode -notin 'builtin','game','bundled') { throw 'Unsupported EXO offline texture decoder.' }
    if ($mode -ne 'builtin') {
        $record = $manifest.decoder
        if ($record.file -ne ('EXO-Runtime/'+$codecName) -or [long]$record.bytes -ne $codecLength -or $record.sha256 -ne $codecSHA) { throw 'Unsupported EXO texture-decoder data inventory.' }
        $table = PackageFile $root $record.file
        if (-not (CorrectFile $table $codecLength $codecSHA $false)) {
            if ($mode -eq 'bundled') { throw 'The bundled EXO texture-decoder file is missing or damaged. Extract the complete offline Windows ZIP.' }
            if ($CheckReady) { exit 1 }
            Add-Type -Path (Join-Path $PSScriptRoot 'CodecInput.cs')
            $data = $null
            foreach ($member in $record.gameSources) {
                $path = PackageFile $game $member
                if (-not [IO.File]::Exists($path)) { continue }
                $stream = [IO.File]::OpenRead($path)
                try { $data = [Exo.Setup.CodecInput]::Find($stream) } finally { $stream.Dispose() }
                if ($null -ne $data) { break }
            }
            if ($null -eq $data) { throw 'The selected game files do not supply this offline decoder. Verify the supported game installation.' }
            StoreFile $table $data $codecSHA
        }
        foreach ($part in $extra) {
            $folder = [IO.Path]::GetDirectoryName($part.file.Replace('/','\'))
            $adjacent = PackageFile $root ($folder+'\'+$codecName)
            if (-not (CorrectFile $adjacent $codecLength $codecSHA $false)) {
                if ($CheckReady) { exit 1 }
                StoreFile $adjacent ([IO.File]::ReadAllBytes($table)) $codecSHA
            }
        }
    }
    if ($CheckReady) { exit 0 }
    if ($ProfileDirectory) {
        if (-not [IO.Directory]::Exists($ProfileDirectory)) { throw 'The selected settings directory does not exist.' }
        foreach ($kind in 'settings','controls') {
            $destination = PackageFile $root ("EXO-Launcher/exo-"+$kind+".txt")
            if ([IO.File]::Exists($destination)) { continue }
            foreach ($name in ("exo-"+$kind+".txt"),("victory-"+$kind+".txt")) {
                $source = [IO.Path]::Combine($ProfileDirectory,$name)
                if ([IO.File]::Exists($source) -and [IO.FileInfo]::new($source).Length -lt 1MB) {
                    try { [IO.File]::Copy($source,$destination,$false) } catch [IO.IOException] { if (-not [IO.File]::Exists($destination)) { throw } }
                    break
                }
            }
        }
    }
    StoreFile $selection ($utf8.GetBytes($game+[Environment]::NewLine)) $null
    StoreFile $stamp ($utf8.GetBytes($manifestHash+[Environment]::NewLine)) $null
    Write-Output 'EXO is ready to play offline. Open EXO Launcher.exe.'
} catch {
    if (-not $CheckReady) {
        $message = $_.Exception.Message
        [Console]::Error.WriteLine($message)
        if ($Interactive -and $message -ne 'EXO setup was cancelled.') {
            Add-Type -AssemblyName System.Windows.Forms
            [void][Windows.Forms.MessageBox]::Show($message,'EXO setup',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Warning)
        }
    }
    exit 1
}
