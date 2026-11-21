function(items){
 var app=getApp();if(app.__qaB02)throw Error('QA probe already exists');
 var s={original:{chooseMedia:wx.chooseMedia,canvasToTempFilePath:wx.canvasToTempFilePath,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum},sources:{},exports:[],saves:[],selection:['G'],failAt:3,permissionAt:0,failAll:false};
 items.forEach(function(it){var path=wx.env.USER_DATA_PATH+'/qa-b-02-'+it.label+'.png';wx.getFileSystemManager().writeFileSync(path,it.base64,'base64');s.sources[it.label]=path;});app.__qaB02=s;
 wx.chooseMedia=function(o){o.success({tempFiles:s.selection.slice(0,o.count).map(function(k){return {tempFilePath:s.sources[k],fileType:'image'};})});};
 wx.canvasToTempFilePath=function(o){var e={physicalWidth:o.canvas.width,physicalHeight:o.canvas.height,x:o.x,y:o.y,width:o.width,height:o.height,destWidth:o.destWidth,destHeight:o.destHeight,fileType:o.fileType,quality:o.quality};s.exports.push(e);return s.original.canvasToTempFilePath.call(wx,Object.assign({},o,{success:function(r){e.path=r.tempFilePath;o.success&&o.success(r);},fail:function(r){e.error=r.errMsg;o.fail&&o.fail(r);}}));};
 wx.saveImageToPhotosAlbum=function(o){var n=s.saves.length+1;s.saves.push({path:o.filePath,attempt:n,result:s.permissionAt===n?'permission':s.failAll||s.failAt===n?'failed':'saved'});if(s.permissionAt===n)o.fail({errMsg:'saveImageToPhotosAlbum:fail auth deny'});else if(s.failAll||s.failAt===n)o.fail({errMsg:'saveImageToPhotosAlbum:fail synthetic system failure'});else o.success({errMsg:'mock album boundary only'});};
 return {sources:s.sources,selection:s.selection,failAt:s.failAt,real:['decode','canvas','canvasToTempFilePath','file read'],mock:['chooseMedia','saveImageToPhotosAlbum'],storageTouched:false};
}
