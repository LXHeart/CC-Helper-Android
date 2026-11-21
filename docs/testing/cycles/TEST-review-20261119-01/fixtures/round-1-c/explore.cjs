const h=require('./c.cjs'),v=require('./tc027.cjs');
const variants=[
['kg-lower','kg','9.9','公斤下边界输入能否保持并给出不可保存；辅助返回不丢值'],
['kg-lower-valid','kg','10','公斤10边界合法，备注折叠与日期往返不破坏'],
['kg-upper','kg','500','公斤500边界与再追加0的超界提示'],
['jin-lower','jin','20','斤20折合10000g，下边界保持'],
['jin-upper','jin','1000','斤1000折合500000g，上边界保持'],
['lb-148','lb','148','磅148显示换算，辅助往返保留单位'],
['decimal-round','kg','67.55','多小数输入应有明确精度反馈，不抹掉日期备注'],
['leading-zero','kg','067.5','前导零与退格重输是否改变数值解释'],
['trailing-dot','jin','135.','小数点结尾经过子层往返如何保持'],
['decimal-first','kg','.5','先按小数点输入是否得到清晰边界反馈'],
['note-50','kg','67.5','50字符备注与折叠/辅助返回保持'],
['note-51','kg','67.5','51字符备注的错误/截断行为与数值保护'],
['note-emoji','jin','135','含emoji备注长度及保留行为'],
['unit-cancel-confirm','jin','135','单位转换取消与确认对同一数字的两种结果'],
['quick-date','kg','67.5','昨天/今天连续快捷选择，最终意图在候选回填中受保护'],
['voice-empty-note','kg','67.5','主动删空备注后候选备注不能重新填入'],
['voice-current-unit','jin','','显式当前单位而数值空，应保护整组'],
['voice-untouched','jin','','未触碰字段可以接受公斤候选并编辑备注'],
['failure-note','kg','67.5','保存失败后长备注和日期能否再次经历辅助往返'],
['settings-existing','kg','67.5','已填kg表单在全局单位变jin后仍以kg解释'],
['settings-empty','jin','','未触碰空表应采用全局新单位'],
['new-session','jin','135','取消有备注旧表后新建必须清空'],
['repeat-unit','kg','67.5','同单位重复选择与子层取消不重解释数字'],
['voice-date-yesterday','jin','135','手选昨天、候选今天仍保手选日期'],
['zero-kg','kg','0','零输入错误与辅助返回内容'],
['over-kg','kg','500.1','公斤上界外值不会因辅助返回而合法'],
['under-jin','jin','19.9','斤下界外值保留与提示'],
['over-jin','jin','1000.1','斤上界外值保留与提示'],
['lb-lower','lb','22','磅换算略低于最低克值的错误反馈'],
['lb-upper','lb','1102','磅接近上界的合法输入']];
(async()=>{let m=await h.connect(),rows=[],total=0,start=new Date().toISOString();try{for(let i=0;i<variants.length&&total<600;i++){let [key,unit,text,hypothesis]=variants[i],n='EXP-C-'+String(i+1).padStart(2,'0')+'-'+key;m=await h.init(m,n);await v.hooks(m);h.note(`\n探索${n} 假设：${hypothesis}。准备完成；下面开始真实交互计时，不计seed/cold/restore。`);let t=Date.now();let originType=i%4===0?'overview':i%4===1?'home':i%4===2?'empty-list':'overview';if(originType==='overview')await h.tap(m,'.q-weight');else{await h.view(m,3);if(originType==='home')await h.tap(m,'.wt-action-main');else{await h.tap(m,'.empty-records');await h.tap(m,'.empty-btn')}}if(key!=='voice-untouched'&&key!=='settings-empty'){await h.unit(m,unit)}if(text)await h.number(m,text);let note=key==='note-50'?'备'.repeat(50):key==='note-51'?'备'.repeat(51):key==='note-emoji'?'备🙂'.repeat(17):'TR19-C-'+key;await h.noteInput(m,note);await h.tap(m,'.note-toggle');await h.tap(m,'.note-toggle');await h.tap(m,'.qdate[data-iso="'+h.day(-1)+'"]');let before=await h.state(m,n+'-before');
if(key==='kg-upper'){await h.number(m,'0')}
if(key==='leading-zero'){await h.erase(m);await h.number(m,'67.5')}
if(key==='unit-cancel-confirm'){await h.config(m,{modal:'cancel'});await h.unit(m,'kg');await h.state(m,n+'-unit-cancel');await h.config(m,{modal:'confirm'});await h.unit(m,'kg')}
if(key==='quick-date')await h.tap(m,'.qdate[data-iso="'+h.day()+'"]');
if(key==='voice-empty-note')await h.noteInput(m,'');
if(key==='failure-note'){await h.config(m,{rules:[{api:'setStorage',key:h.orig[0].key,mode:'fail',label:n+'-first-write'}]});await h.tap(m,'.save-btn');await h.state(m,n+'-failed')}
if(key.startsWith('settings')){await h.nav(m,'/pages/weight/settings');await h.tap(m,'.seg-i[data-key="'+(key==='settings-empty'?'kg':'jin')+'"]');await h.back(m)}else if(key.startsWith('voice')||key==='quick-date'){await h.tap(m,'.voice-btn');await h.tap(m,'.voice-main-btn');await h.tap(m,'.voice-main-btn');await v.candidate(m);if(key==='voice-untouched'){let p=await m.currentPage();await (await p.$$('.vr-row'))[2].tap();await h.sleep(400);await h.input(m,'.vr-input','探索候选编辑');await h.tap(m,'.vr-done')}await h.tap(m,'.btn-primary.vr-btn')}else{await h.tap(m,'.voice-btn');await h.back(m)}
await h.tap(m,'.unit-pick');await h.tap(m,'.sheet-cancel');let after=await h.state(m,n+'-after');let p=await m.currentPage(),save=await p.$('.save-btn');let button={text:await save.text(),disabled:await save.property('disabled')};await h.tap(m,'.save-cancel');let origin=await h.state(m,n+'-cancel');if(originType==='overview')await h.tap(m,'.q-weight');else if(originType==='home')await h.tap(m,'.wt-action-main');else await h.tap(m,'.empty-btn');let fresh=await h.state(m,n+'-fresh');await h.tap(m,'.save-cancel');let elapsed=(Date.now()-t)/1000;total+=elapsed;let row={variant:key,originType,hypothesis,start:new Date(t).toISOString(),end:new Date().toISOString(),activeInteractionSeconds:elapsed,totalActiveSeconds:total,before:before.data.form,after:after.data.form,canSave:after.data.canSave,button,cancelPath:origin.path,newForm:fresh.data.form,newEditing:fresh.data.editing,storageWeights:h.parsed(fresh.storage).weights};rows.push(row);h.save('exploration-log',{start,latest:row.end,activeInteractionSeconds:total,preparationAndCleanupExcluded:true,rows});await h.logs(m,n);h.note(`探索${n}：实际交互${elapsed.toFixed(1)}秒，累计${total.toFixed(1)}秒；观察form/canSave/真实取消重开见${n}-after/fresh。`);m=await h.restore(m,n);console.log(n,elapsed.toFixed(1),total.toFixed(1));}
h.note(`\n## C批探索完成\n实际操作累计${total.toFixed(1)}秒；种子/刷新/恢复均不计，起止与${rows.length}个不同变体见exploration-log.json。观察逐变体保留；未扩入D/E。`);if(total<600)throw Error('active exploratory duration below 10min; need additional varied observations');}catch(e){h.save('exploration-exception',{error:e.stack,totalActiveSeconds:total});console.error(e);process.exitCode=1}finally{await m.disconnect()}})()
