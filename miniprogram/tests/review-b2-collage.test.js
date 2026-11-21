'use strict';
// TC-review-012..015 / IF-project-08: page + kit + kit-img run unchanged.
// Only platform image decoding, Canvas commands and wx IO are external doubles.
const test=require('node:test'),assert=require('node:assert/strict');
const H=require('./_page-helpers.js'),kitimg=require('../utils/kit-img.js');
const tick=()=>H.tick(2),ev=v=>({currentTarget:{dataset:v}});
async function fixture(o={}){
 const previous=global.wx,w=H.makeWxStub(),calls={pick:[],decode:[],draw:[],export:[],save:[],modal:[],setting:0};
 const images=o.images||[{path:'A',w:300,h:180},{path:'B',w:300,h:120},{path:'C',w:300,h:240}];
 const ctx={clearRect(){},fillRect(){},strokeRect(){},fillText(){},drawImage(...args){calls.draw.push(args);}};
 const canvas={width:0,height:0,getContext(){return ctx;},createImage(){const im={};Object.defineProperty(im,'src',{set(path){const i=images.find(x=>x.path===path);Object.assign(im,{path,width:i.w,height:i.h});calls.decode.push(im);if(!o.holdDecode)queueMicrotask(()=>o.decodeFail?im.onerror():im.onload());}});return im;}};
 w.createSelectorQuery=()=>({in(){return this;},select(){return this;},fields(){return this;},exec(cb){cb([{node:canvas}]);}});
 w.chooseMedia=x=>{calls.pick.push(x);x.success({tempFiles:images.map(i=>({tempFilePath:i.path}))});};
 w.getImageInfo=x=>{const i=images.find(i=>i.path===x.src);x.success({width:i.w,height:i.h});};
 w.canvasToTempFilePath=x=>{calls.export.push(x);if(o.holdExport)return;if(o.exportFailAt===calls.export.length)x.fail({});else x.success({tempFilePath:'/cell-'+calls.export.length+'.png'});};
 w.saveImageToPhotosAlbum=x=>{calls.save.push(x);if(o.holdSave)return;if(o.permissionAt===calls.save.length)x.fail({errMsg:'saveImageToPhotosAlbum:fail auth deny'});else if(o.failAll||o.failAt===calls.save.length)x.fail({errMsg:'saveImageToPhotosAlbum:fail disk error'});else x.success({});};
 w.showModal=x=>calls.modal.push(x);w.openSetting=()=>calls.setting++;
 global.wx=w;const p=H.loadPage('pages/kit/collage.js'),set=p.setData;p.setData=function(x,cb){set.call(this,x);if(cb)cb();};
 p.onLoad({mode:o.mode||'stitch'});p.onPick();await tick();
 return {p,w,calls,canvas,ctx,close(){p.onUnload();global.wx=previous;}};
}
async function using(o,fn){const h=await fixture(o);try{await fn(h);}finally{h.close();}}
const flat=()=>[{path:'A',w:100,h:100},{path:'B',w:100,h:100}];
const saved=h=>h.p.data.exportResults.filter(r=>r.status==='saved').length;
// B-02: source crop fields are optional full-canvas defaults, NOT output dimensions.
// IF08 needs complete pixels; real SDK small/large Canvas regression is separately recorded.
function fullSource(x){for(const key of ['x','y','width','height'])assert.equal(Object.hasOwn(x,key),false,'unintended source crop '+key);}

