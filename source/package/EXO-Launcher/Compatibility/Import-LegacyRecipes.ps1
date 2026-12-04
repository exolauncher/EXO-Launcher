#Requires -Version 5.1
# Called with the destination cache writer lock held.
$ErrorActionPreference = 'Stop'
if ($env:EXO_RECIPE_UPGRADE_DEFAULT -ne '1' -or !$env:LOCALAPPDATA -or !$env:VICTORY_CACHE_DIR) { return }
$expected = [IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'FuzeEXO\cache'))
if ([IO.Path]::GetFullPath($env:VICTORY_CACHE_DIR).TrimEnd('\') -ine $expected.TrimEnd('\')) { return }
$target = Join-Path $expected 'pipelines'
if ([IO.Directory]::Exists($target) -and [IO.Directory]::GetFileSystemEntries($target).Length) { return }
$source = Join-Path $env:LOCALAPPDATA 'VIctory\cache-hydra-v2\pipelines'
if (![IO.File]::Exists((Join-Path $source 'known-pipelines.bin'))) { return }
try {
    Add-Type -Path (Join-Path $PSScriptRoot 'LegacyRecipes.cs')
    [Exo.Upgrade.Recipes]::Import($source,$target,(Join-Path $env:VICTORY_GAME_DIR 'game_scarlett_master.exe'))
} catch {
    # Incompatible books and a busy older installation leave this start on the normal
    # clean-cache path. A new renderer never writes into the old cache.
    'Keeping the new shader cache independent. Earlier pipeline records could not be imported. ' + $_.Exception.GetBaseException().Message
}
