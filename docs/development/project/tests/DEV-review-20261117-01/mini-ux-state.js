function(){
 var p=getCurrentPages().slice(-1)[0],s=getApp().__miniUx;
 return {route:p.route,mode:p.data.mode,ready:p.data.ready,imageReady:p.data.imageReady,resultPath:p.data.resultPath,resultLabel:p.data.L.img.compressPreviewLabel,lockLabel:p.data.L.collage.exportLocked,exporting:p.data.exporting,compressing:p.data.compressing,cols:p.data.cols,gapPx:p.data.gapPx,summary:p.data.exportSummary,pendingSave:!!(s&&s.pending),saveCount:s?s.saves.length:0};
}
