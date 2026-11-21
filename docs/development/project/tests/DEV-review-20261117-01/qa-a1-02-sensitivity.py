import pathlib,subprocess,tempfile,shutil,json,datetime
root=pathlib.Path.cwd();out=root/'docs/development/project/tests/DEV-review-20261117-01'
cases=[
 ('remove-timer-identity','pages/todo/index.js','      if (self.undoState !== st || st.pending) return;','      // reverse mutation: removed timer guard',1,'A102-01|A102-03'),
 ('remove-lifecycle-version','pages/todo/index.js','    this._actionVersion = (this._actionVersion || 0) + 1;','    // reverse mutation: no lifecycle invalidation',2,'A102-04'),
 ('log-private-raw','utils/storage.js','if (!ok) console.warn("storageRemoveFailed", key);','if (!ok) console.warn("storageRemoveFailed", key, wx.getStorageSync(key));',1,'failure emits safe code/key')]
results=[]
with tempfile.TemporaryDirectory(prefix='qa-a1-02-sensitivity-') as tmp:
 m=pathlib.Path(tmp)/'miniprogram';m.mkdir()
 for d in ['utils','i18n','pages','tests']:shutil.copytree(root/'miniprogram'/d,m/d)
 shutil.copy2(root/'miniprogram/app.js',m/'app.js')
 for name,file,old,new,count,pattern in cases:
  p=m/file;s=p.read_text();assert s.count(old)==count,(name,s.count(old));p.write_text(s.replace(old,new))
  cmd=['node','--test','--test-name-pattern='+pattern,str(m/'tests/review-a1-02-retry.test.js')]
  r=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=15)
  (out/('qa-a1-02-sensitivity-'+name+'.log')).write_text('REVERSE MUTATION IN TEMPORARY COPY\nFILE: '+file+'\nBEFORE: '+old+'\nAFTER: '+new+'\nCOMMAND: '+repr(cmd)+'\n'+r.stdout+'\nEXIT_CODE: '+str(r.returncode)+'\n')
  results.append({'mutation':name,'source':file,'pattern':pattern,'exit':r.returncode,'assertionFailure':"failureType: 'testCodeFailure'" in r.stdout,'detected':r.returncode==1});p.write_text(s)
(out/'qa-a1-02-sensitivity.json').write_text(json.dumps({'time':datetime.datetime.now().astimezone().isoformat(),'productionUntouched':True,'results':results},ensure_ascii=False,indent=2)+'\n');print(json.dumps(results,indent=2));assert all(x['detected'] and x['assertionFailure'] for x in results)
