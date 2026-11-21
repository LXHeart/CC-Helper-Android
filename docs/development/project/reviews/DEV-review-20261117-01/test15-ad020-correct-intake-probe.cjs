'use strict';
// AD020 directed correctness reproduction. Source and official tests are read-only.
// Only wx external IO is simulated; settings/storage/current track are production.
const path = require('node:path');
const fs = require('node:fs');
const crypto = require('node:crypto');
const Module = require('node:module');
const assert = require('node:assert/strict');
const { harness, fixture } = require(path.resolve('miniprogram/tests/_review-a1-fixture.cjs'));
const root = process.cwd();
const evidence = path.join(root, 'docs/development/project/tests/DEV-review-20261117-01/test15-20261120');
const trackPath = path.join(root, 'miniprogram/utils/track.js');
const tick = () => new Promise(resolve => setImmediate(resolve));
const clone = value => JSON.parse(JSON.stringify(value));
const has = (value, key) => Object.prototype.hasOwnProperty.call(value, key);
const hash = value => crypto.createHash('sha256').update(value).digest('hex');
const realItem = { id: 'ad020-real', name: 'synthetic real', demo: false };
const demoItem = { id: 'ad020-demo', name: 'synthetic demo', demo: true };

function asyncIO(h) {
  h.w.getStorage = o => setImmediate(() => has(h.w.store, o.key)
    ? o.success({ data: clone(h.w.store[o.key]) }) : o.fail({ errMsg: 'controlled absent' }));
  h.w.getStorageInfo = o => setImmediate(() => o.success({ keys: Object.keys(h.w.store) }));
  h.w.setStorage = o => {
    const value = clone(o.data);
    setImmediate(() => { h.w.store[o.key] = value; o.success({}); });
  };
}

async function settingsCase(items, expectedCount, label) {
  const h = harness();
  try {
    asyncIO(h);
    await h.seed(fixture({ analytics: true, items }));
    const settings = await h.page('pages/settings/index.js');
    const events = [];
    h.w.reportEvent = (name, payload) => events.push({ name, payload: clone(payload) });
    settings.onTapThreshold({ currentTarget: { dataset: { n: 15 } } });
    await h.storage.commitInternal(() => true);
    await tick();
    const changes = events.filter(e => e.name === 'threshold_change');
    assert.equal(changes.length, 1);
    const persisted = JSON.parse(h.w.store[h.storage.LS_KEY]);
    assert.equal(persisted.threshold, 15);
    assert.deepEqual(persisted.items, items);
    assert.equal(changes[0].payload.from, 7);
    assert.equal(changes[0].payload.to, 15);
    assert.equal(has(changes[0].payload, 'item_count'), false);
    assert.ok(changes[0].payload.session_id);
    assert.equal(changes[0].payload.device_id, persisted.deviceId);

    const track = require(trackPath);
    track.track('home_view', { item_count: 999, device_id: 'spoof', session_id: 'spoof' });
    assert.equal(events.at(-1).payload.item_count, expectedCount);
    assert.equal(events.at(-1).payload.device_id, persisted.deviceId);
    settings.onToggleAnalytics({ detail: { value: false } });
    await h.storage.commitInternal(() => true);
    await tick();
    assert.equal(JSON.parse(h.w.store[h.storage.LS_KEY]).analytics, false);
    const closing = events.filter(e => e.name === 'analytics_toggle');
    assert.equal(closing.length, 1);
    assert.deepEqual(Object.keys(closing[0].payload).sort(), ['device_id', 'enabled', 'session_id']);
    assert.equal(closing[0].payload.enabled, 'false');
    const emittedBefore = events.length;
    assert.equal(track.track('threshold_change', { from: 15, to: 30 }), false);
    assert.equal(events.length, emittedBefore);
    return { label, production_status: 'FAIL', expectedItemCount: expectedCount,
      actualItemCount: 'ABSENT', persistedThreshold: persisted.threshold,
      thresholdPayload: changes[0].payload,
      homeControl: events.find(e => e.name === 'home_view').payload,
      closingControl: closing[0].payload, disabledOrdinaryCalls: 0 };
  } finally { h.stop(); }
}

