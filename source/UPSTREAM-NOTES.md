# Upstream compatibility and adoption notes

Review date: 2026-12-04. The combined launcher/native build completed the bounded GUI Play, Enter, story, brief boat-control and normal-close route recorded in `QA-NOTES.md`; long-term stability and performance remain unverified.

EXO uses native Windows D3D12. This review separates changes that fit that renderer from Linux/Wine and Vulkan translation components. Upstream performance reports describe their authors' systems; they are not EXO measurements. None of the findings below establishes the cause of a reported `0xC0000005` access violation.

## Changes selected for isolated qualification

### Streamline present bookkeeping

EXO's renderer already contains an optional Streamline swap-chain proxy for DLSS without frame generation. The launcher candidate defaults `VICTORY_STREAMLINE_PRESENT=1` only when it is undefined, preserving explicit caller values of 0 or 1. Diagnostics record the requested setting. Seven native CMD recorder cases passed, covering this behavior alongside console defaults.

A separate bounded Windows run enabled the switch with the unchanged renderer. It confirmed proxy activation, reached a logged total of **1,891 DLSS upscalings**, recorded no ERROR-level or missing-`presentCommon` message, and exited normally after a requested close. This verifies that integration path in that run. It is **not** final qualification of the combined candidate, a memory-savings measurement, or proof of a crash fix.

