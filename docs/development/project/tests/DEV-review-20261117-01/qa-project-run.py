import sys,subprocess,pathlib,datetime,json,hashlib,os
P=pathlib.Path(__file__).resolve().parent;root=P.parents[4]
label,*args=sys.argv[1:];stem=P/('qa-project-'+label)
if pathlib.Path(str(stem)+'.json').exists():raise RuntimeError('Evidence label exists')
metadata={'command':args,'cwd':str(root),'start':datetime.datetime.now().astimezone().isoformat(),'node_version':subprocess.check_output(['node','--version'],text=True).strip(),'npm_version':subprocess.check_output(['npm','--version'],text=True).strip(),'source_baseline':'mini-b-02-source-baseline.json','input_baseline':'qa-project-input-baseline.json','input_baseline_sha256':hashlib.sha256((P/'qa-project-input-baseline.json').read_bytes()).hexdigest(),'runner_pid':os.getpid()}
pathlib.Path(str(stem)+'.running.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2))
with open(str(stem)+'.stdout','wb') as out,open(str(stem)+'.stderr','wb') as err:
 child=subprocess.Popen(args,cwd=root,stdout=out,stderr=err);metadata['child_pid']=child.pid;pathlib.Path(str(stem)+'.running.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2));code=child.wait()
metadata.update(end=datetime.datetime.now().astimezone().isoformat(),exit=code)
pathlib.Path(str(stem)+'.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2)+'\n');pathlib.Path(str(stem)+'.running.json').unlink()
print(json.dumps(metadata,ensure_ascii=False));sys.exit(code)
