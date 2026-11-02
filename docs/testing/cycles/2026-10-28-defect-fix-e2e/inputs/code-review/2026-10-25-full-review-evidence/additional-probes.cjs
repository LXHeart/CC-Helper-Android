// Review defect reproduction: assertions describe the old faulty behavior, not acceptance criteria.
/*
 * 存档说明(2026-11-02,文档迁移批 E;原位置 .e2e/reviews/2026-10-25-full-review-evidence/additional-probes.cjs):
 * - 性质:2026-10-25 miniprogram-code-review 的**一次性缺陷证明**(设备标识/备份保留/模式同步/日历边界 4 个场景),
 *   断言审查基线 278a2c1 上的**旧错误行为**;修复后失败是预期,不得当永久回归(见 2026-10-25-full-review-handoff.md §6)。
 * - 定位已失效:下一行 `resolve(__dirname, '../../..')` 迁入 docs/testing/cycles/<cycle>/inputs/code-review/<evidence>/ 后
 *   解析到 …/inputs 而非仓库根,require 必然失败。本文件**仅作存档,代码一字未改**;确需复跑可设
 *   `CC_HELPER_REVIEW_ROOT=<仓库根>`,且应在审查基线源码上跑才有意义。
 */
const assert=require('node:assert/strict');const root=(process.env.CC_HELPER_REVIEW_ROOT || require('node:path').resolve(__dirname, '../../..'));const core=require(root+'/miniprogram/utils/core.js');const storage=require(root+'/miniprogram/utils/storage.js');let disk={};global.wx={getStorage:a=>disk[a.key]===undefined?a.fail({}):a.success({data:disk[a.key]}),setStorage:a=>{disk[a.key]=a.data;a.success({});},setStorageSync:(k,v)=>disk[k]=v};
(async()=>{
 const a=await storage.load(),b=await storage.load();assert.notEqual(a.db.deviceId,b.db.deviceId);console.log('DEVICE_ID_NOT_PERSISTED',JSON.stringify({changed:a.db.deviceId!==b.db.deviceId,keys:Object.keys(disk)}));
 core.setDB(a.db);disk[storage.CORRUPTED_KEY]='private raw';await storage.save(a.db);assert.ok(disk[storage.CORRUPTED_KEY]);console.log('BACKUP_RETAINED_AFTER_SUCCESSFUL_WRITE',true);
 let page;global.Page=d=>page=d;require(root+'/miniprogram/pages/add/index.js');page.data=structuredClone(page.data);page.setData=function(v){for(const[k,x]of Object.entries(v)){const ps=k.split('.');let o=this.data;for(let i=0;i<ps.length-1;i++)o=o[ps[i]];o[ps.at(-1)]=x;}};page.data.form=core.blankForm();page.onTapMode({currentTarget:{dataset:{mode:'direct'}}});assert.equal(page.data.mode,'direct');core.applyVoiceToForm(page.data.form,{name:'牛奶'});page.setData({mode:page.data.form.mode});assert.equal(page.data.mode,'shelf');console.log('NAME_ONLY_RESETS_SELECTED_MODE',page.data.mode);
 const cal=require(root+'/miniprogram/utils/calendar.js');const illegal=cal.monthCells(1900,0,{allowFuture:false}).filter(x=>x.iso<'1900-01-01'&&!x.disabled);assert.ok(illegal.length);console.log('CALENDAR_BOUNDARY_SELECTABLE',JSON.stringify(illegal.map(x=>x.iso)));
})();
