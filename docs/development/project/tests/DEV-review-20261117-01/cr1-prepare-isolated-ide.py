"""Prepare a disposable DevTools project for an actual cold start on synthetic keys."""
import hashlib
import json
from pathlib import Path
import re
import secrets
import shutil
import tempfile

root = Path(__file__).resolve().parents[5]
source = root / 'miniprogram'
lab = Path(tempfile.mkdtemp(prefix='cc-helper-cr1-ide-'))
project = lab / 'miniprogram'
shutil.copytree(source, project, ignore=shutil.ignore_patterns('tests', 'node_modules', 'project*.json', 'project.private*', '.DS_Store'))
config = json.loads((root / 'project.config.json').read_text())
local_config = json.loads((source / 'project.config.json').read_text())
config.update(appid=local_config['appid'], projectname=lab.name, miniprogramRoot='miniprogram/')
(lab / 'project.config.json').write_text(json.dumps(config, ensure_ascii=False, indent=2))
# Only physical key names change. The persistence, recovery and page code calls
# the same real APIs. Keep the same names when recompiling this temporary project.
prefix = 'cr1_lab_' + secrets.token_hex(8) + '_'
changed = {}
for name, const in [('utils/storage.js','LS_KEY'), ('utils/todo-store.js','TODO_KEY'), ('utils/ai.js','KEY_STORAGE')]:
    path = project / name
    original = path.read_text()
    patched, count = re.subn(r'(const ' + const + r' = ")([^"\n]+)(";)', lambda m:m[1]+prefix+m[2]+m[3], original)
    if count != 1:
        raise RuntimeError(f'{name}: expected exactly one physical key declaration')
    path.write_text(patched)
    changed[name] = {'constant':const, 'original_sha256':hashlib.sha256(original.encode()).hexdigest(), 'lab_sha256':hashlib.sha256(patched.encode()).hexdigest()}
workfile = project / 'utils/work-files.js'
original = workfile.read_text()
if original.count('/cc-helper-work') != 1:
    raise RuntimeError('Cannot isolate the application work directory')
patched = original.replace('/cc-helper-work', '/' + prefix + 'work')
workfile.write_text(patched)
file_isolation = {'source': 'utils/work-files.js', 'original_sha256': hashlib.sha256(original.encode()).hexdigest(), 'lab_sha256': hashlib.sha256(patched.encode()).hexdigest()}
(lab / 'lab-identity.json').write_text(json.dumps({'path':str(lab),'prefix':prefix,'key_changes':changed,'file_isolation':file_isolation},indent=2))
print(lab)
