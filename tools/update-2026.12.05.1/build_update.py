"""Refresh the reviewed 1.0.3-to-1.0.4 native-pair update and corresponding source ZIP.

Run only against a finalized candidate. No installed launcher is modified, and
no payload or game process is executed. The current release validation state
is copied into the update rather than inferred from packaging success.
"""
from pathlib import Path, PurePosixPath
import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import zipfile

BASE_VERSION = "2026.12.04.6"
VERSION = "2026.12.05.1"
BASE_PACKAGE_MANIFEST_SHA256 = "bb23cf2264144cec5454823f4d1dbe52b09d02490542864423abf51d15c9eac7"
PROTECTED = {"EXO-Launcher/exo-settings.txt", "EXO-Launcher/exo-controls.txt", "EXO.exe"}
FRESH_SETTINGS_PATH = "EXO-Launcher/exo-settings.txt"
FRESH_SETTINGS = {
    "old": {"bytes": 277, "sha256": "5ebabada87deb4bed0165c31290a73cd195cc3290764f5761f49525b46bec895"},
    "new": {"bytes": 195, "sha256": "692723399e8b85ad51da110809889927055dbf3ae74b71c28e1577c9c3b2f59d"},
}
# The same reviewed literal pair must be filled in the finalizer and installer.
# An unset or inconsistent identity refuses packaging before output is changed.
NATIVE_PAIR = {'EXO-Runtime/EXO-Renderer.exe': {'old': {'bytes': 16140800,
                                          'sha256': 'd3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3'},
                                  'new': {'bytes': 16146944,
                                          'sha256': 'dc716c28f126acd1baaa4739a6e3a9e78c846885d7c7119a57b224254995a5c9'}},
 'EXO-Launcher/Warm/EXO Warm Coordinator.exe': {'old': {'bytes': 4123136,
                                                        'sha256': 'a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8'},
                                                'new': {'bytes': 4112896,
                                                        'sha256': '20b0b9bf4dea82ad55505c7ec5d51e3e92486aad803867e7117b273076fe3de7'}}}


def accepted_native_pair():
    for relative, identities in NATIVE_PAIR.items():
        current = identities["new"]
        if type(current["bytes"]) is not int or current["bytes"] < 1 or not isinstance(current["sha256"], str) or \
                re.fullmatch(r"[0-9a-f]{64}", current["sha256"]) is None:
            raise ValueError("Reviewed native-pair identity is UNSET: " + relative)
        if current["sha256"] == identities["old"]["sha256"]:
            raise ValueError("The reviewed native update must identify a changed pair: " + relative)
    return {relative: dict(identities["new"]) for relative, identities in NATIVE_PAIR.items()}


def verify_installer_pair(path):
    text = path.read_text(encoding="utf-8-sig")
    match = re.search(r"(?ms)^\$nativePairIdentityJson = @'\n(.*?)\n'@$", text)
    if match is None:
        raise ValueError("The installer must contain its reviewed literal native pair")
    actual = json.loads(match.group(1))
    expected = [{"path": relative, "old_bytes": identities["old"]["bytes"],
                 "old_sha256": identities["old"]["sha256"], **identities["new"]}
                for relative, identities in NATIVE_PAIR.items()]
    if actual != expected:
        raise ValueError("Installer native identities differ from the reviewed builder pair")


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def record(root, relative):
    parsed = PurePosixPath(relative)
    if parsed.is_absolute() or ".." in parsed.parts or "\\" in relative or ":" in relative:
        raise ValueError("Invalid inventory path")
    path = root / relative
    if path.is_symlink() or not path.is_file():
        raise ValueError("Missing or redirected file: " + relative)
    return {"path": relative, "bytes": path.stat().st_size, "sha256": digest(path)}


def verify(root, expected):
    actual = record(root, expected["path"])
    if actual != expected:
        raise ValueError("Inventory mismatch: " + expected["path"])
    return actual


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8", newline="\n")


