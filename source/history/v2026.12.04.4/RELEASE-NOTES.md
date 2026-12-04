# EXO Launcher source update 2026.12.04.4

The optional packaged entry point is now **EXO.exe**, built from **gui/ExoEntryPoint.cs**. Without arguments it opens **EXO Launcher.exe**; with arguments it starts the included **EXO-Runtime/EXO-Renderer.exe**, preserving established forwarding behavior.

The GUI and Setup messages now describe selecting the existing game installation. Internal validation still recognizes the original game files. Runtime environment interfaces, the stable renderer and shader worker, shader-preparation behavior, the 60 rendered-FPS target and disabled frame generation are unchanged. Required licenses and upstream attribution remain intact.

Current focused Windows validation passed both product compilations, exact renderer/entry version-output and exit matching, an isolated no-argument routing check, normal Setup and readiness checks. Eight guarded operations ran in total, including a marker-fixture compilation; no owned job remained and no system-pressure abort was recorded. No real GUI window, game, GPU warmup or performance benchmark was exercised by these focused checks.

The previous revision's 22 GUI checks, 11 package checks and profile capture are retained as historical evidence. They are not presented as current full-suite reruns. Current product identities and scope are in **qa-summary.json** and **QA-NOTES.md**.

This is the editable source archive. It includes the retained renderer recipe/patch archive and upstream pin, but no compiled runtime, decoder, game data, personal settings or prepared cache. Use the separate complete Windows ZIP for installation.
