# EXO Launcher

**[Download EXO Launcher 1.0.4 for Windows x64](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.4/EXO-Launcher-Windows-x64-v2026.12.05.1.zip)**

EXO Launcher includes the entry point, renderer, matching shader-preparation coordinator and bundled runtime components. Select your existing complete game installation during Setup; game files remain separate from the launcher.

Current release: **1.0.4** · Internal build: **2026.12.05.1** · [Release notes](docs/releases/1.0.4.md) · [All downloads](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.4)

## Choose a download

| Download | Use |
|---|---|
| [Complete Windows x64 package](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.4/EXO-Launcher-Windows-x64-v2026.12.05.1.zip) | New installation or a complete clean launcher folder |
| [Update from 1.0.3 / build 2026.12.04.6](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.4/EXO-Launcher-Update-v2026.12.04.6-to-v2026.12.05.1.zip) | Verified update for the exact .6 base; preserves personal configuration and cache |
| [Complete editable source](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.4/EXO-Launcher-Source-v2026.12.05.1.zip) | Launcher, updater, tests, corresponding native sources, rebuild recipe and provenance |
| [SHA-256 checksums](https://github.com/exolauncher/EXO-Launcher/releases/download/1.0.4/SHA256SUMS.txt) | Hashes for all three downloadable archives |

## Install or update

For a new installation, extract the complete Windows ZIP into a writable folder, keep the bundled folders together, and open **EXO.exe** inside `EXOLauncher`. Select your complete game installation, choose a console profile, then choose **Play** and allow preparation to finish. Requires 64-bit Windows and a compatible installed graphics driver. [Installation instructions](docs/install.md)

For an existing **1.0.3 / .6** launcher, extract the update into a separate folder, close EXO and its preparation/game windows, then open **Apply-EXO-Update.cmd** and select the launcher folder containing EXO.exe. The updater verifies the exact base and payload identities, stages files and backs up replaced files before changes. Reported failures trigger rollback. A modified or unsupported base is refused; use the complete package in that case. Individual file replacements do not provide power-loss atomicity.

The updater preserves graphics settings, controls, game-folder selection, saves and cache. It updates the reviewed launcher/support files and matching renderer/coordinator pair; the entry executable and other runtime dependencies retain their accepted bytes. The complete package has a new editable initial settings seed; the updater deliberately excludes that file from its payload and prerequisites, preserving an existing `EXO-Launcher/exo-settings.txt` byte-for-byte. Keep the earlier working release and update backup available for recovery.

## Xbox console profiles

Choose **Xbox Series S** or **Xbox Series X** in the launcher. Series S is the default, and the selection is remembered for both Play and Warm shaders. When the selected console conflicts with saved output/native-resolution options, the launcher adjusts only those options in the persistent profile and first saves an exact backup. The selector is unavailable only while an owned operation runs.

Series S disables the renderer's Series X-only native 1440p/1080p switches. Compatible saved output settings and other graphics preferences remain intact. Switching profiles can require new preparation because console selection is part of cache compatibility. These choices select the game's console path; they do not establish an achieved resolution, memory cap or frame-rate guarantee for every scene.

## Graphics settings and frame generation

Use the in-game **F1** settings to select the frame-rate target, frame-generation mode and other graphics preferences, then choose **Apply** to save. Settings marked for restart take effect after restarting. Normal Play and Warm use the same persistent settings file, so saved choices are read on the next launch. The initial 60 FPS/frame-generation-off values are starting preferences; normal player launches do not impose the diagnostic 60 FPS/no-frame-generation mode. Availability and behavior of individual graphics features still depend on the renderer and hardware.

On the first normal launch, the exact old shipped defaults can be migrated to the new editable seed with a recoverable backup. Edited/custom profiles are not treated as those stock defaults. Explicit console changes may still normalize incompatible output options as described above.

## Changes in 1.0.4

- A dark glass appearance adds softly lit controls and rounded surfaces while preserving the launcher's layout, labels and keyboard navigation.
- Guarded pixel quad reads now include valid helper lanes at primitive edges while keeping ordinary inactive-neighbour protection.
- Streamed writes invalidate the exact produced bytes through mapped aliases, allowing sampled texture views to refresh after another view receives data.
- The launch profile enables the renderer's water-lighting passes by default; explicit off/on overrides remain supported.
- The launcher adds the saved Series S/X selector and retains crash reports, movie preferences and verified warm-cache reuse.

These changes address specific renderer and launch-profile defects. Their observed visual and scene-loading effects are reported below with the remaining limits.

## Keep warm cache

**Keep warm cache** reuses verified preparation on later launches and remembers your choice for your Windows account. Installed shaders, compatibility and retained files are still checked; changed recipes, inputs or missing data return to normal preparation. The new renderer pair or a different console profile can require a new pass while existing cache content remains present.

The cache has no time-based expiry, and the renderer/driver retain their own compatibility checks. Moving the launcher to another folder can require preparation again because driver warm results also depend on the renderer's installed path. Keep the installation in one folder to allow compatible verified results to be reused. The cache does not promise complete preparation for every future scene or an FPS improvement. [Cache behavior and limits](docs/keep-warm-cache.md)

## Observed validation and limits

**Qualified for the observed Series S title, story, boat-water and normal-exit routes; final glass GUI and persistent-player-settings fixtures pass. Universal streaming removal, Series X gameplay and long-term stability remain unverified.**

- The final glass GUI passed all 28 Windows checks and independent render inspection. All 30 existing explicit control geometry/tab declarations are preserved.
- Console dispatch and precedence passed 26 cases plus 24 persistence groups. Saves survive normal/nonzero exits and reopening in the fixture. Persistent-cache handling passed 16 groups with 38 production-script calls. Sixteen default cases cover water, FPS and FSR/DLSS/auto/off preference forwarding; these are configuration checks, not generated GPU frames.
- Twenty positive targeted shader/GPU/HLE/water cases and three coordinator binding tests passed. Disabling the helper fix reproduced the expected derivative failure; the new coordinator accepts only its matching renderer.
- An actual saved Series S GUI Play completed 3,757 driver warm builds with zero failed/unavailable pipelines, passed the title screen and rendered story and user-controlled boat gameplay. The actual native runtime exited normally with code 0 and no forced termination.
- During the 254.482-second recorded world interval with explicit 60-FPS/no-frame-generation test settings there were no F1 changes. Independently reviewed boat captures, including a sun-facing bridge view, retained water shading, reflections and wake without the original broad featureless black foreground.
- The clean run logged two one-draw pipeline omissions around 110.31-110.77 seconds and ongoing texture work. Its last queue sample had zero due items and 22 partial entries; this is a bounded observation, not an all-world-loaded claim.

The recorded native scene runs used a 60 FPS/no-frame-generation test configuration before the persistent-settings support revision. They test the unchanged native renderer/coordinator pair within that scope. The later settings fixtures verify forwarding and persistence; they do not establish GPU-generated frames for player-selected modes.

- The observed water views differ in camera position and distance from the original report; this was not a controlled lighting-off/on comparison. Stills cannot exclude every transient artifact.
- Streaming continues during play. The clean run recorded two one-draw pipeline omissions around 110.31-110.77 seconds; its final zero-due snapshot still had 22 partial entries. Universal removal of first-minute or later pop-in is not established.
- Available memory became tight. Existing pressure safeguards are retained; no frame-rate improvement, 60-FPS guarantee or arbitrary RAM/cache budget increase is claimed.
- Actual gameplay qualification is bounded to Series S on the tested Windows machine. Series X dispatch and profile precedence passed fixtures; actual Series X gameplay and long-term stability remain unverified.
- Actual game/GUI dispatch was observed before the glass and persistent-profile support revisions, using explicit private 60-FPS/no-frame-generation test settings. The exact native pair is unchanged. The final GUI passed 28 Windows fixtures and actual render inspection; final support passed separate dispatch/persistence/default fixtures. Not every DPI or accessibility configuration was visually exercised.
- The original reported access violation is not established as universally fixed. Both tested new-pair scene routes ended normally.
- The unchanged source-policy gate retains an inherited hook-offset metadata finding at frame_users.rs:2022. Full workspace tests and Clippy were not rerun; targeted checks and exact-source builds are recorded separately.
- A new native shader identity or installation path can legitimately require preparation again. Missing warm recipes and future scene content can still require runtime work.
- Frame-generation choices and saved settings are qualified at the launch/configuration boundary. Actual generated GPU frames were intentionally not exercised during visual testing; availability still depends on the native hardware/backend path.

The release record binds the exact GUI, native pair, source inventories, final updater and downloaded assets. GUI, console-profile, cache and updater fixtures exercise their stated boundaries; configuration forwarding and persistence checks do not establish successful GPU frame generation or gameplay performance. Read the [QA notes](source/QA-NOTES.md), [release record](releases/1.0.4.json) and [crash-report guide](docs/crash-reports.md). A selected frame-rate target is not an achieved FPS guarantee.

## Source, community and licenses

The editable source is in [source/](source/README.md). It includes corresponding stable and warm native sources, reviewed patches, retained build recipes, inventories and exact renderer/coordinator binding. Prior releases remain in [release history](https://github.com/exolauncher/EXO-Launcher/releases); the prior [1.0.3 overview](https://github.com/exolauncher/EXO-Launcher/blob/1.0.3/README.md) is retained separately.

Join the [EXO community on Fluxer](https://fluxer.gg/Yv8QJflD). [LICENSE](LICENSE) contains the retained GPL version 3 text. Component notices, [upstream notes](source/UPSTREAM-NOTES.md) and [runtime lineage](source/runtime-lineage.json) remain with the complete package/source. Game files are not included.
