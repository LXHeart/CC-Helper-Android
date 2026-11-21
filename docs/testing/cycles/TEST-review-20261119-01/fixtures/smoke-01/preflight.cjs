const fs=require('fs'),path=require('path'),a=require('miniprogram-automator'),crypto=require('crypto');
const root=__dirname,project=path.resolve(root,'../../../../../..','miniprogram');
(async()=>{const m=await a.connect({wsEndpoint:'ws://127.0.0.1:9420'});try{
const ai=fs.readFileSync(path.join(project,'utils/ai.js'),'utf8').match(/const KEY_STORAGE = "([^"]+)"/)[1];
const keys=['shelf-life-manager-v1','shelf-life-manager-v1_prefs','shelf-life-manager-v1_todo','shelf-life-manager-v1_corrupted',ai,'shelf-life-manager-v1_clear_undo'];
const snap=await m.evaluate(keys=>{let all=wx.getStorageInfoSync().keys;return keys.map(key=>({key,exists:all.indexOf(key)>=0,type:typeof wx.getStorageSync(key),value:wx.getStorageSync(key)}))},keys);
fs.writeFileSync(path.join(root,'private-k6-original.json'),JSON.stringify(snap,null,2),{mode:0o600});
const p=await m.currentPage();let info={time:new Date().toISOString(),project,path:p.path,stack:(await m.pageStack()).map(p=>p.path),system:await m.systemInfo(),keys:snap.map((x,i)=>({slot:i,exists:x.exists,type:x.type,bytes:JSON.stringify(x.value).length})),pageData:await p.data(),elements:[]};
for(const sel of ['.ovtitle','.quickitem','.modbtn']){let els=await p.$$(sel);for(const e of els)info.elements.push({sel,text:await e.text(),dataId:await e.attribute('data-id')});}
fs.writeFileSync(path.join(root,'preflight.json'),JSON.stringify(info,null,2));console.log({path:info.path,keys:info.keys,elements:info.elements});
}finally{await m.disconnect()}})().catch(e=>{console.error(e);process.exit(1)});
