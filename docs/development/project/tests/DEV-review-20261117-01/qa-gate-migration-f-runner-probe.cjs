'use strict';
const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm');
const root=path.resolve(__dirname,'../../../../..');
const source=fs.readFileSync(path.join(root,'tools/minicheck.js'),'utf8');
const a=source.indexOf('function check(name, fn){'),b=source.indexOf('\nfunction assert(',a);
const code='let failures=[], CHECKS=0; const TIMING=false;\n'+source.slice(a,b)+`
(async function(){
  const seen=[];
  check('sync-pass',()=>seen.push('sync'));
  check('sync-fail',()=>{throw Error('sentinel sync');});
  await check('async-pass',async()=>{await Promise.resolve();seen.push('async');});
  seen.push('after-await');
  await check('async-fail',async()=>{await Promise.resolve();throw Error('sentinel async');});
  await check('async-empty-rejection',()=>Promise.reject(undefined));
  if (CHECKS!==5 || failures.length!==3 || seen.join(',')!=='sync,async,after-await')
    throw Error('runner did not await or distinguish rejection: '+JSON.stringify({CHECKS,failures,seen}));
  console.log(JSON.stringify({checks:CHECKS,expectedFailures:failures.length,order:seen,result:'PASS'}));
})()`;
vm.runInNewContext(code,{console,Promise,Date}).catch(e=>{console.error(e);process.exitCode=1;});
