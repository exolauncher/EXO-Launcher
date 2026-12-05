"""Hash and verify an assembled EXO 1.0.4 candidate without installing or launching.

Layout: <candidate>/EXOLauncher and <candidate>/source. Build output and private
QA evidence belong beside those directories, never inside either inventory.
This helper preserves release.json validation state; it cannot qualify gameplay.
"""
from pathlib import Path, PurePosixPath
import argparse
import hashlib
import json
import os
import re
import runpy
import uuid
import zipfile

VERSION = "2026.12.05.1"
BASE_PACKAGE_MANIFEST_SHA256 = "bb23cf2264144cec5454823f4d1dbe52b09d02490542864423abf51d15c9eac7"
PACKAGING_REVISION = 7
PRESERVED = {
    "EXO.exe": "4fc367b0f909a4cce9f0931af49a3002b218d22d75b3e6526e7de60787a20fed",
}
# Fill only from the independently reviewed build receipt. These unset values
# deliberately prevent either finalization or verification of a native update.
NATIVE_PAIR = {'EXO-Runtime/EXO-Renderer.exe': {'old': {'bytes': 16140800,
                                          'sha256': 'd3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3'},
                                  'new': {'bytes': 16146944,
                                          'sha256': 'dc716c28f126acd1baaa4739a6e3a9e78c846885d7c7119a57b224254995a5c9'}},
 'EXO-Launcher/Warm/EXO Warm Coordinator.exe': {'old': {'bytes': 4123136,
                                                        'sha256': 'a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8'},
                                                'new': {'bytes': 4112896,
                                                        'sha256': '20b0b9bf4dea82ad55505c7ec5d51e3e92486aad803867e7117b273076fe3de7'}}}
RETAINED_RECIPE = {
    "path": "Runtime-build-recipe/FuzeEXO-Source-v2026.12.03.5-performance.zip",
    "bytes": 1054182,
    "sha256": "79e1ba040dfd0c7ab368b7870ff63fa4a02feec74e9d53e0fa957e0779127643",
}
# Fill from the reviewed corresponding-source archive receipt, after its exact
# built variants, rebuild recipe, patch and provenance have been inspected.
CORRESPONDING_SOURCE_ARCHIVE = {'path': 'Runtime-build-recipe/EXO-Native-Source-v2026.12.05.1.zip',
 'bytes': 9075002,
 'sha256': 'afb052483ebb55fd5a59292df45ba0ae2ee8461e196a1722d8284bcd1f873404'}
PACKAGE_ADDITIONS = {
    "EXO-Launcher/Compatibility/Run-Play.ps1", "README-CRASH-REPORTS.md", "RELEASE-NOTES.md"
}
PRIVATE_NAMES = {
    "game-folder.txt", "cache-folder.txt", "offline-setup.sha256", "qa.marker",
    "crash-report.txt", "session.json", "report-location.txt",
}
PRIVATE_DIRS = {"cache", "diagnostics", "__pycache__", ".git", "obj", "build", "qa"}


def accepted_native_pair():
    for relative, identities in NATIVE_PAIR.items():
        current = identities["new"]
        if type(current["bytes"]) is not int or current["bytes"] < 1 or not isinstance(current["sha256"], str) or \
                re.fullmatch(r"[0-9a-f]{64}", current["sha256"]) is None:
            raise ValueError("Reviewed native-pair identity is UNSET: " + relative)
        if current["sha256"] == identities["old"]["sha256"]:
            raise ValueError("The reviewed native update must identify a changed pair: " + relative)
    return {relative: dict(identities["new"]) for relative, identities in NATIVE_PAIR.items()}


def accepted_source_archive():
    record = CORRESPONDING_SOURCE_ARCHIVE
    if type(record["bytes"]) is not int or record["bytes"] < 1 or not isinstance(record["sha256"], str) or \
            re.fullmatch(r"[0-9a-f]{64}", record["sha256"]) is None:
        raise ValueError("Reviewed corresponding-source archive identity is UNSET")
    if record["sha256"] == RETAINED_RECIPE["sha256"]:
        raise ValueError("The historical recipe alone is not the corresponding native source archive")
    return dict(record)


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def relative_file(root, relative):
    if "\\" in relative or ":" in relative:
        raise ValueError("Nonportable inventory path: " + relative)
    parsed = PurePosixPath(relative)
    if parsed.is_absolute() or any(p in ("", ".", "..") for p in parsed.parts):
        raise ValueError("Invalid inventory path: " + relative)
    path = root.joinpath(*parsed.parts)
    if path.is_symlink() or not path.is_file() or not path.resolve().is_relative_to(root.resolve()):
        raise ValueError("Missing or redirected inventory file: " + relative)
    return path


