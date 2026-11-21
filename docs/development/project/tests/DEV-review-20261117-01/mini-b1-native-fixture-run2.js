function(base64){
  var app=getApp();if(app.__miniB1)throw new Error('probe exists');
  var s={original:{chooseMedia:wx.chooseMedia,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum,canvasToTempFilePath:wx.canvasToTempFilePath},source:wx.env.USER_DATA_PATH+'/mini-b1-synthetic-1022.jpg',exports:[],saves:[]};
  wx.getFileSystemManager().writeFileSync(s.source,base64,'base64');app.__miniB1=s;
  wx.chooseMedia=function(o){o.success({tempFiles:[{tempFilePath:s.source,fileType:'image'}]});};
  wx.canvasToTempFilePath=function(o){var entry={quality:o.quality,canvasWidth:o.canvas.width,canvasHeight:o.canvas.height};s.exports.push(entry);var copy=Object.assign({},o,{success:function(r){entry.path=r.tempFilePath;if(o.success)o.success(r);},fail:function(e){entry.error=e.errMsg;if(o.fail)o.fail(e);}});return s.original.canvasToTempFilePath.call(wx,copy);};
  wx.saveImageToPhotosAlbum=function(o){s.saves.push(o.filePath);o.success({errMsg:'mock save boundary only'});};
  return {source:s.source,mocks:['chooseMedia','saveImageToPhotosAlbum'],nativeWrapper:'canvasToTempFilePath',storageTouched:false};
}
