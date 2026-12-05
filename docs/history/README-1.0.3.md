# EXO Launcher

**[Download EXO Launcher 1.0.3 for Windows x64](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.3/EXO-Launcher-Windows-x64-v2026.12.04.6.zip)**

EXO Launcher includes the EXO entry point, renderer, matching shader-preparation coordinator and bundled runtime components. Select your existing complete game installation during Setup; game files remain separate from the launcher.

Current release: **1.0.3** · Internal build: **2026.12.04.6** · [Release notes](docs/releases/1.0.3.md) · [All downloads](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.3)

## Choose a download

| Download | Use |
|---|---|
| [Complete Windows x64 package](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.3/EXO-Launcher-Windows-x64-v2026.12.04.6.zip) | New installation or a complete clean launcher folder |
| [Update from 1.0.2 / build 2026.12.04.5](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.3/EXO-Launcher-Update-v2026.12.04.5-to-v2026.12.04.6.zip) | Verified update for the exact .5 base; preserves personal configuration and cache |
| [Complete editable source](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.3/EXO-Launcher-Source-v2026.12.04.6.zip) | Launcher, updater, tests, corresponding native sources, rebuild recipe and provenance |
| [SHA-256 checksums](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.3/SHA256SUMS.txt) | Hashes for all three downloadable archives |

## Install or update

For a new installation, extract the complete Windows ZIP into a writable folder, keep all bundled folders together, and open **EXO.exe** inside `EXOLauncher`. Select your complete game installation, choose **Play**, and allow preparation to finish. Requires 64-bit Windows and a compatible installed graphics driver.

For an existing **1.0.2 / .5** launcher, extract the update into a separate folder, close EXO and its preparation/game windows, then open **Apply-EXO-Update.cmd** and select the launcher folder containing EXO.exe. The updater checks the exact base and payload identities, stages verified files and backs up replaced files before changes. Reported failures trigger rollback. A modified or unsupported base is refused; use the complete package in that case. Individual file replacements do not provide power-loss atomicity.

The updater preserves graphics settings, controls, game-folder selection, saves and prepared cache. It updates the reviewed launcher/support files and the matching renderer/coordinator pair; the entry executable and other runtime dependencies retain their accepted bytes.

## Changes in 1.0.3

- **Persistent crash reports:** Play retains session logs, displays signed and hexadecimal exit codes, and offers **Open crash report** after failure. Reports are not uploaded automatically. [Report contents and limits](docs/crash-reports.md)
- **Fresh-install output default:** the Series S / 1080p path is used when no output choice is saved. Existing F1 choices and explicit launch overrides retain their priority.
- **Presentation bookkeeping:** the existing Streamline present path is enabled by default while explicit 0/1 overrides remain supported. Frame generation remains disabled by the launch profile.
- **Focused upload allocation change:** new requests above 128 MiB round to 32 MiB increments with overflow checks. Smaller-request behavior and spare-buffer retention remain unchanged.

## Keep warm cache

**Keep warm cache** reuses verified preparation work on later launches and remembers your choice for your Windows account. The first successful warm establishes the reuse record. Installed shaders, compatibility and retained files are still checked; changed recipes, inputs or missing data return to normal preparation. The new native pair can require a new preparation pass while retaining existing cache content.

The cache has no time-based expiry, and the renderer/driver retain their own compatibility checks. It does not promise complete preparation for every future scene or an FPS improvement. [Cache behavior and limits](docs/keep-warm-cache.md)

## Observed validation and limits

The exact paired build completed the real GUI Play and Enter route through rendered story scenes and the boat mission. With F1 closed, a guarded 2.016-second W input visibly produced forward acceleration and a wake. An operator-requested close completed with actual native exit **0 / 0x00000000**, with no forced process termination.

The full harness lasted **14 minutes 26.52 seconds**, including preparation and menu time. It reused 3,700 pipelines and built 2, with zero failed, declined or quarantined pipelines; 317 missing recipes were reported separately. This is a bounded startup and brief-control check, not long-term stability or measured gameplay performance. System commit headroom became tight during the run. The original reported access violation was not reproduced, and its cause remains unproven.

The final updater passed all **nine owned-fixture cases**, including exact pair installation, idempotence, modified-base refusal and rollback. Diagnostic/profile/GUI fixtures, native builds, source correspondence, known baseline workspace/Clippy/policy failures and actual runtime observations are documented separately in [QA notes](source/QA-NOTES.md) and the [release record](releases/1.0.3.json). A 60 rendered-FPS target is not an achieved FPS guarantee.

## Source, community and licenses

The editable source is in [source/](source/README.md). It includes the corresponding stable and warm Rust source variants, reviewed patch, retained build recipe, inventories and exact renderer/coordinator binding. Older releases remain available in [release history](https://github.com/exolauncher/EXO-Launcher/releases).

Join the [EXO community on Fluxer](https://fluxer.gg/Yv8QJflD). [LICENSE](LICENSE) contains the retained GPL version 3 text. Component notices and [runtime lineage](source/runtime-lineage.json) remain with the complete package/source. Game files are not included in these downloads.
