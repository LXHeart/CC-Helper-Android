// Review defect reproduction: assertions describe the old faulty behavior, not acceptance criteria.
/*
 * 存档说明(2026-11-02,文档迁移批 E;原位置 .e2e/reviews/2026-10-25-full-review-evidence/defect-probes.cjs):
 * - 性质:2026-10-25 miniprogram-code-review 全项目审查的**一次性缺陷证明**(10 个场景),断言的是审查基线 278a2c1 上的
 *   **旧错误行为**(见同目录上级 2026-10-25-full-review-handoff.md §6「随本文附带」段);修复后失败是预期,不得当永久回归。
 *   各场景已改写为断言期望行为的 L1 测试(miniprogram/tests/ 下 13 份测试文件头注明「改写自」本目录:12 份写全名 + r001 省略式,grep 实测)。
 * - 定位已失效:下一行 `resolve(__dirname, '../../..')` 在原 .e2e/reviews/<evidence>/ 层级指向仓库根;迁入
 *   docs/testing/cycles/<cycle>/inputs/code-review/<evidence>/ 后同一表达式解析到 …/inputs,require 必然失败。
 *   本文件**仅作存档,代码一字未改**;确需复跑可按 handoff 既有约定设置 `CC_HELPER_REVIEW_ROOT=<仓库根>`,
 *   且须在审查基线 278a2c1 的源码上跑才有「复现旧缺陷」意义。
 */
