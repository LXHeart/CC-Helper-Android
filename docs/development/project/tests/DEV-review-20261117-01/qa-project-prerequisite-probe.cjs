'use strict';
// Diagnostic only: real production modules; only wx IO is in-memory.
// Does not replace the 31 original failures or claim their full rerun passed.
const path = require('node:path');
const assert = require('node:assert/strict');
const root = path.resolve(__dirname, '../../../../..');
const { harness, fixture } = require(path.join(root, 'miniprogram/tests/_review-a1-fixture.cjs'));
async function main(){
  const h = harness();
  const track = require(path.join(root, 'miniprogram/utils/track.js'));
  const alerts = require(path.join(root, 'miniprogram/utils/alerts.js'));
  const c = h.core;
  const day = n => c.toISO(c.addDays(c.today(), n));
  const db = fixture({ items:[{id:'qa-final',name:'QA terminal item',cat:'c_food',
    prod:day(-12),shelfVal:10,shelfUnit:'d',openDate:'',openVal:'',openUnit:'m',
    directExpiry:'',note:'',createdAt:1,ackAt:1}], aiKey:'SYNTHETIC-DO-NOT-EXPORT' });
  c.setDB(db);
  for (const name of track.EVENT_IDS) track.track(name, {});
  const before = {readState:h.storage.getReadState(), events:track.EVENT_LOG.length,
    terminal:alerts.scanFinals().length, handled:!!c.getDB().items[0].handledAt};
  assert.equal(before.readState.writable,false);
  assert.equal(before.events,0);assert.equal(before.terminal,0);assert.equal(before.handled,false);
  // A genuine successful read establishes eligibility. Never stub canWrite.
  h.w.store[h.storage.LS_KEY] = JSON.stringify(db);
  const loaded = await h.storage.load();
  assert.equal(loaded.writable,true);
  for (const name of track.EVENT_IDS) track.track(name, {});
  const first = alerts.scanFinals(), second = alerts.scanFinals();
  await h.H.tick(2);
  const after = {readState:h.storage.getReadState(), events:track.EVENT_LOG.length,
    terminal:first.length, duplicateTerminal:second.length,
    handled:!!c.getDB().items[0].handledAt};
  assert.equal(after.events,track.EVENT_IDS.length);
  assert.equal(after.terminal,1);assert.equal(after.duplicateTerminal,0);assert.equal(after.handled,true);
  const secretInRead = Object.hasOwn(c.getDB(),'aiKey');
  c.getDB().aiKey = 'SYNTHETIC-DO-NOT-EXPORT';
  const payload = c.exportPayload();
  const secretInExport = /aiKey|SYNTHETIC-DO-NOT-EXPORT/.test(payload);
  assert.equal(secretInRead,false);assert.equal(secretInExport,false);
  const scanner = require(path.join(root,'tools/scan_ready_then.js'));
  const scan = scanner.scan();
  const summary = {diagnostic:'read prerequisite',before,after,
    eventsRegistered:track.EVENT_IDS.length,secretInRead,secretInExport,
    readyScanner:{files:scan.files,totalThen:scan.totalThen,compliant:scan.compliant.length,
      violations:scan.violations},boundary:'Node + memory wx IO; original minicheck cases not rerun; no GUI or live platform'};
  console.log(JSON.stringify(summary,null,2));
  h.stop();
}
main().catch(e=>{console.error(e);process.exitCode=1;});
