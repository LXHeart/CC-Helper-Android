const h=require("./h.cjs");
const crypto=require("crypto");
const TAG="R15-013-T02-dual-a3";
const A="TR19-R15-013-dual-a3-A",B="TR19-R15-013-dual-a3-B";
const KEY="shelf-life-manager-v1_todo";
const wait=ms=>new Promise(r=>setTimeout(r,ms));
const hash=v=>crypto.createHash("sha256").update(JSON.stringify(v)).digest("hex").slice(0,16);
const check=(name,ok,detail)=>{h.save(`${TAG}-${name}`,{time:new Date().toISOString(),ok,detail});if(!ok)throw Error(`${name} assertion failed`)};
async function restoreUnique(m){
  await h.overview(m);await h.install(m);
  const before=await h.boundary(m,`${TAG}-restore-pre-boundary`);
  if(before.pending||before.holds)throw Error("restore refused: pending storage operations");
  const snap=h.original();h.intent(`${TAG}-RESTORE`,"恢复本轮精确K6+extra快照；受控reportEvent下readOnly reload；不cold原analytics=true库",`${A},${B}`);
  await m.evaluate(s=>{const o=__R15.orig,expected=s.k6.concat(s.extra),current=o.getStorageInfoSync.call(wx).keys;for(const k of current)if(!expected.some(x=>x.key===k))throw Error("unexpected storage key "+k);for(const x of expected){if(x.exists)o.setStorageSync.call(wx,x.key,x.value);else o.removeStorageSync.call(wx,x.key)}return getApp().reloadData({readOnly:true}).then(()=>true)},snap);
  const k6=await h.read(m);
  const extra=await m.evaluate(ks=>{const o=__R15.orig;return o.getStorageInfoSync.call(wx).keys.filter(k=>!ks.includes(k)).map(key=>({key,exists:true,type:typeof o.getStorageSync.call(wx,key),value:o.getStorageSync.call(wx,key)}))},h.keys());
  const result={time:new Date().toISOString(),k6Exact:h.eq(k6,snap.k6),extraExact:h.eq(extra,snap.extra),expectedK6:snap.k6.map(x=>({key:x.key,exists:x.exists,type:x.type,hash:x.exists?hash(x.value):null})),actualK6:k6.map(x=>({key:x.key,exists:x.exists,type:x.type,hash:x.exists?hash(x.value):null})),expectedExtra:snap.extra.map(x=>({key:x.key,exists:x.exists,type:x.type,hash:x.exists?hash(x.value):null})),actualExtra:extra.map(x=>({key:x.key,exists:x.exists,type:x.type,hash:x.exists?hash(x.value):null}))};
  await m.evaluate(()=>{if(__R15.pending||__R15.holds.length)throw Error("pending hook during unhook");const orig=__R15.orig;for(const k of Object.keys(orig))wx[k]=orig[k];delete globalThis.__R15;return true});
  result.runtime=await m.evaluate(()=>({hooks:Object.keys(globalThis).filter(k=>/^__(QA|TR|E2|R15)/.test(k)),maintenance:getApp().globalData.maintenance,reloadPending:getApp()._reloadPending}));
  result.pendingBeforeClear=JSON.parse(h.fs.readFileSync(h.path.join(h.base,"pending.json")));
  h.save("pending",{});result.pendingAfterClear=JSON.parse(h.fs.readFileSync(h.path.join(h.base,"pending.json")));
  h.save(`${TAG}-restoration`,result);h.event("restoration",{tag:TAG,...result});
  if(!result.k6Exact||!result.extraExact||result.runtime.hooks.length||result.runtime.maintenance!==null||result.runtime.reloadPending!==null||Object.keys(result.pendingAfterClear).length)throw Error("restoration verification failed");
  return result;
}
(async()=>{
 let m,seeded=false,finalResult=null;
 try{
  h.note(`\n## ${TAG} fresh dual-page overlap (2026-11-21)\n\n独立attempt3；D-222/D-224；合成A/B；官方miniprogram-automator 0.13.0连接实际IDE窗口；本轮过程及每阶段原件见fixtures/regress-test15-segment2/${TAG}-*.json，截图位于screenshots/regress-test15/segment2。\n`);
  m=await h.connect();await h.install(m);
  const pre=await h.evaluate;
  const initial=await h.state(m,`${TAG}-before-seed`);
  check("single-overview",initial.path==="pages/overview/index"&&initial.stack.length===1,{path:initial.path,stack:initial.stack});
  m=await h.seed(m,TAG,h.db(),[h.task(A,h.day()),h.task(B,h.day())]);seeded=true;
  let s=await h.state(m,`${TAG}-seeded-overview`);
  await h.view(m,2);let list=await h.state(m,`${TAG}-list-before-A`);
  check("list-rendered",list.path&&list.stack.length>=2,{path:list.path,pageId:list.pageId,stack:list.stack});
  await h.shot(m,`${TAG}-01-list-A-B`);
  const listId=list.pageId;await h.tap(m,`.body[data-id="${A}"]`);
  let detail=await h.state(m,`${TAG}-A-detail-before-submit`);
  check("A-detail-distinct-page",detail.pageId!==listId,{listId,detailId:detail.pageId,path:detail.path,stack:detail.stack});
  await h.shot(m,`${TAG}-02-A-detail`);
  await h.config(m,{rules:[{api:"setStorage",key:KEY,left:1,mode:"hold",label:`${TAG}-A-first-write`} ]});
  await h.tapText(m,".td-op","完成");
  let held=await h.boundary(m,`${TAG}-A-hold-boundary`);let heldState=await h.state(m,`${TAG}-A-held-state`);
  const aWrite=held.log.filter(x=>x.op==="setStorage"&&x.key===KEY);
  check("A-write-held",held.pending===1&&held.holds===1&&aWrite.length===1&&detail.pageId===heldState.pageId,{pending:held.pending,holds:held.holds,aWrite,pageId:heldState.pageId});
  await h.shot(m,`${TAG}-03-A-held`);
  const stackBeforeBack=(await m.pageStack()).map(x=>({path:x.path,id:x.id}));
  await m.navigateBack();await wait(500);
  let back=await h.state(m,`${TAG}-return-list`);
  check("returned-to-live-list",back.pageId===listId&&back.path===list.path&&stackBeforeBack.length===list.stack.length+1,{listId,listPage:list.path,backId:back.pageId,backPath:back.path,stackBeforeBack});
  await h.shot(m,`${TAG}-04-list-A-held`);
  const tapAt=Date.now();await h.tap(m,`.task-tick[data-id="${B}"]`);
  let overlap=await h.boundary(m,`${TAG}-B-overlap-boundary`);let overlapState=await h.state(m,`${TAG}-B-overlap-state`);
  const writes=overlap.log.filter(x=>x.op==="setStorage"&&x.key===KEY),callbacks=overlap.log.filter(x=>x.op==="setStorageCallback"&&x.key===KEY);
  check("B-queued-while-A-pending",overlap.pending===1&&overlap.holds===1&&writes.length===1&&overlapState.data?.undo?.committing===true,{tapAt,pending:overlap.pending,holds:overlap.holds,writes,callbacks,pageId:overlapState.pageId,stack:overlapState.stack,undo:overlapState.data?.undo});
  await h.shot(m,`${TAG}-05-B-queued-A-pending`);
  const released=await h.release(m,true);await wait(500);
  let failedBoundary=await h.boundary(m,`${TAG}-A-fail-boundary`);let failedLive=await h.state(m,`${TAG}-after-A-fail-live`);
  const callbacksAfter=failedBoundary.log.filter(x=>x.op==="setStorageCallback"&&x.key===KEY);
  const postWrites=failedBoundary.log.filter(x=>x.op==="setStorage"&&x.key===KEY);
  check("A-fails-then-B-success",released.api==="setStorage"&&released.key===KEY&&failedBoundary.pending===0&&failedBoundary.holds===0&&postWrites.length===2&&callbacksAfter.filter(x=>x.type==="success").length===1&&callbacksAfter.filter(x=>x.type==="fail").length===1,{released,pending:failedBoundary.pending,holds:failedBoundary.holds,writes:postWrites,callbacks:callbacksAfter,pageId:failedLive.pageId});
  await h.shot(m,`${TAG}-06-A-failed-B-success`);
  m=await h.cold(m,`${TAG}-first-cold`);let cold1=await h.state(m,`${TAG}-first-cold-state`);let tasks1=h.parsed(cold1.storage,2).tasks;
  const first={tasks:tasks1.map(x=>({id:x.id,done:x.done,doneAt:x.doneAt})),count:tasks1.length,pending:(await h.boundary(m,`${TAG}-first-cold-boundary`)).pending};h.save(`${TAG}-first-cold-result`,first);
  check("first-cold-preserves-one-failure-one-success",tasks1.length===2&&tasks1.find(x=>x.id===A)?.done===false&&tasks1.find(x=>x.id===B)?.done===true&&first.pending===0,first);
  await h.shot(m,`${TAG}-07-first-cold-A-open-B-done`);
  await h.view(m,2);const retryList=await h.state(m,`${TAG}-retry-list`);
  check("retry-list-shows-A-open",h.parsed(retryList.storage,2).tasks.find(x=>x.id===A)?.done===false,{pageId:retryList.pageId,path:retryList.path});
  await h.tap(m,`.task-tick[data-id="${A}"]`);let retryBoundary=await h.boundary(m,`${TAG}-retry-boundary`);
  check("real-UI-retry-A",retryBoundary.pending===0&&retryBoundary.holds===0&&retryBoundary.log.some(x=>x.op==="setStorage"&&x.key===KEY)&&retryBoundary.log.some(x=>x.op==="setStorageCallback"&&x.key===KEY&&x.type==="success"),{pending:retryBoundary.pending,holds:retryBoundary.holds,log:retryBoundary.log});
  m=await h.cold(m,`${TAG}-retry-cold`);let cold2=await h.state(m,`${TAG}-retry-cold-state`);let tasks2=h.parsed(cold2.storage,2).tasks;
  const last={tasks:tasks2.map(x=>({id:x.id,done:x.done,doneAt:x.doneAt})),count:tasks2.length,pending:(await h.boundary(m,`${TAG}-retry-cold-boundary`)).pending};h.save(`${TAG}-retry-cold-result`,last);
  check("retry-cold-both-complete-once",tasks2.length===2&&tasks2.filter(x=>x.id===A||x.id===B).length===2&&tasks2.every(x=>x.id===A||x.id===B)&&tasks2.every(x=>x.done===true)&&last.pending===0,last);
  await h.shot(m,`${TAG}-08-retry-cold-both-done`);
  finalResult={attempt:TAG,firstCold:first,retryCold:last,release:released,pageIds:{list:listId,detail:detail.pageId,returnedList:back.pageId,overlap:overlapState.pageId},heldCallbacks:callbacksAfter};
 }catch(e){
  h.save(`${TAG}-error`,{time:new Date().toISOString(),message:e.message,stack:e.stack});
  h.note(`\n|R15-013-T02/${TAG}|${new Date().toISOString()} / attempt3|官方automator真实tap；模拟器；受控K6写入故障|工具/前置/断言失败：${e.message}；保留错误原件并执行精确恢复|BLOCKED|${TAG}-error.json|\n`);
  throw e;
 }finally{
  if(m){
   try{let b=await h.boundary(m,`${TAG}-final-boundary`);if(b.holds){for(let i=0;i<b.holds;i++)await h.release(m,true);await wait(500);b=await h.boundary(m,`${TAG}-final-released-boundary`);}if(b.pending||b.holds)throw Error(`unsettled test operations pending=${b.pending} holds=${b.holds}`);if(seeded){const restoration=await restoreUnique(m);h.result("R15-013-T02",`${TAG}-restoration`,"PASS",JSON.stringify({k6Exact:restoration.k6Exact,extraExact:restoration.extraExact,hooks:restoration.runtime.hooks.length}),`${TAG}-restoration.json`);}if(finalResult){h.result("R15-013-T02",`${TAG}-dual-page-overlap`,"PASS",JSON.stringify(finalResult),`${TAG}-first-cold-result.json / ${TAG}-retry-cold-result.json`);h.save(`${TAG}-summary`,finalResult);} }catch(cleanup){h.save(`${TAG}-cleanup-error`,{time:new Date().toISOString(),message:cleanup.message,stack:cleanup.stack});h.note(`\n恢复异常 ${TAG}: ${cleanup.message}; 详见${TAG}-cleanup-error.json。\n`);process.exitCode=1;}
   try{await m.disconnect();h.event("controller-release",{tag:TAG,disconnected:true});}catch(e){h.save(`${TAG}-disconnect-error`,{message:e.message});process.exitCode=1;}
  }
 }
})().catch(e=>{console.error(e.stack);process.exitCode=1});
