# EXO Launcher 1.0.3 / build 2026.12.04.6

## Startup and presentation

Fresh installations without a saved output choice now use the Series S / 1080p launch path. Saved F1 output settings keep their native priority. Explicit console selections and the inherited 1440p/render-1080p flags remain supported. The shipped personal settings file is unchanged.

The launch profile enables the renderer's existing Streamline present-bookkeeping path when `VICTORY_STREAMLINE_PRESENT` is undefined. Explicit caller values of 0 or 1 are preserved. This activates the existing integration for DLSS without changing frame-generation policy or replacing vendor DLLs.

## Focused native change

Large new upload-buffer requests above 128 MiB round to 32 MiB increments using checked arithmetic. Requests at or below 128 MiB retain the existing minimum and power-of-two behavior. Spare-buffer lookup, retention limits, copy completion and release behavior are unchanged. The renderer and its preparation coordinator are rebuilt and distributed as a matching, hash-bound pair.

The smaller capacity for some large requests follows directly from this rounding rule. It is not a measured game-memory saving or a universal explanation for the reported access violation. For source, provenance and the retained upstream research, see the matching editable source archive and `UPSTREAM-NOTES.md` in that archive.

## Crash reports

Play preserves per-session console, renderer, diagnostic and preparation logs. The launcher shows both signed and hexadecimal exit codes and provides **Open crash report** after failure. A reported `-1073741819` is `0xC0000005`, an access violation; that code alone does not identify the cause. Matching stage metadata distinguishes preparation failures from runtime failures.

Bounded console capture retains the final output across rotation. Reports include the selected graphics profile, scoped selected/inherited launch settings, and memory readings at launch boundaries. Diagnostic storage failure does not block Play. In-game restarts receive fresh diagnostic sessions while explicit caller log overrides remain supported. Reports are not uploaded automatically.

## Source and update delivery

The complete editable source includes the launcher, scripts, updater and fixtures; the exact stable and warm Rust source variants; the reviewed patch; retained original recipe; source inventories; and pair/provenance records. The native source receipt explicitly records the existing workspace, Clippy and native source-policy gate failures rather than treating successful focused tests or builds as a complete suite pass.

The .5-to-.6 updater verifies exact base and payload identities, stages the payload and backs up replaced files before changes. Reported failures trigger rollback. It replaces the reviewed launcher/support files and the matching native pair. Personal graphics settings, controls, game-folder selection, saves and prepared cache are preserved, as are the entry executable and other runtime dependencies. Individual replacements and rollback do not claim power-loss atomicity.

## Qualification result

The exact new renderer/coordinator pair and production defaults completed the intended-path check through actual GUI Play, the title/account-picker Enter prompt, rendered story scenes and the boat mission HUD. With the F1 overlay closed, a guarded 2.016-second W input visibly produced forward acceleration and a wake. The operator then requested a normal close; the actual Play session recorded native exit 0 / `0x00000000`, with no forced process termination.

The harness lasted 866.52 seconds (14 minutes 26.52 seconds), including preparation, menus and scene time. This is a bounded route check, not a measurement of sustained controllable gameplay or achieved FPS. Preparation reused 3,700 recorded pipelines and built 2, with zero failed, declined or quarantined pipelines; 317 missing recipes were reported separately. Shared cache contents were preserved. The original access violation was not reproduced and its cause remains unproven.

The earlier runtime-11 attempt was deliberately interrupted during preparation before Enter/gameplay; it is not a crash or a completed runtime qualification. Earlier 05b/06 trials with the previous renderer remain labeled as historical in `QA-NOTES.md`.

The final updater fixture covers nine owned cases; its execution result and exact installer/manifest identities are recorded separately in the release asset receipt. No achieved gameplay FPS, universal memory requirement, long-term stability or universal access-violation fix is claimed.
