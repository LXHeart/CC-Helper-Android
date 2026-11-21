function(){
  const app=getApp();
  if(app.__miniB1) throw new Error('probe already exists');
  const system=wx.getSystemInfoSync();
  const probe={original:{chooseMedia:wx.chooseMedia,saveImageToPhotosAlbum:wx.saveImageToPhotosAlbum,canvasToTempFilePath:wx.canvasToTempFilePath},exports:[],saves:[],source:null};
  app.__miniB1=probe;
  const cv=wx.createOffscreenCanvas({type:'2d',width:800,height:600}), c=cv.getContext('2d');
  const pixels=c.createImageData(800,600);let seed=117;
  for(let i=0;i<pixels.data.length;i+=4){seed=(1664525*seed+1013904223)>>>0;pixels.data[i]=seed&255;pixels.data[i+1]=(seed>>>8)&255;pixels.data[i+2]=(seed>>>16)&255;pixels.data[i+3]=255;}
  c.putImageData(pixels,0,0); c.fillStyle='#FFFFFF';c.fillRect(20,20,360,90);c.fillStyle='#4d3045';c.font='bold 32px sans-serif';c.fillText('B1 / 800 x 600',35,75);c.fillStyle='#FF0000';c.fillRect(0,560,40,40);c.fillStyle='#00FF00';c.fillRect(760,560,40,40);
  return new Promise(function(resolve,reject){probe.original.canvasToTempFilePath.call(wx,{canvas:cv,fileType:'png',width:800,height:600,destWidth:800,destHeight:600,success:function(r){
    probe.source=r.tempFilePath;
    wx.chooseMedia=function(o){o.success({tempFiles:[{tempFilePath:probe.source,fileType:'image'}]});};
    wx.canvasToTempFilePath=function(o){const entry={quality:o.quality,canvasWidth:o.canvas.width,canvasHeight:o.canvas.height};probe.exports.push(entry);const copy=Object.assign({},o,{success:function(r){entry.path=r.tempFilePath;if(o.success)o.success(r);}});return probe.original.canvasToTempFilePath.call(wx,copy);};
    wx.saveImageToPhotosAlbum=function(o){probe.saves.push({path:o.filePath});o.success({errMsg:'synthetic boundary only: no album write'});};
    resolve({SDKVersion:system.SDKVersion,windowWidth:system.windowWidth,windowHeight:system.windowHeight,pixelRatio:system.pixelRatio,source:probe.source,mocks:['chooseMedia','saveImageToPhotosAlbum'],nativeWrapper:'canvasToTempFilePath',storageTouched:false});
  },fail:reject});});
}
