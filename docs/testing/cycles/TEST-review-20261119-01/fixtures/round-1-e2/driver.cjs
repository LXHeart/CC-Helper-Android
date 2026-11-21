const fs=require('fs'),path=require('path'),a=require('miniprogram-automator');
const base=__dirname, cycle=path.resolve(base,'../..'),results=path.join(cycle,'rounds/round-1/results-mini-e2-20261119-01.md'),orig=JSON.parse(fs.readFileSync(path.join(base,'private-k6-original.json')));
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
function save(n,v){fs.writeFileSync(path.join(base,n+'.json'),JSON.stringify(v,null,2),{mode:0o600});}
function note(s){fs.appendFileSync(results,'\n'+s+'\n');}
async function connect(){return a.connect({wsEndpoint:'ws://127.0.0.1:9420'});}
async function read(m){return m.evaluate(keys=>{let all=wx.getStorageInfoSync().keys;return keys.map(key=>({key,exists:all.includes(key),type:typeof wx.getStorageSync(key),value:wx.getStorageSync(key)}))},orig.map(x=>x.key));}
async function seed(m,n,db,tasks){note(`|${n} / ${new Date().toISOString()}|受控本地夹具；D222|TR19-${n}主库/待办/prefs|private-k6-original.json精确原值0600；合成对象；密钥原缺失|提交前 / none|结束按K6原存在位回写并冷读|`);save(n+'-fixture',{db,tasks});await m.evaluate((keys,db,tasks)=>{wx.setStorageSync(keys[0],JSON.stringify(db));wx.setStorageSync(keys[2],JSON.stringify({version:1,tasks,updatedAt:Date.now()}));return true},orig.map(x=>x.key),db,tasks);save(n+'-seed-read',await read(m));}
async function tap(m,sel){let p,e;for(let i=0;i<10;i++){p=await m.currentPage();e=await p.$(sel);if(e)break;await sleep(500);}if(!e)throw Error('missing '+p.path+' '+sel);await e.tap();await sleep(900);}
async function input(m,sel,value){let p=await m.currentPage(),e=await p.$(sel);if(!e)throw Error('missing '+sel);await e.input(value);await sleep(100);}
async function state(m,n){let p=await m.currentPage(),s={time:new Date().toISOString(),path:p.path,pageId:p.id,scrollTop:await p.scrollTop(),query:p.query,stack:(await m.pageStack()).map(x=>x.path),data:await p.data(),storage:await read(m)};save(n,s);return s;}
async function shot(m,n){let p=path.join(cycle,'screenshots/round-1-e2',n+'.png');await m.screenshot({path:p});return p;}
function db(){return {schemaVersion:5,threshold:7,notify:false,dnd:false,analytics:false,continuousMode:false,categories:[{id:'c_food',name:'食品',def:true,order:2},{id:'c_cos',name:'化妆品',def:true,order:1},{id:'c_med',name:'药品',def:true,order:3}],items:[],weights:[],weightSettings:{unit:'jin',heightCm:null,targetWeightG:null,targetDate:'',onboarded:true},ledgerEntries:[],deviceId:'TR19-E2',lastCategory:null,lastShelfByCat:{}};}
function task(id,due,done=false){return {id,title:id,dueISO:due,repeat:'',note:'TR19',source:'manual',done,doneAt:done?new Date().toISOString():null,createdAt:new Date().toISOString()};}
module.exports={fs,path,base,cycle,results,orig,sleep,save,note,connect,read,seed,tap,input,state,shot,db,task};
