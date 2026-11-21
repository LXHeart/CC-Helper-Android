import hashlib,json,pathlib,shutil,subprocess,tempfile,datetime
root=pathlib.Path.cwd(); out=root/'docs/development/project/tests/DEV-review-20261117-01'; results=[]
cases=[
 ('read-error-as-absence','utils/storage-runtime.js','const absent = res && Array.isArray(res.keys) && res.keys.indexOf(key) < 0;','const absent = true;','review-a1-storage.test.js','main fail, prefs=false'),
 ('skip-copy-precondition','utils/storage.js','if (!copied) return res;','if (false) return res;','review-a1-storage.test.js','backupWrite'),
 ('remove-todo-serialization','utils/todo-store.js','const run = writeChain.then(function(){ return Promise.resolve(task()); });','const run = Promise.resolve().then(function(){ return Promise.resolve(task()); });','review-a1-pages.test.js','independent list A/detail B competition'),
 ('reject-without-rollback','utils/storage.js','}, function(){\n      core.setDB(JSON.parse(s));\n      EVER_ADDED = everBefore;\n      FAV_HINT_OFF = favBefore;','}, function(){','review-a1-storage.test.js','Promise reject rolls back'),
 ('remove-category-uniqueness','pages/category/index.js','if (d.categories.some(function(c){ return c.name === name && c.id !== editingId; })){','if (false){','review-a1-pages.test.js','two existing categories renamed'),
 ('reuse-completed-ready','app.js','if (this._reloadPending) return this._reloadPending;','if (this.globalData.ready) return this.globalData.ready;','review-a1-pages.test.js','overview/index error'),
 ('delete-before-snapshot','pages/ledger/detail.js','        storage.commit(function(){','        var prior = core.getDB(); prior.ledgerEntries = prior.ledgerEntries.filter(function(e){ return e.id !== self.entryId; });\n        storage.commit(function(){','review-a1-pages.test.js','ledger confirm/fail')
]
with tempfile.TemporaryDirectory(prefix='qa-a1-sensitivity-') as tmp:
 mini=pathlib.Path(tmp)/'miniprogram'; mini.mkdir()
 for d in ['utils','i18n','pages','tests']: shutil.copytree(root/'miniprogram'/d,mini/d)
 shutil.copy2(root/'miniprogram/app.js',mini/'app.js')
 for ident,file,old,new,suite,pattern in cases:
  target=mini/file; original=target.read_text(); assert original.count(old)==1,(ident,original.count(old))
  target.write_text(original.replace(old,new))
  args=['node','--test','--test-name-pattern='+pattern,str(mini/'tests'/suite)]
  proc=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=20)
  (out/('qa-a1-sensitivity-'+ident+'.log')).write_text('ISOLATED REVERSE MUTATION: '+ident+'\nFILE: '+file+'\nBEFORE: '+old+'\nAFTER: '+new+'\nCOMMAND: '+repr(args)+'\n'+proc.stdout+'\nEXIT_CODE: '+str(proc.returncode)+'\n')
  results.append({'id':ident,'source':file,'suite':suite,'pattern':pattern,'exit':proc.returncode,'detected':proc.returncode!=0,'assertionFailure':"failureType: 'testCodeFailure'" in proc.stdout})
  target.write_text(original)
(out/'qa-a1-sensitivity.json').write_text(json.dumps({'time':datetime.datetime.now().astimezone().isoformat(),'isolation':'temporary copy; production untouched','results':results},ensure_ascii=False,indent=2)+'\n')
print(json.dumps(results,ensure_ascii=False,indent=2))
assert all(x['detected'] and x['assertionFailure'] for x in results)
