import datetime, json, pathlib, subprocess, sys

folder=pathlib.Path(__file__).resolve().parent
project=pathlib.Path.cwd()/"miniprogram"
base=["/usr/local/bin/wechatide","-c","Codex"]
action=sys.argv[1]
site="function(){const pages=getCurrentPages();return {routes:pages.map(p=>p.route),loadError:!!pages[0].data.loadError,sdk:wx.getAppBaseInfo().SDKVersion,probe:!!getApp().__qaCr1Move,busy:pages.some(p=>p.data.exporting||p.data.compressing||p.data.saving)};}"
if action=="status":
    args=["check_wechatide_status","--skill-version","0.3.11"]
else:
    sources={"scene":site,"start":(folder/"cr1-qa-intake-move.js").read_text(),
             "result":"function(){const s=getApp().__qaCr1Move;return s?{done:s.done,tmp:s.tmp,target:s.target,steps:s.steps}:null;}",
             "release":"function(){const a=getApp(),s=a.__qaCr1Move;if(!s||!s.done)throw Error('experiment still active');const r={last:s.steps[s.steps.length-1].step,done:s.done};delete a.__qaCr1Move;return r;}"}
    args=["automation_evaluate","--project",str(project),"--fn-source",sources[action]]
started=datetime.datetime.now().astimezone().isoformat()
result=subprocess.run(base+args,capture_output=True,text=True,timeout=28)
response=json.loads(result.stdout)
if action=="status": response.get("result",{}).pop("loginUser",None)
entry={"step":action,"start":started,"end":datetime.datetime.now().astimezone().isoformat(),
       "command":base+args,"exit":result.returncode,"response":response,"stderr":result.stderr}
with (folder/"cr1-qa-intake-ide.jsonl").open("a") as stream: print(json.dumps(entry,ensure_ascii=False),file=stream)
print(json.dumps(response,ensure_ascii=False))
assert result.returncode==0 and response.get("ok") and response["result"].get("success") is not False
