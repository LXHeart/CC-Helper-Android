function(){
 var s=getApp().__miniB2,p=getCurrentPages().slice(-1)[0],fs=wx.getFileSystemManager();
 return {page:p.route,ready:p.data.ready,exporting:p.data.exporting,summary:p.data.exportSummary,results:p.data.exportResults,exports:s.exports,saves:s.saves,
 files:s.exports.filter(function(e){return !!e.path;}).map(function(e){return {path:e.path,bytes:fs.statSync(e.path).size,base64:fs.readFileSync(e.path,'base64')};})};
}
