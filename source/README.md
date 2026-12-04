# EXO Launcher source — 2026.12.04.5

This is the editable launcher/support source for **Keep warm cache**. Use the separate
`EXO-Launcher-Windows-x64-v2026.12.04.5.zip` to run EXO. The entry remains **EXO.exe**.

The option is off by default. After a verified warm, later Play launches can reuse
an unchanged available cache. Installed shader checks still run. Manual Warm shaders
always checks; new recipes, incompatible identities or missing files fall back to the
ordinary warm path. See [README-PERSISTENT-CACHE.md](README-PERSISTENT-CACHE.md).

## Build and validate

On Windows, run `build.cmd` in `gui` to build **EXO Launcher.exe**. `build-entry.cmd`
builds the unchanged **EXO.exe** entry source; this release retains the accepted .4
entry binary. The Rust renderer, worker and vendor products remain unchanged.

For the GUI fixtures, copy `package/Tools/Setup-EXO.ps1` beside the compiled GUI and
run `"EXO Launcher.exe" --check <fresh-results-directory>`. Run
`tests/Test-PersistentWarmCache.ps1 -Candidate <source-root> -Output <fresh-results>`
for the private warm-cache fixtures. The native package builder already accepted
16 cache behavior groups, 38 production-script fixture runs and 24 GUI checks.

An assembled full package must run `update_launcher_manifest.py <package-root>`
before Setup; the new helper and support scripts are required integrity inventory.
This source archive alone lacks the binary runtime dependencies needed by Setup.

## Contents and provenance

`gui/` and `package/` contain editable support source. `tests/` contains inert cache
fixtures. `patches/` contains the text change from the preserved .4 source.
`qa-summary.json` records this revision's accepted scope. `history/` explicitly
preserves the prior revision's notes. `source-manifest.json` and `SHA256SUMS.txt`
inventory these files. No game assets, user settings, shader cache, compiled launcher,
runtime DLL or decoder data are included.

The unchanged `Runtime-build-recipe/` archive is a recipe and patch collection with
a pinned upstream revision, not a materialized Rust checkout or a new renderer build.
Its original lineage and attribution remain in `runtime-lineage.json`. `LICENSE`
contains the retained GPL version 3 text; vendor payloads keep their own notices in
the complete Windows ZIP. No achieved FPS, VRAM target or measured launch-time gain
is established by these launcher checks. This source companion matches [EXO Launcher 1.0.2](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.2), internal build **2026.12.04.5**.
