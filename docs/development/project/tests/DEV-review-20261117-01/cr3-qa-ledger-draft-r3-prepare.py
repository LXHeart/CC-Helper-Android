"""Prepare a fresh, source-verified AD016 simulator project without touching prior IDE state."""
from __future__ import annotations
import hashlib, json, re, secrets, shutil, tempfile
from pathlib import Path

E = Path(__file__).resolve().parent
ROOT = E.parents[4]
SOURCE = ROOT / 'miniprogram'
BASELINE = json.loads((E / 'cr3-recheck-baseline.json').read_text())
baseline_hashes = {row['path']: row['sha256'] for row in BASELINE['files']}

lab = Path(tempfile.mkdtemp(prefix='cc-helper-ad016-r3-', dir='/private/tmp'))
project = lab / 'project'
shutil.copytree(SOURCE, project, ignore=shutil.ignore_patterns(
    'tests', 'node_modules', 'project*.json', 'project.private*', '.DS_Store'))

mini_config = json.loads((SOURCE / 'project.config.json').read_text())
root_config = json.loads((ROOT / 'project.config.json').read_text())
assert mini_config.get('appid') and mini_config['appid'] != 'touristappid'
root_config.update(appid=mini_config['appid'], projectname=lab.name, miniprogramRoot='project/')
(lab / 'project.config.json').write_text(json.dumps(root_config, ensure_ascii=False, indent=2))
assert (project / 'app.json').is_file()

prefix = 'ad016_r3_' + secrets.token_hex(16) + '_'
key_changes = {}
for rel, const in [('utils/storage.js', 'LS_KEY'), ('utils/todo-store.js', 'TODO_KEY'), ('utils/ai.js', 'KEY_STORAGE')]:
    path = project / rel
    original = path.read_bytes()
    pattern = re.compile(rb'(const ' + const.encode() + rb' = ")([^"\n]+)(";)')
    patched, count = pattern.subn(lambda m: m.group(1) + prefix.encode() + m.group(2) + m.group(3), original)
    if count != 1:
        raise RuntimeError(f'{rel}: expected one physical-key declaration, got {count}')
    path.write_bytes(patched)
    key_changes[rel] = {'constant': const, 'source_sha256': hashlib.sha256(original).hexdigest(), 'isolated_sha256': hashlib.sha256(patched).hexdigest()}

work_rel = 'utils/work-files.js'
work_path = project / work_rel
work_original = work_path.read_bytes()
if work_original.count(b'/cc-helper-work') != 1:
    raise RuntimeError('Cannot isolate the application work directory')
work_isolated = work_original.replace(b'/cc-helper-work', ('/' + prefix + 'work').encode())
work_path.write_bytes(work_isolated)
work_change = {'source_sha256': hashlib.sha256(work_original).hexdigest(), 'isolated_sha256': hashlib.sha256(work_isolated).hexdigest()}

source_map = {}
isolated_map = {}
changed = set(key_changes) | {work_rel}
ignored = {'tests', 'node_modules'}
for src in sorted(p for p in SOURCE.rglob('*') if p.is_file()):
    rel = src.relative_to(SOURCE).as_posix()
    if any(part in ignored for part in Path(rel).parts) or rel.startswith('project') or '.DS_Store' in Path(rel).parts:
        continue
    src_hash = hashlib.sha256(src.read_bytes()).hexdigest()
    source_map['miniprogram/' + rel] = src_hash
    assert baseline_hashes.get('miniprogram/' + rel) == src_hash, f'CR3 baseline mismatch: {rel}'
    dst = project / rel
    assert dst.is_file(), f'copied source missing: {rel}'
    dst_hash = hashlib.sha256(dst.read_bytes()).hexdigest()
    isolated_map['miniprogram/' + rel] = dst_hash
    if rel not in changed:
        assert dst_hash == src_hash, f'unexpected copied-file drift: {rel}'

assert len(source_map) == len(isolated_map) and changed <= {Path(k).relative_to('miniprogram').as_posix() for k in source_map}
assert lab != Path('/var/folders/w7/xt5grzzn099dr8bk18wvfgh80000gp/T/cc-helper-cr1-ide-auvh0ncf')
assert lab.name != 'cc-helper-cr1-ide-auvh0ncf'
assert hashlib.sha256(prefix.encode()).hexdigest()

identity = {
    'run_id': 'AD016-R3', 'project_path': str(lab), 'project_name': lab.name,
    'appid': mini_config['appid'], 'prefix': prefix,
    'prefix_sha256': hashlib.sha256(prefix.encode()).hexdigest(),
    'key_changes': key_changes, 'work_directory_change': {'source': work_rel, **work_change},
    'source_count': len(source_map), 'source_map': source_map, 'isolated_map': isolated_map,
    'root_config_source_sha256': hashlib.sha256((ROOT / 'project.config.json').read_bytes()).hexdigest(),
    'mini_config_source_sha256': hashlib.sha256((SOURCE / 'project.config.json').read_bytes()).hexdigest(),
    'isolated_root_config_sha256': hashlib.sha256((lab / 'project.config.json').read_bytes()).hexdigest(),
}
(lab / 'lab-identity.json').write_text(json.dumps(identity, ensure_ascii=False, indent=2))
(E / 'cr3-qa-ledger-draft-r3-project.path').write_text(str(lab) + '\n')
evidence = {k: v for k, v in identity.items() if k not in ('prefix', 'source_map', 'isolated_map')}
evidence['prefix'] = '<redacted; compare sha256 in isolated identity>'
evidence['source_map_sha256'] = hashlib.sha256(json.dumps(source_map, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
evidence['isolated_map_sha256'] = hashlib.sha256(json.dumps(isolated_map, sort_keys=True, separators=(',', ':')).encode()).hexdigest()
(E / 'cr3-qa-ledger-draft-r3-isolation.json').write_text(json.dumps(evidence, ensure_ascii=False, indent=2))
print(json.dumps({'project_path': str(lab), 'project_name': lab.name, 'appid': mini_config['appid'], 'source_count': len(source_map), 'changed_isolated_files': sorted(changed), 'source_map_sha256': evidence['source_map_sha256'], 'isolated_map_sha256': evidence['isolated_map_sha256'], 'prefix_sha256': identity['prefix_sha256']}, ensure_ascii=False))
