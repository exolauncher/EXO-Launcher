# EXO Launcher source 2026.12.04.6

This is the complete editable launcher/support source for build 2026.12.04.6, public release 1.0.3. It includes the C# GUI and entry-point source, setup/launch scripts, updater and fixtures, package finalization tools, and corresponding stable/warm native sources with exact build provenance. Compiled products and game files belong in the separate Windows package.

Read `RELEASE-NOTES.md` for behavior changes, `QA-NOTES.md` for completed checks and their limits, `README-CRASH-REPORTS.md` for saved diagnostics, and `UPSTREAM-NOTES.md` for the native Windows compatibility research. The exact paired build completed the bounded startup, story, brief boat-control and normal-close route described in `QA-NOTES.md`.

## Launcher build

Use the Windows .NET Framework C# compiler and commands in `gui/build.cmd` and `gui/build-entry.cmd`. This version preserves the accepted entry executable; the GUI is rebuilt at assembly/file version 2026.12.4.6. Keep compiled outputs outside the editable source archive.

Assemble a clean Windows package from its recorded inventory, apply the scripts under `package/`, add the rebuilt `EXO Launcher.exe`, and run `update_launcher_manifest.py` against that package to bind the required support files.

## Native build and correspondence

Extract `Runtime-build-recipe/EXO-Native-Source-v2026.12.04.6.zip` separately. It contains both exact public source variants, their inventories, `Rebuild-Native.py`, the retained build recipe, reviewed patch, source-to-product provenance and QA receipts. Each public variant contains 448 files; three non-build documentation visuals from the 451-file private build inputs are omitted and identified explicitly. The permitted BCPack lookup table remains included as a build input.

Follow the native archive's README and rebuild adapter. It verifies its source inventories and uses the retained recipe's Windows x64 MSVC/Rust 1.98.1 environment and flags. The stable renderer builds first. The warm coordinator then builds with the resulting renderer SHA-256 as its compile-time worker identity. Distribute that matching pair together; the old coordinator will reject a different renderer. New local builds require their own reviewed product identities rather than silently adopting the release's literal hashes.

The older `FuzeEXO-Source-v2026.12.03.5-performance.zip` recipe is retained separately as historical provenance. It is not the corresponding-source archive for the changed .6 pair. `runtime-lineage.json` distinguishes both records.

## Package and source finalization

With the package at `<candidate>/EXOLauncher` and this source at `<candidate>/source`, run:

```text
python source/finalize_candidate.py <candidate>
python source/finalize_candidate.py <candidate> --verify-only
```

The finalizer checks the package allowlist, exact reviewed pair, preserved entry/other runtime identities, matching component records, source/package byte agreement, and schema-2 source lineage. It requires the reviewed native source archive's literal size/hash and retains the old recipe identity. It writes full inventories and SHA-256 lists; it does not install, launch, publish or decide gameplay qualification.

Keep private QA evidence, logs, selected game-folder pointers, cache, saves and compiled outputs outside the distributable source/package directories. The four files under `update-tools/` are the exact corresponding installer, command entry, builder and fixture source; the execution copy must match these bytes before building an update.

## Focused verification

- `tests/Test-PlayDiagnostics.ps1` runs the production CMD/profile/diagnostic path with a compiled synthetic child. It covers exit preservation, storage/fallback routing, retained console tails, arguments, inherited restarts and save/cache sentinels.
- `tests/Test-DefaultProfile.ps1` records the production CMD's effective arguments/settings for seven default/override cases. Native F1 precedence is reviewed separately in source.
- The GUI's `--check <result-directory>` exercises selection/readiness plus crash-report messaging/layout. The matching `Setup-EXO.ps1` must be beside the check executable or under its `Tools` directory.
- `update-tools/Test-EXO-Update.ps1` uses owned .5 fixture copies and inert payloads; it does not run the real renderer or game. Its nine-case result and exact installer/manifest identities are recorded in the release asset receipt.
- `tests/Test-PersistentWarmCache.ps1` retains the earlier cache fixtures; their historical results are not presented as a new rerun.

Existing licenses and third-party attribution remain included. Focused tests, native builds, source inventories, updater fixtures and actual runtime qualification are distinct checks; `QA-NOTES.md` reports each honestly.