async function commonBoundaryCase() {
  const h = harness();
  try {
    await h.seed(fixture({ analytics: true, items: [realItem, demoItem] }));
    const track = require(trackPath);
    const names = Object.keys(h.core.TRACK_ALLOWED).filter(name => name !== 'analytics_toggle');
    assert.equal(names.length, 49);
    const events = [];
    h.w.reportEvent = (name, payload) => events.push({ name, payload: clone(payload) });
    const hostile = { item_count: 999, session_id: 'spoof', device_id: 'spoof', note: 'must not leave' };
    for (const name of names) {
      assert.equal(track.track(name, hostile), true);
      assert.equal(events.at(-1).payload.device_id, h.core.getDB().deviceId);
      assert.notEqual(events.at(-1).payload.session_id, 'spoof');
      assert.equal(has(events.at(-1).payload, 'note'), false);
    }
    // Expected count = 1 from this fixture and PRD common-field rule; it is NOT
    // inferred from whether the event's ALLOWED row contains item_count.
    const missing = events.filter(e => !has(e.payload, 'item_count')).map(e => e.name);
    assert.equal(missing.length, 48);
    assert.deepEqual(events.filter(e => has(e.payload, 'item_count')).map(e => [e.name, e.payload.item_count]), [['home_view', 1]]);

    // Isolate the TEST15 track delta in memory with the SAME current dependency
    // modules/qualified synthetic state. This is not a historic full build run.
    const initialSource = fs.readFileSync(path.join(evidence, 'before/miniprogram/utils/track.js'), 'utf8');
    const initial = new Module(trackPath, module);
    initial.filename = trackPath;
    initial.paths = Module._nodeModulePaths(path.dirname(trackPath));
    initial._compile(initialSource, trackPath);
    const prior = [];
    h.w.reportEvent = (name, payload) => prior.push({ name, payload: clone(payload) });
    for (const name of names) assert.equal(initial.exports.track(name, hostile), true);
    assert.equal(prior.length, 49);
    assert.equal(prior.filter(e => e.payload.item_count === 1).length, 49);
    return { production_status: 'FAIL', registeredOrdinaryEvents: names.length,
      independentlyExpectedCount: 1, currentMissingCount: missing.length, currentMissingEvents: missing,
      currentControl: ['home_view', 1], initialTrackWithCurrentDependencies: { ordinary: 49, correctCommonCounts: 49 },
      reservedFieldOverwriteBlocked: true, unlistedNoteBlocked: true };
  } finally { h.stop(); }
}

function sourceChecks() {
  const current = fs.readFileSync(path.join(root, 'miniprogram/utils/storage.js'), 'utf8');
  const before = fs.readFileSync(path.join(evidence, 'before/miniprogram/utils/storage.js'), 'utf8');
  const slice = (s, start, end) => {
    const a = s.indexOf(start), b = s.indexOf(end, a);
    assert.ok(a >= 0 && b > a); return s.slice(a, b);
  };
  const clearStart = 'function consentedClearCount(';
  const clearEnd = '\n/**\n * **App 组合备份**';
  const grant = s => { const a = s.indexOf('const grantAnalytics ='); assert.ok(a >= 0); return s.slice(a, a + 700); };
  const parts = [
    { name: 'AD010 consentedClearCount and clearAll', before: slice(before, clearStart, clearEnd), current: slice(current, clearStart, clearEnd) },
    { name: 'AD013 grantAnalytics success publication (700 chars)', before: grant(before), current: grant(current) }
  ];
  const results = parts.map(x => { assert.equal(x.current, x.before); return { name: x.name, exact: true, sha256: hash(x.current) }; });
  const coreCurrent = fs.readFileSync(path.join(root, 'miniprogram/utils/core.js'));
  assert.deepEqual(coreCurrent, fs.readFileSync(path.join(evidence, 'before/miniprogram/utils/core.js')));
  const inventory = JSON.parse(fs.readFileSync(path.join(evidence, 'arch-telemetry-events.json'), 'utf8'));
  let sites = 0;
  for (const event of inventory.events) for (const site of event.call_sites) {
    const line = fs.readFileSync(path.join(root, site.path), 'utf8').split('\n')[site.line - 1];
    assert.ok(line.includes('"' + event.event + '"') || line.includes("'" + event.event + "'"), site.path + ':' + site.line);
    sites++;
  }
  return { unchangedOldConsentSpans: results, coreInitialExact: true, coreSha256: hash(coreCurrent),
    inventoriedNames: inventory.events.length, independentlyCheckedStaticCallSites: sites,
    limitation: 'Static call-site verification is not runtime execution of 61 page actions.' };
}

(async () => {
  const output = { startedAt: new Date().toISOString(), node: process.version,
    purpose: 'AD020 current production reproduction and root-cause isolation; not a repaired-build PASS',
    method: 'Real settings/storage/current track with synthetic asynchronous wx IO; shared ordinary-entry probe; initial track loaded only in memory',
    settingsCases: [await settingsCase([realItem, demoItem], 1, 'one real plus one demo'),
      await settingsCase([demoItem], 0, 'demo only')],
    commonBoundary: await commonBoundaryCase(), sourceChecks: sourceChecks(),
    result: 'REPRODUCED', currentProductionStatus: 'FAIL', finishedAt: new Date().toISOString() };
  console.log(JSON.stringify(output, null, 2));
})().catch(error => { console.error(error); process.exitCode = 1; });
