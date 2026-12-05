# Install EXO Launcher 1.0.4

Internal build: **2026.12.05.1**.

## Complete installation

1. Download **EXO-Launcher-Windows-x64-v2026.12.05.1.zip** from the [1.0.4 release](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.4).
2. Extract the entire archive into a new writable folder. Keep all included executables, libraries and folders together.
3. Open **EXO.exe** inside `EXOLauncher` and select your complete existing game installation when Setup asks.
4. Choose **Xbox Series S** or **Xbox Series X** in the launcher. Series S is the default; the choice is remembered for Play and Warm shaders.
5. Choose **Play** and allow preparation to finish.

The package supplies the renderer, matching preparation coordinator and runtime dependencies. Game files remain in your separate installation. Use **Change game folder** when you need a different selection.

Conflicting F1 output/native-resolution settings are adjusted for the selected console in the persistent profile, after an exact-original backup is saved. Compatible output and unrelated settings remain intact. Both console choices stay available when no owned operation is running.

Open **F1** in the game to change graphics and frame-generation options, then choose **Apply** to save. Restart for settings marked as requiring it. Normal Play and Warm read the persistent settings again on later launches. New installations start with editable 60 FPS/frame-generation-off preferences; these do not lock the player's selections. The exact old shipped defaults can be migrated on the first normal launch with a backup. Edited/custom profiles are not replaced as stock defaults.

## Update an existing 1.0.3 installation

Use **EXO-Launcher-Update-v2026.12.04.6-to-v2026.12.05.1.zip** only for the exact **1.0.3 / 2026.12.04.6** base identified in its manifest.

1. Extract the complete update ZIP into its own folder.
2. Close EXO, the renderer and all Play/Warm windows belonging to the launcher folder you will update.
3. Open **Apply-EXO-Update.cmd** and select the folder containing **EXO.exe**.
4. Let verification and replacement finish, then open EXO.exe normally.

The updater checks old and new identities, stages payloads, preserves verified backups and restores reported replacement failures. It replaces the renderer and matching coordinator together. Settings, controls, selected game folder, saves, prepared cache, entry executable and other runtime dependencies are retained. A modified or unsupported base is refused; use the complete Windows package in a fresh folder instead of bypassing that refusal.

The new initial settings seed is included in the complete package. It is excluded from both the update payload and prerequisites, so the updater preserves an existing **EXO-Launcher/exo-settings.txt** byte-for-byte, including custom graphics and frame-generation choices.

Keep the backup folder and your earlier working release. Individual file replacements are not an atomic whole-folder transaction, and automatic power-loss recovery is not asserted. Read the update's **README-UPDATE.md** for details.

## Reuse a prepared cache

**Keep warm cache** is off by default. Enable it to reuse a verified warmup on later Play launches. Installed-shader and retained-file checks still run. **Warm shaders** always checks for available new work.

A changed renderer, graphics profile, console selection, new recorded recipes or missing/incompatible data can require preparation again. Existing cache content is retained. [Keep warm cache](keep-warm-cache.md) explains the exact scope and limits; warmup does not cover every future scene's unseen shader combination.

## Verify the download

Download **SHA256SUMS.txt** from the same release. In PowerShell:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\EXO-Launcher-Windows-x64-v2026.12.05.1.zip'
```

Compare the returned hash with the matching filename in the checksum list before extracting.

## If Play closes

Use **Open crash report** in the launcher. The report retains signed/hexadecimal exit codes and available session evidence; nothing is uploaded automatically. [Crash report contents](crash-reports.md)

The initial 60 FPS/frame-generation-off preferences are editable in F1. Actual performance depends on hardware, settings, scene and game behavior. Configuration tests do not establish successful GPU frame generation. Read the [1.0.4 observations and remaining limits](releases/1.0.4.md). The [previous installation guide](https://github.com/exolauncher/EXO-Launcher/blob/1.0.3/docs/install.md) remains available for historical context.