def row(root, relative):
    path = relative_file(root, relative)
    return {"path": relative, "bytes": path.stat().st_size, "sha256": digest(path)}


def write(path, data):
    if path.exists() and path.read_bytes() == data:
        return
    temporary = path.with_name(path.name + "." + uuid.uuid4().hex + ".part")
    try:
        temporary.write_bytes(data)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def write_json(path, value):
    write(path, (json.dumps(value, indent=2) + "\n").encode("utf-8"))


def inventory(root, excluded, source=False):
    paths = []
    for path in root.rglob("*"):
        if path.is_symlink():
            raise ValueError("Redirected candidate item: " + str(path))
        if not path.is_file():
            continue
        relative = path.relative_to(root).as_posix()
        if relative in excluded:
            continue
        folded = {p.casefold() for p in path.relative_to(root).parts}
        name = path.name.casefold()
        if folded & PRIVATE_DIRS or name in PRIVATE_NAMES or name.startswith("exo-native60-"):
            raise ValueError("Private/generated state is inside the distributable: " + relative)
        if path.suffix.casefold() in {".log", ".tmp", ".part", ".dmp", ".pdb", ".b64"}:
            raise ValueError("Temporary or runtime evidence is inside the distributable: " + relative)
        if source and path.suffix.casefold() in {".exe", ".dll", ".png", ".webp"}:
            raise ValueError("Compiled/preview output is inside the editable source: " + relative)
        paths.append(relative)
    if len({p.casefold() for p in paths}) != len(paths):
        raise ValueError("Case-insensitive duplicate inventory paths")
    return sorted(paths, key=lambda p: (p.casefold(), p))


def verify_rows(root, records):
    for expected in records:
        actual = row(root, expected["path"])
        if actual != expected:
            raise ValueError("Inventory mismatch: " + expected["path"])


def component_rows(manifest):
    for name in ("components", "redistributables"):
        yield from manifest.get(name, [])
    for name in ("coordinator", "optionalCoordinator", "decoder"):
        record = manifest.get(name)
        if isinstance(record, dict) and record.get("file"):
            yield record


