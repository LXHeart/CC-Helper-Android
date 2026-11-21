import sys,subprocess,pathlib,datetime
base=pathlib.Path(__file__).resolve().parent
args=sys.argv[1:]
if args[0]=='evaluate': args=['automation_evaluate','--fn-source',(base/args[1]).read_text()]
cmd=['/usr/local/bin/wechatide','-c','Codex',args[0],'--project','/Users/LXH/claude/CC Helper/miniprogram']+args[1:]
p=subprocess.run(cmd,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,timeout=45)
with (base/'qa-a3-02-native-continued.log').open('a') as f:f.write('\n'+datetime.datetime.now().astimezone().isoformat()+' '+repr(args)+'\nSTDOUT:\n'+p.stdout+'\nSTDERR:\n'+p.stderr+'\nEXIT_CODE: '+str(p.returncode)+'\n')
print(p.stdout);print(p.stderr,file=sys.stderr);sys.exit(p.returncode)
