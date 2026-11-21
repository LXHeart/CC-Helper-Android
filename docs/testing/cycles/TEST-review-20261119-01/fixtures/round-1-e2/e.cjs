const h=require('./c.cjs');
function intent(n,kind,detail){h.save('pending',{at:new Date().toISOString(),n,kind,detail});h.note(`- ${new Date().toISOString()} ${n} ${kind}：${detail}；提交前pending已登记。`)}
async function init(m,n,db=h.db(),tasks=[]){h.save(n+'-private-before',{k6:await h.read(m),extra:await m.evaluate(keys=>wx.getStorageInfoSync().keys.filter(k=>!keys.includes(k)).map(key=>({key,exists:true,type:typeof wx.getStorageSync(key),value:wx.getStorageSync(key)})),h.orig.map(x=>x.key))});intent(n,'fixture','K6本机合成对象；本参数private-before原值/存在位/类型；按本席private-k6-original精确恢复；D222');await h.install(m);m=await h.init(m,n,db,tasks);h.save('pending',{});await h.install(m);return m}
async function settlePending(m){let list=await m.evaluate(()=>globalThis.__E2?__E2.pending.map(x=>({api:x.api,key:x.o.key,label:x.rule.label})).concat(__E2.modalPending?[{api:'showModal',label:'held-native-callback'}]:[]):[]);h.save('pending',list.length?{at:new Date().toISOString(),wxPending:list}:{});return list}
async function tap(m,sel){intent('UI','tap',sel);await h.tap(m,sel);await settlePending(m)}
async function input(m,sel,value){intent('UI','input',sel+' 合成输入length='+value.length);await h.input(m,sel,value);h.save('pending',{})}
async function tapText(m,sel,text){intent('UI','tapText',sel+' / '+text);await h.tapText(m,sel,text);h.save('pending',{})}
async function typed(m,n,sel='.field-input'){let p=await m.currentPage();let e=await p.$(sel);let s=await h.state(m,n);s.actualInput=e?await e.value():null;let b=await p.$('.save-btn');s.actualDisabled=b?await b.attribute('disabled'):null;h.save(n,s);return s}
async function cold(m,n){await h.logs(m,n+'-before-cold');m=await h.cold(m,n);await h.install(m);return m}
async function restore(m,n){let pending=await m.evaluate(()=>globalThis.__E2?(__E2.pending.length+(__E2.modalPending?1:0)):0);if(pending)throw Error('pending callbacks '+pending);if(await m.evaluate(()=>!!globalThis.__E2))await h.logs(m,n+'-final');m=await h.restore(m,n);h.save('pending',{});return m}
async function overview(m){while((await m.pageStack()).length>1)await h.back(m)}
async function settings(m,group='expiry'){await overview(m);await h.view(m,2);await tap(m,'.td-set-btn');if(group)await tap(m,'.chip[data-key="'+group+'"]')}
function ledger(id,amount=12345,date=h.day(),cat='food',source='voice'){return {id,type:'expense',amountFen:amount,categoryId:cat,categoryName:cat==='food'?'餐饮':'交通',date,note:'E2合成',source,rawText:source==='voice'?'合成123.45元餐饮':'',createdAt:Date.parse('2026-11-20T00:00:00+08:00'),edited:false}}
function item(id,cat='c_food'){return {id,name:id,cat,directExpiry:h.day(2),createdAt:Date.parse('2026-11-20T00:00:00+08:00'),alerted:'3|T3|T7|T15|T30',ackAt:null,handledAt:null,demo:false}}
module.exports={...h,init,tap,tapText,input,typed,settlePending,cold,restore,overview,settings,intent,ledger,item};
