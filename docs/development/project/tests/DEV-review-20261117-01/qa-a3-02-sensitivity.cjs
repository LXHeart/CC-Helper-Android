'use strict';
const fs=require('node:fs'),os=require('node:os'),path=require('node:path'),cp=require('node:child_process'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'../../../../..');
const cases=[
 {id:'M003-unit',file:'pages/weight/add.js',before:'!this.unitTouched && !String(this.valueDraft',after:'!String(this.valueDraft',test:'review-a3-02-intent.test.js',pattern:'explicit kg candidate same'},
 {id:'M003-note',file:'pages/weight/add.js',before:'!this.noteTouched && !String(form.note',after:'!String(form.note',test:'review-a3-02-intent.test.js',pattern:'note cleared survives'},
 {id:'M003-date',file:'pages/weight/add.js',before:'p.date && !this.dateTouched && weight.validateDate(p.date, todayISO()).ok',after:'p.date && !this.dateTouched',test:'review-a3-02-intent.test.js',pattern:'date invalid respects'}
];
for(const c of cases){
 const temp=fs.mkdtempSync(path.join(os.tmpdir(),'qa-a3-02-'+c.id+'-'));try{
  for(const dir of ['utils','i18n','pages','tests'])fs.cpSync(path.join(root,'miniprogram',dir),path.join(temp,dir),{recursive:true});fs.copyFileSync(path.join(root,'miniprogram/app.js'),path.join(temp,'app.js'));
  const args=['--test','--test-name-pattern='+c.pattern,path.join(temp,'tests',c.test)];
  const base=cp.spawnSync(process.execPath,args,{encoding:'utf8'});fs.writeFileSync(path.join(__dirname,'qa-a3-02-'+c.id+'-base.log'),base.stdout+base.stderr);assert.equal(base.status,0,'selected base must be green');
  const file=path.join(temp,c.file),src=fs.readFileSync(file,'utf8');assert.equal(src.split(c.before).length,2,'mutation must hit exactly once');fs.writeFileSync(file,src.replace(c.before,c.after));
  const mutant=cp.spawnSync(process.execPath,args,{encoding:'utf8'});fs.writeFileSync(path.join(__dirname,'qa-a3-02-'+c.id+'-mutant.log'),mutant.stdout+mutant.stderr);assert.equal(mutant.status,1,'target test must catch mutation');assert.match(mutant.stdout,/not ok/);
  console.log(JSON.stringify({id:c.id,target:c.file,baselineExit:base.status,mutantExit:mutant.status,result:'PASS-sensitive'}));
 }finally{fs.rmSync(temp,{recursive:true,force:true});}
}
