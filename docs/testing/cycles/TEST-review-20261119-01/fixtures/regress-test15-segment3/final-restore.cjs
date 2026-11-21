const h=require('./u.cjs');
(async()=>{let m=await h.connect();try{
  const b=await h.boundary(m,'final-safety');
  const x=await m.evaluate(()=>({modalPending:!!globalThis.__R15?.modalPending,aiPending:globalThis.__R15?.aiPending?.length||0,hourOriginalPresent:!!globalThis.__R15?.hourOriginal,navigateOriginalPresent:!!globalThis.__R15?.orig.navigateTo}));
  h.save('final-safety',{time:new Date().toISOString(),pending:b.pending,holds:b.holds,outbound:b.outbound,...x});
  if(b.pending||b.holds||x.modalPending||x.aiPending)throw Error('unresolved task before restore');
  const restoration=await h.restore(m);
  const final=await m.evaluate(()=>({time:new Date().toISOString(),hooks:Object.keys(globalThis).filter(k=>/^__(QA|TR|R15|E2)/.test(k)),maintenance:getApp().globalData.maintenance,reloadPending:getApp()._reloadPending,reloadSettled:!getApp()._reloadPending,hour:new Date().getHours(),clockFixtureAbsent:!Date.prototype.getHours.toString().includes('hourHits'),currentPage:getCurrentPages().slice(-1)[0].route}));
  h.save('final-runtime-precise',final);
  if(final.hooks.length||final.maintenance||!final.reloadSettled||!final.clockFixtureAbsent)throw Error('runtime not restored');
  console.log(JSON.stringify({restoration,final}));
}finally{await m.disconnect();h.save('controller-release',{time:new Date().toISOString(),controller:'official miniprogram-automator 0.13.0',wsEndpoint:'ws://127.0.0.1:9420',disconnected:true,ideRetained:20224,guiOwner:'root after release message',remainingTasks:[]})}
const baseline=JSON.parse(h.fs.readFileSync(h.path.join(h.cycle,'inputs/regression-test15-20261120/source-baseline.json'))),pre=JSON.parse(h.fs.readFileSync(h.path.join(h.base,'source-preflight.json'))),changed=[];
for(const f of baseline.files){if(h.crypto.createHash('sha256').update(h.fs.readFileSync(h.path.join(h.root,f.path))).digest('hex')!==f.sha256)changed.push(f.path)}
const indexHash=h.crypto.createHash('sha256').update(h.fs.readFileSync(h.path.join(h.root,'.git/index'))).digest('hex');h.save('source-final',{time:new Date().toISOString(),count:baseline.files.length,changed,indexHash,indexUnchanged:indexHash===pre.indexHash});if(changed.length||indexHash!==pre.indexHash)throw Error('source/index drift');
})().catch(e=>{h.save('final-restore-error',{stack:e.stack});console.error(e);process.exitCode=1});
