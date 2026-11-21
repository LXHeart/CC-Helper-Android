import sys,subprocess,pathlib,datetime
base=pathlib.Path(__file__).resolve().parent
args=sys.argv[1:]
if args[0]=='evaluate': args=['automation_evaluate','--fn-source',(base/args[1]).read_text()]
cmd=['/usr/local/bin/wechatide','-c','Codex',args[0],'--project','/Users/LXH/claude/CC Helper/miniprogram']+args[1:]
p=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=40)
with (base/'qa-a1-02-native.log').open('a') as f:f.write('\n'+datetime.datetime.now().astimezone().isoformat()+' '+repr(args)+'\n'+p.stdout+'\nEXIT_CODE: '+str(p.returncode)+'\n')
print(p.stdout);sys.exit(p.returncode)
