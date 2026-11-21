'use strict';
// Review-only reproduction: real settings handler/commit/track, synthetic wx IO.
// Run from the project root. No GUI, network, user storage, or source writes.
const path = require('node:path');
const assert = require('node:assert/strict');
const { harness, fixture } = require(path.resolve('miniprogram/tests/_review-a1-fixture.cjs'));
const tick = () => new Promise(resolve => setImmediate(resolve));
(async function () {
  const h = harness();
  try {
    h.w.getStorage = o => setImmediate(() => Object.hasOwn(h.w.store, o.key)
      ? o.success({ data: h.w.store[o.key] }) : o.fail({ errMsg: 'controlled absent' }));
    h.w.getStorageInfo = o => setImmediate(() => o.success({ keys: Object.keys(h.w.store) }));
    h.w.setStorage = o => { const value = JSON.parse(JSON.stringify(o.data)); setImmediate(() => { h.w.store[o.key] = value; o.success({}); }); };
    const item = { id: 'review-item', name: 'synthetic', demo: false };
    await h.seed(fixture({ analytics: true, items: [item] }));
    const settings = await h.page('pages/settings/index.js');
    const observed = [];
    h.w.reportEvent = (name, payload) => observed.push({ name, payload: { ...payload } });
    settings.onTapThreshold({ currentTarget: { dataset: { n: 15 } } });
    await h.storage.commitInternal(() => true);
    await tick();
    const event = observed.find(e => e.name === 'threshold_change');
    assert.ok(event);
    assert.equal(JSON.parse(h.w.store[h.storage.LS_KEY]).threshold, 15);
    assert.equal(Object.hasOwn(event.payload, 'item_count'), false);
    const track = require(path.resolve('miniprogram/utils/track.js'));
    track.track('home_view', {});
    assert.equal(observed.at(-1).payload.item_count, 1);
    settings.onToggleAnalytics({ detail: { value: false } });
    await h.storage.commitInternal(() => true);
    await tick();
    const closing = observed.find(e => e.name === 'analytics_toggle');
    assert.equal(closing.payload.enabled, 'false');
    assert.deepEqual(Object.keys(closing.payload).sort(), ['device_id', 'enabled', 'session_id']);
    console.log(JSON.stringify({
      result: 'REPRODUCED',
      method: 'actual settings handler and production modules; asynchronous controlled wx IO',
      persistedThreshold: 15,
      observed: observed.map(e => ({ name: e.name, keys: Object.keys(e.payload).sort(),
        item_count: Object.hasOwn(e.payload, 'item_count') ? e.payload.item_count : 'ABSENT' }))
    }, null, 2));
  } finally { h.stop(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
