"""R4 actions for the existing isolated simulator. No business source edits."""
import importlib.util
import json
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('isolated_lab', HERE.parent / 'cr3-qa-ledger-draft-r3-run.py')
lab = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(lab)
lab.SNAPSHOT = lab.LAB / 'qa-ad016-r4-snapshot.private.json'
lab.LOG = HERE / 'runtime.jsonl'
assert lab.LAB == Path('/private/tmp/cc-helper-ad016-r3-10_kehja')

PROBE = '''
const s = app.__ad016r4;
const compact = (p) => {
    const d = p.data;
    return {route: p.route, pageId: p.__wxWebviewId__ ?? null,
        amount: p.amountText ?? null, weight: p.valueDraft ?? null,
        form: ['pages/ledger/add','pages/weight/add','pages/add/index'].includes(p.route) ? d.form : null,
        title: p.route === 'pages/todo/add' ? p.draft?.title ?? null : null,
        titleData: p.route === 'pages/todo/add' ? d.titleValue ?? d.title ?? null : null,
        hasDraft: p.route === 'pages/todo/add' ? !!d.hasDraft : null,
        voiceState: p.route === 'pages/todo/capture' ? d.stage : null};
};
const rows = getCurrentPages();
'''

STATE = PROBE + '''
const disk = six(), p = page();
return {stack: rows.map(compact), refs: s ? Object.fromEntries(Object.entries(s.refs).map(([k, v]) =>
    [k, {onStack: rows.includes(v), onTop: p === v, exact: eq(compact(v), s.forms[k]), current: compact(v)}])) : null,
    storagePresent: disk.map(r => r.present), sameAsFixture: s ? disk.map((r, i) => eq(r, s.fixture[i])) : null,
    todoRows: disk[3].present ? disk[3].value.tasks.map(t => ({id:t.id, title:t.title, done:!!t.done})) : [],
    tab: p.data.tab ?? null, undo: p.undoState ? {id:p.undoState.itemId ?? p.undoState.id ?? null, visible:!!p.data.undo} : null,
    focusedGroup: p.focus ?? null, todoTotal: p.data.todoTotal ?? null, todoEmpty: p.data.todoEmpty ?? null,
    modals: s?.modals ?? [], removals: s?.removals ?? [], notices: s?.notices ?? [], armed:s?.armed ?? false,
    pending: !!app._reloadPending, maintenance: !!app.globalData.maintenance,
    aiKeyPresent: disk[2].present, pendingTodoFill: !!app.globalData.todoVoiceFill,
    r3Probe: !!app.__ad016r3, r4Probe: !!s};
'''

INSTALL = '''
if (app.__ad016r3 || app.__ad016r4) throw Error('Unexpected existing probe');
const a = {showModal:wx.showModal, removeStorage:wx.removeStorage, showToast:wx.showToast};
const s = app.__ad016r4 = {refs:{}, forms:{}, fixture:six(), modals:[], removals:[], notices:[], armed:false};
const inSettings = () => page().route === 'pages/settings/index';
Object.assign(wx, {
    showModal(o) {
        if (!inSettings()) return a.showModal.call(wx, o);
        const m={title:o.title, text:o.content, confirmText:o.confirmText, cancelText:o.cancelText, result:null};
        s.modals.push(m);
        return a.showModal.call(wx, Object.assign({}, o, {
            success(r) { m.result={confirm:!!r.confirm,cancel:!!r.cancel}; return o.success?.call(this,r); },
            fail(r) { m.result={platformError:r.errMsg||true}; return o.fail?.call(this,r); }
        }));
    },
    removeStorage(o) {
        if (o.key !== keys[3]) return a.removeStorage.call(wx, o);
        const r={injected:s.armed, result:null}; s.removals.push(r);
        if (s.armed) { s.armed=false; r.result='controlled-fail'; return o.fail({errMsg:'removeStorage:fail AD016-R4 fixture'}); }
        return a.removeStorage.call(wx, Object.assign({}, o, {
            success(e) { r.result='platform-success'; return o.success?.call(this,e); },
            fail(e) { r.result='platform-fail'; return o.fail?.call(this,e); }
        }));
    },
    showToast(o) { if (inSettings()) s.notices.push(o.title); return a.showToast.call(wx,o); }
});
return {snapshotPresent:s.fixture.map(r=>r.present), route:page().route};
'''

def main():
    label, cmd, *args = sys.argv[1:]
    # The shared lab wrapper records each tool response with its R4 action label.
    sys.argv[1] = label
    if cmd == 'snapshot':
        return lab.snapshot()
    if cmd in ('seed', 'restore'):
        assert lab.SNAPSHOT.stat().st_mode & 0o777 == 0o600
        body = lab.SEED if cmd == 'seed' else lab.RESTORE.replace('__ad016r3', '__ad016r4').replace('s.inject || s.modals.some(m => !m.callback && !m.platformError)', 's.armed || s.modals.some(m => !m.result)')
        return lab.evaluate(body, arguments=lab.SNAPSHOT)
    if cmd == 'release':
        return lab.evaluate('''return app.globalData.ready.then(r => ({stack:stack(), exact:six().map((v,i)=>eq(v,original[i])),
          writable:!!r.writable, loadError:!!r.loadError, pending:!!app._reloadPending, maintenance:!!app.globalData.maintenance,
          r3Probe:!!app.__ad016r3, r4Probe:!!app.__ad016r4, pendingTodoFill:!!app.globalData.todoVoiceFill}));''', arguments=lab.SNAPSHOT)
    if cmd == 'state':
        return lab.evaluate(STATE)
    if cmd == 'install':
        return lab.evaluate(INSTALL)
    if cmd == 'remember':
        return lab.evaluate(PROBE + 'const k=' + json.dumps(args[0]) + ''';
          const p=page(); if ({ledger:'pages/ledger/add',weight:'pages/weight/add',expiry:'pages/add/index'}[k]!==p.route || s.refs[k]) throw Error('wrong form');
          s.refs[k]=p; s.forms[k]=compact(p); return s.forms[k];''')
    if cmd == 'arm':
        return lab.evaluate(PROBE + '''
          if(page().route!=='pages/settings/index' || s.armed || !s.modals.at(-1) || s.modals.at(-1).result) throw Error('no pending modal');
          s.armed=true; return {armed:s.armed, modal:s.modals.length};''')
    if cmd == 'eval':
        return lab.evaluate(args[0])
    if cmd == 'desktop':
        proc = subprocess.run([str(lab.LAB / 'qa-ad016-r3-window'), *args], text=True, capture_output=True, timeout=10)
        lab.save_event({'step': label, 'tool': 'qa-ad016-r3-window', 'args': args, 'rc':proc.returncode,'stdout':proc.stdout, 'stderr':proc.stderr})
        if proc.returncode:
            raise RuntimeError(proc.stderr)
        return proc.stdout
    if cmd == 'snap':
        path = HERE / (label + '.png')
        assert not path.exists(), 'Refusing to overwrite existing screenshot'
        return lab.invoke('simulator_screenshot', '--path', str(path), '--optimize', 'false')
    return lab.invoke(cmd, *args)


if __name__ == '__main__':
    print(json.dumps(main(), ensure_ascii=False))
