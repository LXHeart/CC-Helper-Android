function(){
 var a=getApp(),keys=['shelf-life-manager-v1','shelf-life-manager-v1_prefs','shelf-life-manager-v1_todo','shelf-life-manager-v1_corrupted'];
 if(a._qaA1||a._qaA102)throw Error('unexpected active probe');
 var s=a._qaA102={original:{},keys:keys,map:{},todoWrites:0,todoFailures:0,realWrites:0,realRemoves:0,pending:0};
 ['getStorage','getStorageInfo','setStorage','setStorageSync','getStorageSync','removeStorage','removeStorageSync'].forEach(function(k){s.original[k]=wx[k];});
 return a.globalData.ready.then(function(r){if(!r.writable)throw Error('not ready after refresh');return new Promise(function(resolve,reject){wx.getStorageInfo({success:resolve,fail:reject});});}).then(function(info){
  return Promise.all(keys.map(function(k){return new Promise(function(resolve,reject){if(info.keys.indexOf(k)<0)return resolve([k,false]);wx.getStorage({key:k,success:function(r){resolve([k,true,r.data]);},fail:reject});});}));
 }).then(function(entries){s.before=entries;
  var db={schemaVersion:5,threshold:7,notify:false,dnd:false,analytics:false,continuousMode:false,categories:[{id:'c_food',name:'食品',def:true,order:1}],items:[],weights:[],weightSettings:{unit:'kg',heightCm:null,targetWeightG:null,targetDate:'',onboarded:false},ledgerEntries:[],lastCategory:null,lastShelfByCat:{},deviceId:'d-qa-native'};
  s.map[keys[0]]=JSON.stringify(db);s.map[keys[2]]={version:1,tasks:[{id:'qa-retry-A',title:'QA重试A',dueISO:'2026-11-17',repeat:'weekly',note:'',done:false,source:'manual',createdAt:1},{id:'qa-retry-B',title:'QA保留B',dueISO:'2026-11-17',repeat:'',note:'',done:false,source:'manual',createdAt:2}],updatedAt:1};
  function copy(v){return v===undefined?undefined:JSON.parse(JSON.stringify(v));}
  wx.getStorage=function(o){setTimeout(function(){Object.prototype.hasOwnProperty.call(s.map,o.key)?o.success({data:copy(s.map[o.key])}):o.fail({errMsg:'synthetic missing'});},0);};
  wx.getStorageSync=function(k){return Object.prototype.hasOwnProperty.call(s.map,k)?copy(s.map[k]):'';};
  wx.getStorageInfo=function(o){o.success({keys:Object.keys(s.map)});};
  wx.setStorage=function(o){s.pending++;setTimeout(function(){s.pending--;if(o.key===keys[2]){s.todoWrites++;if(s.todoWrites===2){s.todoFailures++;s.failureAt=Date.now();o.fail({errMsg:'synthetic quota'});return;}}s.map[o.key]=copy(o.data);o.success({});},0);};
  wx.setStorageSync=function(k,v){s.map[k]=copy(v);};wx.removeStorage=function(o){delete s.map[o.key];o.success({});};wx.removeStorageSync=function(k){delete s.map[k];};
  return a.reloadData({readOnly:true}).then(function(r){return {state:r.state,writable:r.writable,protectedCount:entries.length,syntheticTasks:s.map[keys[2]].tasks.length,SDK:wx.getSystemInfoSync().SDKVersion};});
 });
}
