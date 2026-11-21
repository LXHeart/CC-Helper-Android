'use strict';
// Independent read-only TEST15 review probe. Only in-process synthetic wx storage;
// no IDE, real application storage, official test changes or production writes.
const path = require('node:path');
const assert = require('node:assert/strict');
const root = path.resolve(__dirname, '../../../../..');
const { harness, fixture, task, clone } = require(path.join(root, 'miniprogram/tests/_review-a1-fixture.cjs'));
const tick = () => new Promise(resolve => setImmediate(resolve));
const report = { startedAt: new Date().toISOString(), node: process.version, method: 'Node; real modules with synthetic external wx boundary', checks: [] };
async function run(name, fn) {
  const h = harness();
  try { const observed = await fn(h); report.checks.push({ name, status: 'PASS', observed }); }
  catch (error) { report.checks.push({ name, status: 'FAIL', error: error.stack }); process.exitCode = 1; }
  finally { h.stop(); }
}
(async () => {
  await run('C01 calendar boundaries, numeric compatibility and strict export qualification', async h => {
    await h.seed(fixture({ analytics: false }));
    const ledger = require(path.join(root, 'miniprogram/utils/ledger.js'));
    const weight = require(path.join(root, 'miniprogram/utils/weight.js'));
    const entry = { id: 'review-L', type: 'expense', amountFen: '12345', categoryId: 'food', date: '2024-02-29', createdAt: 1 };
    assert.equal(ledger.isReadableEntry(entry), true);
    assert.equal(ledger.isValidSummaryEntry(entry), false);
    const rows = [entry, { ...entry, id: 'invalid-day', date: '2026-02-30' }, { ...entry, id: 'year-end', date: '2025-12-31', amountFen: 100 }];
    assert.deepEqual(ledger.monthEntries(rows, '2026-02'), []);
    assert.equal(ledger.monthSummary(rows, '2024-02').expenseFen, 12345);
    assert.equal(ledger.monthSummary(rows, '2025-12').expenseFen, 100);
    assert.equal(ledger.isReadableEntries([entry, { ...entry }]), false);
    for (const bad of [null, '', false, {}, 'bad', 1.5, 0, 1000000000]) assert.equal(ledger.isReadableEntry({ ...entry, amountFen: bad }), false);
    const records = [{ id: 'W1', weightG: '67500', unit: 'jin', date: '2024-02-29', createdAt: 1 }, { id: 'W2', weightG: '65000', unit: 'jin', date: '2024-03-01', createdAt: 2 }];
    assert.equal(weight.isReadableRecords(records), true);
    assert.equal(weight.isValidSummaryRecord(records[0]), false);
    assert.equal(weight.ma7(records), 66250);
    assert.equal(weight.isReadableRecord({ ...records[0], date: '2026-02-30' }), false);
    return { leapMonthFen: 12345, crossYearMonthFen: 100, unknownDateExcluded: true, stringMA7: 66250, duplicateIdRejected: true };
  });
  await run('C02 corrupted todo refuses callback and exports; same source recovery preserves legacy compatibility', async h => {
    await h.seed(fixture({ analytics: false }), []);
    const raw = JSON.stringify({ version: 1, updatedAt: 7, tasks: [null, task('legal')] });
    h.w.store[h.todo.TODO_KEY] = raw;
    const beforeWrites = h.calls.writes.length;
    let invoked = 0;
    assert.equal((await h.todo.loadState()).state, 'corrupted');
    const mutation = await h.todo.mutate(xs => { invoked++; return xs; });
    assert.equal(mutation.reason, 'readFailed');
    assert.equal(invoked, 0);
    assert.equal((await h.storage.exportBackup()).json, null);
    assert.equal(h.w.store[h.todo.TODO_KEY], raw);
    assert.equal(h.calls.writes.length, beforeWrites);
    h.w.store[h.todo.TODO_KEY] = [task('legal', { dueISO: null })];
    assert.equal((await h.todo.loadState()).state, 'ok');
    assert.equal((await h.storage.exportBackup()).ok, true);
    return { refusedCallback: true, rejectedArtifact: true, rawExact: true, recoveredLegacySource: true };
  });
  await run('C03 failed combined scan restores ordinary and final flags; callback error does not poison the next write', async h => {
    const expiry = h.core.toISO(h.core.addDays(h.core.today(), -1));
    const items = [{ id: 'ordinary', name: 'synthetic', cat: 'c_food', directExpiry: expiry, alerted: '', ackAt: null, handledAt: null, createdAt: 1 }, { id: 'final', name: 'synthetic', cat: 'c_food', directExpiry: expiry, alerted: '', ackAt: 1, handledAt: null, createdAt: 2 }];
    await h.seed(fixture({ analytics: false, dnd: false, items }));
    const original = h.w.setStorage;
    let hits = 0;
    h.w.setStorage = o => { if (o.key === h.storage.LS_KEY && hits++ === 0) setImmediate(() => o.fail({ errMsg: 'review controlled failure' })); else original(o); };
    const alerts = require(path.join(root, 'miniprogram/utils/alerts.js'));
    let result;
    const preview = alerts.scanAll(value => { result = value; throw Error('review callback failure'); });
    assert.equal(preview.alerts.length, 1);
    assert.equal(preview.finals.length, 1);
    assert.deepEqual(h.core.getDB().items, items);
    await h.storage.commitInternal(() => true);
    await tick();
    assert.deepEqual(result, { ok: false, alerts: [], finals: [] });
    assert.deepEqual(h.core.getDB().items, items);
    assert.equal(await h.storage.commit(() => { h.core.getDB().threshold = 15; return h.storage.save(h.core.getDB()); }), true);
    assert.deepEqual(JSON.parse(h.w.store[h.storage.LS_KEY]).items, items);
    return { failureHits: 1, previewNotShared: true, bothFlagsRestored: true, callbackThrowContained: true, subsequentWriteRetainsOriginalItems: true };
  });
  await run('C04 export reread initializing window retains the existing no-write admission rule', async h => {
    await h.seed(fixture({ analytics: false, threshold: 7 }));
    const settings = await h.page('pages/settings/index.js');
    const original = h.w.getStorage;
    let held;
    h.w.getStorage = o => { if (o.key === h.storage.LS_KEY && !held) held = o; else original(o); };
    const exporting = h.storage.exportBackup();
    await tick();
    assert.ok(held);
    assert.equal(h.storage.getReadState().state, 'initializing');
    settings.onTapThreshold({ currentTarget: { dataset: { n: 15 } } });
    await tick();
    assert.equal(h.core.getDB().threshold, 7);
    h.w.getStorage = original;
    original(held);
    assert.equal((await exporting).ok, true);
    settings.onTapThreshold({ currentTarget: { dataset: { n: 15 } } });
    await h.storage.commitInternal(() => true);
    await tick();
    assert.equal(JSON.parse(h.w.store[h.storage.LS_KEY]).threshold, 15);
    return { duringRead: 'ordinary write rejected with existing failure feedback', afterReadRetry: 'saved 15', classification: 'observed boundary; architecture 3.1 initializing prohibition, not a new blocker' };
  });
  report.finishedAt = new Date().toISOString();
  console.log(JSON.stringify(report, null, 2));
})();
