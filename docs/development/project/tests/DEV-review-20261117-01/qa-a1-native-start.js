function(){
 var a=getApp(),keys=['shelf-life-manager-v1','shelf-life-manager-v1_prefs','shelf-life-manager-v1_todo','shelf-life-manager-v1_corrupted'];
 if(a._qaA1)throw Error('probe already active');
 var s=a._qaA1={original:{},keys:keys,reads:0,writes:0,removes:0,failMain:true};
 ['getStorage','getStorageInfo','setStorage','setStorageSync','getStorageSync','removeStorage','removeStorageSync'].forEach(function(k){s.original[k]=wx[k];});
 return new Promise(function(resolve,reject){wx.getStorageInfo({success:resolve,fail:reject});}).then(function(info){
  return Promise.all(keys.map(function(k){return new Promise(function(resolve,reject){if(info.keys.indexOf(k)<0)return resolve([k,false]);wx.getStorage({key:k,success:function(r){resolve([k,true,r.data]);},fail:reject});});}));
 }).then(function(entries){s.before=entries;wx.getStorage=function(o){s.reads++;if(s.failMain&&o.key===keys[0])return o.fail({errMsg:'QA synthetic read failure'});return s.original.getStorage(o);};
 wx.setStorage=function(o){s.writes++;o.fail({errMsg:'QA write guard'});};wx.setStorageSync=function(){s.writes++;throw Error('QA write guard');};
 wx.removeStorage=function(o){s.removes++;o.fail({errMsg:'QA remove guard'});};wx.removeStorageSync=function(){s.removes++;throw Error('QA remove guard');};
 return a.reloadData({readOnly:true}).then(function(r){return {state:r.state,writable:r.writable,appLoadError:a.globalData.loadError,reads:s.reads,writes:s.writes,removes:s.removes,protectedCount:entries.length,SDK:wx.getSystemInfoSync().SDKVersion};});});
}