def verify_native_lineage(source, accepted_pair, source_archive):
    lineage = read_json(relative_file(source, "runtime-lineage.json"))
    if lineage.get("schema") != 2 or lineage.get("source_release_version") != VERSION:
        raise ValueError("Native update requires the reviewed schema-2 runtime lineage for this release")
    if lineage.get("native_pair_products") != accepted_pair or \
            lineage.get("coordinator_renderer_sha256") != accepted_pair["EXO-Runtime/EXO-Renderer.exe"]["sha256"]:
        raise ValueError("Runtime lineage does not identify the reviewed native pair and coordinator pin")
    if "stable_products" in lineage or lineage.get("new_renderer_build_performed_for_this_gui_release") is False:
        raise ValueError("Historical-only runtime lineage remains in the native update")
    for name, expected in (("recipe_archive", RETAINED_RECIPE), ("corresponding_source_archive", source_archive)):
        declared = lineage.get(name)
        if not isinstance(declared, dict) or {key: declared.get(key) for key in expected} != expected:
            raise ValueError("Runtime lineage differs from the reviewed archive identity: " + name)
        if row(source, expected["path"]) != expected:
            raise ValueError("Runtime source/archive bytes differ from the reviewed identity: " + name)
        if not zipfile.is_zipfile(relative_file(source, expected["path"])):
            raise ValueError("Runtime source/archive is not a complete ZIP: " + name)
    return row(source, "runtime-lineage.json")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--verify-only", action="store_true")
    args = parser.parse_args()
    accepted_pair = accepted_native_pair()
    source_archive = accepted_source_archive()
    candidate = args.candidate.resolve(strict=True)
    package = (candidate / "EXOLauncher").resolve(strict=True)
    source = (candidate / "source").resolve(strict=True)
    lock = candidate / ".finalize-candidate.lock"
    with lock.open("x", encoding="utf-8") as stream:
        stream.write(str(os.getpid()))
    try:
        baseline = candidate / "baseline-package-manifest.json"
        if not baseline.is_file():
            baseline = source / "history/v2026.12.04.6/package-manifest.json"
        if digest(baseline) != BASE_PACKAGE_MANIFEST_SHA256:
            raise ValueError("Baseline inventory differs from the reviewed 1.0.3 manifest")
        baseline_rows = {r["path"]: r for r in read_json(baseline)["files"]}
        permitted = set(baseline_rows) | PACKAGE_ADDITIONS
        package_files = inventory(package, {"PACKAGE-MANIFEST.json", "SHA256SUMS.txt"})
        if set(package_files) != permitted:
            raise ValueError("Package allowlist mismatch; missing=" + repr(sorted(permitted - set(package_files))) +
                             "; unexpected=" + repr(sorted(set(package_files) - permitted)))
        source_files = inventory(source, {"source-manifest.json", "SHA256SUMS.txt"}, source=True)
        for relative in source_files:
            if relative.startswith("package/"):
                packaged = relative[len("package/"):]
                if digest(relative_file(source, relative)) != digest(relative_file(package, packaged)):
                    raise ValueError("Editable source/package mismatch: " + packaged)
        lineage_receipt = verify_native_lineage(source, accepted_pair, source_archive)
        for relative, expected in PRESERVED.items():
            if digest(relative_file(package, relative)) != expected:
                raise ValueError("Preserved runtime or entry changed: " + relative)
        for relative, identities in NATIVE_PAIR.items():
            if baseline_rows.get(relative) != {"path": relative, **identities["old"]}:
                raise ValueError("Native pair does not match the accepted 1.0.3 base: " + relative)
            if row(package, relative) != {"path": relative, **accepted_pair[relative]}:
                raise ValueError("Native product differs from its reviewed build: " + relative)
        components_path = package / "Components/manifest.json"
        components = read_json(components_path)
        if components.get("schema") != 3:
            raise ValueError("Expected offline component schema 3")
        renderer_path = "EXO-Runtime/EXO-Renderer.exe"
        coordinator_path = "EXO-Launcher/Warm/EXO Warm Coordinator.exe"
        stable_rows = [r for r in components.get("components", [])
                       if r.get("file") == renderer_path and r.get("edition") == "stable"]
        if len(stable_rows) != 1 or components.get("coordinator", {}).get("file") != coordinator_path:
            raise ValueError("The component catalog must identify the stable renderer and its coordinator")
        # A hash updater must never silently bless changed runtime payloads.
        native_records = {relative: [] for relative in accepted_pair}
        verified_components = set()
        for record in component_rows(components):
            actual = row(package, record["file"])
            relative = record["file"]
            identity = {"bytes": record["bytes"], "sha256": record["sha256"]}
            if relative in accepted_pair:
                native_records[relative].append(record)
                accepted_record = accepted_pair[relative]
                if identity not in (NATIVE_PAIR[relative]["old"], accepted_record):
                    raise ValueError("Unreviewed native component identity: " + relative)
                if args.verify_only and identity != accepted_record:
                    raise ValueError("Native component inventory is stale: " + relative)
                continue
            if actual != baseline_rows.get(relative) or identity != {"bytes": actual["bytes"], "sha256": actual["sha256"]}:
                raise ValueError("Unchanged component differs from its inventory: " + record["file"])
            verified_components.add(relative)
        if any(len(records) != 1 for records in native_records.values()):
            raise ValueError("The component catalog must contain each reviewed native product exactly once")
        # Components outside the reviewed pair remain the original 1.0.3 bytes,
        # including native-folder assets and binaries not named by the catalog.
        for relative, expected in baseline_rows.items():
            if relative in accepted_pair or relative in verified_components or relative == "EXO Launcher.exe":
                continue
            if relative.startswith(("EXO-Runtime/", "EXO-Launcher/Warm/")) or \
                    PurePosixPath(relative).suffix.casefold() in {".exe", ".dll", ".bin"}:
                if row(package, relative) != expected:
                    raise ValueError("Unreviewed runtime/entry replacement: " + relative)
        support = runpy.run_path(str(source / "update_launcher_manifest.py"))["FILES"]
        launcher_rows = []
        for relative in support:
            actual = row(package, relative)
            launcher_rows.append({"file": relative, "bytes": actual["bytes"], "sha256": actual["sha256"]})
        release_path = package / "release.json"
        release = read_json(release_path)
        if release.get("version") != VERSION:
            raise ValueError("Candidate version does not match this finalizer")
        if args.verify_only:
            if components.get("launcherFiles") != launcher_rows:
                raise ValueError("Component launcher inventory is stale")
            if components.get("launcherVersion") != VERSION or components.get("packagingRevision") != PACKAGING_REVISION:
                raise ValueError("Component launcher version/revision is stale")
        else:
            for relative, records in native_records.items():
                records[0].update(accepted_pair[relative])
            components["launcherFiles"] = launcher_rows
            components["launcherVersion"] = VERSION
            components["packagingRevision"] = PACKAGING_REVISION
            write_json(components_path, components)
            release["launcher_sha256"] = digest(package / "EXO Launcher.exe")
            release["entry_sha256"] = PRESERVED["EXO.exe"]
            release.pop("unchanged_runtime_products", None)
            release["updated_native_products"] = NATIVE_PAIR
            release["remaining_runtime_components_preserved"] = True
            write_json(release_path, release)
        if release.get("launcher_sha256") != digest(package / "EXO Launcher.exe"):
            raise ValueError("Release metadata does not identify the assembled GUI")
        if release.get("entry_sha256") != PRESERVED["EXO.exe"] or release.get("updated_native_products") != NATIVE_PAIR or \
                release.get("remaining_runtime_components_preserved") is not True or "unchanged_runtime_products" in release:
            raise ValueError("Release metadata does not identify the reviewed native pair and preserved entry/components")
        if args.verify_only:
            package_manifest = read_json(package / "PACKAGE-MANIFEST.json")
            source_manifest = read_json(source / "source-manifest.json")
            if {r["path"] for r in package_manifest["files"]} != set(package_files):
                raise ValueError("Package manifest coverage differs from package contents")
            if {r["path"] for r in source_manifest["files"]} != set(source_files):
                raise ValueError("Source manifest coverage differs from editable source contents")
        else:
            package_manifest = {"schema": 1, "version": VERSION,
                "files": [row(package, p) for p in package_files],
                "inventory_excludes": ["PACKAGE-MANIFEST.json", "SHA256SUMS.txt"],
                "scope": "Complete clean Windows package; no selected installation, personal cache, saves or runtime logs."}
            source_manifest = {"schema": 1, "version": VERSION,
                "files": [row(source, p) for p in source_files],
                "inventory_excludes": ["source-manifest.json", "SHA256SUMS.txt"],
                "scope": "Editable launcher/support source, fixture tests, and corresponding native source/rebuild provenance.",
                "contains_compiled_products": False, "contains_game_data": False,
                "source_only_not_a_runnable_offline_package": True}
            write_json(package / "PACKAGE-MANIFEST.json", package_manifest)
            write_json(source / "source-manifest.json", source_manifest)
        for root, manifest_name, manifest in ((package, "PACKAGE-MANIFEST.json", package_manifest),
                                               (source, "source-manifest.json", source_manifest)):
            verify_rows(root, manifest["files"])
            checksum_rows = manifest["files"] + [row(root, manifest_name)]
            sums = "".join(r["sha256"] + "  " + r["path"] + "\n"
                           for r in sorted(checksum_rows, key=lambda r: r["path"]))
            if args.verify_only:
                if (root / "SHA256SUMS.txt").read_text(encoding="utf-8") != sums:
                    raise ValueError("Checksum coverage is stale: " + root.name)
            else:
                write(root / "SHA256SUMS.txt", sums.encode("utf-8"))
        receipt = {"version": VERSION, "verified": True, "package_files": len(package_files),
            "source_files": len(source_files), "runtime_payloads_preserved": False,
            "updated_native_products": NATIVE_PAIR, "remaining_runtime_components_preserved": True,
            "runtime_lineage": lineage_receipt, "corresponding_source_archive": source_archive,
            "gameplay_validation": release.get("validation", False),
            "validation_status": release.get("validation_status", "unspecified"),
            "package_manifest_sha256": digest(package / "PACKAGE-MANIFEST.json"),
            "source_manifest_sha256": digest(source / "source-manifest.json"),
            "components_manifest_sha256": digest(components_path),
            "launcher_sha256": digest(package / "EXO Launcher.exe")}
        if not args.verify_only:
            write_json(candidate / "finalization-receipt.json", receipt)
        print(json.dumps(receipt, indent=2))
    finally:
        lock.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
