'use strict';
// Finite evidence runner. Production files are read-only; mutations and check
// selection exist only in this child process. The shipped gate has no selector.
const fs=require('node:fs'),path=require('node:path'),Module=require('node:module');
const root=path.resolve(__dirname,'../../../../..');
const file=path.join(root,'tools/minicheck.js');
const cases=JSON.parse(fs.readFileSync(path.join(__dirname,'qa-gate-migration-sb-cases.json'),'utf8'));
const spec=cases.find(x=>x.id===process.argv[2]);
if(!spec) throw Error('unknown finite case');
// The removed app catch also leaves its production pending.then observer rejected.
// Record it only for that deliberate variant; target check must independently fail.
if(spec.observeUnhandled) process.on('unhandledRejection',function(error){
  console.error('S9B EXPECTED SECONDARY UNHANDLED '+String(error && error.message || error));
});
const selected=JSON.parse(fs.readFileSync(path.join(__dirname,'qa-gate-migration-sb-selection.json'),'utf8'));
const sourceFile=spec.before?path.join(__dirname,'qa-gate-migration-sb-before-minicheck.js'):file;
let source=fs.readFileSync(sourceFile,'utf8');
const names=spec.indices?spec.indices.map(i=>selected[i]):selected;
if(spec.extraPrefixes){
  for(const m of source.matchAll(/^(?:await )?check\(("(?:\\.|[^"\\])*"),/gm)){
    const name=JSON.parse(m[1]);
    if(spec.extraPrefixes.some(p=>name.startsWith(p))&&!names.includes(name)) names.push(name);
  }
}
const patched=new Map();
for(const change of spec.changes||[]){
  const target=path.join(root,change.path);
  let value=patched.has(target)?patched.get(target):fs.readFileSync(target,'utf8');
  if(change.append!==undefined) value+=change.append;
  else{
    const hits=value.split(change.from).length-1;
    if(hits!==1) throw Error('mutation must hit exactly once: '+change.path+' hits='+hits+' '+change.from);
    value=value.replace(change.from,change.to);
  }
  patched.set(target,value);
}
const rawRead=fs.readFileSync;
fs.readFileSync=function(p,options){
  if(typeof p==='string'&&patched.has(path.resolve(p))){
    const value=patched.get(path.resolve(p));
    return options==='utf8'||(options&&options.encoding==='utf8')?value:Buffer.from(value);
  }
  return rawRead.apply(this,arguments);
};
source=source.replace('function check(name, fn){',
  'const s9Names=new Set('+JSON.stringify(names)+'),s9Seen=[],s9Skipped=[];\nfunction check(name, fn){\n'+
  ' if(!s9Names.has(name)){s9Skipped.push(name);return;} s9Seen.push(name);');
source=source.replace('console.log("\\n" + "=".repeat(46));',
  'assert(s9Seen.length==='+names.length+' && new Set(s9Seen).size==='+names.length+' && s9Skipped.length==='+ (188-names.length) +',"S9 selection incomplete");\n'+
  'console.log("S9B FINITE: executed="+s9Seen.length+" excluded="+s9Skipped.length+"; not a whole-gate PASS");\n'+
  'console.log("\\n" + "=".repeat(46));');
console.log('S9B CASE '+spec.id+' expected='+spec.expected+' selected='+names.length+' in-memory patched files='+patched.size);
const loadedMutations = Object.create(null), originalJSLoader = Module._extensions['.js'];
Module._extensions['.js'] = function(mod, filename){
  if(patched.has(filename)){
    loadedMutations[path.relative(root,filename)] = (loadedMutations[path.relative(root,filename)] || 0) + 1;
    return mod._compile(patched.get(filename),filename);
  }
  return originalJSLoader(mod,filename);
};
process.on('exit',function(){console.log('S9B MUTATED MODULE LOADS '+JSON.stringify(loadedMutations));});
const mod=new Module(file,module);mod.filename=file;mod.paths=Module._nodeModulePaths(path.dirname(file));
mod._compile(source,file);
