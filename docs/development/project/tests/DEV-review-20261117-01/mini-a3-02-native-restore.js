function(){var a=getApp(),s=a._miniA302;if(!s||s.pending)throw Error('probe missing or pending');s.failRestore=false;
 return a.reloadData({readOnly:false}).then(function(){
  Object.keys(s.original).forEach(function(k){wx[k]=s.original[k];});
  return new Promise(function(resolve,reject){wx.getStorageInfo({success:resolve,fail:reject});});
 }).then(function(info){return Promise.all(s.before.map(function(e){return new Promise(function(resolve,reject){if(info.keys.indexOf(e[0])<0)return resolve(!e[1]);wx.getStorage({key:e[0],success:function(r){resolve(e[1]&&JSON.stringify(r.data)===JSON.stringify(e[2]));},fail:reject});});}));}).then(function(equal){
  var result={allProtectedValuesUnchanged:equal.every(Boolean),protectedCount:equal.length,functionsRestored:Object.keys(s.original).every(function(k){return wx[k]===s.original[k];}),realWritesForwarded:0,realRemovesForwarded:0,pending:s.pending};
  delete a._miniA302;
  return a.reloadData({readOnly:true}).then(function(r){result.state=r.state;result.writable=r.writable;result.loadError=a.globalData.loadError;result.probeRemoved=!a._miniA302;return result;});
 });}
