# Keep warm cache

EXO Launcher can remember a verified warmup and reuse it on later launches. Open **EXO.exe**, enable **Keep warm cache**, then use **Play** as usual. The option is off by default and is saved for your Windows user account.

## What happens

The first launch with the option enabled checks the installed shaders and completes the usual pipeline warmup. After a successful, verified pass, EXO saves a record of the available cache and the renderer, driver and graphics settings it belongs to. A successful manual **Warm shaders** pass can establish the same record.

On a later **Play**, EXO still validates the installed shader cache and retained pipeline files. When the saved record and current files agree, it skips the recorded pipeline warmup and displays **“Warm cache verified. Starting without another warmup.”** This avoids starting another pipeline warm worker for an unchanged, verified cache; startup still includes the validation checks.

The cache can remain reusable across application restarts and computer restarts. There is no time-based expiry.

## When EXO checks or prepares it again

EXO falls back to its normal warmup when relevant inputs change: for example, a renderer or driver update, a different graphics profile or game/shader identity, newly recorded pipeline recipes, changed sampler data, or missing or changed retained cache files. Moving the runtime into a new installation folder also requires a fresh verification because the reuse record also binds the installed runtime paths.

Existing valid shader translations and pipeline marks remain available to the normal warmup, so it can reuse the work it already knows about. The option does not erase the cache when it needs another check.

Some previously requested combinations can have no matching recipe yet. EXO records that coverage gap and can reuse the verified **available** cache while the inputs remain unchanged. Gameplay can record new combinations; newly recorded recipes trigger another check. This setting does not mean every possible scene or pipeline has already been prepared.

## Manual checks and turning it off

- **Warm shaders** always runs the normal check, even when a reusable record exists.
- Turn **Keep warm cache** off to restore the usual check before every Play. Turning it off leaves existing cache files in place.
- A missing, damaged or incompatible reuse record falls back to the normal warmup. If EXO cannot save the optional record, an otherwise successful launch can still proceed and EXO will check again next time.
- A real shader-preparation or warmup failure keeps its normal error behavior. The reuse option does not bypass it.

## What this option promises

The option reduces repeated preparation work when the verified inputs stay the same. It does not promise an FPS increase or eliminate every first-use shader stall. Windows and the graphics driver can invalidate or remove their own caches, and the renderer still checks its application pipeline library when it loads it.

Keep the complete EXO package together when updating. The new compatibility helper is required package content and is included in the package integrity checks.
