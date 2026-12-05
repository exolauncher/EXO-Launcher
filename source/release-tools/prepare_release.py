"""Assemble EXO 1.0.4 from reviewed products and exact build inputs, without publishing.

This script is part of the editable source. It requires the integration owner's
actual build receipts and QA summaries; it never infers gameplay success from a
successful build. It copies only inventoried files from the clean 1.0.3 package.
"""
import argparse
import ast
import difflib
import hashlib
import json
from pathlib import Path, PurePosixPath
import pprint
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

sys.dont_write_bytecode = True
SOURCE = Path(__file__).resolve().parent.parent
VERSION = "2026.12.05.1"
PUBLIC_VERSION = "1.0.4"
BASE_VERSION = "2026.12.04.6"
BASE_PACKAGE_MANIFEST_SHA256 = "bb23cf2264144cec5454823f4d1dbe52b09d02490542864423abf51d15c9eac7"
BUILD_RUNNER_SHA256 = "f55a923c7f2ffaeaddaf634a48a215eb288239b2db203989061764683871ae8b"
OLD_NATIVE_ARCHIVE = {
    "path": "Runtime-build-recipe/EXO-Native-Source-v2026.12.04.6.zip",
    "bytes": 8882222,
    "sha256": "ac524c49fd3b98c6f15fc24c4d55d1d0b5c91973af1bf808b80c7787f91d399d",
}
BASE_PAIR = {
    "EXO-Runtime/EXO-Renderer.exe": {
        "bytes": 16140800,
        "sha256": "d3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3",
    },
    "EXO-Launcher/Warm/EXO Warm Coordinator.exe": {
        "bytes": 4123136,
        "sha256": "a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8",
    },
}
RENDERER, COORDINATOR = BASE_PAIR
PORTS = [
    {"repository": "https://github.com/tyr0nsur/Darner",
     "commit": "7a6fb1df4287270807586ab5d1eaebcba7c265dd",
     "scope": "Guarded pixel quad reads include helper lanes; EXO cache identity and regression tests adapted",
     "license": "GPL-3.0-or-later"},
    {"repository": "https://github.com/tyr0nsur/Darner",
     "commit": "083918931eba6337bc6df3d6517df0ce32a9a97d",
     "scope": "Exact streamed alias completion notifications, adapted to EXO's existing memory/guard backend",
     "license": "GPL-3.0-or-later"},
]


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def identity(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError("Required ordinary file missing: " + str(path))
    return {"bytes": path.stat().st_size, "sha256": sha(path)}


def safe(root, relative):
    p = PurePosixPath(relative)
    if not relative or p.is_absolute() or ".." in p.parts or "\\" in relative or ":" in relative:
        raise ValueError("Invalid inventory path: " + relative)
    path = root.joinpath(*p.parts)
    if path.is_symlink() or not path.resolve().is_relative_to(root.resolve()):
        raise ValueError("Redirected inventory path: " + relative)
    return path


def record(root, relative):
    return {"path": relative, **identity(safe(root, relative))}


def inventory(root):
    rows = []
    for p in sorted(root.rglob("*")):
        if p.is_symlink():
            raise ValueError("Redirected source item: " + str(p))
        if p.is_file():
            rows.append(record(root, p.relative_to(root).as_posix()))
    return sorted(rows, key=lambda r: r["path"])


def tree_hash(rows):
    h = hashlib.sha256()
    for row in sorted(rows, key=lambda r: r["path"]):
        h.update(row["path"].encode("utf-8") + b"\0" + bytes.fromhex(row["sha256"]))
    return h.hexdigest()


def verify_rows(root, rows, complete=False):
    names = [r["path"] for r in rows]
    if len({p.casefold() for p in names}) != len(names):
        raise ValueError("Duplicate inventory path")
    for r in rows:
        if record(root, r["path"]) != r:
            raise ValueError("Inventory mismatch: " + r["path"])
    if complete and inventory(root) != sorted(rows, key=lambda r: r["path"]):
        raise ValueError("Source inventory coverage differs from the build inputs")


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8", newline="\n")


def bind_python(path, name, value):
    text = path.read_text(encoding="utf-8")
    nodes = [n for n in ast.parse(text).body if isinstance(n, ast.Assign)
             and any(isinstance(t, ast.Name) and t.id == name for t in n.targets)]
    if len(nodes) != 1:
        raise ValueError("Expected one literal binding: " + name)
    n = nodes[0]
    lines = text.splitlines(keepends=True)
    lines[n.lineno - 1:n.end_lineno] = [name + " = " + pprint.pformat(value, sort_dicts=False, width=110) + "\n"]
    path.write_text("".join(lines), encoding="utf-8", newline="\n")


def zip_files(path, root, rows, prefix=""):
    temporary = path.with_suffix(path.suffix + ".part")
    if temporary.exists() or path.exists():
        raise ValueError("Archive already exists; preserve it and use a fresh candidate/output: " + str(path))
    path.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(temporary, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for row in sorted(rows, key=lambda r: r["path"]):
            if record(root, row["path"]) != row:
                raise ValueError("Archive input changed: " + row["path"])
            info = zipfile.ZipInfo(prefix + row["path"], (2026, 12, 5, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o100644 << 16
            z.writestr(info, safe(root, row["path"]).read_bytes())
    with zipfile.ZipFile(temporary) as z:
        if z.testzip() is not None or len(z.infolist()) != len(rows):
            raise ValueError("Archive verification failed")
    temporary.replace(path)


def public_build(receipt, variant, product):
    command = list(receipt.get("command", []))
    if command:
        command[0] = "cargo"
    return {"phase": variant, "started_utc": receipt.get("started_utc"),
            "finished_utc": receipt.get("finished_utc"), "exit_code": receipt["exit_code"],
            "accepted": receipt["accepted"], "command": command, "product": product,
            "receipt_sha256": receipt.pop("_receipt_sha256"),
            "source_tree_sha256": receipt["source_tree_sha256"],
            "source_inventory_sha256": receipt["source_inventory_sha256"],
            "source_reverified_after_execution": receipt["source_reverified_after_execution"],
            "source_tree_sha256_after": receipt["source_tree_sha256_after"],
            "source_inventory_sha256_after": receipt["source_inventory_sha256_after"],
            "runner_sha256": receipt["runner_sha256"],
            "coordinator_renderer_sha256": receipt.get("coordinator_renderer_sha256")}


def native_archive(candidate, source_root, inventories, receipts, pair, native_qa, evidence):
    old_zip = SOURCE / OLD_NATIVE_ARCHIVE["path"]
    if identity(old_zip) != {k: OLD_NATIVE_ARCHIVE[k] for k in ("bytes", "sha256")}:
        raise ValueError("Retained 1.0.3 native source archive changed")
    with tempfile.TemporaryDirectory(prefix="native-source-", dir=candidate) as temp:
        temp = Path(temp)
        old = temp / "base"
        new = temp / "new"
        old.mkdir(); new.mkdir()
        with zipfile.ZipFile(old_zip) as z:
            names = [m.filename for m in z.infolist()]
            if len({n.casefold() for n in names}) != len(names):
                raise ValueError("Duplicate archived source path")
            for member in z.infolist():
                destination = safe(old, member.filename.rstrip("/"))
                if member.is_dir():
                    destination.mkdir(parents=True, exist_ok=True)
                else:
                    destination.parent.mkdir(parents=True, exist_ok=True)
                    destination.write_bytes(z.read(member))
        old_inventory = read(old / "archive-files.json")
        if isinstance(old_inventory, dict):
            old_inventory = old_inventory["files"]
        verify_rows(old, old_inventory)
        shutil.copytree(old / "recipe", new / "recipe")
        shutil.copyfile(old / "LICENSE", new / "LICENSE")
        shutil.copytree(old / "patches", new / "patches")
        historical = new / "history" / ("v" + BASE_VERSION)
        historical.mkdir(parents=True)
        for name in ("README.md", "qa-receipt.json", "archive-files.json"):
            shutil.copyfile(old / name, historical / name)
        shutil.copytree(old / "provenance", historical / "provenance")
        provenance = {"schema": 2, "source_release_version": VERSION,
                      "base_release_version": BASE_VERSION, "base_source_archive": OLD_NATIVE_ARCHIVE,
                      "upstream": read(old / "provenance/source-to-products.json")["upstream"],
                      "adapted_commits": PORTS, "sources": {}, "builds": {},
                      "native_pair_products": pair, "coordinator_renderer_sha256": pair[RENDERER]["sha256"],
                      "qualification": "Build correspondence and supplied native QA; runtime qualification is in the outer launcher release."}
        for variant, relative in (("stable", RENDERER), ("warm", COORDINATOR)):
            current = source_root / "sources" / variant
            shutil.copytree(current, new / "sources" / variant)
            rows = inventories[variant]
            verify_rows(new / "sources" / variant, rows, complete=True)
            # Keep the Windows build's exact JSON/hash separately. The public
            # rebuild adapter compares canonical case-sensitive path order.
            public_inventory = "provenance/" + variant + "-public-inventory.json"
            write_json(new / public_inventory, sorted(rows, key=lambda r: r["path"]))
            build_inventory = "provenance/" + variant + "-build-inventory.json"
            shutil.copyfile(evidence / (variant + "-source-inventory.json"), new / build_inventory)
            if sha(new / build_inventory) != receipts[variant]["source_inventory_sha256"]:
                raise ValueError("Build source inventory changed during archival: " + variant)
            old_rows = read(old / "provenance" / (variant + "-public-inventory.json"))
            previous = {r["path"]: r for r in old_rows}
            changed = [r for r in rows if previous.get(r["path"]) != r]
            if set(previous) != {r["path"] for r in rows}:
                raise ValueError("This reviewed narrow release must retain the native source file set")
            diff = []
            for row in changed:
                rel = row["path"]
                before = (old / "sources" / variant / rel).read_text(encoding="utf-8").splitlines(keepends=True)
                after = (current / rel).read_text(encoding="utf-8").splitlines(keepends=True)
                diff.extend(difflib.unified_diff(before, after, fromfile="a/" + rel, tofile="b/" + rel))
            patch = "patches/release-1.0.4-" + variant + ".patch"
            (new / patch).write_text("".join(diff), encoding="utf-8", newline="\n")
            provenance["sources"][variant] = {
                "files": len(rows), "bytes": sum(r["bytes"] for r in rows), "tree_sha256": tree_hash(rows),
                "base_tree_sha256": tree_hash(old_rows), "inventory": public_inventory,
                "public_inventory_identity": record(new, public_inventory), "build_inventory_identity": record(new, build_inventory),
                "changed_files": [r["path"] for r in changed], "patch": record(new, patch)}
            provenance["builds"][variant] = public_build(receipts[variant], variant, {"path": relative, **pair[relative]})
        recipe = (old / "Rebuild-Native.py").read_text(encoding="utf-8").replace(BASE_VERSION, VERSION)
        (new / "Rebuild-Native.py").write_text(recipe, encoding="utf-8", newline="\n")
        shutil.copyfile(SOURCE / "release-tools/NATIVE-SOURCE-README.md", new / "README.md")
        write_json(new / "provenance/source-to-products.json", provenance)
        write_json(new / "qa-receipt.json", native_qa)
        rows = inventory(new)
        write_json(new / "archive-files.json", rows)
        rows.append(record(new, "archive-files.json"))
        relative = "Runtime-build-recipe/EXO-Native-Source-v" + VERSION + ".zip"
        zip_files(SOURCE / relative, new, rows)
        return record(SOURCE, relative), provenance, len(rows)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--base-package", type=Path, required=True)
    p.add_argument("--native-source", type=Path, required=True, help="Final verified tree containing sources/stable and sources/warm")
    p.add_argument("--evidence", type=Path, required=True, help="Contains stable/warm-source-inventory.json from the actual Windows build")
    p.add_argument("--stable-receipt", type=Path, required=True)
    p.add_argument("--warm-receipt", type=Path, required=True)
    p.add_argument("--products", type=Path, required=True)
    p.add_argument("--gui", type=Path, required=True)
    p.add_argument("--gui-identity", type=Path, required=True, help="Reviewed JSON object with bytes and sha256")
    p.add_argument("--native-qa", type=Path, required=True, help="Sanitized native QA receipt; never inferred from build success")
    p.add_argument("--runtime-qa", type=Path, required=True, help="Sanitized current qa-summary.json, including explicit qualification status")
    p.add_argument("--output", type=Path, required=True)
    a = p.parse_args()
    candidate = SOURCE.parent
    package = candidate / "EXOLauncher"
    base = a.base_package.resolve(strict=True)
    output = a.output.resolve()
    if package.exists():
        raise ValueError("Use a fresh staged candidate: EXOLauncher already exists")
    if output == candidate or output.is_relative_to(SOURCE) or output.is_relative_to(package):
        raise ValueError("Output must be outside distributable source/package")
    if output.exists() and (not output.is_dir() or any(output.iterdir())):
        raise ValueError("Use a fresh empty output directory so the asset receipt cannot include old artifacts")
    if any(output == root.resolve() or output.is_relative_to(root.resolve())
           for root in (base, a.products, a.native_source, a.evidence)):
        raise ValueError("Output must be outside the supplied inputs")
    if sha(base / "PACKAGE-MANIFEST.json") != BASE_PACKAGE_MANIFEST_SHA256:
        raise ValueError("Baseline inventory differs from the reviewed 1.0.3 manifest")
    old_manifest = read(base / "PACKAGE-MANIFEST.json")
    if old_manifest.get("version") != BASE_VERSION:
        raise ValueError("The clean 1.0.3 / 2026.12.04.6 package is required")
    verify_rows(base, old_manifest["files"])
    old = {r["path"]: r for r in old_manifest["files"]}
    for relative, accepted in BASE_PAIR.items():
        if old.get(relative) != {"path": relative, **accepted}:
            raise ValueError("Base native pair differs from published 1.0.3")
    pair, receipts, inventories = {}, {}, {}
    for variant, relative, receipt_path in (("stable", RENDERER, a.stable_receipt), ("warm", COORDINATOR, a.warm_receipt)):
        receipt = read(receipt_path)
        if receipt.get("phase") != variant or receipt.get("finished") is not True or receipt.get("accepted") is not True or receipt.get("exit_code") != 0:
            raise ValueError("A completed accepted native build receipt is required: " + variant)
        product = identity(safe(a.products, relative))
        if product != {key: receipt.get("product", {}).get(key) for key in ("bytes", "sha256")} or product == BASE_PAIR[relative]:
            raise ValueError("Product differs from the reviewed changed build: " + variant)
        inventory_path = a.evidence / (variant + "-source-inventory.json")
        rows = read(inventory_path)
        verify_rows(a.native_source / "sources" / variant, rows, complete=True)
        if receipt.get("source_tree_sha256") != tree_hash(rows) or receipt.get("source_inventory_sha256") != sha(inventory_path):
            raise ValueError("Build receipt does not bind the exact supplied source tree/inventory: " + variant)
        if (receipt.get("source_reverified_after_execution") is not True
                or receipt.get("source_tree_sha256_after") != tree_hash(rows)
                or receipt.get("source_inventory_sha256_after") != sha(inventory_path)
                or receipt.get("runner_sha256") != BUILD_RUNNER_SHA256):
            raise ValueError("Build receipt lacks matching post-build source verification or reviewed runner identity: " + variant)
        receipt["_receipt_sha256"] = sha(receipt_path)
        pair[relative], receipts[variant], inventories[variant] = product, receipt, rows
    if receipts["warm"].get("coordinator_renderer_sha256") != pair[RENDERER]["sha256"]:
        raise ValueError("Warm coordinator build receipt does not pin this renderer")
    gui_identity = read(a.gui_identity)
    if gui_identity != identity(a.gui):
        raise ValueError("GUI bytes differ from the reviewed rebuild identity")
    native_qa, runtime_qa = read(a.native_qa), read(a.runtime_qa)
    if runtime_qa.get("version") != VERSION or type(runtime_qa.get("rendering_or_gameplay_qualification")) is not bool or not runtime_qa.get("qualification_status"):
        raise ValueError("Current explicit runtime qualification summary required")
    if native_qa.get("source_release_version", native_qa.get("version")) != VERSION:
        raise ValueError("Native QA receipt is for another release")
    if native_qa.get("native_pair_products") != pair or native_qa.get("source_tree_sha256") != {
            variant: tree_hash(rows) for variant, rows in inventories.items()}:
        raise ValueError("Native QA must identify this exact pair and both verified source trees")
    if runtime_qa["rendering_or_gameplay_qualification"] and runtime_qa.get("native_pair_products") != pair:
        raise ValueError("A qualified runtime summary must identify this exact native pair")
    for summary in (native_qa, runtime_qa):
        if re.search(r"[A-Za-z]:\\\\Users\\\\|/Users/|/home/", json.dumps(summary)):
            raise ValueError("Use a sanitized public QA summary; keep private host paths in retained evidence")
    # All products, input trees and supplied QA have been checked before staging.
    archive, provenance, members = native_archive(candidate, a.native_source, inventories, receipts, pair, native_qa, a.evidence)
    package.mkdir()
    for row in old_manifest["files"]:
        target = safe(package, row["path"])
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(safe(base, row["path"]), target)
    shutil.copyfile(base / "PACKAGE-MANIFEST.json", candidate / "baseline-package-manifest.json")
    history = SOURCE / "history" / ("v" + BASE_VERSION)
    shutil.copyfile(base / "PACKAGE-MANIFEST.json", history / "package-manifest.json")
    shutil.copyfile(base / "release.json", history / "package-release.json")
    for path in (SOURCE / "package").rglob("*"):
        if path.is_file():
            target = package / path.relative_to(SOURCE / "package")
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, target)
    for relative in pair:
        shutil.copyfile(safe(a.products, relative), safe(package, relative))
    shutil.copyfile(a.gui, package / "EXO Launcher.exe")
    if identity(package / "EXO Launcher.exe") != gui_identity:
        raise ValueError("GUI changed between verification and staging")
    for name in ("README-INSTALL.txt", "SOURCE-README.md"):
        target = package / name
        if target.is_file():
            text = target.read_text(encoding="utf-8-sig").replace(BASE_VERSION, VERSION).replace("1.0.3", PUBLIC_VERSION)
            target.write_text(text, encoding="utf-8", newline="\n")
    (package / "README.md").write_text(
        "# EXO Launcher " + PUBLIC_VERSION + " / " + VERSION + "\n\n"
        "Qualification status: **" + runtime_qa["qualification_status"] + "**.\n\n"
        "Extract the complete Windows ZIP into its own launcher folder. Open EXO Setup.cmd to select "
        "the complete game installation, then open EXO.exe. Keep the renderer and its matching warm "
        "coordinator together. Read RELEASE-NOTES.md for changes and limits, README-CRASH-REPORTS.md "
        "for retained failure evidence, and README-PERSISTENT-CACHE.md for preparation reuse.\n\n"
        "Choose Xbox Series S or Xbox Series X in the launcher before Play or Warm shaders. "
        "The choice is remembered and defaults to Series S. Conflicting console/output options "
        "align with the selected profile, with a recoverable settings backup when needed. "
        "Normal Play and Warm honor saved frame-generation, FPS and other F1 graphics choices. "
        "F1 saves use the persistent graphics file and survive closing or restarting.\n\n"
        "Existing 1.0.3 installations can use the separate reviewed update ZIP. The updater verifies "
        "the exact old/new pair, stages backups, and preserves personal settings, selected game folder, "
        "saves and cache. Keep the existing working release and update backup for recovery.\n\n"
        "Corresponding editable source is EXO-Launcher-Source-v" + VERSION + ".zip. It contains both "
        "native source variants, build provenance, licenses and the supplied QA record. The renderer "
        "has a new shader identity; compatible cached data is retained and required preparation may "
        "run again. No universal elimination of scene loading or performance improvement is asserted.\n",
        encoding="utf-8", newline="\n")
    shutil.copyfile(SOURCE / "RELEASE-NOTES.md", package / "RELEASE-NOTES.md")
    notices = package / "THIRD-PARTY-NOTICES.txt"
    extra = "\nEXO 1.0.4 source adaptations (GPL-3.0-or-later):\n" + "\n".join(
        r["repository"] + "/commit/" + r["commit"] + " — " + r["scope"] for r in PORTS) + "\n"
    notices.write_text(notices.read_text(encoding="utf-8-sig") + extra, encoding="utf-8", newline="\n")
    shutil.copyfile(notices, SOURCE / "THIRD-PARTY-NOTICES.txt")
    native = {relative: {"old": BASE_PAIR[relative], "new": pair[relative]} for relative in BASE_PAIR}
    for relative in ("finalize_candidate.py", "update-tools/build_update.py"):
        bind_python(SOURCE / relative, "NATIVE_PAIR", native)
    bind_python(SOURCE / "finalize_candidate.py", "CORRESPONDING_SOURCE_ARCHIVE", archive)
    installer = SOURCE / "update-tools/Apply-EXO-Update.ps1"
    text = installer.read_text(encoding="utf-8-sig")
    rows = [{"path": rel, "old_bytes": BASE_PAIR[rel]["bytes"], "old_sha256": BASE_PAIR[rel]["sha256"], **pair[rel]} for rel in BASE_PAIR]
    text, count = re.subn(r"(?ms)^\$nativePairIdentityJson = @'\n(.*?)\n'@$", lambda m: "$nativePairIdentityJson = @'\n" + json.dumps(rows, indent=2) + "\n'@", text)
    if count != 1:
        raise ValueError("Expected one reviewed installer pair literal")
    installer.write_text(text, encoding="utf-8", newline="\r\n")
    lineage = read(SOURCE / "runtime-lineage.json")
    lineage.update(scope="Reviewed native pair and exact corresponding source; supplied runtime qualification is separate", native_pair_products=pair,
                   coordinator_renderer_sha256=pair[RENDERER]["sha256"], corresponding_source_archive=archive,
                   native_source_review={"archive_members": members, "verified_inventory_rows": members - 1,
                                        "provenance_member": "provenance/source-to-products.json", "qa_member": "qa-receipt.json", "native_build_only": True},
                   adapted_commits=PORTS)
    write_json(SOURCE / "runtime-lineage.json", lineage)
    write_json(SOURCE / "qa-summary.json", runtime_qa)
    release = {"schema": 2, "version": VERSION, "public_version": PUBLIC_VERSION,
               "validation": runtime_qa["rendering_or_gameplay_qualification"], "validation_status": runtime_qa["qualification_status"],
               "base_version": BASE_VERSION, "notes": "RELEASE-NOTES.md", "source_archive": "EXO-Launcher-Source-v" + VERSION + ".zip"}
    write_json(package / "release.json", release)
    subprocess.run([sys.executable, str(SOURCE / "finalize_candidate.py"), str(candidate)], check=True)
    subprocess.run([sys.executable, str(SOURCE / "finalize_candidate.py"), str(candidate), "--verify-only"], check=True)
    subprocess.run([sys.executable, str(SOURCE / "update-tools/build_update.py"), "--candidate", str(candidate), "--base-package", str(base), "--output", str(output)], check=True)
    rows = read(package / "PACKAGE-MANIFEST.json")["files"] + [record(package, p) for p in ("PACKAGE-MANIFEST.json", "SHA256SUMS.txt")]
    full = output / ("EXO-Launcher-Windows-x64-v" + VERSION + ".zip")
    zip_files(full, package, rows, "EXOLauncher/")
    artifacts = [{"file": p.name, **identity(p)} for p in sorted(output.glob("*.zip"))]
    sums = output / "SHA256SUMS.txt"
    sums.write_text("".join(r["sha256"] + "  " + r["file"] + "\n" for r in artifacts), encoding="utf-8", newline="\n")
    artifacts.append({"file": sums.name, **identity(sums)})
    write_json(output / "release-assets.json", {"schema": 1, "version": VERSION, "public_version": PUBLIC_VERSION,
               "qualified": release["validation"], "qualification_status": release["validation_status"], "artifacts": artifacts,
               "native_pair_products": pair, "coordinator_renderer_sha256": pair[RENDERER]["sha256"], "gui": gui_identity,
               "scope": "Private assembled artifacts only. No install, game launch, GitHub upload, tag or publication performed."})
    print(json.dumps({"candidate": str(candidate), "output": str(output), "artifacts": artifacts, "published": False}, indent=2))


if __name__ == "__main__":
    main()
