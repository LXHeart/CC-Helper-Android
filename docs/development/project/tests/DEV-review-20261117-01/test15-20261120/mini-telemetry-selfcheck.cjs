'use strict';
// TEST15-DATA-FIX-02 author checks; not official QA or native UI evidence.
// Reuses the independent reproduction's real settings/storage/track path.
// Only wx IO is synthetic and asynchronous; no report leaves this process.
const path = require('node:path');
const fs = require('node:fs');
const crypto = require('node:crypto');
const assert = require('node:assert/strict');
const { harness, fixture } = require(path.resolve('miniprogram/tests/_review-a1-fixture.cjs'));
const trackPath = path.resolve('miniprogram/utils/track.js');
const tick = () => new Promise(resolve => setImmediate(resolve));
const clone = value => JSON.parse(JSON.stringify(value));
const has = (value, key) => Object.prototype.hasOwnProperty.call(value, key);
const realItem = { id: 'ad020-real', name: 'synthetic real', demo: false };
const demoItem = { id: 'ad020-demo', name: 'synthetic demo', demo: true };
const hostile = { item_count: 999, session_id: 'spoof', device_id: 'spoof', note: 'must not leave' };

function asyncIO(h) {
  h.w.getStorage = o => setImmediate(() => has(h.w.store, o.key)
    ? o.success({ data: clone(h.w.store[o.key]) }) : o.fail({ errMsg: 'controlled absent' }));
  h.w.getStorageInfo = o => setImmediate(() => o.success({ keys: Object.keys(h.w.store) }));
  h.w.setStorage = o => {
    const value = clone(o.data);
    setImmediate(() => { h.w.store[o.key] = value; o.success({}); });
  };
}

async function settingsCase(items, expectedCount, detail) {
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
    const persisted = JSON.parse(h.w.store[h.storage.LS_KEY]);
    detail.thresholdPayloads = changes;
    detail.expectedItemCount = expectedCount;
    detail.persistedThreshold = persisted.threshold;
    assert.equal(changes.length, 1);
    assert.equal(persisted.threshold, 15);
    assert.deepEqual(persisted.items, items);
    assert.equal(changes[0].payload.from, 7);
    assert.equal(changes[0].payload.to, 15);
    assert.equal(changes[0].payload.item_count, expectedCount);
    assert.ok(changes[0].payload.session_id);
    assert.equal(changes[0].payload.device_id, persisted.deviceId);
    settings.onToggleAnalytics({ detail: { value: false } });
    await h.storage.commitInternal(() => true);
    await tick();
    assert.equal(JSON.parse(h.w.store[h.storage.LS_KEY]).analytics, false);
    const closing = events.filter(e => e.name === 'analytics_toggle');
    assert.equal(closing.length, 1);
    assert.deepEqual(Object.keys(closing[0].payload).sort(), ['device_id', 'enabled', 'session_id']);
    assert.equal(closing[0].payload.enabled, 'false');
    const emittedBefore = events.length;
    assert.equal(require(trackPath).track('threshold_change', { from: 15, to: 30 }), false);
    assert.equal(events.length, emittedBefore);
    detail.closingPayload = closing[0].payload;
    detail.disabledOrdinaryEmissions = 0;
  } finally { h.stop(); }
}

async function ordinaryCase(items, expectedCount, detail) {
  const h = harness();
  try {
    await h.seed(fixture({ analytics: true, items }));
    const track = require(trackPath);
    const names = Object.keys(h.core.TRACK_ALLOWED).filter(name => name !== 'analytics_toggle');
    assert.equal(names.length, 49);
    const events = [];
    h.w.reportEvent = (name, payload) => events.push({ name, payload: clone(payload) });
    // Names come from registration; expected counts come only from known fixtures.
    // The legacy omit option must not create another common-field exception.
    for (const opts of [undefined, { omitItemCount: true }]) {
      for (const name of names) assert.equal(track.track(name, hostile, opts), true);
    }
    detail.registeredOrdinaryEvents = names.length;
    detail.eventsChecked = events.length;
    detail.expectedItemCount = expectedCount;
    detail.incorrectCountEvents = events.filter(e => e.payload.item_count !== expectedCount).map(e => e.name);
    assert.deepEqual(detail.incorrectCountEvents, []);
    for (const e of events) {
      assert.equal(e.payload.device_id, h.core.getDB().deviceId);
      assert.equal(e.payload.session_id, track.SESSION_ID);
      assert.equal(has(e.payload, 'note'), false);
    }
    detail.reservedAndUnlistedFieldsProtected = true;
  } finally { h.stop(); }
}

