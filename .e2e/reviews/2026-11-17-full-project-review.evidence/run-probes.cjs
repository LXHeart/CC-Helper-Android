'use strict';
const {spawnSync}=require('node:child_process');
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const files=['probes','probes-extra','probes-kit','probes-ledger','probes-storage-extra'];
const all={};
for(const file of files){
  const r=spawnSync(process.execPath,['--require',path.join(__dirname,'freeze-clock.cjs'),path.join(__dirname,file+'.cjs')],{encoding:'utf8',env:{...process.env,TZ:'Asia/Shanghai'}});
  fs.writeFileSync(path.join(__dirname,file+'.log'),r.stdout+r.stderr);
  assert.equal(r.status,0,file+' failed: '+r.stderr);
  for(const line of r.stdout.split('\n')){
    if(!line.startsWith('{'))continue;
    const item=JSON.parse(line);all[item.id]=item;
  }
}
const checks=[
 ['R1-main-read-failure', x=>x.afterStartupItems===0 && x.afterStartupLedger===0 && x.afterStartupWeight===0 && !x.loadError],
 ['R1-todo-read-failure', x=>x.ok && JSON.stringify(x.diskIds)==='["new"]'],
 ['R1-read-failure-with-prefs', x=>x.diskBeforeWrite===1 && x.diskAfterWrite===0 && !x.loadError],
 ['R1-clear-read-failure-false-success', x=>x.reportedSuccess && x.remainingTasks===1],
 ['R15-ledger-failed-delete', x=>x.afterFail.inMemory===0 && x.afterFail.onDisk===1 && x.afterUnrelatedSave===0],
 ['R5-voice-unit-overwrite', x=>x.filled.text==='67.5' && x.filled.unit==='jin' && x.persisted[0].weightG===33750],
 ['R4-todo-stale-rmw', x=>!x.finalTasks[0].done && x.finalTasks[1].done],
 ['R16-backup-fails-raw-overwritten', x=>!x.backupExists && x.mainItems.length===0],
 ['R2-todo-clear-cross-module', x=>x.beforeLedgerAmount==='123.45' && x.afterLedgerAmount==='' && x.todoRemoved],
 ['R6-overview-cancel', x=>x.nav[0].kind==='redirect' && x.nav[0].url==='/pages/weight/index'],
 ['R7-corrupt-card', x=>!x.ledgerError && x.ledgerExpense==='¥0.00' && !x.weightError && x.weightValue==='null'],
 ['R8-category-double-submit', x=>x.matches===2],
 ['R9-retry-no-read', x=>x.loadError && x.readCalls===0],
 ['R9-startup-retry', x=>x.startupLoadError && x.retryReadCalls===0 && x.stillLoadError && x.diskItems===1],
 ['R10-compress-wrong-file', x=>x.shownKB===180 && x.shownOK && x.tested==='file-q0.6' && x.saved[0]==='file-q0.9'],
 ['R11-stitch-reorder-delete', x=>x.moved.ui.join() === 'B,A' && x.moved.drawn.join()==='A,B' && x.afterDeleteUI.join()==='A' && x.afterDeleteDrawn.join()==='A,B'],
 ['R12-stitch-gap', x=>x.selectedGap===40 && x.actualSecondTop===x.firstHeight],
 ['R13-stitch-export-ratio', x=>x.canvasWidth===640 && x.drawWidth===1000 && x.drawHeight===640],
 ['R14-grid-aborts-on-failure', x=>x.expectedAttempts===9 && x.actualAttempts===3],
 ['R3-partial-clear-stale-draft', x=>x.afterClearCount===0 && x.retainedDraft==='456.78' && x.afterOldSave===1]
];
for(const [id,check] of checks){assert(all[id],id+' missing');assert(check(all[id]),id+' no longer reproduces; review baseline/fix');console.log('REPRODUCED '+id);}
console.log('Observed 20 synthetic scenarios covering 15 confirmed findings and one known contract conflict. This is defect reproduction, not product acceptance PASS.');
