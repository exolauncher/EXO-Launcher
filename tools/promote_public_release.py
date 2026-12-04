"""Prepare EXO Launcher 1.0.2 from the sealed .5 acceptance, without publishing.

Creates fresh output only. Native mode reads the accepted complete private ZIP;
bootstrap mode reconstructs its exact member bytes from the pinned .4 ZIP and
sealed .5 overlay. GUI, entry, runtime, source and script bytes cannot change.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
import sys
import zipfile
import zlib

VERSION = '2026.12.04.5'
TAG = '1.0.2'
REPOSITORY = 'exolauncher/EXO-Launcher'
BASE_SHA = '0543e893c1fb200b623baeb900c28efd086c46bc9a33a576562392e17b1470f9'
ACCEPTANCE_SHA = 'b47f05bc9c229b381904521586d328385032729bec2c31f80a64f4310f691281'
ASSETS = {
    'full': ('EXO-Launcher-Windows-x64-v2026.12.04.5.zip', '344c5d2cc79addfab239d2232842c5e5f363693929c534d484129b9742b6db49'),
    'source': ('EXO-Launcher-Source-v2026.12.04.5.zip', '4f753a841066c0212ea5521510d2747a23059d4d4740e331f994760eac3bee84'),
    'update': ('EXO-Launcher-Update-v2026.12.04.4-to-v2026.12.04.5.zip', '2266ed5d03d1bdca2e837f74bfb703945737873aefeb08203a129863bc35e1b2'),
}
FULL_ALLOWED = {'README.md', 'release.json', 'PACKAGE-MANIFEST.json', 'SHA256SUMS.txt'}
SOURCE_ALLOWED = {'README.md', 'PUBLICATION-NOTES.md', 'source-manifest.json', 'SHA256SUMS.txt'}
STABLE_GUI_SHA = '2b4c7b377d8ced85a116d4ec31741ad1cc0c16c236ca66c6fee0c443e1121f2c'
STALE_ROOT_ZIP = 'EXO-Launcher-Windows-x64-v2026.12.03.1 (1).zip'


def sha(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def read(path):
    def unique(pairs):
        out = {}
        for key, value in pairs:
            if key in out:
                raise ValueError('Duplicate JSON key: ' + key)
            out[key] = value
        return out
    return json.loads(Path(path).read_text(encoding='utf-8-sig'), object_pairs_hook=unique)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding='utf-8', newline='\n')


def save(path, data):
    write(path, json.dumps(data, indent=2) + '\n')


def safe(name):
    if not isinstance(name, str) or not name or '\\' in name:
        raise ValueError('Unsafe relative path')
    for part in name.split('/'):
        if (part in ('', '.', '..') or part[-1:] in ('.', ' ') or any(ord(c) < 32 or c in '<>:"|?*' for c in part)
                or re.fullmatch(r'(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?', part, re.I)):
            raise ValueError('Unsafe relative path: ' + name)
    return name


def ordinary(path):
    if path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction()) or not path.is_file():
        raise ValueError('Expected an ordinary file: ' + str(path))
    return path


def checked(path, digest):
    if sha(ordinary(path)) != digest:
        raise ValueError('Pinned input changed: ' + path.name)
    return path


def inventory(root):
    rows = []
    for path in root.rglob('*'):
        if path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction()):
            raise ValueError('Link in prepared content')
        if path.is_file():
            rows.append({'path': safe(path.relative_to(root).as_posix()), 'bytes': path.stat().st_size, 'sha256': sha(path)})
    rows.sort(key=lambda row: row['path'])
    if len({r['path'].casefold() for r in rows}) != len(rows):
        raise ValueError('Case-insensitive path collision')
    return rows


def mapping(rows):
    result = {}
    for row in rows:
        name = safe(row['path'])
        if name in result:
            raise ValueError('Duplicate inventory entry')
        result[name] = {'path': name, 'bytes': row['bytes'], 'sha256': row['sha256']}
    return result


def extract(path, destination, prefix):
    destination.mkdir()
    with zipfile.ZipFile(path) as archive:
        items = archive.infolist()
        if len(items) > 4096 or sum(i.file_size for i in items) > 1024 ** 3:
            raise ValueError('Unexpected package bounds')
        seen = set()
        for item in items:
            name = safe(item.filename.rstrip('/'))
            if name.casefold() in seen or stat.S_ISLNK(item.external_attr >> 16) or item.flag_bits & 1:
                raise ValueError('Duplicate, linked or encrypted archive member')
            seen.add(name.casefold())
            if prefix:
                if not name.startswith(prefix + '/'):
                    raise ValueError('Unexpected archive prefix')
                name = name[len(prefix) + 1:]
            if item.is_dir():
                continue
            target = destination / safe(name)
            target.parent.mkdir(parents=True, exist_ok=True)
            with archive.open(item) as incoming, target.open('xb') as outgoing:
                shutil.copyfileobj(incoming, outgoing, 1024 * 1024)


def validate_catalog(root, name):
    document = read(root / name)
    expected = mapping(document['files'])
    actual = mapping(inventory(root))
    excluded = {name, 'SHA256SUMS.txt'}
    if document.get('version') != VERSION or set(document['inventory_excludes']) != excluded:
        raise ValueError('Wrong internal catalog scope')
    if expected != {key: value for key, value in actual.items() if key not in excluded}:
        raise ValueError('Internal file catalog differs')
    sums = {}
    for line in (root / 'SHA256SUMS.txt').read_text(encoding='utf-8').splitlines():
        digest, relative = line.split('  ', 1)
        if relative in sums:
            raise ValueError('Duplicate checksum entry')
        sums[safe(relative)] = digest
    if sums != {key: value['sha256'] for key, value in actual.items() if key != 'SHA256SUMS.txt'}:
        raise ValueError('Internal checksums differ')
    return actual


def recatalog(root, name):
    data = read(root / name)
    data['files'] = [r for r in inventory(root) if r['path'] not in (name, 'SHA256SUMS.txt')]
    save(root / name, data)
    rows = data['files'] + [{'path': name, 'sha256': sha(root / name)}]
    write(root / 'SHA256SUMS.txt', ''.join(row['sha256'] + '  ' + row['path'] + '\n' for row in sorted(rows, key=lambda r: r['path'])))
    validate_catalog(root, name)


def replace_once(path, old, new):
    value = path.read_text(encoding='utf-8')
    if value.count(old) != 1:
        raise ValueError('Expected exact promotion text in ' + path.name)
    write(path, value.replace(old, new, 1))


def unchanged_except(root, before, allowed):
    after = mapping(inventory(root))
    if set(before) != set(after):
        raise ValueError('Promotion added or removed an archived member')
    changed = sorted(name for name in before if before[name] != after[name])
    if not set(changed) <= allowed:
        raise ValueError('Promotion changed protected bytes: ' + ', '.join(set(changed) - allowed))
    return changed


def make_zip(root, path, prefix):
    rows = inventory(root)
    with zipfile.ZipFile(path, 'x', compression=zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for row in rows:
            name = (prefix + '/' if prefix else '') + row['path']
            info = zipfile.ZipInfo(name, (2026, 12, 4, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            info._compresslevel = 6
            with (root / row['path']).open('rb') as incoming, archive.open(info, 'w', force_zip64=True) as outgoing:
                shutil.copyfileobj(incoming, outgoing, 1024 * 1024)
    with zipfile.ZipFile(path) as archive:
        if len(archive.infolist()) != len(rows):
            raise ValueError('Export member count differs')
        for row in rows:
            name = (prefix + '/' if prefix else '') + row['path']
            with archive.open(name) as stream:
                digest = hashlib.file_digest(stream, 'sha256').hexdigest()
            if digest != row['sha256'] or archive.getinfo(name).file_size != row['bytes']:
                raise ValueError('Export member bytes differ')
    return {'name': path.name, 'bytes': path.stat().st_size, 'sha256': sha(path), 'members': len(rows)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--private-release-dir', type=Path, required=True)
    parser.add_argument('--acceptance-receipt', type=Path)
    parser.add_argument('--full-zip', type=Path)
    parser.add_argument('--base-zip', type=Path)
    parser.add_argument('--work-root', type=Path, required=True)
    parser.add_argument('--public-release-dir', type=Path, required=True)
    parser.add_argument('--materials', type=Path, default=Path(__file__).resolve().parent / 'materials')
    parser.add_argument('--attempt', required=True)
    args = parser.parse_args()
    if not re.fullmatch('[a-z0-9][a-z0-9-]{0,31}', args.attempt):
        raise ValueError('An explicit safe attempt label is required')
    private = args.private_release_dir.resolve(strict=True)
    materials = args.materials.resolve(strict=True)
    work = args.work_root.resolve(strict=True) / ('package-public-' + args.attempt)
    public = args.public_release_dir.resolve(strict=False)
    if os.path.lexists(work) or os.path.lexists(public) or not public.parent.is_dir():
        raise ValueError('Both output directories must be new, with existing parents')
    acceptance_path = args.acceptance_receipt or private / 'package-native-receipt.json'
    acceptance = read(checked(acceptance_path, ACCEPTANCE_SHA))
    if acceptance.get('passed') is not True or acceptance.get('version') != VERSION or acceptance.get('accepted_gui_sha256') != STABLE_GUI_SHA:
        raise ValueError('Private native package acceptance differs')
    for key in ('source', 'update'):
        checked(private / ASSETS[key][0], ASSETS[key][1])
    material_files = ('README.md', 'INSTALL.md', 'RELEASE-NOTES-1.0.2.md')
    material_hashes = {name: sha(ordinary(materials / name)) for name in material_files}
    work.mkdir()
    full = work / 'full'; source = work / 'source'; old_update = work / 'private-update'
    extract(private / ASSETS['source'][0], source, 'EXO-Launcher-Source-v' + VERSION)
    extract(private / ASSETS['update'][0], old_update, '')
    update_record = read(old_update / 'UPDATE-MANIFEST.json')
    if (update_record.get('from_version') != '2026.12.04.4' or update_record.get('to_version') != VERSION
            or update_record.get('required_base_zip_sha256') != BASE_SHA or update_record.get('full_target_zip_sha256') != ASSETS['full'][1]
            or update_record.get('removed_files') != []):
        raise ValueError('Private overlay lineage differs')
    full_archive = args.full_zip.resolve(strict=True) if args.full_zip else private / ASSETS['full'][0]
    if full_archive.is_file():
        extract(checked(full_archive, ASSETS['full'][1]), full, 'EXOLauncher')
        input_route = 'accepted complete private ZIP'
    else:
        if not args.base_zip:
            raise ValueError('Missing complete private ZIP; supply the pinned .4 base for member-exact reconstruction')
        extract(checked(args.base_zip.resolve(strict=True), BASE_SHA), full, 'EXOLauncher')
        if mapping(inventory(full)) != mapping(update_record['expected_base_files']):
            raise ValueError('Base package member inventory differs')
        for path in (old_update / 'EXOLauncher').rglob('*'):
            if path.is_file():
                target = full / path.relative_to(old_update / 'EXOLauncher')
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(path, target)
        input_route = 'pinned .4 ZIP plus sealed .5 overlay; exact accepted .5 members verified'
    if mapping(inventory(full)) != mapping(update_record['target_files']):
        raise ValueError('Accepted full .5 member inventory differs')
    before_full = validate_catalog(full, 'PACKAGE-MANIFEST.json')
    before_source = validate_catalog(source, 'source-manifest.json')
    checked(full / 'EXO Launcher.exe', STABLE_GUI_SHA)
    for row in update_record['changed_files']:
        checked(old_update / 'EXOLauncher' / safe(row['path']), row['sha256'])
        checked(full / row['path'], row['sha256'])

    replace_once(full / 'README.md', 'This is a private candidate; no public release was updated.',
                 'The matching release is **EXO Launcher 1.0.2**, internal build **2026.12.04.5**.')
    release = read(full / 'release.json')
    if release.get('scope') != 'Private launcher-only candidate; stable runtime and entry preserved':
        raise ValueError('Unexpected release metadata preimage')
    release['scope'] = 'Launcher release; stable runtime and entry preserved'
    release['public_release'] = {'repository': REPOSITORY, 'tag': TAG}
    save(full / 'release.json', release)
    replace_once(source / 'README.md', 'This candidate has not been published.',
                 'This source companion matches [EXO Launcher 1.0.2](https://github.com/exolauncher/EXO-Launcher/releases/tag/1.0.2), internal build **2026.12.04.5**.')
    write(source / 'PUBLICATION-NOTES.md', '''# EXO source publication contents — 1.0.2

This is the source companion for EXO Launcher **1.0.2**, internal build **2026.12.04.5**.
The public-promotion step updates documentation, release metadata and hash inventories.
The accepted GUI, entry point, renderer, worker, runtime components, support scripts,
editable code, tests and historical files retain their original accepted bytes.

The source tree is also available under `source/` in the EXO-Launcher repository.
The 1.0.2 release supplies the runnable Windows package, matching source archive,
optional exact-base update overlay and downloadable SHA-256 checksums.

Full private-machine receipts and working directories are outside this source export.
The sanitized QA summary states the actual fixture scope and performance limits.
Historical .4 notes remain under `history/`; original runtime recipe provenance,
licenses and attribution remain intact. The source archive contains no compiled
launcher, runtime payload, decoder table, game data, user profile or shader cache.
''')
    recatalog(full, 'PACKAGE-MANIFEST.json')
    recatalog(source, 'source-manifest.json')
    changes = {'full': unchanged_except(full, before_full, FULL_ALLOWED),
               'source': unchanged_except(source, before_source, SOURCE_ALLOWED)}
    assets = work / 'assets'; assets.mkdir()
    published = [make_zip(full, assets / ASSETS['full'][0], 'EXOLauncher'),
                 make_zip(source, assets / ASSETS['source'][0], 'EXO-Launcher-Source-v' + VERSION)]
    overlay = work / 'update'; overlay.mkdir()
    base_files = mapping(update_record['expected_base_files'])
    targets = inventory(full)
    changed = []
    for row in targets:
        old = base_files.get(row['path'])
        if old and old['sha256'] == row['sha256']:
            continue
        target = overlay / 'EXOLauncher' / row['path']
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(full / row['path'], target)
        changed.append(dict(row, old_sha256=old['sha256'] if old else None))
    update_record.update(full_target_zip_sha256=published[0]['sha256'], changed_files=changed,
                         target_files=targets, public_release={'repository': REPOSITORY, 'tag': TAG})
    save(overlay / 'UPDATE-MANIFEST.json', update_record)
    shutil.copyfile(old_update / 'README-UPDATE.md', overlay / 'README-UPDATE.md')
    published.append(make_zip(overlay, assets / ASSETS['update'][0], ''))
    for name in ('README-INSTALL.txt', 'README-PERSISTENT-CACHE.md'):
        shutil.copyfile(full / name, assets / name)
        published.append({'name': name, 'bytes': (assets / name).stat().st_size, 'sha256': sha(assets / name)})
    write(assets / 'SHA256SUMS.txt', ''.join(row['sha256'] + '  ' + row['name'] + '\n' for row in sorted(published, key=lambda r: r['name'])))
    published.append({'name': 'SHA256SUMS.txt', 'bytes': (assets / 'SHA256SUMS.txt').stat().st_size, 'sha256': sha(assets / 'SHA256SUMS.txt')})

    repo = work / 'repo'; repo.mkdir()
    shutil.copytree(source, repo / 'source')
    shutil.copyfile(materials / 'README.md', repo / 'README.md')
    shutil.copyfile(source / 'LICENSE', repo / 'LICENSE')
    (repo / 'docs/releases').mkdir(parents=True)
    shutil.copyfile(materials / 'INSTALL.md', repo / 'docs/install.md')
    shutil.copyfile(full / 'README-PERSISTENT-CACHE.md', repo / 'docs/keep-warm-cache.md')
    shutil.copyfile(materials / 'RELEASE-NOTES-1.0.2.md', repo / 'docs/releases/1.0.2.md')
    (repo / 'tools/materials').mkdir(parents=True)
    shutil.copyfile(Path(__file__).resolve(), repo / 'tools/promote_public_release.py')
    for name in material_files:
        shutil.copyfile(materials / name, repo / 'tools/materials' / name)
    (repo / 'releases').mkdir()
    metadata = {'schema': 1, 'repository': REPOSITORY, 'tag': TAG, 'internal_build': VERSION,
                'accepted_private_inputs': {key: {'name': name, 'sha256': digest} for key, (name, digest) in ASSETS.items()},
                'native_package_acceptance_sha256': ACCEPTANCE_SHA, 'gui_sha256': STABLE_GUI_SHA,
                'source_manifest_sha256': sha(source / 'source-manifest.json'),
                'full_manifest_sha256': sha(full / 'PACKAGE-MANIFEST.json'), 'documentation_changes': changes,
                'protected_full_member_count': len(before_full) - len(FULL_ALLOWED),
                'protected_source_member_count': len(before_source) - len(SOURCE_ALLOWED), 'assets': published}
    save(repo / 'releases/1.0.2.json', metadata)
    shutil.copyfile(assets / 'SHA256SUMS.txt', repo / 'releases/SHA256SUMS-1.0.2.txt')
    write(work / 'release-body.md', (materials / 'RELEASE-NOTES-1.0.2.md').read_text(encoding='utf-8'))
    if {name: sha(materials / name) for name in material_files} != material_hashes:
        raise ValueError('Publication materials changed during preparation')
    unchanged_except(full, before_full, FULL_ALLOWED); unchanged_except(source, before_source, SOURCE_ALLOWED)
    checked(acceptance_path, ACCEPTANCE_SHA)
    for key in ('source', 'update'):
        checked(private / ASSETS[key][0], ASSETS[key][1])
    if full_archive.is_file():
        checked(full_archive, ASSETS['full'][1])
    else:
        checked(args.base_zip.resolve(strict=True), BASE_SHA)
    public.mkdir()
    for path in assets.iterdir():
        with path.open('rb') as incoming, (public / path.name).open('xb') as outgoing:
            shutil.copyfileobj(incoming, outgoing, 1024 * 1024)
        checked(public / path.name, sha(path))
    receipt = dict(metadata, prepared=True, published=False, input_route=input_route,
                   private_full_outer_zip_verified=full_archive.is_file(),
                   python_version=sys.version, zlib_runtime_version=zlib.ZLIB_RUNTIME_VERSION,
                   zip_parameters={'order': 'ordinal relative paths', 'timestamp': '2026-12-04 00:00:00', 'create_system': 3,
                                   'external_attr': '100644 << 16', 'deflate_level': 6, 'force_zip64': True},
                   helper_sha256=sha(__file__), materials=material_hashes, repository_stage=str(repo),
                   public_assets_directory=str(public), remove_from_new_repository_head=[STALE_ROOT_ZIP],
                   prior_releases_modified=False, runtime_or_compilation_executed=False)
    save(work / 'promotion-receipt.json', receipt)
    print(json.dumps({'prepared': True, 'receipt': str(work / 'promotion-receipt.json'), 'receipt_sha256': sha(work / 'promotion-receipt.json'),
                      'repository_stage': str(repo), 'release_body': str(work / 'release-body.md'), 'public_assets': str(public),
                      'assets': published, 'zlib_runtime_version': zlib.ZLIB_RUNTIME_VERSION}), flush=True)


if __name__ == '__main__':
    try:
        main()
    except (ValueError, OSError, KeyError, TypeError) as error:
        print(json.dumps({'prepared': False, 'error': str(error), 'partial_outputs_retained': True, 'automatic_retry': False}), file=sys.stderr)
        raise SystemExit(2)