def payload_changes(old, new, accepted_pair):
    # The full package has an editable initial seed. The updater never installs
    # that file or treats a player's existing contents as a prerequisite.
    if old.get(FRESH_SETTINGS_PATH) != {"path": FRESH_SETTINGS_PATH, **FRESH_SETTINGS["old"]} or \
            new.get(FRESH_SETTINGS_PATH) != {"path": FRESH_SETTINGS_PATH, **FRESH_SETTINGS["new"]}:
        raise ValueError("Fresh-install settings seed differs from the reviewed old/new identities")
    changed = [relative for relative in new if relative != FRESH_SETTINGS_PATH
               and (relative not in old or old[relative] != new[relative])]
    for relative, identities in NATIVE_PAIR.items():
        if old.get(relative) != {"path": relative, **identities["old"]} or \
                new.get(relative) != {"path": relative, **accepted_pair[relative]} or relative not in changed:
            raise ValueError("The update must contain the exact reviewed old/new native pair: " + relative)
    for relative in changed:
        if relative in accepted_pair:
            continue
        folded = relative.casefold()
        if folded in {p.casefold() for p in PROTECTED} or folded.startswith(("exo-runtime/", "exo-launcher/warm/")) or \
                (folded.endswith((".exe", ".dll", ".bin")) and relative != "EXO Launcher.exe"):
            raise ValueError("Protected configuration/runtime changed; use a separate reviewed update: " + relative)
    return changed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--base-package", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    accepted_pair = accepted_native_pair()
    candidate = args.candidate.resolve(strict=True)
    package = candidate / "EXOLauncher"
    source = candidate / "source"
    base = args.base_package.resolve(strict=True)
    tools = Path(__file__).resolve().parent
    verify_installer_pair(tools / "Apply-EXO-Update.ps1")
    for name in ("Apply-EXO-Update.ps1", "Apply-EXO-Update.cmd", "Test-EXO-Update.ps1", "build_update.py"):
        canonical_tool = source / "update-tools" / name
        if not canonical_tool.is_file() or canonical_tool.is_symlink() or digest(tools / name) != digest(canonical_tool):
            raise ValueError("Execution tool differs from the inventoried corresponding source: " + name)
    output = args.output.resolve()
    if output == package or output == source or output.is_relative_to(package) or output.is_relative_to(source):
        raise ValueError("Update artifacts must be outside canonical package/source")
    verified = subprocess.run([sys.executable, str(source / "finalize_candidate.py"), str(candidate), "--verify-only"],
                              check=True, capture_output=True, text=True)
    if json.loads(verified.stdout).get("updated_native_products") != NATIVE_PAIR:
        raise ValueError("Finalizer native identities differ from the reviewed builder pair")
    if digest(base / "PACKAGE-MANIFEST.json") != BASE_PACKAGE_MANIFEST_SHA256:
        raise ValueError("Baseline inventory differs from the reviewed 1.0.3 manifest")
    old_manifest = read(base / "PACKAGE-MANIFEST.json")
    new_manifest = read(package / "PACKAGE-MANIFEST.json")
    if old_manifest.get("version") != BASE_VERSION or new_manifest.get("version") != VERSION:
        raise ValueError("The updater requires the exact 1.0.3 base and finalized 1.0.4 candidate")
    old = {r["path"]: r for r in old_manifest["files"]}
    new = {r["path"]: r for r in new_manifest["files"]}
    for reserved in ("PACKAGE-MANIFEST.json", "SHA256SUMS.txt"):
        old[reserved] = record(base, reserved)
        new[reserved] = record(package, reserved)
    changed = payload_changes(old, new, accepted_pair)
    verify(base, old[FRESH_SETTINGS_PATH])
    verify(package, new[FRESH_SETTINGS_PATH])
    release = read(package / "release.json")
    output.mkdir(parents=True, exist_ok=True)
    bundle_name = "EXO-Launcher-Update-v" + BASE_VERSION + "-to-v" + VERSION
    bundle = output / bundle_name
    # Only replace our generated bundle after its marker proves ownership.
    marker = bundle / ".generated-exo-update"
    if bundle.exists():
        if not marker.is_file() or marker.read_text() != bundle_name:
            raise ValueError("Refusing to replace an unrecognized output directory")
        shutil.rmtree(bundle)
    bundle.mkdir()
    marker.write_text(bundle_name)
    payload = bundle / "payload"
    payload.mkdir()
    rows = []
    for relative in sorted(changed):
        item = verify(package, new[relative])
        previous = verify(base, old[relative]) if relative in old else None
        destination = payload / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(package / relative, destination)
        item.update({"old_sha256": previous["sha256"] if previous else None,
                     "old_bytes": previous["bytes"] if previous else None})
        rows.append(item)
    old_components = read(base / "Components/manifest.json")
    prerequisite_paths = {"EXO.exe", "EXO-Runtime/EXO-Renderer.exe", "EXO-Launcher/Warm/EXO Warm Coordinator.exe"}
    prerequisite_paths.update(item["file"] for item in old_components["launcherFiles"])
    prerequisite_paths = {p for p in prerequisite_paths if p.casefold() != FRESH_SETTINGS_PATH.casefold()}
    prerequisites = [verify(base, old[p]) for p in sorted(prerequisite_paths)]
    manifest = {"schema": 1, "base_version": BASE_VERSION, "target_version": VERSION,
        "validation": release.get("validation", False),
        "qualification_status": release.get("validation_status", "See release.json"),
        "files": rows, "prerequisites": prerequisites,
        "scope": "Reviewed renderer/coordinator pair and changed/new launcher support; personal configuration, saves, cache, entry and all other runtime components are preserved."}
    write_json(bundle / "update-manifest.json", manifest)
    for name in ("Apply-EXO-Update.ps1", "Apply-EXO-Update.cmd"):
        shutil.copyfile(tools / name, bundle / name)
    for name in ("LICENSE", "THIRD-PARTY-NOTICES.txt"):
        shutil.copyfile(package / name, bundle / name)
    source_zip_name = "EXO-Launcher-Source-v" + VERSION + ".zip"
    readme = f"""# EXO Launcher 1.0.3 to 1.0.4 update

This update is for the exact Windows package version {BASE_VERSION}. The
updater also recognizes an already-applied copy of this same 1.0.4 update.

Qualification status: **{manifest['qualification_status']}**.
Read the included release notes; packaging success is not a gameplay claim.

1. Extract this entire update ZIP into its own folder.
2. Close EXO Launcher, the game renderer, and any Play or Warm Shaders windows
   for the launcher folder being updated.
3. Open **Apply-EXO-Update.cmd** and select the folder containing **EXO.exe**.
   You can also run `Apply-EXO-Update.cmd -LauncherDirectory "C:\\Your\\EXOLauncher"`.
4. When the update finishes, open EXO.exe normally. If Play exits, use
   **Open crash report** to view the retained evidence.

The updater checks the recorded base/support identities and every payload hash,
stages verified files, and backs up every existing file it will replace before
the first replacement. Backups and an update receipt remain under the sibling
**EXO-Update-Backups** folder. A failure triggers rollback; any restoration that
cannot be completed is reported explicitly with the backup location.

Modified or unsupported base files are refused. Do not force the update over
that refusal; use the matching complete launcher package or provide the report
for review. Personal graphics settings, controls, selected game folder, saves,
prepared cache, the entry executable, and all other runtime dependencies are
not replaced. This update replaces the renderer and its matching warm
coordinator together; both new identities are explicitly checked by the
installer. A failure triggers restoration of any replaced pair members too.

The complete package includes a fresh initial graphics-settings seed. Its
60 FPS and frame-generation-off values are editable starting preferences.
That seed is deliberately absent from this update's payload and prerequisites:
your existing **EXO-Launcher/exo-settings.txt** remains byte-for-byte unchanged
by the updater, including custom frame-generation and graphics selections.

The update performs individual file replacements. Automatic rollback covers
reported failures; it does not claim an atomic whole-folder swap or automatic
recovery from power loss. Keep the backup folder if a run is interrupted.

Locally available OneDrive files are supported using the same classification
as EXO Setup. Junctions, symbolic links, unsupported redirections, and files
that still require cloud recall are refused before replacement.

Complete matching editable source is supplied separately as
**{source_zip_name}**. It includes build instructions, licenses, fixtures,
corresponding native source and the exact rebuild/patch provenance. The updater never installs source
files. Its own editable installer source is Apply-EXO-Update.ps1 in this folder.
"""
    (bundle / "README-UPDATE.md").write_text(readme, encoding="utf-8", newline="\n")
    source_manifest = read(source / "source-manifest.json")
    source_paths = [r["path"] for r in source_manifest["files"]] + ["source-manifest.json", "SHA256SUMS.txt"]
    source_zip = output / source_zip_name
    with zipfile.ZipFile(source_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for relative in sorted(source_paths):
            archive.write(source / relative, "EXO-Launcher-Source-v" + VERSION + "/" + relative)
    update_zip = output / (bundle_name + ".zip")
    with zipfile.ZipFile(update_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in sorted(bundle.rglob("*")):
            if path.is_file() and path != marker:
                archive.write(path, bundle_name + "/" + path.relative_to(bundle).as_posix())
    artifacts = [{"file": p.name, "bytes": p.stat().st_size, "sha256": digest(p)} for p in (update_zip, source_zip)]
    (output / "SHA256SUMS.txt").write_text("".join(r["sha256"] + "  " + r["file"] + "\n" for r in artifacts), encoding="utf-8", newline="\n")
    receipt = {"base_version": BASE_VERSION, "target_version": VERSION, "payload_files": len(rows),
        "payload_bytes": sum(r["bytes"] for r in rows), "prerequisite_files": len(prerequisites),
        "updated_native_products": NATIVE_PAIR,
        "validation": manifest["validation"], "qualification_status": manifest["qualification_status"], "artifacts": artifacts}
    write_json(output / "update-build-receipt.json", receipt)
    print(json.dumps(receipt, indent=2))


if __name__ == "__main__":
    main()
