# Publication handoff for 1.0.4

This directory is a private packaging candidate for internal build 2026.12.05.1. Product hashes and current QA are supplied by the release integrator after the exact pair has been built and reviewed. The unbound finalizer, update builder and installer fail closed.

`release-tools/prepare_release.py` prepares the full Windows package, .6-to-new update, corresponding native source and complete launcher source. `release-assets.json` records the final artifact hashes and supplied qualification status. No tool here installs the package or creates/pushes a GitHub tag, release or asset.

Preserve 1.0.3 and its assets for recovery. Publish 1.0.4 only after the integration owner's actual runtime qualification decision, carrying accurate visual, streaming and stability limits into the release description. Keep private host paths, logs, screenshots, game data, saves and cache out of the release trees.
