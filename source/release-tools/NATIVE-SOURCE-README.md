# EXO corresponding native source v2026.12.05.1

This archive contains the exact stable and warm source variants inventoried for the paired products in `provenance/source-to-products.json`. The outer launcher source contains the GUI, support scripts, updater and separate runtime qualification summary. Read `qa-receipt.json` for actual native checks and their limits.

## Windows x64 build

Use Rust 1.98.1 for `x86_64-pc-windows-msvc`, Python 3.10 or later, Git, Visual Studio x64 C++ Build Tools and the Windows SDK. The included lockfiles and retained build recipe identify the dependencies and build environment. The previous release's observed toolchain remains in `history/v2026.12.04.6/provenance/build-toolchain.json`; current build commands and product identities are in the current provenance record. Cross-installation byte-for-byte executable reproducibility is not asserted.

```powershell
python .\Rebuild-Native.py --work D:\Builds\EXO-v2026.12.05.1 --jobs 2 --test
```

Choose an empty work directory outside this source archive. The adapter verifies each source inventory and builds the renderer first, then compiles the coordinator with `EXO_STABLE_WORKER_SHA256` equal to that renderer's actual hash. Keep the products together. `--test` retains the focused send-allocation and coordinator-binding checks; shader and streaming regression commands are recorded separately in the current QA receipt. `--offline --cargo-home <populated-cache>` and `--cargo-config <file>` support existing dependency caches.

Rebuilt products require their own reviewed component identities. Neither this adapter nor a successful compile establishes runtime or visual qualification. Do not copy one member of the pair into an unrelated installation.

## Changes from 1.0.3

- Guarded pixel quad reads recognize helper lanes, preserving derivatives at primitive edges while retaining the ordinary-inactive fallback. The `VICTORY_QUAD_HELPERS` override is included in the native shader-cache key. This adapts Darner commit `7a6fb1df4287270807586ab5d1eaebcba7c265dd`.
- DirectStorage completion reports the exact produced bytes through all mapped aliases, using EXO's existing memory and guard implementation. In-place errors conservatively invalidate a potentially written prefix; failed scratch fills do not publish untouched destination data. This narrowly adapts Darner commit `083918931eba6337bc6df3d6517df0ce32a9a97d`.
- Focused GPU, guard/range and fill-result regressions are included. Existing `HostShader.code_table` omissions in test/reference initializers are repaired so the relevant test executables can compile.

The previous stable-only upload-rounding fix and the separate stable/warm behavior remain intact. This release does not import Darner's replacement memory backend or add Linux Wine/vkd3d runtime DLLs to the native Windows package.

Per-variant patches under `patches/release-1.0.4-*.patch`, current source inventories and tree hashes identify the complete delta from the retained 1.0.3 source. Historical provenance and QA are explicitly under `history`; they are not results from this release. Every current build input is included. The prior release's three excluded non-build documentation visuals remain excluded.

## Cache and validation

The shader-source fingerprint and `VICTORY_QUAD_HELPERS` key distinguish new translations. The launcher also binds cold/warm receipts to the renderer, coordinator and relevant switches. Existing cache files need not be deleted; incompatible identities are not accepted as completed preparation for this pair.

GPU fixture success requires actual execution. In particular, the streamed-texture fixture's two 1,024-pixel readbacks and first-due-slot assertions must execute; a no-adapter skip is not qualification. The quad fixtures should run with `VICTORY_REQUIRE_HW_GPU=1`. A helper-disabled negative control distinguishes the corrected path from the old ballot-only behavior.

`archive-files.json` inventories every other archive member. The outer release records the hash of the complete ZIP. GPL-3.0-or-later notices and the full license are retained. No game files, captured shaders, gameplay images, SDK DLLs, caches or compiled products are included.
