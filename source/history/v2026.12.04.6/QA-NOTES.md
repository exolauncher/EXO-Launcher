# 2026.12.04.6 verification scope

## Focused native fixtures

The diagnostic path was exercised on Windows through the production CMD profile and PowerShell runner using a compiled native fixture. Thirteen checks covered normal and access-violation exits, preparation failures, explicit log paths, storage failures, fallback report routing, bounded console tails, argument forwarding, inherited restarts and unchanged save/cache sentinels. These fixtures do not launch the real game or induce a real access violation.

The final default-profile CMD was separately exercised in seven native launches using an argument/environment recorder: the fresh Series S fallback, explicit Series X and Series S choices, both inherited render-mode flags, and explicit Streamline-present values 0 and 1. Every case records the effective present value, including its default of 1 when undefined. Native F1 setting precedence was reviewed in source and is not simulated by that recorder.

The GUI was compiled using the Windows .NET Framework64 C# compiler. Its full 25-check suite passed, including crash-report messaging, signed/hex codes, report selection, layout, readiness and folder-selection regressions. The actual generated GUI preview was inspected.

## Native build and source checks

The revised stable renderer and matching warm coordinator both completed their retained release builds with exit 0. Four focused send-allocation tests passed, including the unchanged small-request behavior, large-request increment boundaries and overflow refusal. Three warm binding tests passed, with 86 other tests filtered. Actual `--check-worker` accepted the new renderer and rejected the frozen old renderer in an owned fixture without launching a game.

The corresponding native source archive records both exact products and their renderer pin. Its 940 entries passed ZIP CRC verification; all 939 inventoried member sizes/hashes matched. Separate inspection checked path/content scope and product/pin provenance. Both public variants contain 448 files; the private 451-file build inventories identify the three omitted non-build documentation visuals. These records do not assert bit-for-bit reproducibility on a different toolchain environment.

Three broader native gates remain failed and are retained in the archive's QA receipt. The workspace test build exited 101 on 36 existing `HostShader` initializers missing `code_table`. Both Clippy `-D warnings` passes exited 101 on existing shader diagnostics. All referenced shader files were hash-proven unchanged from the frozen baseline. The native source-policy checker exited 1 on the unchanged `frame_users.rs` hook metadata file: its 298 offset literals total 2,022 hex digits. Independent inspection found hook offsets, lengths, BLAKE3 identities and the project's reconstruction descriptions rather than copied game instruction bytes. That interpretation does not change the observed policy result or claim a complete suite pass.

## Final combined runtime and updater checks

The initial canonical package/source finalization and verify-only checks passed with the accepted pair/source identities. A fresh installation copied all 94 package files from the exact inventory and standard Setup exited 0. Runtime 11 was deliberately interrupted during preparation, before Enter or gameplay. Its coordinator had built 1,560 pipelines with zero failed, declined or quarantined pipelines. The QA stop used code `0xE0000011`; the worker then ended on its own, the GUI closed normally, and the harness exited 0. Cache files were not manually changed. This is an operator-aborted preparation pass, not a runtime crash or completed qualification. The follow-up check used the intended installation path to exercise its existing profile normally.

The intended-path runtime-12 check then completed the actual GUI Play/Enter route through rendered story scenes, the boat mission HUD, and a guarded 2.016-second W input with visible forward acceleration/wake while the F1 overlay was closed. The operator requested normal close. The harness recorded completion at 2026-12-05T03:09:46.365Z. The actual Run-Play session completed at 03:09:49.4519231Z with `runtime_started=true`, stage runtime, native code 0 / `0x00000000` and normal-exit classification. The harness recorded GUI exit 0 and no forced process terminations.

The 866.52-second harness duration includes preparation, menus and scene time; it is not sustained player-control time or an FPS measurement. Production defaults were used without an inherited console or Streamline override. Preparation reused 3,700 pipelines and built 2, with zero failed, declined or quarantined pipelines and 317 missing recipes. Shared cache contents were preserved. These observations qualify the bounded startup/control/close route for this exact pair and environment. The reported original access violation was not reproduced, and its cause remains unproven.

