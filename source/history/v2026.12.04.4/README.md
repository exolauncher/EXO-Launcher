# EXO Launcher source — 2026.12.04.4

This source archive contains the editable Windows launcher, the **EXO.exe** entry point, and startup/setup/profile scripts. Use the separate [complete Windows release](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.1) to run the launcher. This source archive does not include compiled runtime products or a game installation.

## Current revision

- The optional command-line entry is **EXO.exe**. Opening it without arguments opens **EXO Launcher.exe**; arguments are forwarded to the bundled **EXO-Runtime/EXO-Renderer.exe**.
- Folder selection and setup instructions ask for the existing game installation without exposing its internal executable name in visible messages.
- Folder validation still checks the actual installation. The external game files and runtime environment interfaces are unchanged.
- Play and Warm retain the same stable renderer and matching worker, a **60 rendered-FPS target**, and disabled frame generation.
- **Join us on Fluxer** remains gated on a successfully validated saved folder and a fresh click-time check. The invite is https://fluxer.gg/Yv8QJflD.
- The previously corrected file-watcher locking behavior remains intact.

## Source layout

| Location | Purpose |
|---|---|
| `gui/ExoLauncher.cs` | WinForms UI, folder selection, readiness monitoring and fixture checks |
| `gui/ExoEntryPoint.cs` | EXO entry point for the bundled GUI/renderer |
| `gui/build.cmd`, `gui/build-entry.cmd`, `gui/exo.manifest` | Compiler commands and GUI application manifest |
| `package/` | Launcher wrappers, profile defaults, Setup and shader-preparation support source |
| `Runtime-build-recipe/` | Unchanged prior renderer build-recipe archive, patches and pinned upstream revision |
| `qa-summary.json`, `QA-NOTES.md` | Current focused checks and clearly separated historical results |
| `runtime-lineage.json` | Stable renderer/worker identities and upstream source lineage |
| `source-manifest.json`, `SHA256SUMS.txt` | Relative-path source inventory and integrity hashes |

## Build the GUI and EXO entry

On Windows with the .NET Framework C# compiler available, open a Command Prompt in `gui` and run:

```bat
build.cmd
build-entry.cmd
```

The outputs are **EXO Launcher.exe** and **EXO.exe**. These commands do not build the Rust renderer or supply its dependencies. The entry keeps argument quoting, caller working directory, standard streams, package-relative dependency paths and renderer exit-code propagation intact.

The GUI's optional fixture checks use a fresh results directory and the provided real Setup source:

```bat
copy "..\package\Tools\Setup-EXO.ps1" "Setup-EXO.ps1"
"EXO Launcher.exe" --check "..\qa-output"
```

The fixtures use synthetic package/game placeholders; they do not launch gameplay or a browser. The full GUI fixture suite was not rerun for this naming-only revision; see the current and historical scopes in [QA-NOTES.md](QA-NOTES.md).

## Renderer lineage and credits

The stable renderer and shader worker retain the verified `v2026.12.03.5-performance` identities. The included `FuzeEXO-Source-v2026.12.03.5-performance.zip` is a **build recipe and patch collection with a pinned upstream revision**. It is not a materialized Rust checkout or evidence of a newly reproduced renderer build. Its original bytes, attribution and provenance are preserved.

`LICENSE` contains the unchanged GNU GPL version 3 text. Runtime/vendor components retain their own accompanying notices. This source package contains no compiled launcher or renderer, vendor DLL, decoder table, game executable, game archive, saved selection, personal profile or shader cache.

The 60 FPS value is a configuration target. Packaging and setup checks do not establish achieved gameplay frame rate, an 8 GB VRAM limit or complete shader coverage.
