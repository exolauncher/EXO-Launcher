# EXO 1.0.4 packaging handoff

Target public release: **1.0.4**. Internal build: **2026.12.05.1**. Exact update base: **1.0.3 / 2026.12.04.6**. Component packaging revision: **7**.

## Prepared in the cloud

The candidate `source` directory is copied from the published .6 source archive. Current QA and native identities are deliberately unbound; prior .6 documentation and results are retained under `history/v2026.12.04.6`. The .6 native source ZIP and older build recipe are retained byte-for-byte. No installed launcher, PC build or GitHub release is changed by this preparation.

The retained finalizer, delta builder and transactional installer are advanced to the new version/base. Their old identities are the exact .6 renderer and coordinator. All three contain null target identities, so they refuse to finalize/build/install before reviewed native products are supplied. The installer preserves its staging, verified backup, rollback, active-process and personal-file protections. A new text-only attribution update is allowed so the adapted Darner commits can ship with their notices.

Launcher changes include the GUI version and accessible, persisted Series S/X selector. Normal Play/Warm use the selected persistent graphics file and honor frame generation, engine/multiplier, FPS and other F1 settings. Explicit console choices normalize only conflicting console/output/native-mode fields, with a recoverable backup and atomic write. Direct callers without the selector keep native/F1 precedence. The legacy-named helper retains an explicit diagnostic path; normal entrypoints do not request it. The exact old factory seed can be migrated with a backup; customized settings and the separate controls file remain intact. A changed fresh-install seed is deliberately excluded from update payload and prerequisites.

`CONSOLE` and `QUAD_HELPERS` are added to `Prepare-ColdShaders.ps1`'s translation-switch list. The persistent warm identity already includes both executable hashes, profile contents and all `VICTORY_` overrides. No cache or save deletion is introduced. The new build naturally prepares its distinct translation identity and leaves existing cached data present.

## Inputs still required from the integrator

1. The clean, verified .6 Windows package containing `PACKAGE-MANIFEST.json`.
2. The final changed native pair, its accepted stable/warm build receipts from `run-windows-candidate.py`, and the exact `stable-source-inventory.json` / `warm-source-inventory.json` used by those builds.
3. The final source tree matching those inventories, plus a sanitized native QA receipt with `source_release_version: "2026.12.05.1"` or equivalent `version`.
4. Rebuilt GUI bytes from `gui/build.cmd`, with a reviewed JSON identity containing exactly `bytes` and `sha256`. The entry executable remains the accepted .6 bytes.
5. A sanitized current `qa-summary.json` with `version`, Boolean `rendering_or_gameplay_qualification`, and an accurate `qualification_status`. Packaging never upgrades a false/pending value to true.

The three `*-TEMPLATE.json` files document the input shapes and deliberately contain no invented identities. The native QA input must identify `native_pair_products` and both `source_tree_sha256` values; use the same tree hash as `Rebuild-Native.py` (sorted UTF-8 path, NUL, raw SHA-256 bytes). A runtime summary marked qualified must identify the same native pair. Keep host-specific absolute paths out of public QA inputs.

Final native build receipts must record `source_tree_sha256`, `source_inventory_sha256`, `source_reverified_after_execution: true`, matching `_after` fields, and the reviewed `runner_sha256`. The assembler checks these against the exact supplied inventory bytes and current source tree. It preserves raw Windows build inventories separately from canonically sorted public inventories, so both build correspondence and the retained rebuild adapter remain valid.

Before invoking the assembler, update `QA-NOTES.md` and `RELEASE-NOTES.md` with the actual observations and limits. Retain detailed private logs/captures outside distributable trees. The native receipt should distinguish actual GPU readbacks, negative controls, source/build checks and known failing gates.

## Assembly command

Run from a fresh copy of this staged candidate. Paths can be Windows or cloud paths; the assembler performs no native execution.

```text
python source/release-tools/prepare_release.py \
  --base-package <clean-.6-package> \
  --native-source <final-native-candidate> \
  --evidence <actual-build-evidence> \
  --stable-receipt <actual-stable-build.json> \
  --warm-receipt <actual-warm-build.json> \
  --products <native-products-root> \
  --gui <rebuilt-EXO-Launcher.exe> \
  --gui-identity <reviewed-gui-identity.json> \
  --native-qa <sanitized-native-qa.json> \
  --runtime-qa <sanitized-runtime-qa.json> \
  --output <private-release-artifacts>
```

The assembler verifies products against accepted build receipts, verifies complete source inventories, confirms the coordinator's renderer pin, and checks the GUI identity. It generates current corresponding native source with exact inventories, per-variant patches, rebuild tooling and provenance; binds identical pair literals in the finalizer, builder and installer; copies only inventoried base files; overlays the reviewed support changes and products; refreshes component and full inventories; then builds the full Windows, updater and editable-source ZIPs. `release-assets.json` records output hashes and supplied qualification status. No publication occurs.

If packaging fails after staging begins, preserve the partially assembled candidate for diagnosis and use a fresh copy for another attempt. Do not hash arbitrary replacement runtime files into acceptance; the finalizer still rejects changes outside the reviewed pair and GUI.

`release-tools/test_prepare_release.py --native-source <candidate>` exercises archive construction with disposable synthetic product metadata and Windows-style inventory ordering. It verifies every archive member and materializes both variants through the actual retained rebuild adapter. It performs no native execution and does not qualify real products.

## Final Windows and release gates

Build `gui/build.cmd` in an owned copy outside the editable source tree, then run the resulting `EXO Launcher.exe --check <fresh-GUI-results-directory>`. It includes both console choices on Play/Warm, preference persistence and invalid-value fallback, busy-state locking, unchanged movie/cache settings and an offscreen layout render. Review that render on the actual Windows DPI in addition to the bounds assertions.

Run `tests/Test-ConsoleProfile.ps1 -ReleaseDirectory <candidate-package> -ResultDirectory <fresh-console-results-directory>`. It executes the actual packaged helper against inert owned child files, covering console precedence, persistent graphics saves/reopening, unchanged other controls/settings, stock-default migration and explicit diagnostic isolation. Cache checks distinguish S/X while keeping the same identity for unchanged profile content. Its independent native-precedence model is metadata validation; it does not execute generated GPU frames or qualify a game. Record the actual current case count and exact source identity from its result.

Run `tests/Test-DefaultProfile.ps1` for the 16 production CMD cases covering water defaults/overrides, FPS preferences and FSR/DLSS/auto/off frame-generation forwarding. Keep visual runtime test overrides confined to private test profiles. The existing persistent-cache and final updater fixtures remain required for their respective changed boundaries.

Run the retained `Test-EXO-Update.ps1` against an owned clean .6 fixture and the newly generated update. It covers successful pair replacement, idempotence, modified support/native refusal, corrupt payload, late sharing-violation rollback, redirected ancestors, and active wrappers. It hashes personal settings/control/game-folder/save/cache sentinels before and after. The old nine-case results are historical, not a substitute for this run.

Confirm the rebuilt coordinator accepts the new renderer and rejects the frozen .6 renderer. Verify cold/warm receipt behavior with the changed binary identities and `QUAD_HELPERS` override, retaining user data. Review actual water/scene captures and matched queue evidence before marking runtime qualification. Re-run the finalizer with `--verify-only` after any content change and rebuild affected ZIPs; published checksums must describe the exact uploaded bytes.

Keep the published 1.0.3 tag/assets and installed rollback backup intact. Publish 1.0.4 only after the integrator's qualification decision, with limits described accurately. This handoff performs no tag, push, upload or publication.
