import subprocess,json,sys,pathlib,datetime
OUT=pathlib.Path(__file__).resolve().parent
label,tool,*args=sys.argv[1:]
if tool=='automation_evaluate' and args[:1]==['SOURCE']:
 args=['--fn-source',pathlib.Path(args[1]).read_text()]+args[2:]
cmd=['/usr/local/bin/wechatide','-c','Codex',tool,'--project','/Users/LXH/claude/CC Helper/miniprogram']+args
r=subprocess.run(cmd,capture_output=True,text=True)
stamp=datetime.datetime.now().strftime('%H%M%S'); stem=OUT/('mini-b1-'+label+'-run-'+stamp)
pathlib.Path(str(stem)+'.stdout').write_text(r.stdout);pathlib.Path(str(stem)+'.stderr').write_text(r.stderr)
print('log:',stem,'exit:',r.returncode)
print(r.stdout[:7000] if len(r.stdout)<7100 else r.stdout[:1200]+'\n[large result stored]')
if r.stderr: print(r.stderr[:1000])
sys.exit(r.returncode)
