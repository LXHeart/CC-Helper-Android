function(){var a=getApp(),s=a._qaA1;if(!s||s.writes||s.removes)throw Error('unexpected real-path write');
 s.realPhase={reads:s.reads,writes:s.writes,removes:s.removes};s.map={};s.calls={reads:0,writes:0,removes:0,failed:0};s.mode='synthetic';
 var db={schemaVersion:5,threshold:7,notify:false,dnd:false,analytics:false,continuousMode:false,categories:[{id:'c_food',name:'食品',def:true,order:1}],items:[],weights:[],weightSettings:{unit:'kg',heightCm:null,targetWeightG:null,targetDate:'',onboarded:false},ledgerEntries:[{id:'qa-ledger-A',type:'expense',amountFen:12300,categoryId:'food',date:'2026-11-17',source:'manual',createdAt:1,note:'QA synthetic only'}],lastCategory:null,lastShelfByCat:{},deviceId:'d-qa-native'};
 s.map[s.keys[0]]=JSON.stringify(db);s.map[s.keys[2]]={version:1,tasks:[{id:'qa-todo-A',title:'QA待办A',dueISO:'2026-11-17',repeat:'weekly',note:'',done:false,source:'manual',createdAt:1},{id:'qa-todo-B',title:'QA待办B',dueISO:'2026-11-17',repeat:'',note:'',done:false,source:'manual',createdAt:2}],updatedAt:1};
 function copy(v){return v===undefined?undefined:JSON.parse(JSON.stringify(v));}
 wx.getStorage=function(o){s.calls.reads++;setTimeout(function(){Object.prototype.hasOwnProperty.call(s.map,o.key)?o.success({data:copy(s.map[o.key])}):o.fail({errMsg:'synthetic missing'});},0);};
 wx.getStorageSync=function(k){return Object.prototype.hasOwnProperty.call(s.map,k)?copy(s.map[k]):'';};
 wx.getStorageInfo=function(o){o.success({keys:Object.keys(s.map)});};
 wx.setStorage=function(o){s.calls.writes++;setTimeout(function(){if(s.failNextMain&&o.key===s.keys[0]){s.failNextMain=false;s.calls.failed++;o.fail({errMsg:'synthetic quota'});return;}s.map[o.key]=copy(o.data);o.success({});},0);};
 wx.setStorageSync=function(k,v){s.calls.writes++;s.map[k]=copy(v);};
 wx.removeStorage=function(o){s.calls.removes++;delete s.map[o.key];o.success({});};wx.removeStorageSync=function(k){s.calls.removes++;delete s.map[k];};
 return a.reloadData({readOnly:true}).then(function(r){return {mode:s.mode,state:r.state,writable:r.writable,realPhase:s.realPhase,syntheticLedgerCount:r.db.ledgerEntries.length,syntheticTodoCount:s.map[s.keys[2]].tasks.length};});}
