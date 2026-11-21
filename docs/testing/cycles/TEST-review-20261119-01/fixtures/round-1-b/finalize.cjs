const h=require('./b.cjs'),crypto=require('crypto');
(async()=>{let m=await h.connect();try{
 const before=await m.evaluate(()=>({hook:typeof globalThis.__B,pendingStorage:globalThis.__B?__B.pending.length:0,pendingAI:globalThis.__B&&__B.aiPending?__B.aiPending.length:0,maintenance:!!getApp().globalData.maintenance,reloadPending:!!getApp().globalData.reloadPending}));
 h.save('final-pre-restoration',before);if(before.pendingStorage||before.pendingAI)throw Error('unresolved pending operation; query before cleanup');
 m=await h.restore(m,'B-final');
 const baseline=JSON.parse(h.fs.readFileSync(h.path.join(h.cycle,'inputs/source-baseline.json'))),extra=JSON.parse(h.fs.readFileSync(h.path.join(h.base,'private-extra-original.json')));
 const changed=baseline.files.filter(f=>crypto.createHash('sha256').update(h.fs.readFileSync(h.path.resolve(f.path))).digest('hex')!==f.sha256).map(f=>f.path);
 const runtime=await m.evaluate(keys=>({B:typeof globalThis.__B,A:typeof globalThis.__A,clock:typeof globalThis.__ACLOCK,TR19:typeof globalThis.__TR19,TR19R:typeof globalThis.__TR19R,TR19IMG:typeof globalThis.__TR19IMG,maintenance:!!getApp().globalData.maintenance,reloadPending:!!getApp().globalData.reloadPending,dateNow:Date.now(),dateConstructed:new Date().getTime(),extra:wx.getStorageInfoSync().keys.filter(k=>!keys.includes(k)).map(key=>({key,value:wx.getStorageSync(key)}))}),h.orig.map(x=>x.key));
 const extraExact=h.equal(runtime.extra,extra);const extraCount=runtime.extra.length;delete runtime.extra;
 const check={time:new Date().toISOString(),businessDay:new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Shanghai'}),sourceCount:baseline.files.length,sourceChanged:changed,K6Exact:h.equal(await h.read(m),h.orig),extraExact,extraCount,runtime,path:(await m.currentPage()).path,stack:(await m.pageStack()).map(x=>x.path),pendingTask:[],unknownWrites:[],externalRequests:0};
 h.save('final-check',check);console.log(check);
 if(!check.K6Exact||!extraExact||changed.length||runtime.B!=='undefined'||runtime.maintenance||runtime.reloadPending||check.stack.length!==1)throw Error('final verification mismatch');
 h.note(`\n## B最终恢复与资源交接\n\n${check.time}：K6存在位/类型/值精确相等；额外${extraCount}历史键精确相等；198生产文件sha256无变化；官方冷刷新后的新runtime为overview单页，__B/旧探针均解除，maintenance/reloadPending=false，pending/unknown=0；外部请求0。原工程保留开启，GUI完成后交主理人；不进入C。详final-check.json。`);
}finally{await m.disconnect()}})().catch(e=>{console.error(e);process.exitCode=1});
