'use strict';
// AD020 / TEST15-DATA-FIX-02. Independent expectations: expiry PRD §12
// common fields (1393–1395), demo exclusion (1362), table enums; task v1.2 §5.
// Event registry enumerates names only; it does not decide whether count is required.
const test = require('node:test');
const assert = require('node:assert/strict');
const {harness, fixture, clone} = require('./_review-a1-fixture.cjs');
const tick = () => new Promise(resolve => setImmediate(resolve));

function setup(t){
  const h = harness(), w = h.w;
  t.after(() => h.stop());
  h.io = []; h.reports = [];
  for (const name of ['getStorage', 'getStorageInfo', 'setStorage', 'removeStorage']){
    const original = w[name];
    w[name] = options => {
      h.io.push({name, key:options.key});
      setImmediate(() => original(options));
    };
  }
  w.reportEvent = (name, payload) => h.reports.push({name, payload:clone(payload)});
  h.drain = async () => { await h.storage.commitInternal(() => true); await tick(); };
  h.disk = () => JSON.parse(w.store[h.storage.LS_KEY]);
  h.track = require('../utils/track.js');
  return h;
}

const real = {id:'qa-real', name:'合成物品', cat:'c_food', directExpiry:'2099-01-01', createdAt:1};
const demo = {...real, id:'qa-demo', demo:true};
// Counts deliberately authored from fixture intent, never calculated with the code under test.
const samples = [
  {name:'one real plus demo', items:[real,demo], count:1},
  {name:'demo only', items:[demo], count:0},
  {name:'empty', items:[], count:0}
];
function common(payload, count, deviceId){
  assert.equal(payload.item_count, count, 'AD020 ordinary event requires independent non-demo item_count');
  assert.equal(typeof payload.item_count, 'number');
  assert.equal(payload.device_id, deviceId);
  assert.match(payload.session_id, /^s-[0-9a-f]+$/);
}

for (const sample of samples){
  test('TELEMETRY-T01 real settings threshold persists then emits common count: '+sample.name, async t => {
    const h = setup(t);
    await h.seed(fixture({items:sample.items}));
    const p = await h.page('pages/settings/index.js');
    const before = clone(h.disk().items), deviceId = h.core.getDB().deviceId;
    h.reports.length = 0; h.io.length = 0;
    p.onTapThreshold({currentTarget:{dataset:{n:15}}});
    assert.equal(h.reports.length, 0, 'threshold must not report before async persistence');
    await h.drain();
    assert(h.io.some(op => op.name === 'setStorage' && op.key === h.storage.LS_KEY));
    assert.equal(h.disk().threshold, 15);
    assert.equal(p.data.threshold, 15);
    assert.deepEqual(h.disk().items, before);
    assert.deepEqual(h.reports.map(e => e.name), ['threshold_change']);
    const payload = h.reports[0].payload;
    assert.equal(payload.from, 7); assert.equal(payload.to, 15);
    common(payload, sample.count, deviceId);
    assert.deepEqual(Object.keys(payload).sort(), ['device_id','from','item_count','session_id','to']);
    p.onToggleAnalytics({detail:{value:false}});
    await h.drain();
    assert.equal(h.disk().analytics, false); assert.equal(p.data.analytics, false);
    assert.deepEqual(h.reports.map(e => e.name), ['threshold_change','analytics_toggle']);
    assert.deepEqual(Object.keys(h.reports[1].payload).sort(), ['device_id','enabled','session_id']);
    assert.equal(h.reports[1].payload.enabled, 'false');
    h.track.track('threshold_change', {from:15,to:7});
    assert.equal(h.reports.length, 2, 'disabled ordinary telemetry must stay silent');
  });
}

test('TELEMETRY-T02 all 49 ordinary names require common fields even with omit and malicious props', async t => {
  const h = setup(t), names = h.track.EVENT_IDS.filter(name => name !== 'analytics_toggle');
  assert.equal(h.track.EVENT_IDS.length, 50); assert.equal(names.length, 49);
  assert(names.includes('home_view') && names.includes('voice_example_view'));
  const observed = [];
  for (const sample of samples){
    await h.seed(fixture({items:sample.items}));
    const deviceId = h.core.getDB().deviceId;
    for (const opts of [undefined, {omitItemCount:true}]) for (const name of names){
      const start = h.reports.length;
      h.track.track(name, {item_count:999, session_id:'override', device_id:'override', note:'private'}, opts);
      assert.equal(h.reports.length, start+1, name+' must reach the local platform boundary once');
      const payload = h.reports.at(-1).payload;
      common(payload, sample.count, deviceId);
      assert.deepEqual(Object.keys(payload).sort(), ['device_id','item_count','session_id'], name);
      observed.push(name);
    }
  }
  assert.equal(observed.length, 294);
  assert.equal(new Set(observed).size, 49);
});

test('TELEMETRY-T03 business enums and payload allowlist remain separate from mandatory common fields', async t => {
  const h = setup(t); await h.seed(fixture({items:[real,demo]}));
  h.track.track('filter_tap', {filter_type:'not-an-enum',filter_value:'c_food',note:'private',item_count:999});
  let payload = h.reports.at(-1).payload;
  common(payload, 1, h.core.getDB().deviceId);
  assert.equal(payload.filter_value, 'c_food');
  assert.equal(Object.hasOwn(payload, 'filter_type'), false);
  assert.equal(Object.hasOwn(payload, 'note'), false);
  h.track.track('filter_tap', {filter_type:'cat',filter_value:'c_food'});
  assert.equal(h.reports.at(-1).payload.filter_type, 'cat');
  h.track.track('notify_toggle', {enabled:false});
  payload = h.reports.at(-1).payload;
  assert.equal(payload.enabled, 'false'); common(payload, 1, h.core.getDB().deviceId);
  h.track.track('home_view', {filter:'all',expired:0,expiring:0,normal:1,unread_count:0,item_count:999});
  payload = h.reports.at(-1).payload;
  common(payload, 1, h.core.getDB().deviceId);
  assert.equal(payload.normal, 1); assert.equal(payload.unread_count, 0);
});

test('TELEMETRY-T04 both toggle values exclude items before evaluation, independently of omit', async t => {
  const h = setup(t); await h.seed(fixture({items:[real,demo]}));
  const db = h.core.getDB(), items = db.items, deviceId = db.deviceId;
  let accesses = 0;
  Object.defineProperty(db, 'items', {configurable:true,get(){accesses++;throw Error('items must not be inspected');}});
  try{
    for (const enabled of [true,false]) for (const opts of [undefined,{force:true},{force:true,omitItemCount:false},{force:true,omitItemCount:true}]){
      const start = h.reports.length;
      h.track.track('analytics_toggle', {enabled,item_count:999,session_id:'override',device_id:'override',note:'private'}, opts);
      assert.equal(accesses, 0, 'toggle must not evaluate items for either value or omit setting');
      assert.equal(h.reports.length, start+1);
      const payload = h.reports.at(-1).payload;
      assert.deepEqual(Object.keys(payload).sort(), ['device_id','enabled','session_id']);
      assert.equal(payload.enabled, String(enabled)); assert.equal(payload.device_id, deviceId);
      assert.match(payload.session_id, /^s-[0-9a-f]+$/);
    }
  }finally{ Object.defineProperty(db, 'items', {configurable:true,writable:true,enumerable:true,value:items}); }
});
