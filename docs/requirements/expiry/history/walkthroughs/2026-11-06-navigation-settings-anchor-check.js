/** Engineering-only targeted M68/M69/M125 checks. Uses current selfcheck assertion bodies.
 * All mutations are read overlays in isolated VM; no product/PRD writes and no full guard suite.
 */
'use strict';
const fs=require('fs'),path=require('path'),vm=require('vm'),assert=require('assert/strict'),crypto=require('crypto'),{createRequire}=require('module');
const root=path.resolve(__dirname,'../../../../..'),toolPath=path.join(root,'tools/selfcheck.js'),localRequire=createRequire(toolPath);
const guards=fs.readFileSync(toolPath,'utf8'),mutations=fs.readFileSync(path.join(root,'tools/mutation-check.js'),'utf8');
const prefix=guards.slice(0,guards.indexOf('\ncheck('));assert.ok(prefix.includes('const g = ctx.__APP__'));
function body(title){const start=guards.indexOf('check("'+title);assert.ok(start>=0,title);const end=guards.indexOf('\n});',start);assert.ok(end>start,title);const call=guards.slice(start,end+4);return call.slice(call.indexOf('() => {')+7,-3);}
const countStart=guards.indexOf('  const mEsc = prd.match('),countEnd=guards.indexOf('\n  // ---------- ④',countStart);
const countBody='const prd=fs.readFileSync(path.join(__dirname,"..","docs/requirements/expiry/prd.md"),"utf8");\n'+guards.slice(countStart,countEnd);
const targets=[['M68',body('清空数据：confirm-clear 清空物品但保留默认分类'),/默认分类被误删/],['M69',body('本地数据可恢复性必须如实告知'),/§5.5 规格表.*暂不支持导回/],['M125',countBody,/escapeHTML（26 处调用）.*实测 25 处/]];
let passed=0;
const frozen=['prototype/index.html','prototype/dist/保质期管家-原型.html'];const hashes=Object.fromEntries(frozen.map(f=>[f,crypto.createHash('sha256').update(fs.readFileSync(path.join(root,f))).digest('hex')]));
for(const [id,guard,expected] of targets){
 const block=mutations.match(new RegExp('  \\{\\n    id: "'+id+'",[\\s\\S]*?\\n  \\},'))[0];const mutation=vm.runInNewContext('('+block.slice(0,-1)+')');const target=path.resolve(root,mutation.file),original=fs.readFileSync(target,'utf8');
 assert.equal(original.split(mutation.from).length-1,1,id+' unique anchor');const mutant=original.replace(mutation.from,mutation.to);
 if(mutation.file.endsWith('.html'))new vm.Script([...mutant.matchAll(/<script>([\s\S]*?)<\/script>/g)].at(-1)[1]);
 for(const changed of [false,true]){
  const overlay={...fs,readFileSync(file,options){return path.resolve(String(file))===target?(changed?mutant:original):fs.readFileSync(file,options);}};
  const ctx={require:name=>name==='fs'?overlay:localRequire(name),__dirname:path.dirname(toolPath),console:{log(){},warn(){}},process:{...process,exit(n){throw Error('unexpected exit '+n);}},Buffer};
  vm.createContext(ctx);vm.runInContext(prefix,ctx,{filename:'selfcheck-setup.js'});let error=null;try{vm.runInContext(guard,ctx,{filename:id+'-actual-selfcheck-guard.js'});}catch(e){error=e;}
  if(changed){assert.ok(error,id+' must be caught');assert.match(error.message,expected);console.log(id+' negative CAUGHT: '+error.message);}else{if(error)throw error;console.log(id+' positive PASS');}
 }
 passed++;
}
for(const f of frozen)assert.equal(crypto.createHash('sha256').update(fs.readFileSync(path.join(root,f))).digest('hex'),hashes[f]);
console.log(JSON.stringify({targets:passed,uniqueAnchors:3,positivePass:3,negativeCaught:3,broken:0,productFilesUnchanged:true,frozenSHA256:hashes},null,2));