Independent final-session review counted 55,145 native log lines with zero ERROR-level, `presentCommon` or access-violation markers. The final DLSS total was 24,413 upscalings, with 0.00 failed per frame reported; failed host pipelines and untranslated shaders were zero. The actual RTX 4070 Ti SUPER path rendered 960×540 to 1920×1080 with frame generation disabled and the shipped Streamline present proxy enabled. Preparation also reported 25,789 translated entries and 2,077 unsupported inputs; these do not imply complete shader coverage for future scenes.

Memory headroom still became tight. The minimum sampled actual available system commit was 282,603,520 bytes (269.512 MiB), while the system commit limit grew from 49,200,738,304 to 52,448,247,808 bytes. The two sampled OS interfaces agreed on the limit across 3,098 samples. These are observations from this run, not a memory requirement, a guaranteed continuous minimum or evidence of broad stability. No performance gain is inferred from the upscale count.

The paired updater fixture covers nine owned cases: success, idempotence, modified support refusal, modified renderer refusal, modified coordinator refusal, rollback after a late file lock, corrupt native payload refusal, ancestor junction refusal and active-wrapper refusal. It treats copied native bytes as inert payloads and never executes the game. The final execution result and exact installer/manifest identities are recorded in the release asset receipt; the older support-only seven-case result is not relabeled as this run. The rollback fixture does not simulate power loss or rare partial ReplaceFile failures 1176/1177.

## Historical real-runtime checks with the previous renderer

The two bounded runs below used the previous accepted renderer and the earlier .6 launcher candidate. They do not qualify the new pair. They are separate from the synthetic fixtures above. Detailed local telemetry and session logs remain outside the distributable source and package.

| Observation | Run 05b: full production Play | Run 06: actual GUI Play |
|---|---|---|
| Preparation | 3,699 built; zero failed | 3,699 reused; zero to prepare; zero failed |
| Recipe coverage | 317 missing recipes reported separately | 317 missing recipes reported separately |
| Rendering evidence | In-engine cinematic visually inspected after Enter | Successful scene upscaling recorded in renderer log |
| Bounded observation | 56.29 s from Enter and 36.19 s from first upscale to title close | QA guard triggered 18.56 s after first upscale; title close at 18.65 s |
| Stop reason | External QA time limit | External 1 GiB available-system-commit test boundary |
| Completed native result | Exit 0; cooperative close; no forced termination | Actual Play session exit 0 after renderer child cleanup; no forced termination |
| Controllable gameplay | Unverified | Unverified |

Run 05b's full harness lasted 1,202.91 seconds, including preparation and menu time. That duration must not be reported as gameplay time. Its sampled minimum actual OS commit headroom was 2,224,525,312 bytes. Run 06's guard sample recorded 885,686,272 bytes of actual OS commit headroom. These are sampled observations from this environment, not guaranteed continuous minima or system requirements. Native renderer estimates that include possible pagefile growth are different measurements and are not substituted for these OS samples.

The Run 06 GUI process result was available before its renderer descendant had finished cleanup. The retained Run-Play session subsequently recorded native code 0 / `0x00000000` and normal exit. The completed child result, rather than the earlier GUI root exit alone, supports the reported shutdown result.

The 1 GiB guard and bounded runtime harness are private QA controls and are not included in production launcher behavior. A guard-requested close is not evidence that an unguarded run would have crashed. No production memory threshold, pagefile setting or BAR policy was changed for this candidate.

## Retained qualifications

Both runtime logs reported zero failed host pipelines and zero untranslated shaders, but neither log was error-free. The Streamline `presentCommon()` bookkeeping/garbage-collection error appeared in the earlier known-working run and in both 05b and 06. Its presence alone does not distinguish the outcomes or establish the cause of memory growth or the separate reported access violation. Native memory-pressure warnings are also retained in the private evidence.

The exact new pair completed the bounded runtime-12 startup, story, brief boat-control and normal-close route described above. Sustained controllable gameplay and long-term stability remain unverified. `release.json` records this bounded qualification with validation true; this does not promote the earlier trials into tests of the new pair. The reported results do not establish achieved gameplay FPS, universal memory requirements, a universal crash fix or complete shader preparation for every future scene. Historical .5 cache validation is preserved separately and is not presented as a new full-suite rerun.
