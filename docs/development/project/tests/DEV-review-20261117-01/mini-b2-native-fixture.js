function(items){
 var app=getApp();if(app.__miniB2)throw Error('probe exists');
 var s={original:{chooseMedia:wx.chooseMedia,canvasToTempFilePath:wx.canvasToTempFilePath,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum},sources:[],exports:[],saves:[],failAt:0};
 items.forEach(function(it){var p=wx.env.USER_DATA_PATH+'/mini-b2-'+it.label+'.png';wx.getFileSystemManager().writeFileSync(p,it.base64,'base64');s.sources.push(p);});app.__miniB2=s;
 wx.chooseMedia=function(o){o.success({tempFiles:s.sources.slice(0,o.count).map(function(p){return {tempFilePath:p,fileType:'image'};})});};
 wx.canvasToTempFilePath=function(o){var e={width:o.width,height:o.height,destWidth:o.destWidth,destHeight:o.destHeight};s.exports.push(e);return s.original.canvasToTempFilePath.call(wx,Object.assign({},o,{success:function(r){e.path=r.tempFilePath;o.success&&o.success(r);},fail:function(r){e.error=r.errMsg;o.fail&&o.fail(r);}}));};
 wx.saveImageToPhotosAlbum=function(o){s.saves.push(o.filePath);if(s.failAt===s.saves.length)o.fail({errMsg:'saveImageToPhotosAlbum:fail synthetic system failure'});else o.success({errMsg:'mock album boundary only'});};
 return {sources:s.sources,mocks:['chooseMedia','saveImageToPhotosAlbum'],realWrapper:'canvasToTempFilePath',storageTouched:false};
}
