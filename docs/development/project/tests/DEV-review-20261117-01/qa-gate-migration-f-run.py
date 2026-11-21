import sys,subprocess,pathlib,datetime,json,hashlib,os
P=pathlib.Path(__file__).resolve().parent;root=P.parents[4]
label,*args=sys.argv[1:];stem=P/('qa-gate-migration-f-'+label)
if pathlib.Path(str(stem)+'.json').exists():raise RuntimeError('Evidence label exists')
meta={'command':args,'cwd':str(root),'start':datetime.datetime.now().astimezone().isoformat(),'node':subprocess.check_output(['node','--version'],text=True).strip(),'npm':subprocess.check_output(['npm','--version'],text=True).strip(),'runner_pid':os.getpid(),'source_baseline':'mini-ux-source-baseline.json','minicheck_sha256':hashlib.sha256((root/'tools/minicheck.js').read_bytes()).hexdigest()}
with open(str(stem)+'.stdout','wb') as out,open(str(stem)+'.stderr','wb') as err:
 child=subprocess.Popen(args,cwd=root,stdout=out,stderr=err);meta['child_pid']=child.pid;pathlib.Path(str(stem)+'.running.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2));code=child.wait()
meta.update(end=datetime.datetime.now().astimezone().isoformat(),exit=code)
pathlib.Path(str(stem)+'.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n');pathlib.Path(str(stem)+'.running.json').unlink();print(json.dumps(meta,ensure_ascii=False));sys.exit(code)