async function toggleCase(detail) {
  const h = harness();
  try {
    await h.seed(fixture({ analytics: true, items: [null, realItem] }));
    const track = require(trackPath), db = h.core.getDB(), items = db.items;
    let reads = 0;
    const events = [];
    h.w.reportEvent = (name, payload) => events.push({ name, payload: clone(payload) });
    Object.defineProperty(db, 'items', { configurable: true, get() { reads++; throw Error('items must not be read'); } });
    try {
      for (const enabled of [true, false]) {
        for (const opts of [undefined, { omitItemCount: false }, { omitItemCount: true }, { force: true }]) {
          assert.equal(track.track('analytics_toggle', { ...hostile, enabled }, opts), true);
          const payload = events.at(-1).payload;
          assert.deepEqual(Object.keys(payload).sort(), ['device_id', 'enabled', 'session_id']);
          assert.equal(payload.enabled, String(enabled));
          assert.equal(payload.device_id, db.deviceId);
          assert.equal(payload.session_id, track.SESSION_ID);
        }
      }
      assert.equal(reads, 0);
      detail.itemReads = reads;
      detail.toggleEmissions = events.length;
      detail.options = ['absent', 'omit false', 'omit true', 'force true'];
    } finally { Object.defineProperty(db, 'items', { configurable: true, writable: true, value: items }); }
  } finally { h.stop(); }
}

async function propsCase(detail) {
  const h = harness();
  try {
    await h.seed(fixture({ analytics: true, items: [] }));
    const track = require(trackPath), events = [];
    h.w.reportEvent = (name, payload) => events.push({ name, payload: clone(payload) });
    assert.equal(track.track('filter_tap', { filter_type: 'user text', note: 'private' }), true);
    assert.equal(has(events.at(-1).payload, 'filter_type'), false);
    assert.equal(has(events.at(-1).payload, 'note'), false);
    assert.equal(track.track('filter_tap', { filter_type: 'cat' }), true);
    assert.equal(events.at(-1).payload.filter_type, 'cat');
    assert.equal(track.track('data_clear', { count: 2, item_count: 999 }), true);
    assert.equal(events.at(-1).payload.count, 2);
    assert.equal(events.at(-1).payload.item_count, 0);
    detail.dataClearPayload = events.at(-1).payload;
    detail.enumPositiveAndNegative = true;
    detail.limitation = 'Shared entry only; durable clear authorization timing is covered by the existing AD010 tests.';
  } finally { h.stop(); }
}

(async () => {
  const output = { startedAt: new Date().toISOString(), node: process.version,
    trackSha256: crypto.createHash('sha256').update(fs.readFileSync(trackPath)).digest('hex'),
    method: 'Author self-check with real production settings/storage/track and local wx IO; no native UI or real telemetry', cases: [] };
  async function check(name, fn) {
    const detail = { name };
    try { await fn(detail); detail.result = 'PASS'; }
    catch (error) { detail.result = 'FAIL'; detail.error = error.stack; }
    output.cases.push(detail);
  }
  for (const [label, items, count] of [
    ['one real plus one demo', [realItem, demoItem], 1], ['demo only', [demoItem], 0], ['empty', [], 0]
  ]) {
    await check('settings threshold: ' + label, detail => settingsCase(items, count, detail));
    await check('49 ordinary names with and without omit: ' + label, detail => ordinaryCase(items, count, detail));
  }
  await check('toggle on and off never read items', toggleCase);
  await check('business enum and clear count distinction', propsCase);
  output.result = output.cases.every(c => c.result === 'PASS') ? 'PASS' : 'FAIL';
  output.finishedAt = new Date().toISOString();
  console.log(JSON.stringify(output, null, 2));
  if (output.result !== 'PASS') process.exitCode = 1;
})().catch(error => { console.error(error); process.exitCode = 1; });
