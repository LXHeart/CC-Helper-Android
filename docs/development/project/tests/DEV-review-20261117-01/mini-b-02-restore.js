function(){
 var app=getApp(),s=app.__miniB02,fs=wx.getFileSystemManager();
 if(!s)throw Error('owned probe missing');
 var pages=getCurrentPages();
 if(pages.some(function(p){return p.data.exporting||p.data.saving||p.data.compressing||p.data.picking||p.data.decoding;}))throw Error('work still active');
 var names=['A','B','C','G','L'];
 names.forEach(function(n){if(s.sources[n]!==wx.env.USER_DATA_PATH+'/mini-b-02-'+n+'.png')throw Error('unexpected owned source');});
 wx.chooseMedia=s.original.chooseMedia;
 wx.canvasToTempFilePath=s.original.canvasToTempFilePath;
 wx.saveImageToPhotosAlbum=s.original.saveImageToPhotosAlbum;
 var restored={chooseMedia:wx.chooseMedia===s.original.chooseMedia,canvasToTempFilePath:wx.canvasToTempFilePath===s.original.canvasToTempFilePath,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum===s.original.saveImageToPhotosAlbum};
 var cleanup=names.map(function(n){var path=s.sources[n];fs.unlinkSync(path);var absent=false;try{fs.accessSync(path);}catch(e){absent=true;}return {path:path,absent:absent};});
 var result={restored:restored,cleanup:cleanup,temporaryExportCount:s.exports.length,temporaryExportsPolicy:'platform-managed http://tmp paths retained; no unlink attempts',businessStorageTouched:false,navigateBackDelta:pages.length-1};
 delete app.__miniB02;
 result.probeAbsent=!app.__miniB02;
 if(pages.length>1)wx.navigateBack({delta:pages.length-1});
 return result;
}
