# EXO Launcher 1.0.4 / build 2026.12.05.1

This release contains a matched renderer/coordinator update based on the exact working 1.0.3 source. Qualification status and observed limits are recorded separately in `qa-summary.json` and the package's `release.json`.

## Rendering and streamed textures

Guarded pixel quad reads now recognize helper lanes, preserving valid derivatives at primitive edges. Ordinary inactive neighbours retain their existing fallback. Both DPP and swizzle paths have targeted hardware fixtures, and the shader-cache identity includes `VICTORY_QUAD_HELPERS`.

DirectStorage completion now reports the exact produced bytes through mapped aliases so a sampled view can be refreshed after another view receives the data. Successful short fills report their actual output; an in-place error conservatively invalidates potentially modified bytes, while failed scratch fills do not publish untouched destinations. EXO's existing memory backend, upload queue and stable/warm differences are retained.

The standard launch profile now enables the renderer's corrected wave32 water-lighting path by default. An explicit inherited `VICTORY_WATER_LIGHT=0` or `1` remains respected. This setting is read when the renderer starts; changing the F1 switch during a session does not provide a valid before/after comparison.

These changes address concrete renderer defects. The targeted GPU checks pass, and an actual Series S run reached rendered story and boat scenes and exited normally. Streaming continues during play; no universal elimination of pop-in or frame-time improvement is asserted. See the supplied runtime record for the inspected camera views, settings changes and remaining comparison limits.

## Launcher and compatibility

The GUI now offers a saved **Xbox Series S / Xbox Series X** selection for Play and Warm shaders. Series S is the default. An explicit choice aligns conflicting console/output/native-resolution fields with that profile. Changes to the persistent graphics file retain a recoverable backup; other saved graphics choices and controls are preserved. Both choices remain available, and the selector is locked only while an owned operation runs. Direct script callers without a launcher selection retain native/F1 console precedence.

Normal Play and Warm now honor player frame-generation settings, engine choice, multiplier, frame-rate cap and other F1 options. They use a persistent graphics file, so F1 saves survive closing and restarting the game. The diagnostic temporary 60-FPS/no-frame-generation path is no longer used by the normal launcher buttons. The separate controls file remains persistent.

The launcher no longer injects a fixed title frame rate that overrides the F1 cap. Fresh installs receive editable F1-level defaults of 60 FPS and frame generation off. Only the exact untouched legacy factory file is eligible for backup-and-migrate cleanup; customized raw overrides are not stripped. Save and restart for options that the existing renderer marks as restart-required. Available frame-generation engines and multipliers depend on its supported hardware/backend path; active frame generation is not part of the visual qualification run.

The GUI version advances to 1.0.4's internal build. Crash-report support, persistent cache handling and personal settings remain intact. Cold shader preparation now includes the selected console and helper-lane override in its identity; warm receipts already bind both executable hashes, profile contents and all renderer overrides. Existing cache data is retained and incompatible completion receipts are not reused for the new pair.

## Glass appearance, familiar layout

The launcher has a new Liquid Glass-inspired dark navy and teal appearance: softly lit panels, fine translucent-looking rims, rounded buttons and a mint primary Play action. Hover, pressed, disabled and keyboard-focus states remain distinct. All existing control positions, dimensions, order and tab order are preserved, including the console selector.

The appearance is painted locally, with a cached backdrop and no added animation or background rendering loop. It does not depend on desktop blur. Native-derived buttons, checkboxes and the console dropdown retain their input behavior, and high-contrast mode uses system colors and native painting. Supported Windows versions receive matching DWM frame colors and corners; other versions retain their native window frame.

## Updating an existing installation

The updater accepts the exact 1.0.3 / 2026.12.04.6 base or an already-applied copy of this same update. It replaces the renderer and matching coordinator together with reviewed support/metadata changes, verifies staged payloads and original backups, and restores reported replacement failures. It preserves the entry executable, other runtime dependencies, settings, controls, selected game folder, saves and cache. The fresh-install settings seed is excluded from the updater payload and prerequisites. Interrupted-power recovery is not presented as an atomic whole-folder transaction.

## Source and attribution

Both corresponding native source variants, exact inventories, release deltas, retained build recipe and supplied QA receipts are included. Test/reference `HostShader.code_table` initializers are repaired to enable the affected regression builds. The helper and alias changes adapt Darner commits `7a6fb1df4287270807586ab5d1eaebcba7c265dd` and `083918931eba6337bc6df3d6517df0ce32a9a97d` under GPL-3.0-or-later. Previous 1.0.3 provenance remains historical and recoverable.
