'use strict';
// TC-review-011 / IF-project-08: independent QA page/kit-img integration.
// Only wx IO is replaced. Production onPick/decode/draw/measure/save and generation logic run.
const test=require('node:test'),assert=require('node:assert/strict');
const H=require('./_page-helpers.js');
const tick=()=>H.tick(3);
async function fixture(o={}){
 const previous=global.wx,w=H.makeWxStub(),files=new Map(),calls={export:[],measure:[],save:[],unlink:[],pick:[],decode:[]};
 const source={path:'/qa-source.jpg',width:640,height:480};files.set(source.path,{bytes:800000,width:640,height:480});
 const ctx={clearRect(){},fillRect(){},drawImage(){},save(){},restore(){},strokeText(){},fillText(){},measureText(){return {width:10};}};
 const canvas={width:0,height:0,getContext(){return ctx;},createImage(){const im={width:640,height:480};Object.defineProperty(im,'src',{set(path){calls.decode.push({path,im});if(!o.holdDecode)queueMicrotask(()=>im.onload());}});return im;}};
 w.createSelectorQuery=()=>({in(){return this;},select(){return this;},fields(){return this;},exec(cb){cb([{node:canvas}]);}});
 w.chooseMedia=x=>{calls.pick.push(x);if(!o.holdPick)x.success({tempFiles:[{tempFilePath:source.path}]});};
 w.getImageInfo=x=>{const f=files.get(x.src);f?x.success({width:f.width,height:f.height}):x.fail({errMsg:'missing image'});};
 const emit=(x,size)=>{const path='/qa-output-'+calls.export.indexOf(x)+'.jpg';files.set(path,{bytes:size,width:canvas.width,height:canvas.height});x.success({tempFilePath:path});return path;};
 w.canvasToTempFilePath=x=>{calls.export.push(x);if(o.holdExport)return;if(o.exportFail)return x.fail({errMsg:'synthetic export failure'});emit(x,(o.sizes||[180*1024])[calls.export.length-1]??180*1024);};
 const measure=x=>{const f=files.get(x.filePath);if(f)x.success({size:f.bytes});else x.fail({errMsg:'missing file'});};
 w.getFileInfo=x=>{calls.measure.push(x);if(o.holdMeasure)return;if(o.measureFail)return x.fail({errMsg:'synthetic measurement failure'});measure(x);};
 w.getFileSystemManager=()=>({unlink(x){calls.unlink.push(x.filePath);files.delete(x.filePath);x.success&&x.success({});}});
 if(o.ownedFiles){
   w.env={USER_DATA_PATH:'/qa-private'};calls.moves=[];
   const directories=new Set();
   w.getFileSystemManager=()=>({
     accessSync(path){if(!directories.has(path))throw Error('ENOENT');},
     mkdirSync(path){directories.add(path);},
     saveFile(x){assert(files.has(x.tempFilePath));assert(directories.has(x.filePath.slice(0,x.filePath.lastIndexOf('/'))));
       files.set(x.filePath,files.get(x.tempFilePath));files.delete(x.tempFilePath);calls.moves.push([x.tempFilePath,x.filePath]);x.success({savedFilePath:x.filePath});},
     unlink(x){calls.unlink.push(x.filePath);assert(files.delete(x.filePath));x.success({});}
   });
 }
 w.saveImageToPhotosAlbum=x=>{calls.save.push(x.filePath);o.saveFailure?x.fail({errMsg:o.saveFailure}):x.success({});};
 global.wx=w;
 const p=H.loadPage('pages/kit/img.js'),set=p.setData;p.setData=function(v,cb){set.call(this,v);if(cb)cb();};p.onLoad({mode:o.mode||'compress'});p.onReady();
 if(!o.manualPick){p.onPick();await tick();assert.equal(p.data.imageReady,true,'real selection/decode must finish before compression');}
 return {p,w,calls,files,canvas,emit,measure,close(){p.onUnload();global.wx=previous;}};
}
async function withFixture(o,fn){const h=await fixture(o);try{await fn(h);}finally{h.close();}}

