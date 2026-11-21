'use strict';
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),cp=require('node:child_process'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'../../../../..');
const cases=[
 {id:'M003',file:'pages/weight/add.js',before:'if (this.editingId || this.data.editing || this.unitTouched || this.pendingVoice\n        || String(this.valueDraft || "").trim()) return;',after:'if (this.editingId || this.data.editing) return;',test:'review-a3-lifecycle.test.js',pattern:'TC003 voice kg'},
 {id:'M008',file:'pages/overview/index.js',before:'!entries.every(ledgerUtil.isValidSummaryEntry)',after:'false',test:'review-a3-overview.test.js',pattern:'TC008 ledgerEntries amountFen=12345'}
];
for(const c of cases){
 const temp=fs.mkdtempSync(path.join(os.tmpdir(),'qa-a3-'+c.id+'-'));try{
  for(const dir of ['utils','i18n','pages','tests'])fs.cpSync(path.join(root,'miniprogram',dir),path.join(temp,dir),{recursive:true});fs.copyFileSync(path.join(root,'miniprogram/app.js'),path.join(temp,'app.js'));
  const args=['--test','--test-name-pattern='+c.pattern,path.join(temp,'tests',c.test)];
  const base=cp.spawnSync(process.execPath,args,{encoding:'utf8'});fs.writeFileSync(path.join(__dirname,'qa-a3-'+c.id+'-base.log'),base.stdout+base.stderr);assert.equal(base.status,0,'selected base must be green');
  const file=path.join(temp,c.file),src=fs.readFileSync(file,'utf8');assert.equal(src.split(c.before).length,2,'mutation must hit exactly once');fs.writeFileSync(file,src.replace(c.before,c.after));
  const mutant=cp.spawnSync(process.execPath,args,{encoding:'utf8'});fs.writeFileSync(path.join(__dirname,'qa-a3-'+c.id+'-mutant.log'),mutant.stdout+mutant.stderr);assert.equal(mutant.status,1,'target test must catch mutation');assert.match(mutant.stdout,/not ok/);
  console.log(JSON.stringify({id:c.id,target:c.file,baselineExit:base.status,mutantExit:mutant.status,result:'PASS-sensitive'}));
 }finally{fs.rmSync(temp,{recursive:true,force:true});}
}
