'use strict';
// TEST15-IMAGES-FIX-01: F03-AC04/B7 and IF08/AD009. Canvas-command tests complement
// (do not replace) native JPEG/PNG visual and byte evidence in qa-images-*.
const test=require('node:test'),assert=require('node:assert/strict'),H=require('./_page-helpers.js');
function probe(){const calls=[];const ctx={measureText(){return {width:120};}};for(const op of ['save','restore','translate','rotate','fillText','strokeText'])ctx[op]=(...args)=>calls.push({op,args});return {ctx,calls};}
test('TI04 tile draws multiple30degree staggered rows; switching tr restores one mark and settings',()=>{
 const prior=global.wx;global.wx=H.makeWxStub();try{
 const p=H.loadPage('pages/kit/img.js');p.onLoad({mode:'watermark'});p.onWText({detail:{value:'TR19'}});p.onPos({currentTarget:{dataset:{v:'tile'}}});const x=probe();p.drawWatermark(x.ctx,800,600);
 const marks=x.calls.filter(x=>x.op==='fillText');assert.ok(marks.length>9,'tile must actually draw multiple marks, not merely be in the menu');assert.ok(p.data.positions.includes('tile'));const rotations=x.calls.filter(x=>x.op==='rotate');assert.equal(rotations.length,1);assert.ok(Math.abs(Math.abs(rotations[0].args[0])*180/Math.PI-30)<1e-7);
 const rows=new Map();for(const mark of marks){assert.equal(mark.args[0],'TR19');const y=mark.args[2];if(!rows.has(y))rows.set(y,[]);rows.get(y).push(mark.args[1]);}assert.ok(rows.size>=3);
 const starts=[...rows.values()];assert.notEqual(starts[0][0],starts[1][0],'adjacent rows must not align');assert.equal(starts[0][0],starts[2][0],'alternating offset repeats');const pitch=starts[0][1]-starts[0][0];assert.ok(Math.abs(Math.abs(starts[1][0]-starts[0][0])-pitch/2)<1e-7);
 assert.equal(x.ctx.globalAlpha,.35);assert.equal(x.calls.filter(x=>x.op==='save').length,x.calls.filter(x=>x.op==='restore').length);
 p.onPos({currentTarget:{dataset:{v:'tr'}}});const single=probe();p.drawWatermark(single.ctx,800,600);assert.equal(single.calls.filter(x=>x.op==='fillText').length,1);assert.equal(single.calls.filter(x=>x.op==='rotate').length,0);assert.equal(p.data.wtext,'TR19');assert.equal(p.data.opacity,35);assert.equal(p.data.size,5);
 }finally{global.wx=prior;}
});
test('TI02 cold-style cleanup deletes new and legacy owned names but retains active and foreign files',async()=>{
 const prior=global.wx;delete require.cache[require.resolve('../utils/work-files.js')];const work=require('../utils/work-files.js'),dir='/qa-test15-images/cc-helper-work';
 const legacy=dir+'/work-1700000000000-1-abc.png',grid=dir+'/work-1700000000001-2-abc-grid-9.png',sixteen=dir+'/work-1700000000002-3-abc-grid-16.png';
 const foreign=[dir+'/family.png',dir+'/work-1700000000000-1-abc-grid-17.png',dir+'/work-1700000000000-1-abc-grid-0.png',dir+'/work-1700000000000-1-abc-grid-1.txt'];const files=new Set([legacy,grid,sixteen,...foreign]),removed=[];
 global.wx={env:{USER_DATA_PATH:'/qa-test15-images'},getFileSystemManager:()=>({accessSync(){},mkdirSync(){},readdir(o){o.success({files:[...files].map(p=>p.slice(dir.length+1))});},unlink(o){removed.push(o.filePath);files.delete(o.filePath);o.success({});}})};
 try{const active=work.reserve('png',1);files.add(active);work.cleanPreviousRun();assert.deepEqual(new Set(removed),new Set([legacy,grid,sixteen]));assert.deepEqual(new Set(files),new Set([...foreign,active]));await work.release(active);assert.deepEqual(new Set(files),new Set(foreign));const n=removed.length;await work.release(active);assert.equal(removed.length,n,'release is idempotent');}finally{global.wx=prior;delete require.cache[require.resolve('../utils/work-files.js')];}
});
test('TI02 grid numbering does not alter ordinary shared output names or permit out-of-range suffix',async()=>{
 const prior=global.wx;delete require.cache[require.resolve('../utils/work-files.js')];const work=require('../utils/work-files.js'),paths=[];global.wx={env:{USER_DATA_PATH:'/qa-test15-images'},getFileSystemManager:()=>({accessSync(){},unlink(o){o.success({});}})};
 try{for(const n of [undefined,0,17,'1',1.5]){const p=work.reserve('jpg',n);paths.push(p);assert.doesNotMatch(p,/-grid-/);}for(const n of [1,9,16]){const p=work.reserve('png',n);paths.push(p);assert.ok(p.endsWith('-grid-'+n+'.png'));}assert.equal(new Set(paths).size,8);for(const p of paths)await work.release(p);}finally{global.wx=prior;delete require.cache[require.resolve('../utils/work-files.js')];}
});
