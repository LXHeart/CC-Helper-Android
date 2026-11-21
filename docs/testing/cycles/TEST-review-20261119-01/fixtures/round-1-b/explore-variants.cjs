const h=require('./b.cjs');
const fs=h.fs;
(async()=>{
 let m=await h.connect(),start=Date.now(),prior=JSON.parse(fs.readFileSync(h.path.join(h.base,'explore-session.json'))),priorMs=prior.elapsedMs,steps=[];
 const plans=[['ledger','todo','cancel'],['weight','todo','fail'],['todo','todo','success'],['ledger','all','cancel'],['weight','all','fail'],['todo','all','success'],['ledger','todo','success'],['weight','todo','cancel'],['todo','all','fail'],['ledger','all','fail'],['weight','all','success'],['todo','all','cancel']];
 try{
  h.note(`\n## B探索变体（安全续段）\n\n首段7轮实际操作计${priorMs}ms；暂停与准备间隔排除。变体开始${new Date(start).toISOString()}，不同来源/快速分组/子页返回/清理顺序；累计实际操作>=900000ms。`);
  let i=0;
  while(priorMs+Date.now()-start<900000 || i<plans.length){
   const [source,scope,mode]=plans[i%plans.length],n='EXP-B-V'+String(++i).padStart(2,'0'),draftText=n+'-draft',hypothesis=`${source}来源经过快速设置分组及子页后${scope}/${mode}，应回原来源；草稿按清理范围保留或失效，其他记录不受无关切组影响。`;
   h.note(`探索意图${n}：${hypothesis} 对象TR19-B-*；pending=seed/GUI；每变体K6恢复。`);
   m=await h.init(m,n);await h.tap(m,'.q-todo');await h.input(m,'.td-input',draftText);await h.tap(m,'.td-cancel');
   let sourceBefore,undo=null;
   if(source==='ledger'){await h.tap(m,'.q-ledger');await h.input(m,'.value-input',String(80+i)+'.25');sourceBefore=await h.state(m,n+'-source-before');await h.tap(m,'.quick-note-go');}
   else {await h.view(m,source==='weight'?3:2);if(source==='todo'){let at=Date.now();await h.fasttap(m,'.task-tick[data-id="TR19-B-todo"]');await h.sleep(100);await h.fasttap(m,'.undo-btn');await h.sleep(120);undo={elapsedMs:Date.now()-at,done:h.parsed(await h.read(m),2).tasks[0].done};}sourceBefore=await h.state(m,n+'-source-before');await h.tap(m,source==='weight'?'.topbar-btn':'.td-set-btn');}
   const groups=i%2?['common','weight','expiry','todo','ledger']:['ledger','todo','expiry','common','weight'];
   const rapidStart=Date.now();for(const g of groups)await h.fasttap(m,'.chip[data-key="'+g+'"]');await h.sleep(150);const rapidEnd=Date.now();
   const subOrder=i%2?['weight','ledger']:['ledger','weight'],subReturns=[];
   for(const g of subOrder){await h.tap(m,'.chip[data-key="'+g+'"]');await h.tapText(m,'.row',g==='weight'?'瘦了么设置':'记账设置');await h.back(m);let s=await h.state(m,n+'-'+g+'-subreturn');subReturns.push({expected:g,actual:s.data.focus,path:s.path});}
   await h.tap(m,'.chip[data-key="'+(scope==='all'?'common':'todo')+'"]');
   let beforeClear=await h.read(m);await h.install(m,{modal:mode==='cancel'?'cancel':'confirm',rules:mode==='fail'?[{api:'removeStorage',key:h.orig[scope==='all'?0:2].key,label:'exploration-clear-failure'}]:[]});
   await h.clear(m,scope);if(mode==='cancel'&&i%2===1)await h.clear(m,scope);
   let cleared=await h.state(m,n+'-clear');await h.back(m);let returned=await h.state(m,n+'-source-return');await h.back(m);
   let overview=await h.state(m,n+'-overview');await h.tap(m,'.q-todo');let draft=await h.state(m,n+'-draft-return');
   await h.input(m,'.td-input',n+'-next-draft');await h.tap(m,'.td-cancel');await h.tap(m,'.q-todo');let nextDraft=await h.state(m,n+'-next-draft');await h.tap(m,'.td-cancel');
   let boundary=await h.logs(m,n),success=mode==='success';
   const checks={sourceReturned:returned.path===sourceBefore.path,subgroupReturned:subReturns.every(x=>x.expected===x.actual),todoDraftLifecycle:draft.data.form.title===(success?'':draftText),newDraftSurvivesReturn:nextDraft.data.form.title===n+'-next-draft',noNewPending:boundary.pending.length===0};
   if(!success)checks.storageExact=h.equal(beforeClear,cleared.storage);else if(scope==='all')checks.sixAbsent=cleared.storage.every(x=>!x.exists);else checks.otherFiveExact=h.equal(beforeClear.filter((x,j)=>j!==2),cleared.storage.filter((x,j)=>j!==2));
   if(source==='ledger')checks.ledgerDraftPreserved=h.equal(sourceBefore.data.form,returned.data.form);
   if(undo)checks.undoEffective=undo.elapsedMs<5000&&undo.done===false;
   let entry={n,source,scope,mode,businessDay:new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Shanghai'}),hypothesis,rapidGroups:groups,rapidMs:rapidEnd-rapidStart,subReturns,undo,checks,overviewTodoDue:overview.data.todoDue,fixtureDue:h.parsed(sourceBefore.storage,2).tasks[0].dueISO,evidencePrefix:n};
   steps.push(entry);h.save('explore-variants-session',{start:new Date(start).toISOString(),now:new Date().toISOString(),priorActiveMs:priorMs,segmentElapsedMs:Date.now()-start,totalActiveMs:priorMs+Date.now()-start,steps});h.note(`变体${n}：${JSON.stringify(entry)}`);
   m=await h.restore(m,n);console.log(n,source,scope,mode,'activeSeconds',Math.round((priorMs+Date.now()-start)/1000),checks);
  }
  let end=Date.now(),summary={firstSegmentStart:prior.start,firstSegmentActiveMs:priorMs,firstSegmentRounds:prior.steps.length,secondSegmentStart:new Date(start).toISOString(),end:new Date(end).toISOString(),secondSegmentActiveMs:end-start,totalActiveMs:priorMs+end-start,excludedGap:true,rounds:prior.steps.length+steps.length,firstSteps:prior.steps,variantSteps:steps};h.save('explore-final',summary);h.note(`B探索结束：合计实际操作${summary.totalActiveMs}ms；${summary.rounds}轮（首段${prior.steps.length}、变体${steps.length}）；间隔不计。详explore-final.json。`);
 }catch(e){h.save('explore-variants-exception',{error:e.stack,start:new Date(start).toISOString(),now:new Date().toISOString(),priorMs,steps});console.error(e);process.exitCode=1}finally{await m.disconnect()}
})()