test('TC012-01 reorder/delete agree in source, plan, preview and exported draw',()=>using({},async h=>{
 h.p.onMove(ev({i:2,dir:'up'}));h.p.onMove(ev({i:1,dir:'up'}));h.p.onRemove(ev({i:2}));
 assert.deepEqual(h.p.data.imgs.map(i=>i.path),['C','A']);assert.deepEqual(h.p.plan().parts,[{w:300,h:240,top:0},{w:300,h:180,top:240}]);
 assert.deepEqual(h.calls.draw.slice(-2).map(a=>a[0].path),['C','A']);h.calls.draw=[];h.p.onExport();await tick();
 assert.deepEqual(h.calls.draw.map(a=>[a[0].path,...a.slice(1)]),[['C',0,0,300,240],['A',0,240,300,180]]);
 assert.equal(h.calls.export.length,1);assert.deepEqual(h.calls.save.map(x=>x.filePath),['/cell-1.png']);assert.equal(h.p.data.countText,'共 2 张');
}));
test('TC012-02 deletion and moves during decode cannot resurrect removed source',()=>using({holdDecode:true},async h=>{
 const removed=h.p.data.imgs[0].id;h.p.onMove(ev({i:2,dir:'up'}));h.p.onRemove(ev({i:0}));assert.equal(h.p.data.ready,false);
 h.calls.decode[2].onload();h.calls.decode[1].onload();h.calls.decode[0].onload();await tick();
 assert.deepEqual(h.p.data.imgs.map(i=>i.path),['C','B']);assert.equal(h.p._decoded[removed],undefined);assert.equal(h.p.data.ready,true);assert.deepEqual(h.calls.draw.slice(-2).map(a=>a[0].path),['C','B']);
}));
test('TC012-03 remove all then select again reacquires ready Canvas; one image can export',()=>using({images:[{path:'A',w:37,h:83}]},async h=>{
 h.p.onRemove(ev({i:0}));assert.equal(h.p.data.ready,false);h.p.onExport();assert.equal(h.calls.export.length,0);h.p.onPick();await tick();
 h.p.onExport();await tick();assert.equal(h.calls.export.length,1);assert.deepEqual([h.calls.export[0].destWidth,h.calls.export[0].destHeight],[37,83]);
}));
test('TC012-04 pending/failed decode cannot export and source remains selectable',()=>using({decodeFail:true},async h=>{
 assert.equal(h.p.data.ready,false);assert.ok(h.p.data.imageError);assert.equal(h.p.data.imgs.length,3);h.p.onExport();assert.equal(h.calls.export.length,0);
}));
test('TC012-05 append respects remaining slots and hard cap even if external chooser returns too many',()=>using({images:Array.from({length:13},(_,i)=>({path:'P'+i,w:1,h:1}))},async h=>{
 assert.equal(h.calls.pick[0].count,20);h.p.onPick();await tick();assert.equal(h.calls.pick[1].count,7);assert.equal(h.p.data.imgs.length,20);assert.equal(new Set(h.p.data.imgs.map(i=>i.id)).size,20);h.p.onPick();assert.equal(h.calls.pick.length,2);
}));
for(const gap of [0,10,20,40])test('TC013 gap='+gap+' reaches geometry, preview and export',()=>using({images:flat()},async h=>{
 h.p.onGap(ev({v:gap}));assert.equal(h.p.plan().parts[1].top,100+gap);assert.equal(h.p.plan().totalHeight,200+gap);assert.equal(h.canvas.height,200+gap);
 h.calls.draw=[];h.p.onExport();await tick();assert.deepEqual(h.calls.draw.map(a=>a.slice(1)),[[0,0,100,100],[0,100+gap,100,100]]);assert.equal(h.calls.export[0].destHeight,200+gap);fullSource(h.calls.export[0]);
}));
test('TC014-01 1000-to-640 scales every coordinate and dimension by 0.64',()=>using({images:[{path:'A',w:1000,h:100},{path:'B',w:1000,h:100}]},async h=>{
 h.p.onGap(ev({v:40}));h.calls.draw=[];h.p.onExport();await tick();assert.equal(h.calls.draw.length,2);
 for(const [i,expected] of [[0,[0,0,640,64]],[1,[0,89.6,640,64]]])h.calls.draw[i].slice(1).forEach((x,j)=>assert.ok(Math.abs(x-expected[j])<1e-9));
 const x=h.calls.export[0];fullSource(x);assert.deepEqual([x.destWidth,x.destHeight],[640,154]);
}));
test('TC014-02 non-square sources and narrow requested width retain aspect geometry',()=>using({images:[{path:'A',w:100,h:200},{path:'B',w:200,h:50}]},async h=>{
 h.p.onStitchWidth({detail:{value:'50'}});h.calls.draw=[];h.p.onExport();await tick();assert.deepEqual(h.calls.draw.map(a=>a.slice(1)),[[0,0,50,100],[0,100,50,13]]);assert.deepEqual([h.calls.export[0].destWidth,h.calls.export[0].destHeight],[50,113]);
}));
for(const height of [8000,8001])test('TC014-03 exact design height '+height+' is '+(height===8000?'exportable':'blocked'),()=>using({images:[{path:'A',w:1000,h:4000},{path:'B',w:1000,h:height-4000}]},async h=>{
 assert.equal(h.p.plan().totalHeight,height);assert.equal(h.p.data.overflow,height===8001);h.p.onExport();await tick();assert.equal(h.calls.export.length,height===8000?1:0);
 if(height===8000)assert.deepEqual([h.calls.export[0].destWidth,h.calls.export[0].destHeight],[640,5120]);
}));
for(const failAt of [1,3])test('TC015-01 ordinary failure at cell '+failAt+' still attempts all nine once',()=>using({mode:'grid',failAt,images:[{path:'G',w:101,h:62}]},async h=>{
 h.calls.draw=[];h.p.onExport();await tick();assert.equal(h.calls.export.length,9);assert.equal(h.calls.save.length,9);assert.equal(new Set(h.calls.save.map(x=>x.filePath)).size,9);assert.equal(saved(h),8);
 assert.deepEqual(h.p.data.exportResults.map(r=>r.index),[1,2,3,4,5,6,7,8,9]);const f=h.p.data.exportResults[failAt-1];assert.equal(f.status,'failed');assert.equal(f.reason,'saveFailed');assert.ok(f.text.includes(h.p.data.L.toast.saveFailed));
 assert.match(h.p.data.exportSummary,/成功 8 张 \/ 失败 1 张/);assert.equal(h.w.pending.toasts.length,1);assert.equal(h.calls.modal.length,0);assert.equal(h.p.data.exporting,false);
 h.calls.export.forEach(fullSource);assert.deepEqual(h.calls.export.map(x=>[x.destWidth,x.destHeight]),[[34,21],[34,21],[33,21],[34,21],[34,21],[33,21],[34,20],[34,20],[33,20]]);assert.deepEqual([h.canvas.width,h.canvas.height],[101,62]);
 await tick();assert.equal(h.calls.save.length,9,'no automatic re-save');
}));
for(const failAll of [false,true])test('TC015-02 all '+(failAll?'failures':'successes')+' accurate totals and one final summary',()=>using({mode:'grid',failAll},async h=>{
 h.p.onExport();await tick();assert.equal(h.calls.save.length,9);assert.equal(saved(h),failAll?0:9);assert.equal(h.p.data.exportResults.filter(r=>r.status==='failed').length,failAll?9:0);assert.equal(h.w.pending.toasts.length,1);assert.match(h.p.data.exportSummary,failAll?/成功 0 张 \/ 失败 9 张/:/成功 9 张 \/ 失败 0 张/);
}));
test('TC015-03 export failure has own reason, skips its album save and continues',()=>using({mode:'grid',exportFailAt:3},async h=>{
 h.p.onExport();await tick();assert.equal(h.calls.export.length,9);assert.deepEqual(h.calls.save.map(x=>x.filePath),[1,2,4,5,6,7,8,9].map(x=>'/cell-'+x+'.png'));assert.equal(saved(h),8);assert.equal(h.p.data.exportResults[2].reason,'exportFailed');assert.ok(h.p.data.exportResults[2].text.includes(h.p.data.L.collage.cellExportFailed));
}));
test('TC015-04 permission on third: 2 saved 1 failed 6 unattempted; settings only after confirmation',()=>using({mode:'grid',permissionAt:3},async h=>{
 h.p.onExport();await tick();assert.equal(h.calls.export.length,3);assert.equal(h.calls.save.length,3);assert.equal(saved(h),2);assert.deepEqual(h.p.data.exportResults.map(r=>r.status),['saved','saved','failed',...Array(6).fill('unattempted')]);
 assert.ok(h.p.data.exportResults.slice(2).every(r=>r.reason==='noPermission'));assert.match(h.p.data.exportSummary,/成功 2 张 \/ 失败 1 张/);assert.match(h.p.data.exportSummary,/6/);assert.equal(h.calls.modal.length,1);assert.equal(h.w.pending.toasts.length,0);assert.equal(h.calls.setting,0);
 h.calls.modal[0].success({confirm:false});assert.equal(h.calls.setting,0);h.calls.modal[0].success({confirm:true});assert.equal(h.calls.setting,1);
}));
test('TC015-05 in-flight save locks controls; original spec and source are used through completion',()=>using({mode:'grid',holdSave:true,images:[{path:'G',w:101,h:62}]},async h=>{
 h.p.onExport();await tick();assert.equal(h.calls.export.length,1);assert.equal(h.calls.save.length,1);h.p.onExport();h.p.onPick();h.p.onCols(ev({v:4}));assert.equal(h.calls.pick.length,1);assert.equal(h.p.data.cols,3);assert.equal(h.calls.export.length,1);
 for(let i=0;i<9;i++){assert.equal(h.calls.save.length,i+1);h.calls.save[i].success({});await tick();}
 assert.equal(h.calls.export.length,9);assert.equal(saved(h),9);assert.equal(h.p.data.exporting,false);assert.ok(h.calls.draw.filter(x=>x.length===9).every(x=>x[0].path==='G'));assert.deepEqual([h.canvas.width,h.canvas.height],[101,62]);
}));
test('TC015-06 stitch locks move/remove/gap/width/pick and duplicate export',()=>using({holdExport:true},async h=>{
 h.p.onExport();const before=structuredClone(h.p.data.imgs);h.p.onMove(ev({i:2,dir:'up'}));h.p.onRemove(ev({i:0}));h.p.onGap(ev({v:40}));h.p.onStitchWidth({detail:{value:'900'}});h.p.onPick();h.p.onExport();
 assert.deepEqual(h.p.data.imgs,before);assert.equal(h.p.data.gapPx,0);assert.equal(h.p.data.stitchWidth,300);assert.equal(h.calls.pick.length,1);assert.equal(h.calls.export.length,1);h.calls.export[0].success({tempFilePath:'/done.png'});await tick();assert.equal(h.calls.save.length,1);assert.equal(h.p.data.exporting,false);
}));
test('TC015-07 unloading during export stops late album side effect and next cell',()=>using({mode:'grid',holdExport:true},async h=>{
 h.p.onExport();h.p.onUnload();h.calls.export[0].success({tempFilePath:'/late.png'});await tick();assert.equal(h.calls.save.length,0);assert.equal(h.calls.export.length,1);
}));
for(const dimensions of [[4000,3000],[8192,4096]])test('TC015-08 '+dimensions.join('x')+' crop rectangles span original image and restore full preview',()=>using({mode:'grid',images:[{path:'G',w:dimensions[0],h:dimensions[1]}]},async h=>{
 h.calls.draw=[];h.p.onExport();await tick();const crops=h.calls.draw.filter(x=>x.length===9);assert.equal(crops.length,9);assert.deepEqual(crops[0].slice(1,3),[0,0]);const last=crops[8];assert.equal(last[1]+last[3],dimensions[0]);assert.equal(last[2]+last[4],dimensions[1]);
 if(dimensions[0]===8192){assert.deepEqual(crops[0].slice(1),[0,0,2732,1366,0,0,1366,683]);assert.deepEqual([h.canvas.width,h.canvas.height],[4096,2048]);}
 else {assert.deepEqual(crops[0].slice(1),[0,0,1334,1000,0,0,1334,1000]);assert.deepEqual([h.canvas.width,h.canvas.height],[4000,3000]);}
}));
for(const format of ['jpg','png','webp'])test('IF08 shared export '+format+' uses physical dimensions, independent of DPR',async()=>{
 const previous=global.wx;let actual;global.wx={canvasToTempFilePath(x){actual=x;x.success({tempFilePath:'/actual.'+format});}};
 try {assert.equal(await kitimg.exportCanvas({width:295,height:413},format,.8),'/actual.'+format);fullSource(actual);assert.deepEqual([actual.destWidth,actual.destHeight],[295,413]);assert.equal(actual.fileType,format);assert.equal(actual.quality,.8);}finally{global.wx=previous;}
});
test('IF08 shared qrcode consumer exports physical 290-square and restores 300-square preview',async()=>{
 const previous=global.wx,w=H.makeWxStub(),exports=[],saves=[],ctx={fillRect(){}};const canvas={width:0,height:0,getContext(){return ctx;}};global.wx=w;
 w.createSelectorQuery=()=>({in(){return this;},select(){return this;},fields(){return this;},exec(cb){cb([{node:canvas}]);}});w.canvasToTempFilePath=x=>{exports.push(x);x.success({tempFilePath:'/qr.png'});};w.saveImageToPhotosAlbum=x=>{saves.push(x.filePath);x.success({});};
 try{const p=H.loadPage('pages/kit/qrcode.js');p.onLoad();p.onReady();p.onText({detail:{value:'QA'}});p.onSave();await tick();fullSource(exports[0]);assert.deepEqual([exports[0].destWidth,exports[0].destHeight],[290,290]);assert.deepEqual(saves,['/qr.png']);assert.deepEqual([canvas.width,canvas.height],[300,300]);}finally{global.wx=previous;}
});

