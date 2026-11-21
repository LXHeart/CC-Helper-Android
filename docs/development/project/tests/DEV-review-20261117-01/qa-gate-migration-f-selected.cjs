'use strict';
// Finite evidence runner: execute the original 18 checks from current minicheck.
// Selection occurs only in this in-memory copy, never in the shipped gate.
const fs=require('node:fs'),path=require('node:path'),Module=require('node:module');
const root=path.resolve(__dirname,'../../../../..');
const file=path.join(root,'tools/minicheck.js');
const names=JSON.parse(fs.readFileSync(path.join(__dirname,'qa-gate-migration-f-mapping.json'),'utf8')).map(x=>x.full_check_name);
if(names.length!==18 || new Set(names).size!==18)throw Error('invalid F18 selection');
let source=fs.readFileSync(file,'utf8');
source=source.replace('function check(name, fn){',
  'const f18Names=new Set('+JSON.stringify(names)+'), f18Seen=[], f18Skipped=[];\nfunction check(name, fn){\n'+
  '  if(!f18Names.has(name)){ f18Skipped.push(name); return; }\n  f18Seen.push(name);');
source=source.replace('console.log("\\n" + "=".repeat(46));',
  'assert(f18Seen.length===18 && new Set(f18Seen).size===18 && f18Skipped.length===170,"F18 selection incomplete");\n'+
  'console.log("F18 ONLY: executed="+f18Seen.length+" excluded="+f18Skipped.length+"; not a whole-gate PASS");\n'+
  'console.log("\\n" + "=".repeat(46));');
const mod=new Module(file,module);mod.filename=file;mod.paths=Module._nodeModulePaths(path.dirname(file));
mod._compile(source,file);
