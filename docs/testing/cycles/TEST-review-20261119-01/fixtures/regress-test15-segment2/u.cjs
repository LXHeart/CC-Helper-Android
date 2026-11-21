const h=require('./h.cjs');
function ck(id,member,c,n){h.save(n,c);h.result(id,member,Object.values(c).every(Boolean)?'PASS':'FAIL',JSON.stringify(c),n+'.json')}
const tasklist=r=>h.parsed(r,2).tasks;
async function fast(m,s,w=300){let p=await m.currentPage(),e=await p.$(s);if(!e)throw Error('missing '+p.path+' '+s);h.event('tap',{path:p.path,pageId:p.id,selector:s});await e.tap();await h.sleep(w)}
async function clear(m,scope='all',wait=600){await h.tapText(m,'.row',scope==='todo'?'清空待办':'清空全部数据',wait)}
function day(off=0){return new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Shanghai',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date(Date.now()+off*86400000))}
function item(id,off=2){return {id,name:id,cat:'c_food',directExpiry:day(off),createdAt:1795132800000,alerted:'',ackAt:null,handledAt:null,demo:false}}
function ledger(id,amt=12345){return {id,type:'expense',amountFen:amt,categoryId:'food',categoryName:'餐饮',date:day(),note:'TR19-R15',source:'manual',rawText:'',createdAt:1795132800000,edited:false}}
function weight(id,g=67500){return {id,weightG:g,unit:'kg',date:day(),note:'TR19-R15',source:'manual',rawText:'',createdAt:1795132800000,edited:false}}
function mixed(){let d=h.db();d.items=[null,item('TR19-R15-mixed-item')];d.ledgerEntries=[ledger('TR19-R15-bad-ledger','bad'),ledger('TR19-R15-ledger')];d.weights=[weight('TR19-R15-bad-weight','bad'),weight('TR19-R15-weight')];return {d,t:[null,h.task('TR19-R15-mixed-todo',day())]}}
async function extras(m,n){h.intent(n,'K6内corrupt/key合成值，按fresh原值恢复','K6[3],K6[4]');await m.evaluate(ks=>{__R15.orig.setStorageSync.call(wx,ks[3],'TR19-R15-synthetic-corrupt');__R15.orig.setStorageSync.call(wx,ks[4],'TR19-R15-synthetic-key')},h.keys());h.save('pending',{})}
async function modalHold(m){await m.evaluate(()=>{wx.showModal=o=>{__R15.modalPending=o;__R15.log.push({seq:__R15.log.length,at:Date.now(),op:'modal-held',title:o.title})}})}
async function modalRelease(m,confirm){await m.evaluate(confirm=>{let o=__R15.modalPending;if(!o)throw Error('no modal');__R15.modalPending=null;__R15.log.push({seq:__R15.log.length,at:Date.now(),op:'modal-release',confirm});let v={confirm,cancel:!confirm};o.success&&o.success(v);o.complete&&o.complete(v)},confirm)}
async function pageInput(m,s){let e=await(await m.currentPage()).$(s);return e?await e.value():null}
module.exports={...h,ck,fast,clear,day,item,ledger,weight,mixed,extras,modalHold,modalRelease,pageInput,tasklist};