// External boundary model: explicit source crop uses display coordinates; omitted crop
// covers full backing pixels. Matches the recorded SDK counterexample, not a claim
// that a double substitutes for native PNG equality on every platform.
for(const [pw,ph,dw,dh] of [[101,61,260,156],[1334,1000,260,195]])test('BUG016 full output corners when physical '+pw+'x'+ph+' differs from display '+dw+'x'+dh,async()=>{
 const previous=global.wx;let output;const canvas={width:pw,height:ph};
 global.wx={canvasToTempFilePath(o){
  const left=(o.x||0)/dw,top=(o.y||0)/dh,right=((o.x||0)+(o.width===undefined?dw:o.width))/dw,bottom=((o.y||0)+(o.height===undefined?dh:o.height))/dh;
  output={width:o.destWidth,height:o.destHeight,sourceCorners:[[left,top],[right,top],[left,bottom],[right,bottom]]};o.success({tempFilePath:'/model.png'});
 }};
 try{await kitimg.exportCanvas(canvas,'png',1);assert.deepEqual(output,{width:pw,height:ph,sourceCorners:[[0,0],[1,0],[0,1],[1,1]]});}finally{global.wx=previous;}
});

test('CR1 AD007 grid accepted decode survives canceled replacement and exports all nine',()=>using({mode:'grid',images:[{path:'G',w:99,h:60}],holdDecode:true},async h=>{
 let chooser;h.w.chooseMedia=o=>{chooser=o;};h.p.onPick();assert(chooser);chooser.fail({errMsg:'chooseMedia:fail cancel'});await tick();
 h.calls.decode[0].onload();await tick();assert.equal(h.p.img.path,'G');assert.equal(h.p.data.picking,false);assert.equal(h.p.data.ready,true);assert.equal(h.p.data.imageError,'');assert.deepEqual(h.w.pending.toasts,[]);
 h.p.onExport();await tick();assert.equal(h.calls.save.length,9);assert.equal(saved(h),9);
}));
for(const finalAction of ['delete','reorder','explicitWidth']) test('CR1 AD008 different widths '+finalAction+' determines actual export dimensions',()=>using({images:[{path:'A',w:100,h:100},{path:'B',w:500,h:100}]},async h=>{
 if(finalAction==='explicitWidth')h.p.onStitchWidth({detail:{value:'250'}});
 if(finalAction==='reorder')h.p.onMove(ev({i:1,dir:'up'}));else h.p.onRemove(ev({i:0}));
 const expected=finalAction==='delete'?[500,100]:finalAction==='reorder'?[500,600]:[250,50];
 assert.deepEqual([h.p.data.stitchWidth,h.p.plan().totalHeight],expected);h.p.onExport();await tick();assert.deepEqual(h.calls.save.map(o=>o.filePath),['/cell-1.png']);assert.equal(h.w.pending.toasts.at(-1),h.p.data.L.img.save);
 assert.deepEqual([h.calls.export[0].destWidth,h.calls.export[0].destHeight],expected);
}));

