function(){
 var app=getApp(),s=app.__miniUx,fs=wx.getFileSystemManager(),pages=getCurrentPages();
 if(!s||s.pending)throw Error('owned probe missing or callback pending');
 if(pages.some(function(p){return p.data.exporting||p.data.saving||p.data.compressing||p.data.picking||p.data.decoding;}))throw Error('page operation pending');
 if(s.source!==wx.env.USER_DATA_PATH+'/mini-ux-G.png')throw Error('unexpected source');
 wx.chooseMedia=s.original.chooseMedia;wx.saveImageToPhotosAlbum=s.original.saveImageToPhotosAlbum;
 var restored={chooseMedia:wx.chooseMedia===s.original.chooseMedia,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum===s.original.saveImageToPhotosAlbum};
 fs.unlinkSync(s.source);var absent=false;try{fs.accessSync(s.source);}catch(e){absent=true;}
 var result={restored:restored,sourceAbsent:absent,saves:s.saves,album:'mock only',businessStorageTouched:false,temporaryFiles:'platform-managed; not unlinked',delta:pages.length-1};
 delete app.__miniUx;if(pages.length>1)wx.navigateBack({delta:pages.length-1});return result;
}
