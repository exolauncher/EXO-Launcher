# EXO crash reports

If Play stops unexpectedly, choose **Open crash report** in the launcher. The report shows the exit code, the preparation or runtime stage, and the location of the saved session files. Starting Play again keeps the previous report.

The code **-1073741819 / 0xC0000005** means that the process accessed an invalid memory address. That code alone does not identify the faulty component or establish a cache, driver, RAM, or installation problem.

Reports normally live in `%LOCALAPPDATA%\EXO Launcher\Diagnostics`. If that location cannot be written, EXO attempts a temporary-folder fallback and directs the launcher to the actual report. A CMD launch also prints the report path when it fails.

Each session can contain:

- `crash-report.txt` and `session.json`: the result and scoped launch metadata.
- `console.log` and, after rotation, `console.previous.log`: retained console output. Read the previous segment first. The default capture retains up to two 8 MiB segments so later failure messages remain available.
- `renderer.log` and `renderer-diagnostics.log`: native runtime evidence.
- `warm.log`: the preparation transcript.
- `selected-graphics-profile.txt`: the selected graphics settings, preserved before temporary-profile cleanup.

Memory readings are snapshots at preparation start, immediately before the runtime, and after child exit. They do not measure the peak or minimum during gameplay and do not establish the cause of an access violation.

The report records selected or inherited launch settings and local file paths. The runtime profile applies additional defaults. Diagnostic collection does not upload anything, reset game saves, or remove prepared cache. Existing caller-selected log locations remain supported.

If diagnostic storage is unavailable, the launch still runs and its actual exit code is preserved. The launcher reports that the crash report could not be saved.
