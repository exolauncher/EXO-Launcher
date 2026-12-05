"""Exercise archive/inventory plumbing with disposable synthetic product metadata.

No native executable is built or run. No generated fixture archive is retained.
Run with --native-source pointing to the final directory containing sources/.
"""
import argparse
import hashlib
import json
from pathlib import Path, PureWindowsPath
import runpy
import shutil
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-source", type=Path, required=True)
    parser.add_argument("--result", type=Path)
    args = parser.parse_args()
    source = Path(__file__).resolve().parent.parent
    script = source / "release-tools/prepare_release.py"
    ns = {"__file__": str(script), "__name__": "packaging_fixture"}
    exec(compile(script.read_text(encoding="utf-8"), str(script), "exec"), ns)
    checks = []
    with tempfile.TemporaryDirectory(prefix="exo-packaging-fixture-") as raw:
        temp = Path(raw)
        inputs = temp / "inputs"
        inputs.mkdir()
        (inputs / "one.txt").write_text("known bytes", encoding="utf-8")
        rows = ns["inventory"](inputs)
        ns["verify_rows"](inputs, rows, complete=True)
        (inputs / "one.txt").write_text("changed bytes", encoding="utf-8")
        try:
            ns["verify_rows"](inputs, rows, complete=True)
        except ValueError:
            checks.append("Changed inventoried source bytes rejected")
        else:
            raise AssertionError("Changed source accepted")
        (inputs / "one.txt").write_text("known bytes", encoding="utf-8")
        (inputs / "extra.txt").write_text("unlisted", encoding="utf-8")
        try:
            ns["verify_rows"](inputs, rows, complete=True)
        except ValueError:
            checks.append("Unlisted source file rejected")
        else:
            raise AssertionError("Unlisted source accepted")
        try:
            ns["safe"](inputs, "../outside")
        except ValueError:
            checks.append("Parent traversal rejected")
        else:
            raise AssertionError("Traversal accepted")
        copied = temp / "candidate/source"
        shutil.copytree(source, copied)
        ns["SOURCE"] = copied
        evidence = temp / "evidence"
        evidence.mkdir()
        inventories = {}
        receipts = {}
        pair = {path: {"bytes": 123, "sha256": str(i) * 64}
                for i, path in enumerate(ns["BASE_PAIR"], 1)}
        for variant in ("stable", "warm"):
            # This is the real Windows Path ordering, deliberately different
            # from the public adapter's case-sensitive string-path ordering.
            rows = sorted(ns["inventory"](args.native_source / "sources" / variant),
                          key=lambda row: PureWindowsPath(row["path"]))
            if rows == sorted(rows, key=lambda row: row["path"]):
                raise AssertionError("Fixture must exercise a noncanonical Windows inventory order")
            inventory_path = evidence / (variant + "-source-inventory.json")
            ns["write_json"](inventory_path, rows)
            tree = ns["tree_hash"](rows)
            inventory_hash = ns["sha"](inventory_path)
            inventories[variant] = rows
            receipts[variant] = {
                "exit_code": 0, "accepted": True, "command": ["synthetic-fixture-only", "build"],
                "_receipt_sha256": "f" * 64, "source_tree_sha256": tree,
                "source_inventory_sha256": inventory_hash, "source_reverified_after_execution": True,
                "source_tree_sha256_after": tree, "source_inventory_sha256_after": inventory_hash,
                "runner_sha256": ns["BUILD_RUNNER_SHA256"],
                "coordinator_renderer_sha256": pair[ns["RENDERER"]]["sha256"] if variant == "warm" else None}
        archive_record, provenance, members = ns["native_archive"](
            temp / "candidate", args.native_source, inventories, receipts, pair,
            {"fixture_only": True, "release_qualified": False}, evidence)
        archive = copied / archive_record["path"]
        unpacked = temp / "unpacked"
        import zipfile
        with zipfile.ZipFile(archive) as z:
            expected = json.loads(z.read("archive-files.json"))
            assert len(z.infolist()) == members == len(expected) + 1
            for row in expected:
                data = z.read(row["path"])
                assert len(data) == row["bytes"] and hashlib.sha256(data).hexdigest() == row["sha256"]
            for variant in inventories:
                public_rows = json.loads(z.read("provenance/" + variant + "-public-inventory.json"))
                assert public_rows == sorted(inventories[variant], key=lambda row: row["path"])
                assert z.read("provenance/" + variant + "-build-inventory.json") == (
                    evidence / (variant + "-source-inventory.json")).read_bytes()
            assert json.loads(z.read("qa-receipt.json"))["fixture_only"] is True
            z.extractall(unpacked)  # This archive was just built from validated owned inputs.
        checks.append("Every native archive member hash, canonical public inventory and original Windows build inventory verified")
        rebuild = runpy.run_path(str(unpacked / "Rebuild-Native.py"))
        for variant in inventories:
            target, got_hash = rebuild["materialize"](variant, temp / "rebuild-work")
            assert got_hash == ns["tree_hash"](inventories[variant])
            ns["verify_rows"](target, inventories[variant], complete=True)
        checks.append("Actual retained rebuild adapter materializes both Windows-ordered input variants successfully")
        summary = {"schema": 1, "passed": True, "checks": checks,
                   "fixture_archive_members": members, "source_files": {v: len(r) for v, r in inventories.items()},
                   "source_tree_sha256": {v: ns["tree_hash"](r) for v, r in inventories.items()},
                   "scope": "Disposable synthetic-product archive fixture only; no Windows native execution, real product qualification or publication"}
    summary["synthetic_fixture_deleted"] = True
    if args.result:
        args.result.parent.mkdir(parents=True, exist_ok=True)
        args.result.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
