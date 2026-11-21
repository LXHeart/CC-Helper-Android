const path=require('node:path'),fs=require('node:fs'),assert=require('node:assert/strict');
const api=require(path.resolve('node_modules/miniprogram-automator'));
(async()=>{const port=fs.readFileSync(path.join(__dirname,'cr1-qa-auto-port.txt'),'utf8').trim();const mp=await api.connect({wsEndpoint:'ws://127.0.0.1:'+port});try{
const run=process.argv[2],lab=fs.readFileSync(path.join(__dirname,'cr1-ide-location.txt'),'utf8').trim(),prefix=JSON.parse(fs.readFileSync(path.join(lab,'lab-identity.json'))).prefix;
const before=await mp.evaluate(prefix=>({lab:wx.getStorageInfoSync().keys.includes(prefix+'qa2_checkpoint'),route:getCurrentPages().slice(-1)[0].route,modal:getApp().__buttonQA?.shown||getApp().__qaB2?.modals||0}),prefix);assert(before.lab);console.log(new Date().toISOString(),run,before);
if(run!=='inspect'){assert(before.modal>0||run==='navigateLeft');await mp.native()[run]();console.log('native method resolved',run);}
}finally{mp.disconnect();}})().catch(e=>{console.error(e.message);process.exitCode=1;});
