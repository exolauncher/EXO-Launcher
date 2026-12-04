# EXO source validation — 2026.12.04.4

## Current focused native checks

The parent-owned Windows validation completed **eight guarded operations**, including three compilations. Both release products compiled successfully. The unchanged renderer and **EXO.exe** returned identical `--version` output and exit status. A deliberately owned marker executable at the GUI target path verified the entry's no-argument route without opening the real WinForms interface. Normal Setup and `-CheckReady` passed in the private package fixture.

The monitor recorded no system-pressure abort and all owned jobs drained. The current checks did not launch the game, execute GPU shader preparation, measure FPS or measure VRAM.

| Current product | Bytes | SHA-256 |
|---|---:|---|
| EXO Launcher.exe | 68,608 | `fd52daf3f337c8ecf4db138e7665b9d542d794ca32abbed49806285adc0e7402` |
| EXO.exe | 6,144 | `4fc367b0f909a4cce9f0931af49a3002b218d22d75b3e6526e7de60787a20fed` |

The current Setup source SHA-256 is `997e0676c4a1fd33766010a4c663f7b79effdabad2a67f5a612895970c7ff2f6`. The component manifest remains `f1238d30b9503151d8dc7636717f5e0bc9673f07a11653839d7de8d2dbc0c88c`; it is supplied by the complete Windows package, not this source-only archive.

## Historical checks retained as history

The previous `2026.12.04.3` package passed **22 GUI checks**, **11 native package checks**, and a separate 60-FPS/frame-generation-off profile capture. Those counts belong to that prior package and were **not rerun in full** for this revision. The prior GUI fixture included folder selection, cancellation/reopening, normal Setup, readiness invalidation, persisted-folder routing, Fluxer gating, wrapper behavior and watcher contention.

Its targeted negative control restored the old readiness-lock order and failed the intended assertion. The accepted implementation disposed the watcher outside the readiness gate. The new revision retains that implementation; current changes are entry naming, metadata and visible selection wording.

Relevant framework reference source:

- [FileSystemWatcher.cs](https://github.com/microsoft/referencesource/blob/main/System/services/io/system/io/FileSystemWatcher.cs)
- [Component.cs](https://github.com/microsoft/referencesource/blob/main/System/compmod/system/componentmodel/Component.cs)

## Scope limits

The source export's hash/CRC and payload checks establish source-package integrity. The native checks establish the specific build, entry routing and Setup behavior described above. They do not establish a clean-machine installation matrix, a new renderer build, gameplay performance, complete shader coverage or an 8 GB VRAM ceiling. Raw private-machine records remain separate from this sanitized source summary.