test('TC-review-011-01 original 600/600/180KB counterexample: measured third file is saved without re-export',()=>withFixture({sizes:[614400,614400,184320]},async h=>{
 h.p.onTryCompress();await tick();assert.deepEqual(h.calls.export.map(x=>x.quality),[.9,.75,.6]);assert.equal(h.p.data.tries,3);assert.equal(h.p.data.actualKB,180);assert.equal(h.p.data.ok,true);const path=h.p.data.resultPath;
 assert.equal(h.files.get(path).bytes,184320);assert.equal(h.p.compressedResult.width,640);assert.equal(h.p.compressedResult.height,480);h.p.onSave();await tick();assert.deepEqual(h.calls.save,[path]);assert.equal(h.calls.export.length,3);assert.equal(h.calls.measure.at(-1).filePath,path);
}));
test('TC-review-011-02 five attempts select smallest artifact even if it is not last; honest display and advice',()=>withFixture({sizes:[800000,550000,300000,410000,500000]},async h=>{
 h.p.onTryCompress();await tick();assert.equal(h.calls.export.length,5);assert.equal(h.p.data.tries,5);assert.equal(h.p.data.ok,false);assert.equal(h.p.data.actualKB,293);assert.match(h.p.data.adviceText,/293/);assert.match(h.p.data.adviceText,/640/);assert.doesNotMatch(h.p.data.resultText,/已压到/);assert.equal(h.p.compressedResult.path,'/qa-output-2.jpg');h.p.onSave();await tick();assert.deepEqual(h.calls.save,['/qa-output-2.jpg']);assert.equal(h.calls.export.length,5);
}));
test('TC-review-011-03 raw byte threshold cannot round an oversized file into success',()=>withFixture({sizes:[204801,204801,204801,204801,204801]},async h=>{h.p.onTryCompress();await tick();assert.equal(h.p.data.actualKB,200.1);assert.equal(h.p.data.ok,false);assert.equal(h.p.data.tries,5);}));
for(const value of [0,-1,NaN,Infinity,'184320'])test('TC-review-011-04 invalid measurement '+String(value)+' never yields 0KB or a savable result',()=>withFixture({sizes:[value]},async h=>{h.p.onTryCompress();await tick();assert.equal(h.calls.measure.length,1);assert.equal(h.p.data.actualKB,null);assert.equal(h.p.data.ok,null);assert.equal(h.p.data.resultPath,'');assert.ok(h.p.data.compressError);h.p.onSave();await tick();assert.equal(h.calls.save.length,0);assert.equal(h.p.data.imageReady,true);}));
for(const kind of ['measureFail','exportFail'])test('TC-review-011-05 '+kind+' is observable and retry uses the same selected image',()=>withFixture({[kind]:true},async h=>{
 h.p.onTryCompress();await tick();assert.equal(h.calls.export.length,1);if(kind==='measureFail')assert.equal(h.calls.measure.length,1);assert.equal(h.p.data.actualKB,null);assert.ok(h.p.data.compressError);h.p.onSave();await tick();assert.equal(h.calls.save.length,0);
 h.w.canvasToTempFilePath=x=>{h.calls.export.push(x);h.emit(x,190000);};h.w.getFileInfo=x=>{h.calls.measure.push(x);h.measure(x);};h.p.onTryCompress();await tick();assert.equal(h.p.data.tries,1);assert.equal(h.p.data.ok,true);assert.equal(h.p.data.compressError,'');
}));
test('TC-review-011-06 target edits invalidate old result and invalid targets perform no export',()=>withFixture({ownedFiles:true},async h=>{
 h.p.onTryCompress();await tick();const old=h.p.data.resultPath;h.p.onTargetKB({detail:{value:'100'}});assert.equal(h.p.data.actualKB,null);assert.equal(h.p.data.resultPath,'');assert(h.calls.unlink.includes(old));h.p.onSave();await tick();assert.equal(h.calls.save.length,0);
 assert.deepEqual(h.calls.moves,[['/qa-output-0.jpg',old]]);assert.match(old,/^\/qa-private\/cc-helper-work\//);assert.deepEqual(h.calls.unlink,[old]);assert.deepEqual([...h.files.keys()],['/qa-source.jpg']);
 const before=h.calls.export.length;for(const v of ['', '9','5001','200.5','x']){h.p.onTargetKB({detail:{value:v}});h.p.onTryCompress();assert.ok(h.p.data.targetError);}assert.equal(h.calls.export.length,before);assert.equal(h.w.pending.modals.length,0);
}));
test('TC-review-011-07 late export after target change is discarded and cannot enable save',()=>withFixture({holdExport:true,ownedFiles:true},async h=>{
 h.p.onTryCompress();assert.equal(h.calls.export.length,1);h.p.onTargetKB({detail:{value:'100'}});const late=h.emit(h.calls.export[0],1000);await tick();
 assert.equal(h.p.data.resultPath,'');assert.equal(h.p.data.actualKB,null);assert.equal(h.calls.moves.length,1);
 const [tmp,owned]=h.calls.moves[0];assert.equal(tmp,late);assert.match(owned,/^\/qa-private\/cc-helper-work\//);assert.deepEqual(h.calls.unlink,[owned]);assert.deepEqual([...h.files.keys()],['/qa-source.jpg']);
 h.p.onSave();await tick();assert.equal(h.calls.save.length,0);
}));
test('TC-review-011-08 late measurement cannot replace the later generation',()=>withFixture({holdMeasure:true},async h=>{
 h.p.onTryCompress();await tick();const old=h.calls.measure[0];h.p.onTargetKB({detail:{value:'100'}});h.p.onTryCompress();await tick();assert.equal(h.calls.measure.length,2);const current=h.calls.measure[1];current.success({size:50000});await tick();old.success({size:100});await tick();assert.equal(h.p.data.resultPath,current.filePath);assert.equal(h.p.compressedResult.bytes,50000);assert.equal(h.p.data.tries,1);
}));
test('TC-review-011-09 reselect invalidates old result; late old decoding cannot attach to new selection',()=>withFixture({manualPick:true,holdPick:true,holdDecode:true},async h=>{
 h.files.set('/new.jpg',{bytes:1000,width:640,height:480});h.p.onPick();h.calls.pick[0].success({tempFiles:[{tempFilePath:'/qa-source.jpg'}]});await tick();h.p.onPick();h.calls.pick[1].success({tempFiles:[{tempFilePath:'/new.jpg'}]});await tick();assert.equal(h.calls.decode.length,2);h.calls.decode[1].im.onload();h.calls.decode[0].im.onload();await tick();assert.equal(h.p.img.path,'/new.jpg');assert.equal(h.p.img.img,h.calls.decode[1].im);h.p.onTryCompress();await tick();assert.ok(h.p.data.resultPath);h.p.onPick();assert.equal(h.p.data.resultPath,'');h.p.onSave();assert.equal(h.calls.save.length,0);
}));
test('TC-review-011-10 repeated compress while export is in flight starts one pipeline; next attempt resets count',()=>withFixture({holdExport:true},async h=>{
 h.p.onTryCompress();h.p.onTryCompress();assert.equal(h.calls.export.length,1);h.emit(h.calls.export[0],100000);await tick();assert.equal(h.p.data.tries,1);h.p.onTryCompress();assert.equal(h.p.data.resultPath,'');assert.equal(h.calls.export.length,2);h.emit(h.calls.export[1],90000);await tick();assert.equal(h.p.data.tries,1);
}));
for(const mode of ['missing','changed'])test('TC-review-011-11 '+mode+' output at save preserves source, blocks album, and allows regeneration',()=>withFixture({},async h=>{
 h.p.onTryCompress();await tick();const old=h.p.data.resultPath;if(mode==='missing')h.files.delete(old);else h.files.get(old).bytes+=1;h.p.onSave();await tick();assert.equal(h.calls.save.length,0);assert.equal(h.p.data.resultPath,'');assert.equal(h.p.data.actualKB,null);assert.equal(h.p.data.imageReady,true);assert.ok(h.p.data.compressError);assert.equal(h.p.data.saving,false);h.p.onTryCompress();await tick();h.p.onSave();await tick();assert.equal(h.calls.save.length,1);assert.notEqual(h.calls.save[0],old);
}));
test('TC-review-011-12 unloading during save measurement never invokes album',()=>withFixture({},async h=>{h.p.onTryCompress();await tick();let pending;h.w.getFileInfo=x=>pending=x;h.p.onSave();assert.ok(pending);h.p.onUnload();pending.success({size:184320});await tick();assert.equal(h.calls.save.length,0);assert.equal(h.p.compressedResult,null);}));
for(const error of ['saveImageToPhotosAlbum:fail auth deny','saveImageToPhotosAlbum:fail system error'])test('TC-review-011-13 failure class '+error+' retains the measured result',()=>withFixture({saveFailure:error},async h=>{h.p.onTryCompress();await tick();const old=h.p.data.resultPath;h.p.onSave();await tick();assert.equal(h.calls.save.length,1);assert.equal(h.p.data.resultPath,old);assert.equal(h.calls.export.length,1);assert.equal(h.w.pending.modals.length,error.includes('auth deny')?1:0);assert.equal(h.w.pending.toasts.length,error.includes('auth deny')?0:1);}));
for(const mode of ['resize','watermark'])test('TC-review-011-14 shared '+mode+' path still exports and saves through real kit-img',()=>withFixture({mode},async h=>{if(mode==='watermark')h.p.onWText({detail:{value:'QA'}});h.p.onSave();await tick();assert.equal(h.calls.export.length,1);assert.equal(h.calls.export[0].quality,.92);assert.equal(h.calls.save.length,1);}));

test('CR1 AD007 accepted compression image still decodes after reselect cancel',()=>withFixture({manualPick:true,holdPick:true,holdDecode:true},async h=>{
 h.p.onPick();h.calls.pick[0].success({tempFiles:[{tempFilePath:'/qa-source.jpg'}]});await tick();assert.equal(h.calls.decode.length,1);
 h.p.onPick();h.calls.pick[1].fail({errMsg:'chooseMedia:fail cancel'});await tick();assert.equal(h.p.data.picking,false);
 h.calls.decode[0].im.onload();await tick();assert.equal(h.p.data.imageReady,true);assert.equal(h.p.img.path,'/qa-source.jpg');assert.deepEqual(h.w.pending.toasts,[]);
 h.p.onTryCompress();await tick();h.p.onSave();await tick();assert.equal(h.calls.export.length,1);assert.deepEqual(h.calls.save,[h.p.data.resultPath]);
}));

test('CR1 AD007 compression late first decode cannot revive unloaded page',()=>withFixture({manualPick:true,holdDecode:true},async h=>{
 h.p.onPick();await tick();assert.equal(h.calls.decode.length,1);assert.equal(h.p.data.imageReady,false);h.p.onUnload();h.calls.decode[0].im.onload();await tick();assert.equal(h.p.data.imageReady,false);assert.equal(h.calls.export.length,0);assert.equal(h.calls.save.length,0);
}));
