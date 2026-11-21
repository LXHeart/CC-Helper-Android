const h=require('./u.cjs');
(async()=>{let m=await h.connect();try{
  const n='R15-047-E08-notify-a2-stable',p=await m.currentPage();
  const old=JSON.parse(h.fs.readFileSync(h.path.join(h.base,'R15-047-E08-notify-a2-attribute-failed.json')));
  const state=await h.state(m,n+'-state');
  const e1=(await p.$$('switch'))[0],v1={attribute:await e1.attribute('checked'),property:await e1.property('checked')};
  const e2=(await(await m.currentPage()).$$('switch'))[0],v2={attribute:await e2.attribute('checked'),property:await e2.property('checked')};
  for(const v of [v1,v2]){v.attributeType=typeof v.attribute;v.propertyType=typeof v.property}
  const b=await h.boundary(m,n),runtime=await m.evaluate(()=>({hooks:Object.keys(globalThis).filter(k=>/^__(QA|TR|R15|E2)/.test(k)),modalPending:!!globalThis.__R15?.modalPending,hourOriginalPresent:!!globalThis.__R15?.hourOriginal,hourFunction:Date.prototype.getHours.toString(),hour:new Date().getHours(),navigateOriginalPresent:!!globalThis.__R15?.orig.navigateTo,maintenance:getApp().globalData.maintenance,reloadPending:getApp()._reloadPending}));
  const out={time:new Date().toISOString(),operation:'read-only; no tap, no seed, no retry',oldPageId:old.pageId,pageId:p.id,samePage:p.id===old.pageId,path:p.path,elapsedMs:Date.now()-Date.parse(old.time),firstFreshQuery:v1,secondFreshQuery:v2,pageData:state.data.notify,raw:h.parsed(state.storage).notify,pending:b.pending,holds:b.holds,runtime};
  h.save(n+'-control',out);await h.shot(m,n+'-a2-V02');h.save('final-pre-restore-runtime',runtime);console.log(JSON.stringify(out));
}finally{await m.disconnect()}})().catch(e=>{h.save('final-readonly-error',{stack:e.stack});console.error(e);process.exitCode=1});
