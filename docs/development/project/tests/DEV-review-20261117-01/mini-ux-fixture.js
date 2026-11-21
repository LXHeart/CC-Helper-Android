function(base64){
 var app=getApp();if(app.__miniUx)throw Error('owned probe already exists');
 var s={original:{chooseMedia:wx.chooseMedia,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum},source:wx.env.USER_DATA_PATH+'/mini-ux-G.png',hold:false,failAll:false,saves:[],pending:null};
 wx.getFileSystemManager().writeFileSync(s.source,base64,'base64');app.__miniUx=s;
 wx.chooseMedia=function(o){o.success({tempFiles:[{tempFilePath:s.source,fileType:'image'}]});};
 s.settle=function(o){if(s.failAll)o.fail({errMsg:'saveImageToPhotosAlbum:fail synthetic ordinary failure'});else o.success({errMsg:'mock album boundary only'});};
 wx.saveImageToPhotosAlbum=function(o){s.saves.push({path:o.filePath,fail:s.failAll});if(s.hold){s.hold=false;s.pending=o;}else s.settle(o);};
 return {source:s.source,real:['decode','canvas','canvasToTempFilePath','stat'],mock:['chooseMedia','saveImageToPhotosAlbum'],businessStorageTouched:false};
}
