"""Bind the required launcher support files in an assembled private 1.0.4 package.

The caller assembles and reviews the complete package first. This helper only
updates its Components/manifest.json; it never installs, launches or publishes.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os

FILES = (
    "EXO-Launcher/Compatibility/Persistent-WarmCache.ps1",
    "EXO-Launcher/Compatibility/Run-Warm.ps1",
    "EXO-Launcher/Compatibility/Prepare-ColdShaders.ps1",
    "EXO-Launcher/Compatibility/Existing-Profile.cmd",
    "EXO-Launcher/Compatibility/Run-Play.ps1",
    "EXO-Launcher/Compatibility/Play-Profile.cmd",
    "EXO-Launcher/Compatibility/Ensure-Ready.cmd",
    "Tools/Play-Native60.ps1",
    "Tools/Setup-EXO.ps1",
)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    args = parser.parse_args()
    package = args.package.resolve(strict=True)
    path = package / "Components/manifest.json"
    original = path.read_bytes()
    manifest = json.loads(original.decode("utf-8-sig"))
    if manifest.get("schema") != 3:
        raise ValueError("Expected the matching offline schema-3 package manifest")
    rows = []
    for relative in FILES:
        file = package / relative
        if file.is_symlink() or not file.is_file():
            raise ValueError("Required ordinary launcher support file missing: " + relative)
        data = file.read_bytes()
        if not data:
            raise ValueError("Required launcher support file is empty: " + relative)
        rows.append({"file": relative, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
    manifest["launcherFiles"] = rows
    temporary = path.with_name(path.name + ".warm-cache.part")
    with temporary.open("xb") as stream:
        stream.write((json.dumps(manifest, indent=2) + "\n").encode("utf-8"))
    if path.read_bytes() != original:
        raise ValueError("Package manifest changed concurrently; staged manifest retained")
    os.replace(temporary, path)
    print(json.dumps({"manifest": str(path), "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
                      "launcher_files": rows}, indent=2))


if __name__ == "__main__":
    main()
