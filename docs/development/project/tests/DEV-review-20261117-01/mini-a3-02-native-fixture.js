function(){
 var a=getApp(),names=['getStorage','getStorageInfo','setStorage','setStorageSync','getStorageSync','removeStorage','removeStorageSync','getStorageInfoSync'];
 if(a._qaA1||a._qaA102||a._miniA2||a._qaA2||a._qaA3||a._miniA3||a._miniA302)throw Error('unexpected active probe');
 var keys=['shelf-life-manager-v1','shelf-life-manager-v1_prefs','shelf-life-manager-v1_aikey','shelf-life-manager-v1_todo','shelf-life-manager-v1_corrupted','shelf-life-manager-v1_clear_undo'];
 var s=a._miniA302={keys:keys,original:{},map:{},pending:0,sets:0,removes:0,failRestore:false};
 names.forEach(function(k){s.original[k]=wx[k];});
 return a.globalData.ready.then(function(r){if(!r.writable)throw Error('runtime not ready');return new Promise(function(resolve,reject){wx.getStorageInfo({success:resolve,fail:reject});});}).then(function(info){
  if(info.keys.indexOf(keys[5])>=0)throw Error('real journal must remain untouched');
  return Promise.all(keys.map(function(k){return new Promise(function(resolve,reject){if(info.keys.indexOf(k)<0)return resolve([k,false]);wx.getStorage({key:k,success:function(r){resolve([k,true,r.data]);},fail:reject});});}));
 }).then(function(entries){
  s.before=entries;
  var db={schemaVersion:5,threshold:7,notify:false,dnd:false,analytics:false,continuousMode:false,categories:[{id:'c_food',name:'食品',def:true,order:1}],items:[],weights:[],weightSettings:{unit:'jin'},ledgerEntries:[{id:'a3-ledger',type:'expense',amountFen:12345,date:'2026-11-17',createdAt:1}],lastCategory:null,lastShelfByCat:{},deviceId:'d-mini-a3'};
  s.db=db;s.map[keys[0]]=JSON.stringify(db);s.map[keys[1]]=JSON.stringify({deviceId:'d-mini-a3',everAdded:0});s.map[keys[2]]='sk-QA-SYNTHETIC-A3';s.map[keys[3]]={version:1,tasks:[],updatedAt:1};
  function copy(v){return v===undefined?undefined:JSON.parse(JSON.stringify(v));}
  wx.getStorage=function(o){s.pending++;setTimeout(function(){s.pending--;Object.prototype.hasOwnProperty.call(s.map,o.key)?o.success({data:copy(s.map[o.key])}):o.fail({errMsg:'synthetic missing'});},0);};
  wx.getStorageInfo=function(o){o.success({keys:Object.keys(s.map)});};
  wx.getStorageInfoSync=function(){return {keys:Object.keys(s.map)};};
  wx.getStorageSync=function(k){return Object.prototype.hasOwnProperty.call(s.map,k)?copy(s.map[k]):'';};
  wx.setStorage=function(o){s.sets++;s.pending++;setTimeout(function(){s.pending--;if(s.failRestore&&o.key===keys[0]){o.fail({errMsg:'synthetic quota'});return;}s.map[o.key]=copy(o.data);o.success({});},0);};
  wx.setStorageSync=function(k,v){s.sets++;s.map[k]=copy(v);};
  wx.removeStorage=function(o){s.removes++;delete s.map[o.key];o.success({});};
  wx.removeStorageSync=function(k){s.removes++;delete s.map[k];};
  return a.reloadData({readOnly:true}).then(function(r){getCurrentPages().slice(-1)[0].onShow();return {state:r.state,writable:r.writable,maintenance:r.maintenance,protectedKeys:entries.length,SDK:wx.getSystemInfoSync().SDKVersion};});
 });
}
