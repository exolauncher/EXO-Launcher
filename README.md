# EXO Launcher

**[Download EXO Launcher 1.0.2 for Windows x64](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.2/EXO-Launcher-Windows-x64-v2026.12.04.5.zip)**

EXO Launcher includes the EXO entry point, stable renderer, matching shader preparation worker and bundled runtime components. Your existing game installation is selected during Setup and remains separate from the launcher package.

Current release: **1.0.2** · Internal build: **2026.12.04.5** · [Release notes and downloads](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.2)

## Install

1. Download the complete **Windows x64** ZIP linked above.
2. Extract the entire ZIP into a new writable folder, keeping all bundled folders together.
3. Open **EXO.exe** in the extracted `EXOLauncher` folder.
4. Select your existing game installation when Setup asks, then choose **Play** and allow preparation to finish.

Requires 64-bit Windows, a compatible installed graphics driver and your complete game installation. The [installation guide](docs/install.md) includes package verification and update details.

## Keep warm cache

Enable **Keep warm cache** to reuse a verified available cache on later launches. The option is off by default and remembers your choice for your Windows account.

The first successful warm establishes the reuse record. On later Play launches, EXO still checks installed shaders, compatibility and retained files. When those checks agree, EXO skips another recorded pipeline warmup. New recipes, incompatible settings or missing cache data return to the usual preparation path. **Warm shaders** always performs the normal check.

The cache has no time-based expiry, while the renderer and graphics driver retain their own compatibility checks. This feature does not promise that every future scene is prepared or establish an FPS improvement. [Cache behavior and limits](docs/keep-warm-cache.md)

## Choose a download

| Asset | Purpose |
|---|---|
| `EXO-Launcher-Windows-x64-v2026.12.04.5.zip` | Complete runnable Windows package |
| `EXO-Launcher-Source-v2026.12.04.5.zip` | Editable launcher/support source, tests and runtime recipe provenance |
| `EXO-Launcher-Update-v2026.12.04.4-to-v2026.12.04.5.zip` | Small overlay for a fresh extraction of the exact .4 base package |
| `SHA256SUMS.txt` | SHA-256 hashes for the downloadable release assets |

The update overlay includes default settings and is intended for a fresh extraction of its specified base. The complete Windows ZIP provides the straightforward installation route.

## Source and validation

The editable source is in [source/](source/README.md). On Windows, run `build.cmd` in `source/gui` to build the GUI. The source guide covers the entry point, fixture tests and assembling the required package inventory.

Build .5 passed **16 cache behavior groups across 38 production-script fixture executions**, **24 GUI regression checks**, GUI compilation, and complete-package Setup/readiness validation. Those checks used isolated fixtures. This launcher update preserves the accepted stable renderer, worker and EXO.exe bytes. The launch profile retains its 60 rendered-FPS target with frame generation disabled; the target is not a measured performance guarantee or an 8 GB memory qualification.

## Community and licenses

Join the [EXO community on Fluxer](https://fluxer.gg/Yv8QJflD). The launcher also offers the invite after validating the selected installation.

[LICENSE](LICENSE) contains the retained GPL version 3 text. Component notices and source provenance remain with the complete package and [runtime lineage](source/runtime-lineage.json). Game files are not included in these downloads.
