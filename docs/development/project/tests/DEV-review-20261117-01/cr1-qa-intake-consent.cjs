'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const snapshot = fs.readFileSync(path.join(__dirname,'cr1-before-location.txt'),'utf8').trim();
const {harness,fixture} = require(path.join(snapshot,'miniprogram/tests/_review-a1-fixture.cjs'));
async function inspect(){
  const host = harness();
  const trace = [];
  let sequence = 0;
  const record = (event,details={}) => {
    trace.push({sequence:++sequence,event,...details});
    console.log(JSON.stringify(trace.at(-1)));
  };
  try {
    await host.seed(fixture({analytics:false}));
    const key = host.storage.LS_KEY;
    const persisted = () => JSON.parse(host.w.store[key]).analytics;
    const track = require(path.join(snapshot,'miniprogram/utils/track.js'));
    const settings = await host.page('pages/settings/index.js');
    const events = [];
    host.w.reportEvent = name => { events.push(name); record('mock reportEvent',{name,persisted:persisted()}); };
    const ledger = await host.page('pages/ledger/index.js');
    assert.equal(persisted(),false);
    assert.deepEqual(events,[]);
    record('persisted disabled',{accepted:track.analyticsOn(),ordinary:events.length});
    const save = host.w.setStorage;
    let errors = 0;
    let proposedVisible;
    host.w.setStorage = options => {
      if(options.key !== key) return save(options);
      errors++;
      proposedVisible = track.analyticsOn();
      record('write refused',{accepted:proposedVisible,persisted:persisted()});
      options.fail({errMsg:'synthetic write failure'});
    };
    settings.onToggleAnalytics({detail:{value:true}});
    await host.H.tick(3);
    assert.equal(errors,1);
    assert.equal(persisted(),false);
    assert.equal(track.analyticsOn(),false);
    ledger.onShow();
    await host.H.tick(2);
    assert.deepEqual(events,[]);
    record('after rollback',{accepted:track.analyticsOn(),persisted:persisted(),ordinary:events.length});
    host.w.setStorage = save;
    settings.onToggleAnalytics({detail:{value:true}});
    await host.H.tick(3);
    assert.equal(persisted(),true);
    assert.equal(track.analyticsOn(),true);
    ledger.onShow();
    await host.H.tick(2);
    assert.deepEqual(events,['analytics_toggle','ledger_home_view']);
    record('committed positive control',{ordinary:events.filter(name=>name==='ledger_home_view').length,persisted:persisted()});
    record('read-only observation',{consentAheadOfPersistence:proposedVisible,scope:'ordinary events exercised only in settled states'});
    assert.equal(proposedVisible,false,'analytics must stay disabled until the enabling write succeeds');
  } finally { host.stop(); }
}
inspect().catch(error=>{console.error(error);process.exitCode=1;});
