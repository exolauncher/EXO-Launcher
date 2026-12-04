# Install EXO Launcher 1.0.2

Internal build: **2026.12.04.5**.

## Complete installation

1. Download **EXO-Launcher-Windows-x64-v2026.12.04.5.zip** from the [1.0.2 release](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.2).
2. Extract the entire archive into a new writable folder. Keep all included executables, libraries and folders together.
3. Open **EXO.exe** inside `EXOLauncher`.
4. Select your existing game installation when Setup asks.
5. Choose **Play** and allow shader preparation to finish.

The Windows package supplies the stable renderer, matching preparation worker and runtime dependencies. Game files remain in your separate installation. Setup verifies the bundled inventory and remembers the selected folder. Use **Change game folder** in the GUI when you need a different selection.

## Reuse a prepared cache

**Keep warm cache** is off by default. Enable it to retain a verified warmup for later Play launches. The next successful warm establishes the reuse record; unchanged valid content can then skip the recorded pipeline warm worker. Installed shader and retained-file checks still run.

Updates, changed graphics settings, newly recorded recipes or missing/incompatible data can require another normal warm check. **Warm shaders** always checks. See [Keep warm cache](keep-warm-cache.md) for the full behavior.

## Verify the download

Download **SHA256SUMS.txt** from the same release. In PowerShell, compute the ZIP hash:

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath '.\EXO-Launcher-Windows-x64-v2026.12.04.5.zip'
```

Compare the returned hash with the matching filename in the checksum list. Extract the full package after the hashes agree.

## Small update overlay

The optional **EXO-Launcher-Update-v2026.12.04.4-to-v2026.12.04.5.zip** applies to a fresh extraction of the specified .4 complete package. Its `README-UPDATE.md` and `UPDATE-MANIFEST.json` identify the exact base and target files.

Extract the .4 base into a fresh directory, apply the overlay at the same level as its `EXOLauncher` folder, then open **EXO.exe** and complete Setup. The overlay includes default settings, so this procedure uses a fresh extraction. The complete .5 Windows ZIP is available for a direct installation without the older base.

## Scope

The retained profile targets 60 rendered FPS with frame generation off. Actual performance depends on the game, scene and hardware. This launcher release does not establish an FPS gain, an 8 GB graphics-memory limit or preparation of every future pipeline combination.
