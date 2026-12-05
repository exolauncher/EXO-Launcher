"""Synthetic metadata/archive regressions; no product, Git or network execution."""
import argparse
import hashlib
import io
import json
from pathlib import Path
import stat
import tempfile
import types
import unittest
from unittest.mock import patch
import zipfile

MODULE = types.ModuleType('promotion_fixture_subject')
MODULE.__file__ = str(Path(__file__).with_name('promote_public_release_1_0_4.py'))
exec(compile(Path(MODULE.__file__).read_text(), MODULE.__file__, 'exec'), MODULE.__dict__)


def j(value):
    return (json.dumps(value, indent=2) + '\n').encode()


def ident(data):
    return {'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()}


def rows(files):
    return [{'path': name, **ident(data)} for name, data in sorted(files.items())]


def zip_bytes(files, prefix=''):
    output = io.BytesIO()
    with zipfile.ZipFile(output, 'w', zipfile.ZIP_DEFLATED) as z:
        for name, data in sorted(files.items()):
            z.writestr((prefix + '/' if prefix else '') + name, data)
    return output.getvalue()


def catalog(files, name):
    document = {'version': MODULE.VERSION, 'files': rows(files), 'inventory_excludes': [name, 'SHA256SUMS.txt']}
    if name == 'source-manifest.json':
        document.update(contains_compiled_products=False, contains_game_data=False)
    files[name] = j(document)
    files['SHA256SUMS.txt'] = ''.join(ident(data)['sha256'] + '  ' + path + '\n'
                                    for path, data in sorted(files.items())).encode()


class Fixture:
    def __init__(self, root):
        self.root = root
        self.repository, self.release, self.evidence, self.materials = [root / name for name in ('repository', 'release', 'evidence', 'materials')]
        for path in (self.repository, self.release, self.evidence, self.materials):
            path.mkdir()
        self.native_path = 'Runtime-build-recipe/EXO-Native-Source-v' + MODULE.VERSION + '.zip'
        self.pair = {MODULE.RENDERER: ident(b'new inert renderer'), MODULE.WORKER: ident(b'new inert coordinator')}
        self.old_pair = {MODULE.RENDERER: ident(b'old inert renderer'), MODULE.WORKER: ident(b'old inert coordinator')}
        self.gui = ident(b'new inert GUI')
        self.source_trees = {}
        native, provenance = {}, {'source_release_version': MODULE.VERSION, 'native_pair_products': self.pair,
                                 'coordinator_renderer_sha256': self.pair[MODULE.RENDERER]['sha256'], 'sources': {}, 'builds': {}}
        for variant, product in (('stable', MODULE.RENDERER), ('warm', MODULE.WORKER)):
            data = ('// inert ' + variant + ' source').encode()
            item = {'path': 'src/lib.rs', **ident(data)}
            tree = hashlib.sha256(b'src/lib.rs\0' + bytes.fromhex(item['sha256'])).hexdigest()
            self.source_trees[variant] = tree
            public_path, build_path = 'provenance/' + variant + '-public.json', 'provenance/' + variant + '-build.json'
            native['sources/' + variant + '/src/lib.rs'] = data
            native[public_path] = native[build_path] = j([item])
            provenance['sources'][variant] = {'inventory': public_path, 'tree_sha256': tree,
                'public_inventory_identity': {'path': public_path, **ident(native[public_path])},
                'build_inventory_identity': {'path': build_path, **ident(native[build_path])}}
            provenance['builds'][variant] = {'accepted': True, 'exit_code': 0, 'product': {'path': product, **self.pair[product]},
                'runner_sha256': MODULE.RUNNER_SHA256, 'source_reverified_after_execution': True,
                'source_tree_sha256': tree, 'source_tree_sha256_after': tree,
                'source_inventory_sha256': ident(native[build_path])['sha256'],
                'source_inventory_sha256_after': ident(native[build_path])['sha256'],
                'coordinator_renderer_sha256': self.pair[MODULE.RENDERER]['sha256'] if variant == 'warm' else None}
        native['provenance/source-to-products.json'] = j(provenance)
        native['qa-receipt.json'] = j({'source_release_version': MODULE.VERSION, 'native_pair_products': self.pair,
                                     'source_tree_sha256': self.source_trees})
        native['archive-files.json'] = j(rows(native))
        self.native = native
        full = {
            MODULE.RENDERER: b'new inert renderer', MODULE.WORKER: b'new inert coordinator', 'EXO Launcher.exe': b'new inert GUI',
            'EXO.exe': b'preserved entry', 'Tools/Play-Native60.ps1': b'inert source fixture',
            'EXO-Launcher/Compatibility/Play-Profile.cmd': b'inert water default fixture',
            'EXO-Launcher/Compatibility/Persistent-WarmCache.ps1': b'inert cache helper',
            MODULE.FRESH_SETTINGS_PATH: b'inert editable fresh settings seed',
            'Components/manifest.json': j({'fixture': True}),
            'LICENSE': b'preserved license', 'THIRD-PARTY-NOTICES.txt': b'preserved notices',
        }
        for name in MODULE.CONSOLE_PRODUCTION_INPUTS:
            full.setdefault(name, ('inert production input ' + name).encode())
        old = dict(full)
        old[MODULE.FRESH_SETTINGS_PATH] = b'inert previous shipped settings seed'
        old[MODULE.RENDERER] = b'old inert renderer'; old[MODULE.WORKER] = b'old inert coordinator'; old['EXO Launcher.exe'] = b'old inert GUI'
        old['release.json'] = j({'version': MODULE.BASE_VERSION})
        old_manifest = j({'version': MODULE.BASE_VERSION, 'files': rows(old)})
        changed_pair = {p: {'old': self.old_pair[p], 'new': self.pair[p]} for p in self.pair}
        status = 'Synthetic staging fixture; no actual runtime qualification claimed.'
        full['release.json'] = j({'version': MODULE.VERSION, 'public_version': MODULE.TAG, 'validation': True,
            'validation_status': status, 'launcher_sha256': self.gui['sha256'], 'updated_native_products': changed_pair,
            'remaining_runtime_components_preserved': True})
        catalog(full, 'PACKAGE-MANIFEST.json')
        source = {
            self.native_path: zip_bytes(native), 'history/v' + MODULE.BASE_VERSION + '/package-manifest.json': old_manifest,
            'qa-summary.json': j({'version': MODULE.VERSION, 'rendering_or_gameplay_qualification': True,
                                 'native_pair_products': self.pair, 'qualification_status': status}),
            'README-CRASH-REPORTS.md': b'preserved crash guide', 'README-PERSISTENT-CACHE.md': b'preserved cache guide',
            'gui/ExoLauncher.cs': b'// inert reviewed GUI source',
            'tests/Test-DefaultProfile.ps1': b'# inert default-profile fixture source',
            'tests/Test-ConsoleProfile.ps1': b'# inert persistence fixture source',
        }
        for name in MODULE.CONSOLE_PRODUCTION_INPUTS | {'Tools/Play-Native60.ps1', MODULE.FRESH_SETTINGS_PATH}:
            source['package/' + name] = full[name]
        for name in ('Apply-EXO-Update.cmd', 'Apply-EXO-Update.ps1', 'Test-EXO-Update.ps1', 'build_update.py'):
            source['update-tools/' + name] = ('inert ' + name).encode()
        catalog(source, 'source-manifest.json')
        base_rows = {r['path']: r for r in rows(old)}
        changed = []
        update = {}
        for name, data in full.items():
            if name == MODULE.FRESH_SETTINGS_PATH or old.get(name) == data:
                continue
            row = {'path': name, **ident(data), 'old_bytes': base_rows.get(name, {}).get('bytes'),
                   'old_sha256': base_rows.get(name, {}).get('sha256')}
            changed.append(row); update['payload/' + name] = data
        manifest = {'base_version': MODULE.BASE_VERSION, 'target_version': MODULE.VERSION, 'validation': True,
                    'qualification_status': status, 'files': changed, 'prerequisites': rows({p: old[p] for p in self.pair})}
        update['update-manifest.json'] = j(manifest)
        for name in ('Apply-EXO-Update.cmd', 'Apply-EXO-Update.ps1'):
            update[name] = source['update-tools/' + name]
        for name in ('LICENSE', 'THIRD-PARTY-NOTICES.txt'):
            update[name] = full[name]
        update['README-UPDATE.md'] = b'inert updater instructions'
        self.full, self.source, self.update = full, source, update
        asset_bytes = {
            MODULE.FULL_NAME: zip_bytes(full, 'EXOLauncher'),
            MODULE.SOURCE_NAME: zip_bytes(source, 'EXO-Launcher-Source-v' + MODULE.VERSION),
            MODULE.UPDATE_NAME: zip_bytes(update, MODULE.UPDATE_PREFIX),
        }
        asset_bytes['SHA256SUMS.txt'] = ''.join(ident(data)['sha256'] + '  ' + name + '\n' for name, data in sorted(asset_bytes.items())).encode()
        self.asset_rows = {name: ident(data) for name, data in asset_bytes.items()}
        for name, data in asset_bytes.items():
            (self.release / name).write_bytes(data)
        assembler = {'version': MODULE.VERSION, 'public_version': MODULE.TAG, 'qualified': True, 'qualification_status': status,
            'native_pair_products': self.pair, 'gui': self.gui, 'coordinator_renderer_sha256': self.pair[MODULE.RENDERER]['sha256'],
            'artifacts': [{'file': n, **r} for n, r in self.asset_rows.items()]}
        (self.release / 'release-assets.json').write_bytes(j(assembler))
        baseline_files = {'.gitattributes': b'source/** -text\n', 'README.md': b'previous overview\n', 'docs/install.md': b'previous install\n',
            'docs/releases/1.0.3.md': b'prior release notes\n', 'releases/1.0.3.json': b'{"prior":true}\n',
            'tools/promote_public_release.py': b'# retained prior helper\n', 'source/old.txt': b'old source\n'}
        baseline_rows = []
        for name, data in baseline_files.items():
            p = self.repository / name; p.parent.mkdir(parents=True, exist_ok=True); p.write_bytes(data)
            baseline_rows.append({'path': name, 'bytes': len(data), 'git_blob_sha1': hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest()})
        baseline = {'repository': MODULE.REPOSITORY, 'base_commit': MODULE.BASE_COMMIT, 'files': baseline_rows,
                    'allowed_final_source_paths': sorted(source), 'allowed_native_archive_paths': sorted(native)}
        mats = {'README.md.in': b'# Current\n{{QUALIFICATION_STATUS}}\n{{OBSERVED_RESULTS}}\n{{REMAINING_LIMITS}}\n',
                'INSTALL.md': b'Current install\n', 'RELEASE-NOTES-1.0.4.md.in': b'# Release\n{{OBSERVED_RESULTS}}\n{{REMAINING_LIMITS}}\n',
                'baseline-repository.json': j(baseline)}
        for name, data in mats.items():
            (self.materials / name).write_bytes(data)
        self.constants = {'PAIR': self.pair, 'OLD_PAIR': self.old_pair, 'GUI': self.gui, 'SOURCE_TREES': self.source_trees,
                          'FRESH_SETTINGS': {'old': ident(old[MODULE.FRESH_SETTINGS_PATH]),
                                             'new': ident(full[MODULE.FRESH_SETTINGS_PATH])},
                          'GUI_SOURCE': ident(source['gui/ExoLauncher.cs']),
                          'NATIVE_FILES': 1, 'BASELINE_SHA256': ident(mats['baseline-repository.json'])['sha256'],
                          'BASE_MANIFEST_SHA256': ident(old_manifest)['sha256']}
        gate_docs = {
            'gui': {'passed': True, 'checks': ['fixture'] * 28},
            'console': {'schema': 2, 'passed': True, 'failure': None, 'dispatch_cases': 26, 'persistence_cases': 24,
                        'warm_cache_profiles_distinct': True, 'warm_cache_filename_stable': True,
                        'production_script_sha256': ident(full['Tools/Play-Native60.ps1'])['sha256'],
                        'production_inputs': {name: ident(full[name])['sha256'] for name in MODULE.CONSOLE_PRODUCTION_INPUTS},
                        'runs': [{'name': name, 'passed': True, 'persistent_profile_used': True,
                                  'other_preferences_preserved': True, 'console_adjusted': False,
                                  'invalid_selection_refused': name.startswith('invalid-selection-')}
                                 for name in sorted(MODULE.CONSOLE_DISPATCH_NAMES)],
                        'persistence_checks': [{'name': name, 'passed': True} for name in sorted(MODULE.CONSOLE_PERSISTENCE_NAMES)]},
            'persistent_cache': {'success': True, 'checks': ['fixture'] * 16, 'production_script_runs': 38},
            'updater': {'passed': True, 'check_count': 9, 'checks': ['fixture'] * 9,
                        'installer_sha256': ident(update['Apply-EXO-Update.ps1'])['sha256'],
                        'manifest_sha256': ident(update['update-manifest.json'])['sha256']},
            'default_profile': {'passed': True, 'profile_sha256': ident(full['EXO-Launcher/Compatibility/Play-Profile.cmd'])['sha256'],
                'runs': [{'passed': True, 'name': n, 'water_light': v, 'title_fps': ''} for n, v in
                         [('01-fresh', '1'), ('08-explicit-water-off', '0'), ('09-explicit-water-on', '1')] + [('fixture-' + str(i), '1') for i in range(6)]] + [
                    {'passed': True, 'name': '10-menu-fps-120', 'title_fps': '', 'menu_fps': '120'},
                    {'passed': True, 'name': '11-explicit-advanced-title-fps', 'title_fps': '30', 'menu_fps': '120', 'frame_interval_ms': '8.333'},
                    {'passed': True, 'name': '12-player-fsr-frame-generation', 'framegen': '0', 'fsr_framegen': '1', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'fsr'},
                    {'passed': True, 'name': '13-player-dlss-frame-generation', 'framegen': '1', 'fsr_framegen': '0', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'dlss'},
                    {'passed': True, 'name': '14-player-frame-generation-off', 'framegen': '0', 'fsr_framegen': '0', 'framegen_multiplier': '0', 'menu_framegen': '0', 'fg_type': 'auto'},
                    {'passed': True, 'name': '15-player-auto-frame-generation', 'framegen': '1', 'fsr_framegen': '1', 'framegen_multiplier': '2', 'menu_framegen': '2', 'fg_type': 'auto'},
                    {'passed': True, 'name': '16-menu-fps-unlimited', 'title_fps': '', 'menu_fps': '0', 'frame_interval_ms': '0'},
                ]},
        }
        gate_specs = {}
        for name, value in gate_docs.items():
            # This raw path must stay private even in a successful staging run.
            value['private_fixture_path'] = 'C:\\Users\\fixture-owner\\Private Evidence'
            data = j(value); (self.evidence / (name + '.json')).write_bytes(data)
            key = 'EXO-Launcher/Compatibility/Persistent-WarmCache.ps1' if name == 'persistent_cache' else 'EXO Launcher.exe'
            gate_specs[name] = {'file': name + '.json', **ident(data), 'tested_inputs': {key: ident(full[key])}}
            if name == 'gui':
                gate_specs[name]['tested_inputs']['source/gui/ExoLauncher.cs'] = ident(source['gui/ExoLauncher.cs'])
            if name == 'default_profile':
                key = 'EXO-Launcher/Compatibility/Play-Profile.cmd'
                gate_specs[name]['tested_inputs'] = {key: ident(full[key]),
                    'source/tests/Test-DefaultProfile.ps1': ident(source['tests/Test-DefaultProfile.ps1'])}
            if name == 'console':
                gate_specs[name]['tested_inputs'].update({p: ident(full[p]) for p in
                    MODULE.CONSOLE_PRODUCTION_INPUTS | {'Tools/Play-Native60.ps1', MODULE.FRESH_SETTINGS_PATH}})
                gate_specs[name]['tested_inputs']['source/tests/Test-ConsoleProfile.ps1'] = ident(source['tests/Test-ConsoleProfile.ps1'])
        finalization = {'verified': True, 'version': MODULE.VERSION, 'updated_native_products': changed_pair, 'gameplay_validation': True,
            'validation_status': status, 'package_manifest_sha256': ident(full['PACKAGE-MANIFEST.json'])['sha256'],
            'source_manifest_sha256': ident(source['source-manifest.json'])['sha256'], 'components_manifest_sha256': ident(full['Components/manifest.json'])['sha256'],
            'corresponding_source_archive': {'path': self.native_path, **ident(source[self.native_path])}, 'launcher_sha256': self.gui['sha256']}
        updater_build = {'target_version': MODULE.VERSION, 'base_version': MODULE.BASE_VERSION, 'validation': True, 'updated_native_products': changed_pair,
                         'artifacts': [{'file': name, **self.asset_rows[name]} for name in (MODULE.SOURCE_NAME, MODULE.UPDATE_NAME)]}
        for name, value in (('finalization.json', finalization), ('update-build.json', updater_build)):
            (self.evidence / name).write_bytes(j(value))
        self.acceptance = {'schema': 1, 'repository': MODULE.REPOSITORY, 'tag': MODULE.TAG, 'version': MODULE.VERSION,
            'base_commit': MODULE.BASE_COMMIT, 'promotion_ready': True, 'native_pair_products': self.pair, 'gui': self.gui,
            'source_tree_sha256': self.source_trees, 'release_assets': {'file': 'release-assets.json', **ident(j(assembler))},
            'finalization_receipt': {'file': 'finalization.json', **ident(j(finalization))},
            'update_build_receipt': {'file': 'update-build.json', **ident(j(updater_build))},
            'full_manifest_sha256': ident(full['PACKAGE-MANIFEST.json'])['sha256'],
            'source_manifest_sha256': ident(source['source-manifest.json'])['sha256'],
            'runtime_qa_sha256': ident(source['qa-summary.json'])['sha256'], 'native_qa_sha256': ident(native['qa-receipt.json'])['sha256'],
            'fixture_receipts': gate_specs, 'materials': {n: ident(b) for n, b in mats.items()},
            'public_observations': ['Synthetic test only; no actual game was executed.'], 'remaining_limits': ['This is not product qualification.']}
        self.args = argparse.Namespace(repository=self.repository, release_dir=self.release, evidence=self.evidence,
            materials=self.materials, acceptance=root / 'acceptance.json', acceptance_sha256='', output=root / 'staged')
        self.reseal()

    def reseal(self):
        data = j(self.acceptance); self.args.acceptance.write_bytes(data); self.args.acceptance_sha256 = ident(data)['sha256']

    def run(self):
        with patch.multiple(MODULE, **self.constants):
            return MODULE.prepare(self.args)


class PromotionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='exo-promotion-fixture-')
        self.fixture = Fixture(Path(self.temp.name))

    def tearDown(self):
        self.temp.cleanup()

    def test_complete_stage_preserves_assets_history_and_private_boundary(self):
        f = self.fixture
        (f.repository / 'private-untracked.log').write_text('must not copy')
        f.acceptance['fixture_receipts']['console']['tested_inputs']['EXO Launcher.exe']['private_annotation'] = 'DO-NOT-PUBLISH-TEST-SECRET'
        f.reseal()
        self.assertTrue(f.run()['prepared'])
        out = f.args.output
        for name in MODULE.ASSET_NAMES:
            self.assertEqual((out / 'assets' / name).read_bytes(), (f.release / name).read_bytes())
        for name in ('docs/releases/1.0.3.md', 'releases/1.0.3.json', 'tools/promote_public_release.py'):
            self.assertEqual((out / 'repo' / name).read_bytes(), (f.repository / name).read_bytes())
        self.assertEqual((out / 'repo/docs/history/README-1.0.3.md').read_bytes(), (f.repository / 'README.md').read_bytes())
        self.assertFalse((out / 'repo/private-untracked.log').exists())
        self.assertFalse((out / 'repo/source/old.txt').exists())
        for path in (out / 'repo').rglob('*.json'):
            self.assertNotIn('fixture-owner', path.read_text())
            self.assertNotIn('DO-NOT-PUBLISH-TEST-SECRET', path.read_text())
        self.assertEqual(set(p.name for p in (out / 'assets').iterdir()), MODULE.ASSET_NAMES)
        manifest = json.loads(f.update['update-manifest.json'])
        self.assertNotIn('payload/' + MODULE.FRESH_SETTINGS_PATH, f.update)
        self.assertNotIn(MODULE.FRESH_SETTINGS_PATH, [row['path'] for row in manifest['prerequisites']])
        self.assertEqual((out / 'repo/source/package' / MODULE.FRESH_SETTINGS_PATH).read_bytes(),
                         f.full[MODULE.FRESH_SETTINGS_PATH])

    def test_pending_acceptance_refuses_before_output(self):
        self.fixture.acceptance['promotion_ready'] = False; self.fixture.reseal()
        with self.assertRaisesRegex(ValueError, 'pending templates'):
            self.fixture.run()
        self.assertFalse(self.fixture.args.output.exists())

    def test_acceptance_requires_external_hash(self):
        self.fixture.args.acceptance_sha256 = '0' * 64
        with self.assertRaisesRegex(ValueError, 'separately reviewed hash'):
            self.fixture.run()

    def test_changed_download_refuses(self):
        with (self.fixture.release / MODULE.FULL_NAME).open('ab') as stream:
            stream.write(b'changed')
        with self.assertRaisesRegex(ValueError, 'downloadable asset changed'):
            self.fixture.run()

    def test_changed_baseline_refuses(self):
        (self.fixture.repository / 'README.md').write_text('changed')
        with self.assertRaisesRegex(ValueError, 'baseline changed'):
            self.fixture.run()

    def test_private_public_observation_refuses(self):
        self.fixture.acceptance['public_observations'] = ['C:\\Users\\owner\\private\\run.log']
        self.fixture.reseal()
        with self.assertRaisesRegex(ValueError, 'private host path'):
            self.fixture.run()

    def test_stale_console_receipt_refuses_even_when_outer_hash_is_reviewed(self):
        f = self.fixture; path = f.evidence / 'console.json'; original = path.read_bytes()
        for case in ('script', 'old_schema', 'missing_persistence', 'wrapper_hash', 'discarded_settings'):
            value = json.loads(original)
            if case == 'script':
                value['production_script_sha256'] = 'f' * 64
            elif case == 'old_schema':
                value['schema'] = 1
            elif case == 'missing_persistence':
                value['persistence_checks'].pop()
            elif case == 'wrapper_hash':
                value['production_inputs']['Play-Performance.cmd'] = 'f' * 64
            else:
                next(r for r in value['runs'] if r['name'] == 'fresh-s-play')['persistent_profile_used'] = False
            data = j(value); path.write_bytes(data)
            f.acceptance['fixture_receipts']['console'].update(ident(data)); f.reseal()
            with self.subTest(case=case), self.assertRaisesRegex(ValueError, 'Console'):
                f.run()

    def test_stale_updater_receipt_refuses_even_when_outer_hash_is_reviewed(self):
        f = self.fixture; path = f.evidence / 'updater.json'; value = json.loads(path.read_bytes())
        value['manifest_sha256'] = 'f' * 64; data = j(value); path.write_bytes(data)
        f.acceptance['fixture_receipts']['updater'].update(ident(data)); f.reseal()
        with self.assertRaisesRegex(ValueError, 'updater fixtures are stale'):
            f.run()

    def test_native_post_build_source_mismatch_is_rejected(self):
        f = self.fixture; native = dict(f.native)
        value = json.loads(native['provenance/source-to-products.json'])
        value['builds']['stable']['source_tree_sha256_after'] = 'f' * 64
        native['provenance/source-to-products.json'] = j(value)
        del native['archive-files.json']; native['archive-files.json'] = j(rows(native))
        source = MODULE.Archive(io.BytesIO(zip_bytes({f.native_path: zip_bytes(native)})))
        try:
            with patch.multiple(MODULE, **f.constants), self.assertRaisesRegex(ValueError, 'build correspondence differs'):
                MODULE.verify_native(source, f.acceptance, f.native)
        finally:
            source.close()

    def test_extra_cataloged_native_private_member_is_rejected(self):
        f = self.fixture; native = dict(f.native)
        native['unrelated/private-machine.log'] = b'must never be exported'
        del native['archive-files.json']; native['archive-files.json'] = j(rows(native))
        source = MODULE.Archive(io.BytesIO(zip_bytes({f.native_path: zip_bytes(native)})))
        try:
            with patch.multiple(MODULE, **f.constants), self.assertRaisesRegex(ValueError, 'Unreviewed member in the nested'):
                MODULE.verify_native(source, f.acceptance, f.native)
        finally:
            source.close()

    def test_existing_output_is_preserved(self):
        f = self.fixture; f.args.output.mkdir(); (f.args.output / 'sentinel').write_text('keep')
        with self.assertRaisesRegex(ValueError, 'new publication staging output'):
            f.run()
        self.assertEqual((f.args.output / 'sentinel').read_text(), 'keep')

    def test_incomplete_update_payload_is_rejected(self):
        f = self.fixture; broken = dict(f.update)
        manifest = json.loads(broken['update-manifest.json']); removed = manifest['files'].pop()
        del broken['payload/' + removed['path']]; broken['update-manifest.json'] = j(manifest)
        archive = MODULE.Archive(io.BytesIO(zip_bytes(broken)))
        full = MODULE.Archive(io.BytesIO(zip_bytes(f.full)))
        source = MODULE.Archive(io.BytesIO(zip_bytes(f.source)))
        try:
            with patch.multiple(MODULE, **f.constants), self.assertRaisesRegex(ValueError, 'exactly the changed'):
                MODULE.verify_update(archive, full, source, MODULE.rows_map(json.loads(f.source['history/v' + MODULE.BASE_VERSION + '/package-manifest.json'])['files']))
        finally:
            archive.close(); full.close(); source.close()

    def test_archive_path_collision_and_link_guards(self):
        for members in ((('../escape', b'x', 0o100644),), (('Case', b'x', 0o100644), ('case', b'y', 0o100644)),
                        (('link', b'target', stat.S_IFLNK | 0o777),)):
            output = io.BytesIO()
            with zipfile.ZipFile(output, 'w') as z:
                for name, data, mode in members:
                    info = zipfile.ZipInfo(name); info.external_attr = mode << 16; z.writestr(info, data)
            with self.subTest(members=members), self.assertRaises(ValueError):
                MODULE.Archive(io.BytesIO(output.getvalue()))

    def test_fresh_seed_exception_is_exact_and_never_updates_personal_settings(self):
        f = self.fixture
        baseline = MODULE.rows_map(json.loads(f.source['history/v' + MODULE.BASE_VERSION + '/package-manifest.json'])['files'])
        for case in ('wrong_seed', 'seed_in_payload', 'seed_in_prerequisites', 'changed_controls'):
            full_bytes, source_bytes, update_bytes = dict(f.full), dict(f.source), dict(f.update)
            manifest = json.loads(update_bytes['update-manifest.json'])
            expected_error = 'Fresh-install settings seed'
            if case == 'wrong_seed':
                full_bytes[MODULE.FRESH_SETTINGS_PATH] = b'unreviewed seed bytes'
                source_bytes['package/' + MODULE.FRESH_SETTINGS_PATH] = full_bytes[MODULE.FRESH_SETTINGS_PATH]
            elif case == 'seed_in_payload':
                manifest['files'].append({'path': MODULE.FRESH_SETTINGS_PATH, **ident(full_bytes[MODULE.FRESH_SETTINGS_PATH]),
                    'old_bytes': baseline[MODULE.FRESH_SETTINGS_PATH]['bytes'],
                    'old_sha256': baseline[MODULE.FRESH_SETTINGS_PATH]['sha256']})
                update_bytes['payload/' + MODULE.FRESH_SETTINGS_PATH] = full_bytes[MODULE.FRESH_SETTINGS_PATH]
                expected_error = 'exactly the changed'
            elif case == 'seed_in_prerequisites':
                manifest['prerequisites'].append({'path': MODULE.FRESH_SETTINGS_PATH, **baseline[MODULE.FRESH_SETTINGS_PATH]})
                expected_error = 'must never be an update prerequisite'
            else:
                path, data = 'EXO-Launcher/exo-controls.txt', b'unreviewed personal control replacements'
                full_bytes[path] = data
                manifest['files'].append({'path': path, **ident(data), 'old_bytes': None, 'old_sha256': None})
                update_bytes['payload/' + path] = data
                expected_error = 'Protected configuration/runtime'
            update_bytes['update-manifest.json'] = j(manifest)
            full = MODULE.Archive(io.BytesIO(zip_bytes(full_bytes)))
            source = MODULE.Archive(io.BytesIO(zip_bytes(source_bytes)))
            update = MODULE.Archive(io.BytesIO(zip_bytes(update_bytes)))
            try:
                with self.subTest(case=case), patch.multiple(MODULE, **f.constants), self.assertRaisesRegex(ValueError, expected_error):
                    MODULE.verify_update(update, full, source, baseline)
            finally:
                full.close(); source.close(); update.close()


if __name__ == '__main__':
    unittest.main(verbosity=2)
