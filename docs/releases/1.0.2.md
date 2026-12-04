# EXO Launcher 1.0.2 — Keep warm cache

**[Download the complete Windows x64 launcher](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.2/EXO-Launcher-Windows-x64-v2026.12.04.5.zip)**

Internal build: **2026.12.04.5**.

## New: Keep warm cache

You can now enable **Keep warm cache** in EXO Launcher to reuse a verified available cache on later launches. The setting is off by default and remembers your choice.

- The first successful verified warm establishes the reuse record.
- Later **Play** launches still validate the installed shaders, compatibility and retained cache files. When they agree, EXO skips another recorded pipeline warmup.
- New recipes, changed renderer/driver/settings identities, or missing and incompatible files return to the usual preparation path while retaining valid existing cache content.
- **Warm shaders** always performs the normal check.
- Missing recipe coverage remains explicit. Reusing an available cache does not mean every future scene is already prepared.

The cache has no time-based expiry. Driver and runtime compatibility checks remain active.

## Install

1. Extract the complete Windows x64 ZIP into a new writable folder, keeping its bundled folders together.
2. Open **EXO.exe** in `EXOLauncher` and select your existing game installation.
3. Choose **Play** and allow preparation to finish. Enable **Keep warm cache** if you want the optional reuse behavior.

The package includes the stable renderer, matching preparation worker and runtime components. Game files remain separate and are not included.

## Downloads and source

- **Windows x64 ZIP:** complete runnable package.
- **Source ZIP:** editable launcher/support source, fixture tests and preserved runtime source provenance.
- **.4 → .5 update ZIP:** a small overlay for a fresh extraction of the exact .4 base described in its instructions.
- **SHA256SUMS.txt:** exact hashes for the release downloads.

The source is also available in the repository under **source/**. The earlier 1.0.1 release remains available with its original assets.

## Validation and retained behavior

Build .5 passed 16 cache behavior groups across 38 executions of the production warm script using isolated stage fixtures, plus 24 GUI checks, native GUI compilation and complete-package Setup/readiness checks. GUI previews were also inspected.

The renderer, preparation worker, EXO.exe entry and runtime components retain their accepted stable bytes. Movie skipping, saved game-folder selection, readiness checks and the validated Fluxer invite remain available. The profile retains its 60 rendered-FPS target with frame generation disabled.

These launcher checks establish the described behavior and package integrity. They do not establish a measured launch-time gain, gameplay FPS improvement, an 8 GB graphics-memory limit or complete preparation for every future scene. Component licenses, credits and source lineage remain included.
