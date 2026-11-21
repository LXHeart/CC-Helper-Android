import sys,os,json,subprocess,datetime,pathlib
D=pathlib.Path(__file__).resolve().parent; R=D.parents[4]
label,*arguments=sys.argv[1:];base=D/('qa-gate-migration-n-'+label)
assert not pathlib.Path(str(base)+'.json').exists()
command=['node','--require',str(D/'qa-gate-migration-n-observe.cjs'),'tools/sync_docnums.js',*arguments]
meta={'command':command,'effective_tool_arguments':['node','tools/sync_docnums.js',*arguments],'cwd':str(R),'start':datetime.datetime.now().astimezone().isoformat(),'runner_pid':os.getpid(),'input_baseline':'qa-gate-migration-n-input-baseline.json','observer':'qa-gate-migration-n-observe.cjs'}
env=dict(os.environ,QA_DOCNUMS_RUN=label)
assert not any(env.get(k) for k in ['DOCNUMS_SELFCHECK_COUNT','MINICHECK_ONLY','NODE_OPTIONS'])
with open(str(base)+'.stdout','wb') as out,open(str(base)+'.stderr','wb') as err:
 child=subprocess.Popen(command,cwd=R,env=env,stdout=out,stderr=err);meta['child_pid']=child.pid;pathlib.Path(str(base)+'.running.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2));code=child.wait()
meta.update(end=datetime.datetime.now().astimezone().isoformat(),exit=code)
pathlib.Path(str(base)+'.json').write_text(json.dumps(meta,ensure_ascii=False,indent=2)+'\n');pathlib.Path(str(base)+'.running.json').unlink()
print(json.dumps(meta,ensure_ascii=False));sys.exit(code)
