"""AD016-R3 isolated simulator QA. Each subcommand records exactly one tool call/check."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

E = Path(__file__).resolve().parent
LAB = Path((E / 'cr3-qa-ledger-draft-r3-project.path').read_text().strip())
ID = json.loads((LAB / 'lab-identity.json').read_text())
assert ID['run_id'] == 'AD016-R3' and ID['project_path'] == str(LAB)
ROOT = LAB / json.loads((LAB / 'project.config.json').read_text())['miniprogramRoot']
PFX = ID['prefix']
SNAPSHOT = LAB / 'qa-ad016-r3-snapshot.private.json'
LOG = E / 'cr3-qa-ledger-draft-r3-runtime.jsonl'
SLOTS = ['main', 'prefs', 'aiKey', 'todo', 'corrupted', 'undo']


def read_isolated_keys():
    constants = {}
    for rel, meta in ID['key_changes'].items():
        source = (ROOT / rel).read_bytes()
        assert hashlib.sha256(source).hexdigest() == meta['isolated_sha256']
        constants[meta['constant']] = re.search(r'const ' + meta['constant'] + r' = "([^"]+)";', source.decode())[1]
    main = constants['LS_KEY']
    keys = [main, main + '_prefs', constants['KEY_STORAGE'], constants['TODO_KEY'], main + '_corrupted', main + '_clear_undo']
    assert len(set(keys)) == len(SLOTS) and all(key.startswith(PFX) for key in keys)
    return keys


KEYS = read_isolated_keys()
HEAD = '''
const keys = %s, prefix = %s;
const listed = () => wx.getStorageInfoSync().keys;
const read = (k, presentKeys) => presentKeys.includes(k) ? { present: true, value: wx.getStorageSync(k) } : { present: false };
const six = () => { const presentKeys = listed(); return keys.map(k => read(k, presentKeys)); };
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const page = () => getCurrentPages().slice(-1)[0];
const stack = () => getCurrentPages().map(p => p.route);
const app = getApp();
''' % (json.dumps(KEYS), json.dumps(PFX))


def save_event(row):
    row['time'] = datetime.datetime.now().astimezone().isoformat(timespec='milliseconds')
    with LOG.open('a') as handle:
        print(json.dumps(row, ensure_ascii=False), file=handle)


def invoke(tool, *args, private=False):
    cmd = ['wechatide', '-c', 'Codex', tool, '--project', str(LAB), *args]
    proc = subprocess.run(cmd, text=True, capture_output=True, timeout=25)
    event = {'step': sys.argv[1], 'tool': tool, 'rc': proc.returncode}
    if '--fn-source' in args:
        source = args[args.index('--fn-source') + 1]
        event['fnSha256'] = hashlib.sha256(source.encode()).hexdigest()
    else:
        event['args'] = list(args)
    try:
        envelope = json.loads(proc.stdout)
    except ValueError:
        if not private:
            event.update(stdout=proc.stdout, stderr=proc.stderr)
        save_event(event)
        raise RuntimeError('CLI output did not contain a complete JSON envelope') from None
    result = envelope.get('result')
    payload_valid = result.get('success') is True if isinstance(result, dict) else tool == 'automation_element_action' and isinstance(result, str)
    valid = proc.returncode == 0 and envelope.get('ok') is True and payload_valid
    if not private:
        event.update(response=envelope, stderr=proc.stderr)
        save_event(event)
    if not valid:
        raise RuntimeError('CLI operation did not succeed' if private else json.dumps(envelope, ensure_ascii=False))
    return envelope['result']


def evaluate(body, *, private=False, arguments=None):
    extra = ['--args-file', str(arguments)] if arguments else []
    answer = invoke('automation_evaluate', '--fn-source', 'function(original){' + HEAD + body + '}', *extra, private=private)
    return answer['result']['result']


CAPTURE = '''
return app.globalData.ready.then(ready => {
    const physical = listed();
    const rows = keys.map(k => read(k, physical));
    return {
        appIdMatches: wx.getAccountInfoSync().miniProgram.appId === %s,
        sdk: wx.getAppBaseInfo().SDKVersion, stack: stack(),
        writable: !!ready.writable, loadError: !!ready.loadError,
        pending: !!app._reloadPending, maintenance: !!app.globalData.maintenance,
        probeAttached: !!app.__ad016r3,
        matchingPrefixOnly: physical.filter(k => k.startsWith(prefix)).every(k => keys.includes(k)),
        present: rows
    };
});
''' % json.dumps(ID['appid'])


def snapshot():
    assert not SNAPSHOT.exists(), 'Refuse to overwrite the original snapshot'
    before = evaluate(CAPTURE, private=True)
    assert before['appIdMatches'] and before['sdk'] == '3.18.0' and before['stack'] == ['pages/overview/index']
    assert before['writable'] and before['matchingPrefixOnly']
    assert not any(before[k] for k in ['loadError', 'pending', 'maintenance', 'probeAttached'])
    rows = before.pop('present')
    assert len(rows) == 6 and rows[0]['present'] and not rows[5]['present']
    fd = os.open(SNAPSHOT, os.O_WRONLY | os.O_EXCL | os.O_CREAT, 0o600)
    with os.fdopen(fd, 'w') as handle:
        json.dump([rows], handle, ensure_ascii=False, separators=(',', ':'))
        handle.flush()
        os.fsync(handle.fileno())
    [stored] = json.loads(SNAPSHOT.read_text())
    second = evaluate(CAPTURE, private=True)
    fresh = second.pop('present')
    assert before == second
    exact = [x == y == z for x, y, z in zip(rows, stored, fresh, strict=True)]
    assert all(exact)
    result = dict(before, slots=SLOTS, present=[r['present'] for r in rows], types=[type(r['value']).__name__ if r['present'] else None for r in rows], exact=exact, snapshotMode=oct(SNAPSHOT.stat().st_mode & 0o777))
    save_event({'step': 'snapshot', 'tool': 'automation_evaluate', 'samples': 2, 'snapshotReadback': result})
    return result


SEED = '''
if (!original || !eq(original, six()) || page().route !== 'pages/overview/index') throw Error('snapshot drift');
const db = JSON.parse(original[0].value);
const prefs = original[1].present ? JSON.parse(original[1].value) : {};
db.analytics = false;
prefs.analytics = false;
db.ledgerEntries = [{id: 'qa-ad016-prior', amountFen: 980, type: 'expense', date: '2026-11-17', categoryId: 'food', createdAt: 1}];
const todo = {version: 1, updatedAt: 1, tasks: [{id: 'qa-ad016-todo', title: '待清除样本', dueISO: '', note: '', repeat: '', done: false, createdAt: 1}]};
wx.setStorageSync(keys[0], JSON.stringify(db));
wx.setStorageSync(keys[1], JSON.stringify(prefs));
if (original[2].present) wx.removeStorageSync(keys[2]);
wx.setStorageSync(keys[3], todo);
const seeded = six();
return {analytics: JSON.parse(seeded[0].value).analytics, prefsAnalytics: JSON.parse(seeded[1].value).analytics,
    savedLedger: JSON.parse(seeded[0].value).ledgerEntries.map(e => [e.id, e.amountFen]), todoIds: seeded[3].value.tasks.map(t => t.id),
    aiKeyAbsent: !seeded[2].present, untouched: [4, 5].map(i => eq(seeded[i], original[i]))};
'''

FIXTURE_READ = '''
return app.globalData.ready.then(ready => {
    const rows = six();
    const p = page();
    return {stack: stack(), analytics: ready.db.analytics, prefsAnalytics: JSON.parse(rows[1].value).analytics,
        savedLedger: ready.db.ledgerEntries.map(e => [e.id, e.amountFen]), todoIds: rows[3].value.tasks.map(t => t.id),
        aiKeyAbsent: !rows[2].present, writable: !!ready.writable, busy: !!(p.data.loading || p.data.maintenance || app._reloadPending)};
});
'''

FORM = '''
const p = page();
return {route: p.route, editing: !!p.data.editing, editingId: p.editingId,
    dataAmount: p.data.form && p.data.form.amount, instanceAmount: p.amountText, saving: !!p.data.saving};
'''

ATTACH = '''
const p = page();
if (app.__ad016r3 || p.route !== 'pages/ledger/add' || p.data.editing || p.editingId || p.amountText !== '123.45') throw Error('wrong form');
const originalApis = {showModal: wx.showModal, removeStorage: wx.removeStorage, showToast: wx.showToast};
const s = app.__ad016r3 = {form: p, before: six(), originalApis, modals: [], removals: [], notices: [], inject: false};
s.hooks = {
    showModal(options) {
        const current = page();
        if (current.route !== 'pages/settings/index' || current.focus !== 'todo') return originalApis.showModal.call(wx, options);
        const observed = {title: options.title, content: options.content, confirmText: options.confirmText, cancelText: options.cancelText, callback: null};
        s.modals.push(observed);
        return originalApis.showModal.call(wx, Object.assign({}, options, {
            success(result) {
                observed.callback = {confirm: !!result.confirm, cancel: !!result.cancel, errMsg: result.errMsg || null};
                if (options.success) return options.success.call(this, result);
            },
            fail(error) {
                observed.platformError = error.errMsg || true;
                if (options.fail) return options.fail.call(this, error);
            }
        }));
    },
    removeStorage(options) {
        if (options.key !== keys[3]) return originalApis.removeStorage.call(wx, options);
        const removal = {isolatedTodoOnly: true, injected: s.inject, result: null};
        s.removals.push(removal);
        if (s.inject) {
            s.inject = false;
            removal.result = 'controlled-fail';
            return options.fail({errMsg: 'removeStorage:fail AD016-R3 fixture'});
        }
        return originalApis.removeStorage.call(wx, Object.assign({}, options, {
            success(result) {
                removal.result = 'platform-success';
                if (options.success) return options.success.call(this, result);
            },
            fail(error) {
                removal.result = 'platform-fail';
                if (options.fail) return options.fail.call(this, error);
            }
        }));
    },
    showToast(options) {
        const current = page();
        if (current.route === 'pages/settings/index' && current.focus === 'todo') s.notices.push(options.title);
        return originalApis.showToast.call(wx, options);
    }
};
Object.assign(wx, s.hooks);
return {installed: Object.keys(s.hooks).every(k => wx[k] === s.hooks[k]), retained: s.form === p,
    baselinePresent: s.before.map(x => x.present)};
'''

STATE = '''
const s = app.__ad016r3, p = page(), local = six();
const f = s.form, todo = local[3];
return {stack: stack(), route: p.route, currentIsOriginalForm: p === f, originalOnStack: getCurrentPages().includes(f),
    editing: !!f.data.editing, editingId: f.editingId, dataAmount: f.data.form.amount, instanceAmount: f.amountText, saving: !!f.data.saving,
    focus: p.focus || null, todoTotal: p.data.todoTotal ?? null, todoEmpty: p.data.todoEmpty ?? null,
    todoLoading: p.data.todoLoading ?? null, todoReadFailed: p.data.todoReadFailed ?? null, todoCountText: p.data.todoCountText || null,
    savedLedger: JSON.parse(local[0].value).ledgerEntries.map(e => [e.id, e.amountFen]), todoIds: todo.present ? todo.value.tasks.map(t => t.id) : [],
    present: local.map(r => r.present), exactToFixture: local.map((r, i) => eq(r, s.before[i])),
    modals: s.modals, removals: s.removals, notices: s.notices, faultArmed: s.inject};
'''

ARM = '''
const s = app.__ad016r3;
if (page().route !== 'pages/settings/index' || page().focus !== 'todo' || s.modals.length !== 2 || s.removals.length || s.inject) throw Error('unexpected branch');
if (!s.modals[0].callback || !s.modals[0].callback.cancel || s.modals[1].callback || page().data.todoTotal !== 1) throw Error('expected second unanswered modal');
s.inject = true;
return {oneShotIsolatedTodo: s.inject, dialogAttempt: s.modals.length};
'''

RESTORE = '''
if (!original || original.length !== 6 || stack().join(',') !== 'pages/overview/index') throw Error('need original snapshot and overview');
const s = app.__ad016r3;
if (s) {
    if (s.inject || s.modals.some(m => !m.callback && !m.platformError)) throw Error('branch still in progress');
    // The IDE bridges wx functions through wrappers, so raw function equality is not a runtime-reset receipt.
    // Restore storage before refresh, retain the probe marker as evidence that release sees a fresh runtime.
    s.restoreStarted = true;
}
const current = six();
original.forEach((row, i) => {
    if (eq(row, current[i])) return;
    if (row.present) wx.setStorageSync(keys[i], row.value);
    else wx.removeStorageSync(keys[i]);
});
const after = six();
return {present: after.map(r => r.present), exact: after.map((r, i) => eq(r, original[i])), probeAttached: !!app.__ad016r3, stack: stack()};
'''

if __name__ == '__main__':
    stage, *args = sys.argv[1:]
    if stage == 'snapshot':
        result = snapshot()
    elif stage in ('seed', 'restore'):
        assert SNAPSHOT.stat().st_mode & 0o777 == 0o600
        result = evaluate(SEED if stage == 'seed' else RESTORE, arguments=SNAPSHOT)
    elif stage in ('ready', 'form', 'attach', 'state', 'arm'):
        result = evaluate({'ready': FIXTURE_READ, 'form': FORM, 'attach': ATTACH, 'state': STATE, 'arm': ARM}[stage])
    elif stage == 'release':
        result = evaluate('''
        return app.globalData.ready.then(ready => {
            const current = six();
            return {present: current.map(r => r.present), exact: current.map((r, i) => eq(r, original[i])),
                probeAttached: !!app.__ad016r3, stack: stack(), pending: !!app._reloadPending,
                maintenance: !!app.globalData.maintenance, writable: !!ready.writable, loadError: !!ready.loadError};
        });''', arguments=SNAPSHOT)
    elif stage == 'query':
        result = invoke('automation_page_action', '--action', 'querySelectorAll', '--selector', args[0])
    elif stage in ('tap', 'input', 'value', 'text'):
        extra = ['--value', args[1]] if stage == 'input' else []
        result = invoke('automation_element_action', '--action', stage, '--selector', args[0], '--wait-for-selector', args[0], *extra)
    elif stage == 'refresh':
        result = invoke('simulator_refresh')
    elif stage == 'page':
        result = invoke('automation_runtime_info', '--action', 'currentPage')
    elif stage == 'back':
        result = invoke('automation_navigate', '--action', 'navigateBack')
    else:
        raise SystemExit(f'Unknown action: {stage}')
    print(json.dumps(result, ensure_ascii=False))