test('CR1 AD009 two nine-cell batches and leaving during third album call retain source and release exactly the owned inputs',()=>using({mode:'grid',holdSave:true,images:[{path:'G',w:99,h:66}]},async h=>{
 const files=new Set(['G']),moves=[],removed=[],dirs=new Set();h.w.env={USER_DATA_PATH:'/qa-private'};
 h.w.canvasToTempFilePath=o=>{h.calls.export.push(o);const tmp='/tmp/cell-'+h.calls.export.length;files.add(tmp);o.success({tempFilePath:tmp});};
 h.w.getFileSystemManager=()=>({accessSync(p){if(!dirs.has(p))throw Error('ENOENT');},mkdirSync(p){dirs.add(p);},
   saveFile(o){assert(files.delete(o.tempFilePath));assert(dirs.has(o.filePath.slice(0,o.filePath.lastIndexOf('/'))));files.add(o.filePath);moves.push([o.tempFilePath,o.filePath]);o.success({savedFilePath:o.filePath});},
   unlink(o){assert(files.delete(o.filePath));removed.push(o.filePath);o.success({});}
 });
 for(let batch=0;batch<2;batch++){
  h.p.onExport();
  for(let i=0;i<9;i++){
   await tick();const n=9*batch+i;assert.equal(h.calls.save.length,n+1);const call=h.calls.save[n];const [tmp,owned]=moves[n];
   assert.match(owned,/^\/qa-private\/cc-helper-work\//);assert.equal(call.filePath,owned);assert(!files.has(tmp));assert.deepEqual([...files],['G',owned]);
   if(n===2)call.fail({errMsg:'saveImageToPhotosAlbum:fail ordinary'});else call.success({});
  }
  await tick();assert.equal(saved(h),batch===0?8:9);assert.equal(h.p.data.exportResults.filter(r=>r.status==='failed').length,batch===0?1:0);assert.deepEqual([...files],['G']);
 }
 h.p.onExport();await tick();assert.equal(h.calls.save.length,19);const current=h.calls.save.at(-1);h.p.onUnload();assert(files.has(current.filePath));current.success({});await tick();
 assert.equal(h.calls.save.length,19);assert.deepEqual([...files],['G']);assert.equal(new Set(removed).size,19);assert.deepEqual(removed,moves.map(m=>m[1]));
}));

test('CR1 AD007 grid late old decode cannot replace new current source or revive unloaded page',()=>using({mode:'grid',holdDecode:true,images:[{path:'A',w:99,h:60},{path:'B',w:12,h:24}]},async h=>{
 h.w.chooseMedia=o=>o.success({tempFiles:[{tempFilePath:'B'}]});h.p.onPick();await tick();assert.equal(h.calls.decode.length,2);
 h.calls.decode[1].onload();h.calls.decode[0].onload();await tick();assert.equal(h.p.img.path,'B');assert.equal(h.p.img.img,h.calls.decode[1]);assert.equal(h.p.data.ready,true);
 h.p.onPick();await tick();assert.equal(h.calls.decode.length,3);assert.equal(h.p.data.ready,false);h.p.onUnload();h.calls.decode[2].onload();await tick();assert.equal(h.p.data.ready,false);assert.equal(h.calls.save.length,0);
}));

// TEST15 kit001 / F04-AC01: observe product album paths through the complete page pipeline.
// Two batches must restart visible cell numbering; uniqueness must not replace numbering.
test('TI01 TEST15 two503x307 batches name product paths1to9 and keep official move/release',()=>using({mode:'grid',images:[{path:'G',w:503,h:307}]},async h=>{
 const files=new Set(['G']),moves=[],removed=[],dirs=new Set();h.w.env={USER_DATA_PATH:'/qa-test15-images'};
 h.w.canvasToTempFilePath=o=>{h.calls.export.push(o);const tmp='/tmp/test15-'+h.calls.export.length+'.png';files.add(tmp);o.success({tempFilePath:tmp});};
 h.w.getFileSystemManager=()=>({accessSync(p){if(!dirs.has(p))throw Error('ENOENT');},mkdirSync(p){dirs.add(p);},
  saveFile(o){assert(files.delete(o.tempFilePath));files.add(o.filePath);moves.push([o.tempFilePath,o.filePath]);o.success({savedFilePath:o.filePath});},
  unlink(o){assert(files.delete(o.filePath));removed.push(o.filePath);o.success({});}});
 for(let batch=0;batch<2;batch++){
  h.p.onExport();await tick();const saves=h.calls.save.slice(batch*9);assert.equal(saves.length,9);
  assert.deepEqual(saves.map(x=>Number(/-grid-(\d+)\.png$/.exec(x.filePath)?.[1])),[1,2,3,4,5,6,7,8,9]);
  assert.deepEqual(h.calls.export.slice(batch*9).map(x=>[x.destWidth,x.destHeight]),[[168,103],[168,103],[167,103],[168,102],[168,102],[167,102],[168,102],[168,102],[167,102]]);
  assert.deepEqual([...files],['G']);assert.equal(saved(h),9);
 }
 assert.equal(new Set(h.calls.save.map(x=>x.filePath)).size,18);assert.deepEqual(removed,moves.map(x=>x[1]));assert.equal(moves.length,18);
}));
