from pathlib import Path
import tempfile,shutil,subprocess,json,datetime
root=Path.cwd();out=root/'docs/development/project/tests/DEV-review-20261117-01';results=[]
mutants=[
 ('skip-aiKey-restore','utils/storage.js','if (entry.present) await runtime.writeRaw(key, entry.value);','if (entry.present && entry.slot !== "aiKey") await runtime.writeRaw(key, entry.value);','review-a2-protocol.test.js','original delete failure corrupted'),
 ('skip-journal-verification','utils/storage.js','if (verified.state !== runtime.PRESENT || !runtime.sameRaw(verified.raw, serialized)){','if (false){','review-a2-protocol.test.js','journal prepare verifyMismatch'),
 ('todo-invalidates-all','utils/todo-store.js','runtime.invalidate("todo");','runtime.invalidate("all");','review-a2-pages.test.js','TC006 todo success: real input')]
for name,file,before,after,test,pattern in mutants:
 with tempfile.TemporaryDirectory(prefix='qa-a2-mutant-') as tmp:
  target=Path(tmp)/'miniprogram';target.mkdir()
  for directory in ['utils','tests','pages','i18n']:
   shutil.copytree(root/'miniprogram'/directory,target/directory)
  shutil.copy2(root/'miniprogram/app.js',target/'app.js')
  p=target/file;s=p.read_text();assert s.count(before)==1,(name,s.count(before));p.write_text(s.replace(before,after))
  command=['node','--test','--test-name-pattern='+pattern,str(target/'tests'/test)]
  result=subprocess.run(command,capture_output=True,text=True,timeout=20)
  output=result.stdout+result.stderr;(out/('qa-a2-sensitivity-'+name+'.log')).write_text(output)
  detected=result.returncode!=0 and 'ERR_ASSERTION' in output and '# cancelled 0' in output
  results.append({'name':name,'sourceMutation':file,'before':before,'after':after,'test':test,'pattern':pattern,'exit_code':result.returncode,'assertion_detected':detected})
(out/'qa-a2-sensitivity.json').write_text(json.dumps({'time':datetime.datetime.now().astimezone().isoformat(),'results':results},indent=2));print(json.dumps(results,indent=2));assert all(r['assertion_detected'] for r in results)
