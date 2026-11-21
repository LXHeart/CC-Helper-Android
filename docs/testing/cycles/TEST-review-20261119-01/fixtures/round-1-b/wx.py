import subprocess,json,sys,pathlib,os,datetime
ROOT=pathlib.Path(__file__).resolve().parent
n,tool,*args=sys.argv[1:]
r=subprocess.run(['/usr/local/bin/wechatide','-c','Codex',tool,'--project','/Users/LXH/claude/CC Helper/miniprogram']+args,capture_output=True,text=True)
for suffix,content in [('stdout',r.stdout),('stderr',r.stderr),('exit',str(r.returncode))]:
 p=ROOT/(n+'.'+suffix);p.write_text(content);p.chmod(0o600)
try:
 o=json.loads(r.stdout); (ROOT/(n+'.json')).write_text(json.dumps(o,ensure_ascii=False,indent=2));(ROOT/(n+'.json')).chmod(0o600)
 if n.startswith('private'): print(n,'saved-private',r.returncode)
 else: print(json.dumps(o,ensure_ascii=False))
except Exception as e: print('PARSE_ERROR',str(e),r.stdout[:2000],r.stderr[:500])
switch=ROOT/'explore-switch-request.json'
if switch.exists() and n.startswith('EXP-B-') and n.endswith('-restore-refresh') and r.returncode==0:
 import signal
 marker={'time':datetime.datetime.now(datetime.timezone.utc).isoformat(),'label':n,'parentPid':os.getppid(),'phase':'original K6 written; official cold refresh completed; parent paused before reconnect'}
 (ROOT/'explore-switch-paused.json').write_text(json.dumps(marker,ensure_ascii=False,indent=2))
 (ROOT/'explore-switch-paused.json').chmod(0o600)
 switch.unlink()
 os.kill(os.getppid(),signal.SIGSTOP)
