import subprocess,json,sys,pathlib,datetime
P=pathlib.Path(__file__).resolve().parent
label,tool,*args=sys.argv[1:]
if tool=='automation_evaluate' and args[:1]==['SOURCE']:
 args=['--fn-source',pathlib.Path(args[1]).read_text()]+args[2:]
cmd=['/usr/local/bin/wechatide','-c','Codex',tool]
if tool!='check_wechatide_status':cmd+=['--project','/Users/LXH/claude/CC Helper/miniprogram']
cmd+=args
start=datetime.datetime.now().astimezone().isoformat();stem=P/('mini-b-02-'+label)
if pathlib.Path(str(stem)+'.run.json').exists():raise RuntimeError('Evidence name already used')
try:
 r=subprocess.run(cmd,capture_output=True,text=True,timeout=55)
except subprocess.TimeoutExpired as e:
 r=subprocess.CompletedProcess(cmd,124,e.stdout.decode() if isinstance(e.stdout,bytes) else (e.stdout or ''),e.stderr.decode() if isinstance(e.stderr,bytes) else (e.stderr or '')+'\nQA outer timeout 55s')
out=r.stdout
if tool=='check_wechatide_status':
 # Identity is not needed for readiness evidence; keep the protocol structure with that value redacted.
 startjson=out.find('{'); obj=json.loads(out[startjson:])
 def redact(x):
  if isinstance(x,dict):return {k:('[redacted identity]' if k in ['loginUser','openid','openId','unionid','unionId','nickName','avatarUrl'] else redact(v)) for k,v in x.items()}
  if isinstance(x,list):return [redact(v) for v in x]
  return x
 out=json.dumps(redact(obj),ensure_ascii=False,indent=2)+'\n'
pathlib.Path(str(stem)+'.stdout').write_text(out);pathlib.Path(str(stem)+'.stderr').write_text(r.stderr)
metadata={'command':cmd,'cwd':str(pathlib.Path.cwd()),'start':start,'end':datetime.datetime.now().astimezone().isoformat(),'exit':r.returncode,'identity_redacted':tool=='check_wechatide_status'}
pathlib.Path(str(stem)+'.run.json').write_text(json.dumps(metadata,ensure_ascii=False,indent=2)+'\n')
print('log:',stem,'exit:',r.returncode);print(out[:6500] if len(out)<6501 else out[:1000]+'\n[full response saved]')
if r.stderr:print(r.stderr[:1000])
sys.exit(r.returncode)
