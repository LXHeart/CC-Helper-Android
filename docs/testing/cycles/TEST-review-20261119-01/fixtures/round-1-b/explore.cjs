const h=require('./b.cjs');
(async()=>{
  let m=await h.connect(),start=Date.now(),deadline=start+15*60*1000,round=0,steps=[];
  try{
    h.note(`\n## B探索会话\n\n开始${new Date(start).toISOString()}；计划连续真实操作15分钟，范围返回/清理/旧撤销/设置，D222；无纯等待凑时。每轮实际交互与读数写explore-session.json；业务日期逐轮按Asia/Shanghai记录。`);
    while(Date.now()<deadline){
      let n='EXP-B-'+String(++round).padStart(2,'0'),mode=round%3===0?'success':round%3===1?'cancel':'fail';
      m=await h.init(m,n);
      let baseline=await h.read(m),businessDay=new Date().toLocaleDateString('en-CA',{timeZone:'Asia/Shanghai'});
      await h.tap(m,'.q-todo');await h.input(m,'.td-input',n+'-draft');await h.tap(m,'.td-cancel');await h.view(m,2);
      let completeAt=Date.now();await h.fasttap(m,'.task-tick[data-id="TR19-B-todo"]');await h.sleep(120);
      await h.fasttap(m,'.undo-btn');await h.sleep(150);let undoRead=await h.read(m),undoMs=Date.now()-completeAt;
      await h.tap(m,'.td-set-btn');for(let group of ['weight','ledger','expiry','common','todo'])await h.tap(m,'.chip[data-key="'+group+'"]');
      await h.install(m,{modal:mode==='cancel'?'cancel':'confirm',rules:mode==='fail'?[{api:'removeStorage',key:h.orig[2].key,label:'explore-fail'}]:[]});
      await h.clear(m,'todo');let s=await h.state(m,n+'-clear');
      await h.tap(m,'.chip[data-key="weight"]');await h.tapText(m,'.row','瘦了么设置');await h.back(m);let returned=await h.state(m,n+'-group-return');
      await h.back(m);await h.back(m);await h.tap(m,'.q-todo');let draft=await h.state(m,n+'-draft-return');await h.back(m);let overview=await h.state(m,n+'-overview');
      let read={round,mode,time:new Date().toISOString(),businessDay,fixtureDue:h.parsed(baseline,2).tasks[0].dueISO,undoMs,undoDone:h.parsed(undoRead,2).tasks[0].done,returnGroup:returned.data.focus,todoExists:s.storage[2].exists,draft:draft.data.form,overviewDue:overview.data.todoDue,rawOtherFiveExact:h.equal(s.storage.filter((x,i)=>i!==2),baseline.filter((x,i)=>i!==2))};
      read.assertions={undoEffective:read.undoMs<5000&&read.undoDone===false,otherKeysExact:read.rawOtherFiveExact,todoExistence:read.todoExists===(mode!=='success'),draftLifecycle:read.draft.title===(mode==='success'?'':n+'-draft'),groupReturn:read.returnGroup==='weight'};
      await h.logs(m,n);steps.push(read);h.save('explore-session',{start:new Date(start).toISOString(),now:new Date().toISOString(),elapsedMs:Date.now()-start,steps});
      h.note(`探索${n} ${mode} / ${businessDay}：undoDone=${read.undoDone}/${undoMs}ms，returnGroup=${read.returnGroup}，todoExists=${read.todoExists}，otherFiveExact=${read.rawOtherFiveExact}，draft=${JSON.stringify(read.draft)}；逐项=${JSON.stringify(read.assertions)}。`);
      m=await h.restore(m,n);console.log(n,mode,'elapsed',Math.round((Date.now()-start)/1000),'assertions',read.assertions);
    }
    let end=Date.now();h.save('explore-final',{start:new Date(start).toISOString(),end:new Date(end).toISOString(),elapsedMs:end-start,rounds:round,steps});
    h.note(`探索结束${new Date(end).toISOString()}，实际${Math.round((end-start)/1000)}秒/${round}轮；无纯等待，逐轮检查点见explore-session/final。`);
  }catch(e){h.save('explore-exception',{error:e.stack,start:new Date(start).toISOString(),now:new Date().toISOString(),round,steps});console.error(e);process.exitCode=1}finally{await m.disconnect()}
})()
