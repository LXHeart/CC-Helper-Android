'use strict';
const fs=require('fs'),vm=require('vm'),assert=require('node:assert/strict'),crypto=require('crypto'),path=require('path');
const root=process.cwd(),e=__dirname,file='miniprogram/pages/weight/list.wxss';
const before=fs.readFileSync(path.join(e,'mini-fields-gate-before.wxss'),'utf8'),after=fs.readFileSync(file,'utf8');
assert.equal(after,before.replace('min-width:88rpx;','min-width:44px;'),'only intended unit declaration changes');
// Execute the current read-only gate's size-declaration parser, scoped to this selector.
const gate=fs.readFileSync('tools/minicheck.js','utf8'),start=gate.indexOf('  function sizeDecls(body){'),end=gate.indexOf('\n  /**',start);
assert(start>=0&&end>start);const parserSource=gate.slice(start,end);const sizeDecls=vm.runInNewContext('('+parserSource.trim()+')');
const rule=s=>{const m=/\.list-add\{([^}]*)\}/.exec(s);assert(m);return m[1]};
const b=Array.from(sizeDecls(rule(before))),a=Array.from(sizeDecls(rule(after)));
const bad=ds=>ds.filter(d=>d.unit==='rpx'&&d.val*320/750<44);
assert.equal(bad(b).length,1,'original min-width must fail UX-A05 scoped criterion');assert.equal(bad(a).length,0);
const d=Object.fromEntries(a.map(x=>[x.prop,x]));assert.equal(d.width.unit,'px');assert.equal(d.width.val,88);assert.equal(d['min-width'].unit,'px');assert.equal(d['min-width'].val,44);assert.equal(d['min-height'].unit,'px');assert.equal(d['min-height'].val,44);
const template=fs.readFileSync('miniprogram/pages/weight/list.wxml','utf8');assert.match(template,/<button class="list-add" bindtap="onAdd">/);
const app=fs.readFileSync('miniprogram/app.wxss','utf8');assert.match(app,/view, text, button, input, scroll-view, image, canvas \{ box-sizing: border-box; \}/);assert.match(rule(after),/width:88px !important/);assert.match(rule(after),/flex:none/);
const matrix=[320,375,390,430].map(screen=>{const oldMin=88*screen/750;return {screen,oldMin,newMin:44,widthBefore:Math.max(88,oldMin),widthAfter:Math.max(88,44),minHeight:44}});for(const row of matrix){assert.equal(row.widthBefore,row.widthAfter);assert.equal(row.widthAfter,88);assert.equal(row.minHeight,44)}
const result={scope:'author static check for .list-add only, not execution of whole UX gates or native rendering',result:'PASS',source:file,changedDeclarations:1,originalViolations:bad(b),currentViolations:bad(a),parserSha256:crypto.createHash('sha256').update(parserSource).digest('hex'),criteria:{UX_A01:'min-height 44px',UX_A05:'no invalid relative touch-size declarations',UX_A06:'min-height remains44 in four widths'},matrix,templateBinding:'onAdd',visualEquivalence:'fixed important width88px and min-height44px unchanged; redundant min bound <=88 at all four source matrix widths'};
fs.writeFileSync(path.join(e,'mini-fields-gate-selfcheck.json'),JSON.stringify(result,null,2)+'\n');console.log(JSON.stringify(result,null,2));