const assert = require('node:assert/strict');
const root = (process.env.CC_HELPER_REVIEW_ROOT || require('node:path').resolve(__dirname, '../../..'));
const core = require(root + '/miniprogram/utils/core.js');
const storage = require(root + '/miniprogram/utils/storage.js');
const ai = require(root + '/miniprogram/utils/ai.js');
const alerts = require(root + '/miniprogram/utils/alerts.js');
const i18n = require(root + '/miniprogram/i18n/index.js');
const base = () => ({...JSON.parse(JSON.stringify(core.DEFAULTS)), deviceId:'d-probe', lastCategory:null, lastShelfByCat:{}});
const item = (extra={}) => ({id:'i-probe',name:'测试物品',cat:'c_food',prod:'',shelfVal:'',shelfUnit:'m',openDate:'',openVal:'',openUnit:'m',directExpiry:core.toISO(core.addDays(core.today(),1)),createdAt:1,alerted:'',ackAt:null,handledAt:null,...extra});
let disk={}, writes=[], toasts=[];
function setup(db=base()) {
 core.setDB(db); disk={[storage.LS_KEY]:JSON.stringify(db)}; writes=[]; toasts=[];
 global.wx={setStorage:a=>writes.push(a),setStorageSync:(k,v)=>disk[k]=v,getStorageSync:k=>disk[k],getStorage:a=>disk[a.key]===undefined?a.fail({}):a.success({data:disk[a.key]}),removeStorage:a=>{delete disk[a.key];a.success({});},removeStorageSync:k=>delete disk[k],showToast:a=>toasts.push(a.title),reportEvent(){},switchTab(){},setNavigationBarTitle(){}};
 storage.setEverAdded(0); storage.setFavHintOff(false);
}
function flush(){while(writes.length){const w=writes.shift();disk[w.key]=w.data;w.success({});}}
function page(name){let def;global.Page=p=>def=p;const path=root+'/miniprogram/pages/'+name+'/index.js';delete require.cache[require.resolve(path)];require(path);return {...def,data:structuredClone(def.data),setData(values){for(const[k,v]of Object.entries(values)){const parts=k.split('.');let o=this.data;for(let i=0;i<parts.length-1;i++)o=o[parts[i]];o[parts.at(-1)]=v;}}};}
const tick=()=>new Promise(r=>setImmediate(r));
(async()=>{
 setup();const p=page('add');p.data.form={...core.blankForm(),cat:'c_food'};
 const parsed=core.normalizeExtracted({name:'测试牛奶',prodDate:'2026-02-30',shelfVal:1,shelfUnit:'d'});core.applyVoiceToForm(p.data.form,parsed);assert.equal(p.validate(),true);p.onSave();flush();await tick();assert.equal(core.getDB().items[0].prod,'2026-02-30');console.log('DATE_INVALID_ACCEPTED',JSON.stringify({savedProd:core.getDB().items[0].prod,expiry:core.decorate(core.getDB().items[0]).expiryISO}));
 setup({...base(),items:[item()]});storage.setEverAdded(4);wx.removeStorage=a=>a.fail({errMsg:'injected remove failure'});assert.equal(await storage.clearAll(),false);assert.equal(core.getDB().items.length,0);const c=storage.commit(()=>{core.getDB().threshold=15;return storage.save(core.getDB());});flush();await c;assert.equal(JSON.parse(disk[storage.LS_KEY]).items.length,0);console.log('CLEAR_FAILURE_LOSES_DATA_ON_NEXT_SAVE',JSON.stringify({memoryItems:core.getDB().items.length,diskItems:JSON.parse(disk[storage.LS_KEY]).items.length,everAdded:storage.getEverAdded()}));
 setup();disk[ai.KEY_STORAGE]='sk-probe';disk[storage.CORRUPTED_KEY]='private backup';wx.removeStorage=a=>{if(a.key===storage.LS_KEY){delete disk[a.key];a.success({});}else a.fail({errMsg:'injected aux failure'});};assert.equal(await storage.clearAll(),true);assert.equal(ai.hasKey(),true);console.log('CLEAR_SUCCESS_WITH_SECRETS_REMAINING',JSON.stringify({keyRetained:!!disk[ai.KEY_STORAGE],backupRetained:!!disk[storage.CORRUPTED_KEY]}));
 setup();const a=storage.commit(()=>{core.getDB().threshold=15;return storage.save(core.getDB());});const b=storage.commit(()=>{core.getDB().dnd=true;return storage.save(core.getDB());});const w1=writes.shift(),w2=writes.shift();w1.fail({errMsg:'injected quota'});assert.equal(await a,false);disk[w2.key]=w2.data;w2.success({});assert.equal(await b,true);console.log('OVERLAPPING_COMMITS_DIVERGE',JSON.stringify({memory:{threshold:core.getDB().threshold,dnd:core.getDB().dnd},disk:JSON.parse(disk[storage.LS_KEY])}));
 setup();const p2=page('add');p2.data.form={...core.blankForm(),cat:'c_food',name:'测试',directExpiry:'2027-01-01'};p2.onSave();p2.onSave();assert.equal(core.getDB().items.length,2);flush();await tick();console.log('DOUBLE_SAVE_DUPLICATES',core.getDB().items.length);
 setup({...base(),items:[item({ackAt:1,alerted:'T7'})]});const s=alerts.scanAlerts();assert.equal(s.length,1);assert.equal(core.unreadAlerts().length,0);console.log('MUTED_STILL_TRIGGERS_NEW_ALERT',JSON.stringify({fresh:s.length,badge:core.unreadAlerts().length}));flush();await tick();
 setup();const p3=page('add');p3.data.form={...core.blankForm(),cat:'c_food',name:'第一件',directExpiry:'2027-01-01'};let resolveExtract;const orig=ai.extract;ai.extract=()=>new Promise(r=>resolveExtract=r);p3.applyVoice('第一件生产日期2026年10月1日保质期6个月',500);p3.onSave();flush();await tick();assert.equal(p3.data.form.name,'');resolveExtract({raw:{name:'第一件',prodDate:'2026-10-01',shelfVal:6,shelfUnit:'m'}});await tick();assert.equal(p3.data.form.name,'第一件');console.log('OLD_AI_RESULT_REFILLS_NEXT_ITEM',JSON.stringify({newFormName:p3.data.form.name,newFormProd:p3.data.form.prod}));ai.extract=orig;
 setup({...base(),lastCategory:'c_deleted'});const p4=page('add');p4.init();p4.data.form.name='孤立分类物品';p4.data.form.directExpiry='2027-01-01';assert.equal(p4.validate(),true);p4.onSave();flush();await tick();assert.equal(core.getDB().items[0].cat,'c_deleted');console.log('DELETED_CATEGORY_ACCEPTED',JSON.stringify({cat:core.getDB().items[0].cat,catName:core.decorate(core.getDB().items[0]).catName}));
 setup();disk[ai.KEY_STORAGE]='sk-probe';wx.removeStorageSync=()=>{throw Error('injected failure');};wx.getAccountInfoSync=()=>({miniProgram:{envVersion:'develop'}});const settings=page('settings');settings.onClearAiKey();assert.equal(ai.hasKey(),true);console.log('CLEAR_KEY_FALSE_SUCCESS',JSON.stringify({toast:toasts,configured:ai.hasKey()}));
 setup({...base(),items:[item({directExpiry:'2026-01-01',ackAt:1})]});const home=page('home');const originalDnd=core.inDND;core.inDND=()=>true;home.showScanTips(alerts.scanAll());core.inDND=originalDnd;assert.ok(toasts.length);console.log('FINAL_IGNORES_DND',JSON.stringify(toasts));flush();await tick();
 console.log('ALL 10 DEFECT PROBES REPRODUCED');
})().catch(e=>{console.error(e);process.exitCode=1;});