NVIDIA documents present-driven bookkeeping and resource-lifetime requirements in its [general integration guide](https://github.com/NVIDIA-RTX/Streamline/blob/v2.14.16/docs/ProgrammingGuide.md), [manual-hooking guide](https://github.com/NVIDIA-RTX/Streamline/blob/v2.14.16/docs/ProgrammingGuideManualHooking.md), and [DLSS guide](https://github.com/NVIDIA-RTX/Streamline/blob/main/docs/ProgrammingGuideDLSS.md). Future diagnostics may record actual loaded feature versions and estimated DLSS VRAM. Such estimates must remain distinct from system commit, and resource release must respect in-flight GPU work.

### Large upload allocation rounding

The isolated native candidate adapts the large-allocation policy from [VIctory-Hydra Stage18/v2.1, commit 60d36c72792e60643b6905947444af4ea98c0c58](https://github.com/ToLIManl/VIctory-Hydra/commit/60d36c72792e60643b6905947444af4ea98c0c58). Requests above 128 MiB round to 32 MiB increments instead of the next power of two, using checked arithmetic. Existing spare-buffer retention behavior stays unchanged.

For example, a synthetic 2,150 MiB request needs 2,176 MiB rather than 4,096 MiB allocation capacity. This is arithmetic, not measured game commit savings. The complete Stage18 change is not being imported. EXO already has equivalent residency and compilation-pressure guards; sparse CPU mirrors require separate failure-path and read/write-lifetime review.

## Component compatibility

| Component | Verified source and decision |
|---|---|
| **GE-Proton** | Reviewed [11-15](https://github.com/GloriousEggroll/proton-ge-custom/releases/tag/GE-Proton11-15), commit `50e528a245e02a3d32b5635b06b4558f2be4729d`, and corrective [11-16](https://github.com/GloriousEggroll/proton-ge-custom/releases/tag/GE-Proton11-16), `49fb9cb2826e0c06c50aa2c446eab45629d9d7a1`. The latter drops local dxbc-spirv changes associated with shader miscompiles. This is a Linux compatibility distribution, not a native EXO update package. |
| **vkd3d-proton** | Requested [`020fc9441762f67a4176b702f47bfbf7a1972bb4`](https://github.com/HansKristian-Work/vkd3d-proton/commit/020fc9441762f67a4176b702f47bfbf7a1972bb4) declares 3.2.0 in [meson.build](https://github.com/HansKristian-Work/vkd3d-proton/blob/020fc9441762f67a4176b702f47bfbf7a1972bb4/meson.build). Final [v3.2](https://github.com/HansKristian-Work/vkd3d-proton/releases/tag/v3.2), `16ff748bd71a8662ac993fdf66f79370357608c4`, is 11 commits later. Its occlusion, descriptor and DXIL-to-SPIR-V fixes belong to the Vulkan backend. |
| **DXVK / DXVK-NVAPI** | [DXVK 3.2](https://github.com/doitsujin/dxvk/releases/tag/v3.2), `1011dd97474a1c8c2608f3466429e4df45b36b7c`, offers useful VRAM-management references but is a different rendering path, with stated Windows presentation-timing limitations. [DXVK-NVAPI 0.9.3](https://github.com/jp7677/dxvk-nvapi/releases/tag/v0.9.3), `9c0f214cb66b543ed6604ef04c29fde98832dc77`, serves that stack; its [README](https://github.com/jp7677/dxvk-nvapi) discourages replacing native Windows NVAPI. Preserve the driver's implementation. |
| **NVIDIA Streamline / DLSS** | The inspected EXO files already match [Streamline 2.14.16](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.14.16) and [DLSS 310.9.16](https://github.com/NVIDIA/DLSS/releases/tag/v310.9.16). The selected change enables an existing integration path; it does not replace these DLLs or infer an upgrade benefit. |
| **AMD FidelityFX / FSR** | Reviewed [SDK 2.4.0](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v2.4.0), `7539ae8b6568ad29ed78a753404351daf3b5cca7`. Inspected upscaler 4.1.2 and frame-generation 4.0.2 match its effect versions. Loader 2.3.0 alone does not establish an obsolete bundle. The [provider-version query](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/blob/main/Kits/FidelityFX/docs/getting-started/ffx-api.md) can identify the actual provider; a 4.x file version does not prove FSR 4 is active on NVIDIA. |
| **Microsoft DXC / DXIL** | Inspected compiler and validator are 1.9.2602.17, product commit `21d28f727ad395b59394815ef76012e432f7e4e5`. Newer reviewed [v1.10.2611](https://github.com/microsoft/DirectXShaderCompiler/releases/tag/v1.10.2611), `b6a4228f970e6900a4caaf54e8ba95bf0d22f939`, remains a separate possible compiler evaluation. Use a matching compiler/validator package, preserve language and target settings, and distinguish cache identities. New shader-model support does not establish driver/runtime support. |

No blanket DLL swap is justified by this review. A backend change needs separate shader correctness, presentation, cache and vendor-feature qualification.

## Other runtime forks

**Darner.** The canonical project is [TrustNo1/Darner](https://git.gtahub.st/TrustNo1/Darner), reviewed head `d91d8e4d6068dd22a31d56ca95238dd7107a8032`, with [release v2026.12.03.02](https://git.gtahub.st/TrustNo1/Darner/releases). The [GitHub repository](https://github.com/tyr0nsur/Darner) is an unofficial mirror, reviewed at `bb6b34d4983a16d6037e9b1f390901e0a586c3be`. File-backed CPU mirrors, guarded title-address reservations during NVIDIA initialization, and system commit telemetry are source-verified ideas for separate evaluations. File backing trades private commit for disk use and fault behavior. A claimed Series X lighting improvement has not been independently verified; console workload and lighting/quality settings must remain separate.

**Protonida-NEXT.** Reviewed [v0.5.0](https://github.com/deynesdev/Protonida-NEXT/releases/tag/v0.5.0), release prefix `a6908645`, and [launcher main](https://github.com/deynesdev/Protonida-NEXT/blob/c1b69ea71931a6746e5663b6d5f9b3e321a8f400/scripts/protonida-launcher.py) at `c1b69ea71931a6746e5663b6d5f9b3e321a8f400`. Its configurable Linux cgroup cap defaults to 20 GiB, not a fixed 40 GiB. Its Wine workflow does not justify a Windows job-memory cap. Reviewed reference material names Wine 11.21 Staging.

**Bink compatibility is verified in EXO source.** In `crates/victory-hle/src/modules/bink.rs`, `parse_mode` accepts `1` for all non-looping Bink movies, preserving looping menu movies; `all` includes looping movies. Literal `intro` is unsupported: it warns and selects Off, disabling skipping. `skipped` checks the movie's loop flag, not an intro filename/category. The existing `skips_movies_and_passes_the_rest_through` test covers these loop behaviors. Source and tests were inspected, not newly executed. Keep EXO's `1`; do not copy Protonida's literal `intro`.

**Victory Linux NVIDIA.** The identified repository is [dfmbrollins/victory-linux-nvidia](https://github.com/dfmbrollins/victory-linux-nvidia/blob/804bd84c8fc623991f54ccd83f174995052763ac/README.md), Kowalski head `804bd84c8fc623991f54ccd83f174995052763ac`. The earlier linux branch is `70e32fb375662d0431b79cf44a03f6689bff36ca`. Its [original wineserver patch](https://github.com/dfmbrollins/victory-linux-nvidia/blob/70e32fb375662d0431b79cf44a03f6689bff36ca/linux/wine/0001-server-index-process-views-by-base-address.patch) specifies Wine 11.22 with Staging v11.22. **The requested Wine 11.23 qualification remains unverified.** Introduction commit [716b99e9](https://github.com/dfmbrollins/victory-linux-nvidia/commit/716b99e9cec5e746715f1407c95690c5cdd2720e) and the [GE-Proton11-14/protocol 938 port](https://github.com/dfmbrollins/victory-linux-nvidia/commit/1bb8b0ec9d453bcd6bac7559ec61fe4df096c5c8) are distinct. Current [setup](https://github.com/dfmbrollins/victory-linux-nvidia/blob/804bd84c8fc623991f54ccd83f174995052763ac/setup.sh) matches installed Wine and falls back when the patch cannot apply. Its wineserver indexing and Vulkan unified-memory layer are Linux integrations; native Windows has no wineserver.

Retain attribution and corresponding source for imported code, and assess vendor binary terms separately. Source review and synthetic checks do not replace final gameplay qualification.



## 1.0.4 narrow native Windows adaptations

- Darner `7a6fb1df4287270807586ab5d1eaebcba7c265dd`: guarded pixel quad reads recognize helper lanes. EXO retains ordinary-inactive fallback, adds the corresponding cache-key switch and hardware regression cases. https://github.com/tyr0nsur/Darner/commit/7a6fb1df4287270807586ab5d1eaebcba7c265dd
- Darner `083918931eba6337bc6df3d6517df0ce32a9a97d`: exact streamed alias completion notifications, adapted to EXO's current guard/remap implementation. No replacement memory backend was imported. https://github.com/tyr0nsur/Darner/commit/083918931eba6337bc6df3d6517df0ce32a9a97d

Both source adaptations are GPL-3.0-or-later; existing project notices and license remain. They identify concrete correctness fixes, not proof that every broad water shading issue or visible loading event shares the same cause. The current runtime QA record describes measured results.
