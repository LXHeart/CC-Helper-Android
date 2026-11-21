'use strict';
const path=require('node:path');const root=process.env.CC_REVIEW_ROOT || path.resolve(__dirname, '../../..');const H=require(path.join(root,'miniprogram/tests/_page-helpers.js'));const core=require(path.join(root,'miniprogram/utils/core.js'));const storage=require(path.join(root,'miniprogram/utils/storage.js'));const handoff=require(path.join(root,'miniprogram/utils/weight-handoff.js'));const i18n=require(path.join(root,'miniprogram/i18n/index.js'));
function init(unit='kg'){global.wx=H.makeWxStub();core.setDB(H.baseDB({schemaVersion:5,weights:[],ledgerEntries:[],weightSettings:{unit}}));const app={globalData:{ready:Promise.resolve({db:core.getDB()})}};global.getApp=()=>app;return app;}
function log(id,e){console.log(JSON.stringify({id,...e}));}
async function main(){
 init('jin');const p=H.loadPage('pages/weight/add.js');p.onLoad({from:'home'});await H.tick();
 handoff.setPending({text:'67.5',unit:'kg',date:'2026-11-17',note:''});p.onShow();await H.tick();
 const filled={text:p.valueDraft,unit:p.data.form.unit};wx.navigateBack=()=>{};global.getCurrentPages=()=>[{},p];p.onSave();await H.tick(4);
 log('R5-voice-unit-overwrite',{filled,persisted:core.getDB().weights.map(w=>({weightG:w.weightG,unit:w.unit}))});
 init();const cancel=H.loadPage('pages/weight/add.js');cancel.onLoad({});await H.tick();const nav=[];wx.navigateBack=o=>nav.push({kind:'back',...o});wx.redirectTo=o=>nav.push({kind:'redirect',...o});global.getCurrentPages=()=>[{route:'pages/overview/index'},cancel];cancel.onCancel();log('R6-overview-cancel',{nav});
 init();core.getDB().weights=[{id:'damaged',weightG:'broken',date:'2026-11-17',createdAt:1}];core.getDB().ledgerEntries=[{id:'damaged',type:'expense',amountFen:'broken',date:'2026-11-17'}];const ov=H.loadPage('pages/overview/index.js');ov.onLoad();ov.render();log('R7-corrupt-card',{ledgerError:ov.data.ledgerError,ledgerExpense:ov.data.ledgerExpense,ledgerCount:ov.data.ledgerCountText,weightError:ov.data.weightError,weightValue:ov.data.weightValue});
 init();const cat=H.loadPage('pages/category/index.js');cat.onLoad();await H.tick();cat.onOpenNew();cat.onInput({detail:{value:'custom'}});cat.onConfirm();cat.onConfirm();await H.tick(4);log('R8-category-double-submit',{matches:core.getDB().categories.filter(c=>c.name==='custom').length});
 init();let reads=0;wx.getStorage=o=>{reads++;o.fail({errMsg:'getStorage:fail data not found'});};const app=getApp();app.globalData.ready=Promise.resolve({db:core.getDB(),loadError:true});app.globalData.loadError=true;const retry=H.loadPage('pages/overview/index.js');retry.onLoad();retry.onRetry();await H.tick();log('R9-retry-no-read',{loadError:retry.data.loadError,readCalls:reads});
}
main().catch(e=>{console.error(e);process.exitCode=1;});
