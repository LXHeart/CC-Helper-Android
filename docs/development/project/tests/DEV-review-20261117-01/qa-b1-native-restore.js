function(){
 var app=getApp(),s=app.__qaB1;if(!s)throw new Error('probe missing; check reload before restoration');
 var p=getCurrentPages().slice(-1)[0],fs=wx.getFileSystemManager();
 var outputs=s.exports.map(function(e){return e.path;}).filter(Boolean),remaining=[];
 outputs.forEach(function(path){try{fs.accessSync(path);remaining.push(path);}catch(e){}});
 Object.keys(s.original).forEach(function(k){wx[k]=s.original[k];});
 var refs=Object.keys(s.original).map(function(k){return {name:k,restored:wx[k]===s.original[k]};});
 var source=s.source;fs.unlinkSync(source);var sourceGone;try{fs.accessSync(source);sourceGone=false;}catch(e){sourceGone=true;}
 var summary={route:p.route,wrappers:refs,sourceDeleted:sourceGone,probeDeleted:true,storageTouched:false,physicalTempDeletion:'simulator tmp paths deny unlink; no alternate deletion attempted',remainingRuntimeTempPaths:remaining,exports:s.exports,measures:s.measures,saves:s.saves,compressing:p.data.compressing,saving:p.data.saving,picking:p.data.picking};
 delete app.__qaB1;return summary;
}
