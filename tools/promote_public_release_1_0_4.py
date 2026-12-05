"""Validate and stage EXO 1.0.4 publication without Git or network operations.

Final assembler ZIPs are copied byte-for-byte. A separately reviewed, hash-pinned
acceptance binds final receipts, QA evidence and public materials. Raw machine
receipts stay outside the repository/assets stage. Existing release records,
historical documents, source recipes and promotion tools are preserved.
"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import re
import shutil
import stat
import tempfile
import zipfile

VERSION = '2026.12.05.1'
TAG = '1.0.4'
BASE_VERSION = '2026.12.04.6'
BASE_COMMIT = 'd9658961949126597a133a0a83c77f341660d981'
REPOSITORY = 'exolauncher/EXO-Launcher'
BASELINE_SHA256 = '54fc2997d7a0db9b2cb7098b313957cf1d81d1d2587656cbb42f97395aa14ed5'
BASE_MANIFEST_SHA256 = 'bb23cf2264144cec5454823f4d1dbe52b09d02490542864423abf51d15c9eac7'
RUNNER_SHA256 = 'f55a923c7f2ffaeaddaf634a48a215eb288239b2db203989061764683871ae8b'
RENDERER = 'EXO-Runtime/EXO-Renderer.exe'
WORKER = 'EXO-Launcher/Warm/EXO Warm Coordinator.exe'
PAIR = {
    RENDERER: {'bytes': 16146944, 'sha256': 'dc716c28f126acd1baaa4739a6e3a9e78c846885d7c7119a57b224254995a5c9'},
    WORKER: {'bytes': 4112896, 'sha256': '20b0b9bf4dea82ad55505c7ec5d51e3e92486aad803867e7117b273076fe3de7'},
}
OLD_PAIR = {
    RENDERER: {'bytes': 16140800, 'sha256': 'd3b9f19e81e0f0724b311a371107d816c05231f90d6280ad5de08a870c8a25a3'},
    WORKER: {'bytes': 4123136, 'sha256': 'a51be1fd2a153e482ce6367fa56156a561d0601723a2968b3fee4dd4258b43f8'},
}
GUI = {'bytes': 97280, 'sha256': 'd65f957bed8418d71df3f0382d49403238589924d2929118a8a15499a5c5e568'}
GUI_SOURCE = {'bytes': 121532, 'sha256': 'aa4421b075efcf475f11aa2a549a029cfac87aab135e676cf1f9607729ea2afa'}
SOURCE_TREES = {
    'stable': '7955b1cb6817b722992b8d73b4fbfebfbae78df10fa7372097ad37fc8b6ecd4f',
    'warm': '45e09494acd57945038837ecaf013538ccdb8b7627e98f1a41d0487ce64e37d0',
}
NATIVE_FILES = 448
FULL_NAME = 'EXO-Launcher-Windows-x64-v' + VERSION + '.zip'
SOURCE_NAME = 'EXO-Launcher-Source-v' + VERSION + '.zip'
UPDATE_PREFIX = 'EXO-Launcher-Update-v' + BASE_VERSION + '-to-v' + VERSION
UPDATE_NAME = UPDATE_PREFIX + '.zip'
ASSET_NAMES = {FULL_NAME, SOURCE_NAME, UPDATE_NAME, 'SHA256SUMS.txt'}
MATERIAL_NAMES = {'README.md.in', 'INSTALL.md', 'RELEASE-NOTES-1.0.4.md.in', 'baseline-repository.json'}
FIXTURE_NAMES = {'gui', 'console', 'persistent_cache', 'updater', 'default_profile'}
FRESH_SETTINGS_PATH = 'EXO-Launcher/exo-settings.txt'
FRESH_SETTINGS = {
    'old': {'bytes': 277, 'sha256': '5ebabada87deb4bed0165c31290a73cd195cc3290764f5761f49525b46bec895'},
    'new': {'bytes': 195, 'sha256': '692723399e8b85ad51da110809889927055dbf3ae74b71c28e1577c9c3b2f59d'},
}
PROTECTED_UPDATE_PATHS = {FRESH_SETTINGS_PATH.casefold(), 'exo-launcher/exo-controls.txt', 'exo.exe'}
CONSOLE_PRODUCTION_INPUTS = {
    'EXO-Launcher/Compatibility/' + name for name in (
        'Persistent-WarmCache.ps1', 'Run-Warm.ps1', 'Play-Profile.cmd',
        'Prepare-ColdShaders.ps1', 'Existing-Profile.cmd')
} | {'Play-Performance.cmd', 'Warm Shaders.cmd'}
CONSOLE_DISPATCH_NAMES = {
    case + '-' + route for case in (
        'fresh-s', 'fresh-x', 's-saved-high-output', 'x-saved-low-output',
        's-mixed-case-inherited', 'x-mixed-case-inherited', 's-compatible-720p',
        'x-compatible-1440p', 'x-native-1080p', 's-saved-console-conflict',
        'x-saved-console-conflict', 'direct-caller-unchanged', 'invalid-selection')
    for route in ('play', 'warm')
}
CONSOLE_PERSISTENCE_NAMES = {
    'normal-play-wrapper', 'normal-warm-wrapper', 'explicit-profile-precedence',
    'menu-file-fallback', 'default-file-created', 'f1-atomic-save', 'f1-restart-rereads',
    'f1-save-nonzero-exit', 'f1-relaunch-after-nonzero', 'exact-stock-migration-play',
    'exact-stock-migration-warm', 'custom-legacy-edited', 'custom-legacy-crlf',
    'custom-legacy-bom', 'formatted-console-adjustment', 'explicit-target-diagnostic',
} | {'read-only-' + probe + '-' + profile for probe in ('check', 'status', 'warm-check', 'warm-status')
     for profile in ('stock', 'conflict')}
PRIVATE_PATH = re.compile(r'(?:[A-Za-z]:[\\/]+Users[\\/]|/(?:Users|home|workspace|tmp)/)', re.I)


def require(condition, message):
    if not condition:
        raise ValueError(message)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def file_hash(path):
    with ordinary(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def identity(path):
    ordinary(path)
    return {'bytes': path.stat().st_size, 'sha256': file_hash(path)}


def valid_identity(row):
    require(isinstance(row, dict) and type(row.get('bytes')) is int and row['bytes'] > 0
            and isinstance(row.get('sha256'), str) and re.fullmatch(r'[0-9a-f]{64}', row['sha256']),
            'An exact positive-size SHA-256 identity is required')
    return {key: row[key] for key in ('bytes', 'sha256')}


def safe(name):
    require(isinstance(name, str) and name and '\\' not in name, 'Unsafe relative path')
    for part in name.split('/'):
        require(part not in ('', '.', '..') and not part.endswith(('.', ' '))
                and not any(ord(c) < 32 or c in '<>:"|?*' for c in part)
                and not re.fullmatch(r'(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?', part, re.I),
                'Unsafe relative path: ' + name)
    return name


def redirected(path):
    return path.is_symlink() or (hasattr(path, 'is_junction') and path.is_junction())


def ordinary(path):
    require(path.is_file() and not redirected(path), 'Expected an ordinary file: ' + str(path))
    for parent in path.parents:
        require(not redirected(parent), 'Redirected input ancestor: ' + str(parent))
    return path


def relative(root, name):
    target = root / safe(name)
    require(target.resolve().is_relative_to(root.resolve()), 'Path escaped its root')
    return ordinary(target)


def parse_json(data):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            require(key not in result, 'Duplicate JSON key: ' + key)
            result[key] = value
        return result
    return json.loads(data.decode('utf-8-sig') if isinstance(data, bytes) else data,
                      object_pairs_hook=unique)


def read_json(path):
    return parse_json(ordinary(path).read_bytes())


def public_text(value):
    if isinstance(value, dict):
        for key, item in value.items():
            public_text(key)
            public_text(item)
    elif isinstance(value, (list, tuple)):
        for item in value:
            public_text(item)
    elif isinstance(value, str):
        require(not PRIVATE_PATH.search(value), 'Public material contains a private host path')
    return value


def rows_map(rows):
    result, seen = {}, set()
    for row in rows:
        name = safe(row['path'])
        require(name.casefold() not in seen, 'Duplicate or case-colliding inventory path')
        seen.add(name.casefold())
        require(type(row.get('bytes')) is int and row['bytes'] >= 0
                and re.fullmatch(r'[0-9a-f]{64}', row.get('sha256', '')), 'Invalid file inventory identity')
        result[name] = {key: row[key] for key in ('bytes', 'sha256')}
    return result


class Archive:
    """Bounded, read-only ZIP inventory; no untrusted extractall or execution."""
    def __init__(self, source, prefix=''):
        self.archive = zipfile.ZipFile(source)
        self.members, self.rows = {}, {}
        infos = self.archive.infolist()
        require(len(infos) <= 4096 and sum(i.file_size for i in infos) <= 1024 ** 3, 'Unexpected archive bounds')
        seen = set()
        for item in infos:
            raw = safe(item.filename.rstrip('/'))
            require(raw.casefold() not in seen and not stat.S_ISLNK(item.external_attr >> 16)
                    and not item.flag_bits & 1, 'Duplicate, linked or encrypted archive member')
            seen.add(raw.casefold())
            if prefix:
                require(raw.startswith(prefix + '/'), 'Unexpected archive prefix')
                name = safe(raw[len(prefix) + 1:])
            else:
                name = raw
            if item.is_dir():
                continue
            with self.archive.open(item) as incoming:
                actual = hashlib.file_digest(incoming, 'sha256').hexdigest()
            self.members[name] = item
            self.rows[name] = {'bytes': item.file_size, 'sha256': actual}

    def data(self, name):
        require(name in self.members, 'Required archive member missing: ' + name)
        return self.archive.read(self.members[name])

    def json(self, name):
        return parse_json(self.data(name))

    def copy(self, destination):
        destination.mkdir()
        for name in sorted(self.rows):
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            with self.archive.open(self.members[name]) as incoming, target.open('xb') as outgoing:
                shutil.copyfileobj(incoming, outgoing, 1024 * 1024)
            require(identity(target) == self.rows[name], 'Source extraction bytes changed')

    def close(self):
        self.archive.close()


def verify_catalog(archive, name):
    catalog = archive.json(name)
    excluded = {name, 'SHA256SUMS.txt'}
    require(catalog.get('version') == VERSION and set(catalog.get('inventory_excludes', [])) == excluded,
            'Catalog version/scope differs')
    require(rows_map(catalog['files']) == {k: v for k, v in archive.rows.items() if k not in excluded},
            'Catalog does not cover exactly the archive files')
    sums = ''.join(row['sha256'] + '  ' + path + '\n' for path, row in sorted(archive.rows.items())
                   if path != 'SHA256SUMS.txt').encode()
    require(archive.data('SHA256SUMS.txt') == sums, 'Archive checksums differ')
    return catalog


def tree_hash(rows):
    h = hashlib.sha256()
    for row in sorted(rows, key=lambda item: item['path']):
        h.update(row['path'].encode('utf-8') + b'\0' + bytes.fromhex(row['sha256']))
    return h.hexdigest()


def verify_native(source, acceptance, allowed_paths):
    path = 'Runtime-build-recipe/EXO-Native-Source-v' + VERSION + '.zip'
    native = Archive(io.BytesIO(source.data(path)))
    try:
        require(set(native.rows) == set(allowed_paths), 'Unreviewed member in the nested native source archive')
        require(rows_map(native.json('archive-files.json')) ==
                {k: v for k, v in native.rows.items() if k != 'archive-files.json'}, 'Native archive catalog differs')
        provenance = native.json('provenance/source-to-products.json')
        require(provenance.get('source_release_version') == VERSION and provenance.get('native_pair_products') == PAIR
                and provenance.get('coordinator_renderer_sha256') == PAIR[RENDERER]['sha256'], 'Native provenance pair differs')
        for variant, product_path in (('stable', RENDERER), ('warm', WORKER)):
            item, build = provenance['sources'][variant], provenance['builds'][variant]
            rows = native.json(item['inventory'])
            expected = rows_map(rows)
            actual = {k[len('sources/' + variant + '/'):]: v for k, v in native.rows.items()
                      if k.startswith('sources/' + variant + '/')}
            require(actual == expected and len(rows) == NATIVE_FILES and tree_hash(rows) == SOURCE_TREES[variant]
                    and item['tree_sha256'] == SOURCE_TREES[variant], 'Native source tree differs: ' + variant)
            for inventory_key in ('public_inventory_identity', 'build_inventory_identity'):
                declared = item[inventory_key]
                require(native.rows.get(declared['path']) == valid_identity(declared), 'Native inventory identity differs')
            build_rows = native.json(item['build_inventory_identity']['path'])
            require(rows_map(build_rows) == expected, 'Build/public source inventories differ')
            require(build.get('accepted') is True and build.get('exit_code') == 0
                    and build.get('product') == {'path': product_path, **PAIR[product_path]}
                    and build.get('runner_sha256') == RUNNER_SHA256
                    and build.get('source_reverified_after_execution') is True
                    and build.get('source_tree_sha256') == SOURCE_TREES[variant]
                    and build.get('source_tree_sha256_after') == SOURCE_TREES[variant]
                    and build.get('source_inventory_sha256') == item['build_inventory_identity']['sha256']
                    and build.get('source_inventory_sha256_after') == item['build_inventory_identity']['sha256'],
                    'Native build correspondence differs: ' + variant)
        require(provenance['builds']['warm']['coordinator_renderer_sha256'] == PAIR[RENDERER]['sha256'], 'Worker build pin differs')
        native_qa = native.json('qa-receipt.json')
        require(digest(native.data('qa-receipt.json')) == acceptance['native_qa_sha256']
                and native_qa.get('source_release_version', native_qa.get('version')) == VERSION
                and native_qa.get('native_pair_products') == PAIR and native_qa.get('source_tree_sha256') == SOURCE_TREES,
                'Native QA identity/source correspondence differs')
        public_text(provenance)
        public_text(native_qa)
        return {'path': path, **source.rows[path]}
    finally:
        native.close()


def receipt(evidence, spec):
    path = relative(evidence, spec['file'])
    require(identity(path) == valid_identity(spec), 'Accepted evidence receipt changed: ' + spec['file'])
    return read_json(path)


def verify_fixtures(evidence, specs, full, update, source):
    require(set(specs) == FIXTURE_NAMES, 'Complete current fixture receipt set required')
    public = {}
    for name, spec in specs.items():
        seen = receipt(evidence, spec)
        if name == 'persistent_cache':
            require(seen.get('success') is True and len(seen.get('checks', [])) == 16
                    and seen.get('production_script_runs') == 38, 'Persistent cache fixtures did not pass the expected scope')
            count = 16
        elif name == 'console':
            require(seen.get('schema') == 2 and seen.get('passed') is True and seen.get('failure') is None
                    and seen.get('dispatch_cases') == 26 and seen.get('persistence_cases') == 24
                    and seen.get('warm_cache_profiles_distinct') is True and seen.get('warm_cache_filename_stable') is True
                    and seen.get('production_script_sha256') == full.rows['Tools/Play-Native60.ps1']['sha256']
                    and len(seen.get('runs', [])) == 26 and all(r.get('passed') is True for r in seen['runs'])
                    and {r.get('name') for r in seen['runs']} == CONSOLE_DISPATCH_NAMES
                    and len(seen.get('persistence_checks', [])) == 24
                    and all(r.get('passed') is True for r in seen['persistence_checks'])
                    and {r.get('name') for r in seen['persistence_checks']} == CONSOLE_PERSISTENCE_NAMES,
                    'Console fixture scope or production script identity differs')
            for run in seen['runs']:
                require(run.get('invalid_selection_refused') is True if run['name'].startswith('invalid-selection-') else
                        (run.get('persistent_profile_used') is True and run.get('other_preferences_preserved') is True
                         and (run.get('console_adjusted') is False or run.get('exact_backup') is True)),
                        'Console fixture did not preserve persistent preferences and recoverable originals')
            require(seen.get('production_inputs') == {p: full.rows[p]['sha256'] for p in CONSOLE_PRODUCTION_INPUTS},
                    'Console production input hashes differ from the final package')
            count = 50
        elif name == 'gui':
            require(seen.get('passed') is True and len(seen.get('checks', [])) == 28, 'GUI fixtures did not pass the expected scope')
            count = 28
        elif name == 'default_profile':
            require(seen.get('passed') is True and len(seen.get('runs', [])) == 16
                    and all(r.get('passed') is True for r in seen['runs'])
                    and seen.get('profile_sha256') == full.rows['EXO-Launcher/Compatibility/Play-Profile.cmd']['sha256'],
                    'Default/water profile fixtures or production profile identity differ')
            values = {r['name']: r.get('water_light') for r in seen['runs']}
            require(values.get('01-fresh') == '1' and values.get('08-explicit-water-off') == '0'
                    and values.get('09-explicit-water-on') == '1', 'Water default/override fixtures differ')
            runs = {r['name']: r for r in seen['runs']}
            expected_choices = {
                '10-menu-fps-120': {'title_fps': '', 'menu_fps': '120'},
                '11-explicit-advanced-title-fps': {'title_fps': '30', 'menu_fps': '120', 'frame_interval_ms': '8.333'},
                '12-player-fsr-frame-generation': {'framegen': '0', 'fsr_framegen': '1', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'fsr'},
                '13-player-dlss-frame-generation': {'framegen': '1', 'fsr_framegen': '0', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'dlss'},
                '14-player-frame-generation-off': {'framegen': '0', 'fsr_framegen': '0', 'framegen_multiplier': '0', 'menu_framegen': '0', 'fg_type': 'auto'},
                '15-player-auto-frame-generation': {'framegen': '1', 'fsr_framegen': '1', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'auto'},
                '16-menu-fps-unlimited': {'title_fps': '', 'menu_fps': '0', 'frame_interval_ms': '0'},
            }
            require(len(runs) == 16 and runs['01-fresh'].get('title_fps') == '' and all(
                    all(runs.get(case, {}).get(key) == value for key, value in expected.items())
                    for case, expected in expected_choices.items()), 'Player FPS/frame-generation forwarding fixtures differ')
            count = 16
        else:
            require(seen.get('passed') is True and seen.get('check_count') == 9 and len(seen.get('checks', [])) == 9
                    and seen.get('installer_sha256') == update.rows['Apply-EXO-Update.ps1']['sha256']
                    and seen.get('manifest_sha256') == update.rows['update-manifest.json']['sha256'], 'Final updater fixtures are stale or incomplete')
            count = 9
        # The separately reviewed acceptance states which exact inputs were run
        # where an older fixture's own JSON does not record a product identity.
        inputs = spec.get('tested_inputs')
        require(isinstance(inputs, dict) and inputs, 'Accepted tested-input identities required: ' + name)
        public_inputs = {}
        for path, expected in inputs.items():
            safe(path)
            actual = source.rows.get(path[7:]) if path.startswith('source/') else full.rows.get(path)
            accepted_identity = valid_identity(expected)
            require(actual == accepted_identity, 'Tested input differs from final package/source: ' + path)
            public_inputs[path] = accepted_identity
        if name == 'gui':
            require(inputs.get('EXO Launcher.exe') == GUI and inputs.get('source/gui/ExoLauncher.cs') == GUI_SOURCE,
                    'GUI fixture must bind the reviewed GUI and corresponding source bytes')
        if name == 'persistent_cache':
            key = 'EXO-Launcher/Compatibility/Persistent-WarmCache.ps1'
            require(inputs.get(key) == full.rows[key], 'Cache fixture must bind its production helper')
        if name == 'default_profile':
            key, fixture = 'EXO-Launcher/Compatibility/Play-Profile.cmd', 'tests/Test-DefaultProfile.ps1'
            require(public_inputs.get(key) == full.rows[key]
                    and public_inputs.get('source/' + fixture) == source.rows.get(fixture)
                    and fixture in source.rows, 'Default-profile fixture must bind its production command and test source')
        if name == 'console':
            required_inputs = CONSOLE_PRODUCTION_INPUTS | {'Tools/Play-Native60.ps1', FRESH_SETTINGS_PATH}
            require(all(public_inputs.get(p) == full.rows[p] for p in required_inputs)
                    and public_inputs.get('source/tests/Test-ConsoleProfile.ps1') == source.rows.get('tests/Test-ConsoleProfile.ps1')
                    and 'tests/Test-ConsoleProfile.ps1' in source.rows,
                    'Console fixture must bind its production inputs, fresh seed and test source')
        public[name] = {'passed': True, 'checks': count, 'receipt_sha256': spec['sha256'], 'tested_inputs': public_inputs}
        if name == 'console':
            public[name].update(dispatch_cases=26, persistence_cases=24)
    return public


def verify_update(update, full, source, base_rows):
    manifest = update.json('update-manifest.json')
    require(manifest.get('base_version') == BASE_VERSION and manifest.get('target_version') == VERSION
            and manifest.get('validation') is True, 'Update lineage or qualification differs')
    payload = rows_map(manifest['files'])
    require(base_rows.get(FRESH_SETTINGS_PATH) == FRESH_SETTINGS['old']
            and full.rows.get(FRESH_SETTINGS_PATH) == FRESH_SETTINGS['new']
            and source.rows.get('package/' + FRESH_SETTINGS_PATH) == FRESH_SETTINGS['new'],
            'Fresh-install settings seed differs from the reviewed old/new identities')
    require(set(payload) == {name for name, row in full.rows.items()
                             if name != FRESH_SETTINGS_PATH and base_rows.get(name) != row},
            'Update payload does not cover exactly the changed full-package files')
    allowed = {'update-manifest.json', 'Apply-EXO-Update.cmd', 'Apply-EXO-Update.ps1',
               'LICENSE', 'THIRD-PARTY-NOTICES.txt', 'README-UPDATE.md'}
    require(set(update.rows) == allowed | {'payload/' + k for k in payload}, 'Unexpected update archive file')
    for row in manifest['files']:
        name = row['path']
        folded = name.casefold()
        require(name in PAIR or (folded not in PROTECTED_UPDATE_PATHS
                and not folded.startswith(('exo-runtime/', 'exo-launcher/warm/'))
                and (not folded.endswith(('.exe', '.dll', '.bin')) or name == 'EXO Launcher.exe')),
                'Protected configuration/runtime changed in update: ' + name)
        require(update.rows['payload/' + name] == payload[name] == full.rows.get(name), 'Update payload differs from full package')
        if name in base_rows:
            require(row.get('old_sha256') == base_rows[name]['sha256'] and row.get('old_bytes') == base_rows[name]['bytes'],
                    'Update old-file identity differs from pinned base')
    for name in PAIR:
        require(payload.get(name) == PAIR[name], 'Update is missing a matching native product')
    prerequisites = rows_map(manifest['prerequisites'])
    require(all(p.casefold() != FRESH_SETTINGS_PATH.casefold() for p in prerequisites),
            'Personal settings must never be an update prerequisite')
    for path, expected in prerequisites.items():
        require(base_rows.get(path) == expected, 'Update prerequisite differs from pinned base')
    for name in ('Apply-EXO-Update.cmd', 'Apply-EXO-Update.ps1'):
        require(update.rows[name] == source.rows['update-tools/' + name], 'Updater executable script differs from editable source')
    return manifest


def baseline_files(root, document):
    require(document.get('base_commit') == BASE_COMMIT and document.get('repository') == REPOSITORY,
            'Wrong repository baseline')
    result = {}
    for row in document['files']:
        path = relative(root, row['path'])
        data = path.read_bytes()
        blob = hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()
        require(len(data) == row['bytes'] and blob == row['git_blob_sha1'], 'Repository baseline changed: ' + row['path'])
        result[row['path']] = {'bytes': len(data), 'sha256': digest(data), 'git_blob_sha1': blob}
    require(len(result) == len(document['files']), 'Duplicate baseline file')
    return result


def save(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2) + '\n', encoding='utf-8', newline='\n')


def put(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data if isinstance(data, bytes) else data.encode('utf-8'))


def render(template, values):
    text = template.decode('utf-8')
    for key, value in values.items():
        text = text.replace('{{' + key + '}}', value)
    require(not re.search(r'\{\{[^}]+\}\}', text), 'Unresolved public material placeholder')
    return public_text(text)


def validate_acceptance(acceptance):
    require(acceptance.get('schema') == 1 and acceptance.get('repository') == REPOSITORY
            and acceptance.get('tag') == TAG and acceptance.get('version') == VERSION
            and acceptance.get('base_commit') == BASE_COMMIT and acceptance.get('promotion_ready') is True,
            'A reviewed final 1.0.4 promotion acceptance is required; pending templates cannot stage')
    require(acceptance.get('native_pair_products') == PAIR and acceptance.get('gui') == GUI
            and acceptance.get('source_tree_sha256') == SOURCE_TREES, 'Accepted native/GUI/source identities differ')
    for key in ('public_observations', 'remaining_limits'):
        value = acceptance.get(key)
        require(isinstance(value, list) and value and all(isinstance(v, str) and v.strip() for v in value),
                'Reviewed public observations and remaining limits are required')
        public_text(value)


def prepare(args):
    repository, release_dir, evidence, materials = [p.resolve(strict=True) for p in
                                                    (args.repository, args.release_dir, args.evidence, args.materials)]
    acceptance_path = ordinary(args.acceptance.resolve(strict=True))
    require(re.fullmatch('[0-9a-f]{64}', args.acceptance_sha256) and file_hash(acceptance_path) == args.acceptance_sha256,
            'Promotion acceptance does not match its separately reviewed hash')
    acceptance = read_json(acceptance_path)
    validate_acceptance(acceptance)
    helper_path = ordinary(Path(__file__).resolve())
    test_path = ordinary(helper_path.with_name('test_promote_public_release_1_0_4.py'))
    helper_data, test_data = helper_path.read_bytes(), test_path.read_bytes()
    output = args.output.resolve()
    require(not os.path.lexists(output), 'Use a new publication staging output')
    require(output.parent.is_dir(), 'Publication staging parent must already exist')
    for root in (repository, release_dir, evidence, materials):
        require(not output.is_relative_to(root) and not root.is_relative_to(output), 'Publication output and inputs must be separate')
    material_rows = acceptance.get('materials', {})
    require(set(material_rows) == MATERIAL_NAMES, 'Exact reviewed publication material set required')
    material_data = {}
    for name in MATERIAL_NAMES:
        path = relative(materials, name)
        require(identity(path) == valid_identity(material_rows[name]), 'Publication material changed: ' + name)
        material_data[name] = path.read_bytes()
    require(digest(material_data['baseline-repository.json']) == BASELINE_SHA256, 'Pinned repository baseline catalog changed')
    baseline = parse_json(material_data['baseline-repository.json'])
    before = baseline_files(repository, baseline)
    assets_path = relative(release_dir, 'release-assets.json')
    require(acceptance['release_assets'].get('file') == 'release-assets.json'
            and identity(assets_path) == valid_identity(acceptance['release_assets']), 'Final assembler receipt changed')
    assets = read_json(assets_path)
    require(assets.get('version') == VERSION and assets.get('public_version') == TAG and assets.get('qualified') is True
            and assets.get('native_pair_products') == PAIR and assets.get('gui') == GUI
            and assets.get('coordinator_renderer_sha256') == PAIR[RENDERER]['sha256'], 'Final assembler qualification or products differ')
    artifact_rows = {r['file']: valid_identity(r) for r in assets['artifacts']}
    require(len(artifact_rows) == len(assets['artifacts']) and set(artifact_rows) == ASSET_NAMES, 'Exactly three ZIPs and their checksums are allowed')
    for name, expected in artifact_rows.items():
        require(identity(relative(release_dir, name)) == expected, 'Final downloadable asset changed: ' + name)
    sums = ''.join(r['sha256'] + '  ' + name + '\n' for name, r in sorted(artifact_rows.items()) if name.endswith('.zip')).encode()
    require((release_dir / 'SHA256SUMS.txt').read_bytes() == sums, 'Download checksum list is stale')
    full = Archive(release_dir / FULL_NAME, 'EXOLauncher')
    source = Archive(release_dir / SOURCE_NAME, 'EXO-Launcher-Source-v' + VERSION)
    update = Archive(release_dir / UPDATE_NAME, UPDATE_PREFIX)
    try:
        verify_catalog(full, 'PACKAGE-MANIFEST.json')
        source_catalog = verify_catalog(source, 'source-manifest.json')
        require(set(source.rows) == set(baseline['allowed_final_source_paths']), 'Unreviewed file added to or removed from editable source')
        require(source_catalog.get('contains_compiled_products') is False and source_catalog.get('contains_game_data') is False,
                'Source catalog must explicitly exclude binaries and game data')
        require(source.rows.get('gui/ExoLauncher.cs') == GUI_SOURCE, 'GUI source differs from the reviewed glass selector build')
        require(full.rows['PACKAGE-MANIFEST.json']['sha256'] == acceptance['full_manifest_sha256']
                and source.rows['source-manifest.json']['sha256'] == acceptance['source_manifest_sha256'], 'Final catalog identity differs')
        for path, expected in {**PAIR, 'EXO Launcher.exe': GUI}.items():
            require(full.rows.get(path) == expected, 'Full package product differs: ' + path)
        old_bytes = source.data('history/v' + BASE_VERSION + '/package-manifest.json')
        require(digest(old_bytes) == BASE_MANIFEST_SHA256, 'Retained base package manifest changed')
        base_rows = rows_map(parse_json(old_bytes)['files'])
        require(set(full.rows) == set(base_rows) | {'PACKAGE-MANIFEST.json', 'SHA256SUMS.txt'}, 'Unexpected full-package member')
        for path, expected in base_rows.items():
            if (path == 'EXO.exe' or path.startswith(('EXO-Runtime/', 'EXO-Launcher/Warm/'))) and path not in PAIR:
                require(full.rows[path] == expected, 'Unreviewed entry/runtime dependency changed: ' + path)
        for path, expected in source.rows.items():
            if path.startswith('package/'):
                require(full.rows.get(path[8:]) == expected, 'Packaged support does not match source: ' + path)
        runtime_qa = public_text(source.json('qa-summary.json'))
        require(source.rows['qa-summary.json']['sha256'] == acceptance['runtime_qa_sha256']
                and runtime_qa.get('version') == VERSION and runtime_qa.get('rendering_or_gameplay_qualification') is True
                and runtime_qa.get('native_pair_products') == PAIR
                and runtime_qa.get('qualification_status') == assets.get('qualification_status'), 'Runtime QA is pending, stale or identifies different products')
        release = full.json('release.json')
        changed_pair = {p: {'old': OLD_PAIR[p], 'new': PAIR[p]} for p in PAIR}
        require(release.get('version') == VERSION and release.get('public_version') == TAG and release.get('validation') is True
                and release.get('validation_status') == assets['qualification_status'] and release.get('launcher_sha256') == GUI['sha256']
                and release.get('updated_native_products') == changed_pair and release.get('remaining_runtime_components_preserved') is True,
                'Full release metadata differs from accepted qualification')
        native_source = verify_native(source, acceptance, baseline['allowed_native_archive_paths'])
        update_manifest = verify_update(update, full, source, base_rows)
        require(update_manifest['qualification_status'] == assets['qualification_status'], 'Update/runtime qualification differs')
        finalization = receipt(evidence, acceptance['finalization_receipt'])
        require(finalization.get('verified') is True and finalization.get('version') == VERSION
                and finalization.get('updated_native_products') == changed_pair and finalization.get('gameplay_validation') is True
                and finalization.get('package_manifest_sha256') == acceptance['full_manifest_sha256']
                and finalization.get('source_manifest_sha256') == acceptance['source_manifest_sha256']
                and finalization.get('components_manifest_sha256') == full.rows['Components/manifest.json']['sha256']
                and finalization.get('corresponding_source_archive') == native_source
                and finalization.get('validation_status') == assets['qualification_status']
                and finalization.get('launcher_sha256') == GUI['sha256'], 'Finalization receipt is stale')
        update_build = receipt(evidence, acceptance['update_build_receipt'])
        require(update_build.get('target_version') == VERSION and update_build.get('base_version') == BASE_VERSION
                and update_build.get('validation') is True and update_build.get('updated_native_products') == changed_pair
                and {r['file']: valid_identity(r) for r in update_build.get('artifacts', [])} ==
                {name: artifact_rows[name] for name in (SOURCE_NAME, UPDATE_NAME)}, 'Update build receipt is stale')
        fixture_results = verify_fixtures(evidence, acceptance['fixture_receipts'], full, update, source)
        notes = {'QUALIFICATION_STATUS': public_text(assets['qualification_status']),
                 'OBSERVED_RESULTS': '\n'.join('- ' + v for v in acceptance['public_observations']),
                 'REMAINING_LIMITS': '\n'.join('- ' + v for v in acceptance['remaining_limits'])}
        rendered_readme = render(material_data['README.md.in'], notes)
        release_body = render(material_data['RELEASE-NOTES-1.0.4.md.in'], notes)
        public_text(material_data['INSTALL.md'].decode('utf-8'))
        # Every source and receipt is validated before a staging directory exists.
        temporary = Path(tempfile.mkdtemp(prefix=output.name + '.stage-', dir=output.parent))
        try:
            repo_stage, asset_stage = temporary / 'repo', temporary / 'assets'
            repo_stage.mkdir(); asset_stage.mkdir()
            for path in before:
                target = repo_stage / path
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(relative(repository, path), target)
            # This is a newly owned stage, never the supplied repository.
            shutil.rmtree(repo_stage / 'source')
            source.copy(repo_stage / 'source')
            put(repo_stage / 'docs/history/README-1.0.3.md', relative(repository, 'README.md').read_bytes())
            put(repo_stage / 'docs/history/install-through-1.0.3.md', relative(repository, 'docs/install.md').read_bytes())
            put(repo_stage / 'README.md', rendered_readme)
            put(repo_stage / 'docs/install.md', material_data['INSTALL.md'])
            put(repo_stage / 'docs/releases/1.0.4.md', release_body)
            put(repo_stage / 'docs/crash-reports.md', source.data('README-CRASH-REPORTS.md'))
            put(repo_stage / 'docs/keep-warm-cache.md', source.data('README-PERSISTENT-CACHE.md'))
            put(repo_stage / 'tools/promote_public_release_1_0_4.py', helper_data)
            put(repo_stage / 'tools/test_promote_public_release_1_0_4.py', test_data)
            for name, data in material_data.items():
                put(repo_stage / 'tools/materials/1.0.4' / name, data)
            for name in ('Apply-EXO-Update.cmd', 'Apply-EXO-Update.ps1', 'Test-EXO-Update.ps1', 'build_update.py'):
                put(repo_stage / 'tools/update-2026.12.05.1' / name, source.data('update-tools/' + name))
            attributes = relative(repository, '.gitattributes').read_bytes()
            attributes += (b'\n# Preserve the byte-verified 1.0.4 publication materials and updater.\n'
                           b'tools/update-2026.12.05.1/** -text\n'
                           b'tools/materials/1.0.4/** -text\n'
                           b'tools/promote_public_release_1_0_4.py -text\n'
                           b'tools/test_promote_public_release_1_0_4.py -text\n')
            put(repo_stage / '.gitattributes', attributes)
            public_record = {'schema': 2, 'repository': REPOSITORY, 'tag': TAG, 'internal_build': VERSION,
                'publication_status': 'artifacts verified; publication recorded by the GitHub release',
                'base_commit': BASE_COMMIT, 'validation': True, 'qualification_status': assets['qualification_status'],
                'source_manifest_sha256': acceptance['source_manifest_sha256'], 'full_manifest_sha256': acceptance['full_manifest_sha256'],
                'gui_sha256': GUI['sha256'], 'gui_source': GUI_SOURCE, 'native_pair_products': PAIR, 'source_tree_sha256': SOURCE_TREES,
                'coordinator_renderer_sha256': PAIR[RENDERER]['sha256'], 'corresponding_native_source': native_source,
                'runtime_qa_sha256': acceptance['runtime_qa_sha256'], 'native_qa_sha256': acceptance['native_qa_sha256'],
                'recorded_fixture_results': fixture_results, 'observed_results': acceptance['public_observations'],
                'remaining_limits': acceptance['remaining_limits'], 'promotion_acceptance_sha256': args.acceptance_sha256,
                'assembler_receipt_sha256': acceptance['release_assets']['sha256'], 'promotion_helper_sha256': digest(helper_data),
                'promotion_test_script_sha256': digest(test_data),
                'assets': [{'name': name, **row} for name, row in sorted(artifact_rows.items())], 'asset_names': sorted(ASSET_NAMES),
                'scope': 'Final accepted archives copied byte-for-byte; prior releases, entry and other runtime dependencies preserved.'}
            save(repo_stage / 'releases/1.0.4.json', public_text(public_record))
            put(repo_stage / 'releases/SHA256SUMS-1.0.4.txt', (release_dir / 'SHA256SUMS.txt').read_bytes())
            for name, expected in artifact_rows.items():
                shutil.copyfile(relative(release_dir, name), asset_stage / name)
                require(identity(asset_stage / name) == expected, 'Staged asset bytes changed')
            after = {p.relative_to(repo_stage).as_posix(): identity(p) for p in repo_stage.rglob('*') if p.is_file()}
            changed = []
            allowed_current = {'.gitattributes', 'README.md', 'docs/install.md', 'docs/crash-reports.md', 'docs/keep-warm-cache.md'}
            for path in sorted(set(before) | set(after)):
                old = {k: before[path][k] for k in ('bytes', 'sha256')} if path in before else None
                if old == after.get(path):
                    continue
                if old is not None:
                    require(path.startswith('source/') or path in allowed_current, 'Historical repository file changed: ' + path)
                changed.append({'path': path, 'old': old, 'new': after.get(path),
                                'old_git_blob_sha1': before.get(path, {}).get('git_blob_sha1')})
            save(temporary / 'repository-change-plan.json', {'schema': 1, 'base_commit': BASE_COMMIT, 'changes': changed,
                 'prior_release_records_and_tools_preserved': True, 'source_matches_final_download': True})
            put(temporary / 'release-body.md', release_body)
            # Revalidate all mutable inputs at the end of staging.
            require(baseline_files(repository, baseline) == before, 'Repository baseline changed during staging')
            require(file_hash(acceptance_path) == args.acceptance_sha256 and identity(assets_path) == valid_identity(acceptance['release_assets']),
                    'Acceptance/assembler receipt changed during staging')
            require(helper_path.read_bytes() == helper_data and test_path.read_bytes() == test_data,
                    'Publication tooling changed during staging')
            for name, spec in material_rows.items():
                require(identity(relative(materials, name)) == valid_identity(spec), 'Public material changed during staging')
            for spec in [acceptance['finalization_receipt'], acceptance['update_build_receipt'], *acceptance['fixture_receipts'].values()]:
                receipt(evidence, spec)
            for name, expected in artifact_rows.items():
                require(identity(relative(release_dir, name)) == expected, 'Final asset changed during staging')
            save(temporary / 'promotion-receipt.json', {'schema': 1, 'prepared': True, 'published': False,
                 'base_commit': BASE_COMMIT, 'acceptance_sha256': args.acceptance_sha256,
                 'asset_bytes_unchanged': True, 'repository_inputs_unchanged': True, 'raw_private_receipts_copied': False,
                 'git_or_network_operations': False, 'repository_change_count': len(changed), 'assets': public_record['assets']})
            require(not os.path.lexists(output), 'Publication output became occupied')
            temporary.rename(output)
        except BaseException:
            shutil.rmtree(temporary)
            raise
    finally:
        full.close(); source.close(); update.close()
    return {'prepared': True, 'published': False, 'output': str(output), 'assets': sorted(ASSET_NAMES)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--repository', type=Path, required=True, help='Read-only exact repository checkout at the pinned base commit')
    parser.add_argument('--release-dir', type=Path, required=True, help='Final assembler directory containing the four fixed assets')
    parser.add_argument('--acceptance', type=Path, required=True)
    parser.add_argument('--acceptance-sha256', required=True, help='Separately reviewed final acceptance hash; not computed implicitly')
    parser.add_argument('--evidence', type=Path, required=True, help='Private current receipt files; never copied to publication')
    parser.add_argument('--materials', type=Path, default=Path(__file__).resolve().parent / 'materials/1.0.4')
    parser.add_argument('--output', type=Path, required=True, help='Fresh sibling staging directory; not a live repository')
    print(json.dumps(prepare(parser.parse_args()), indent=2))


if __name__ == '__main__':
    main()
