function(base64){
 var app=getApp();if(app.__qaB1||app.__miniB1)throw new Error('unexpected existing probe');
 var s={original:{chooseMedia:wx.chooseMedia,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum,canvasToTempFilePath:wx.canvasToTempFilePath,getFileInfo:wx.getFileInfo},source:wx.env.USER_DATA_PATH+'/qa-b1-synthetic-1112.jpg',exports:[],saves:[],measures:[],failMeasure:false};
 wx.getFileSystemManager().writeFileSync(s.source,base64,'base64');app.__qaB1=s;
 wx.chooseMedia=function(o){o.success({tempFiles:[{tempFilePath:s.source,fileType:'image'}]});};
 wx.canvasToTempFilePath=function(o){var e={quality:o.quality,width:o.canvas.width,height:o.canvas.height};s.exports.push(e);return s.original.canvasToTempFilePath.call(wx,Object.assign({},o,{success:function(r){e.path=r.tempFilePath;o.success&&o.success(r);},fail:function(r){e.error=r.errMsg;o.fail&&o.fail(r);}}));};
 wx.getFileInfo=function(o){var e={path:o.filePath};s.measures.push(e);if(s.failMeasure){e.injectedFailure=true;o.fail&&o.fail({errMsg:'synthetic measurement failure'});return;}return s.original.getFileInfo.call(wx,Object.assign({},o,{success:function(r){e.bytes=r.size;o.success&&o.success(r);},fail:function(r){e.error=r.errMsg;o.fail&&o.fail(r);}}));};
 wx.saveImageToPhotosAlbum=function(o){s.saves.push(o.filePath);o.success&&o.success({errMsg:'mock album boundary only'});};
 return {source:s.source,inputBytes:wx.getFileSystemManager().statSync(s.source).size,mocks:['chooseMedia','saveImageToPhotosAlbum'],nativeWrappers:['canvasToTempFilePath','getFileInfo'],storageTouched:false};
}
