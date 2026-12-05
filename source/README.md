# EXO Launcher source 2026.12.05.1

Complete editable launcher and support source for public release 1.0.4. The current native pair and its exact source are bound during release assembly; this staged copy deliberately refuses packaging or update installation while product identities remain unset.

Build the GUI using `gui/build.cmd` (assembly/file 2026.12.5.1, informational 2026.12.05.1). Preserve the accepted `EXO.exe` entry executable. Build the native renderer first, then its coordinator with the renderer's SHA-256 as `EXO_STABLE_WORKER_SHA256`. The corresponding native archive contains both exact source variants, per-variant patches, inventories, rebuild instructions and supplied QA records.

`release-tools/PACKAGING-PLAN.md` gives the complete assembly handoff. `release-tools/prepare_release.py` verifies the clean 1.0.3 package, actual build receipts/source inventories, reviewed GUI identity, and supplied QA summaries before assembling the full Windows, updater and editable-source artifacts. It performs no installation, native execution or publication.

Read `RELEASE-NOTES.md`, `QA-NOTES.md` and `qa-summary.json` for the scope and qualification limits of this release. Historical 1.0.3 results remain explicitly under `history/v2026.12.04.6`; they are not new test results. Read `README-CRASH-REPORTS.md` for retained crash evidence and `README-PERSISTENT-CACHE.md` for compatible preparation reuse.

The launcher offers **Xbox Series S** and **Xbox Series X** profiles for both Play and Warm shaders, defaults to Series S, and remembers the selection separately from the game's graphics file. Normal launches use a persistent graphics file: the explicit `EXO_PROFILE_FILE` or `VICTORY_MENU_FILE`, otherwise `EXO-Launcher/exo-settings.txt`. F1 saves remain available on the next launch and after restart. Frame generation, its engine/multiplier, frame-rate cap and other saved graphics choices are honored; normal entrypoints do not impose the diagnostic 60-FPS/no-frame-generation setup.

An explicit console selection aligns only conflicting console/output/native-resolution fields, keeping a recoverable backup when the persistent file changes. Compatible settings, other raw overrides and controls remain intact. Series X-only native 1440p/1080p switches are disabled for Series S. Direct script callers without `EXO_CONSOLE_PROFILE` retain native/F1 console precedence. The selected console and profile contents participate in preparation identity.

Fresh installations start with editable F1 preferences of 60 FPS and frame generation off. These are initial choices, not restrictions. The exact untouched legacy factory settings can be migrated with a backup; customized profiles are preserved. Options marked as requiring a restart should be saved and restarted from F1. Frame-generation availability follows the existing renderer's hardware/backend support.

The .6-to-new updater verifies the old and new renderer/coordinator pair together, stages payloads and backups before replacement, and rolls back reported failures. User settings, controls, selected game folder, cache and saves remain outside its replacement allowlist. A new translation identity causes necessary preparation without deleting existing cached data.

All existing licenses and notices remain included. The Darner helper-lane and exact streaming-alias adaptations are identified in `UPSTREAM-NOTES.md` and the native source provenance. This native Windows package does not bundle Linux Wine/vkd3d substitutions. Game files, private logs, captures, saves, selected paths and compiled products do not belong in this editable source tree.
