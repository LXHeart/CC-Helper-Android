"""Small serial evidence runner for AD020; command arguments are passed verbatim."""
from pathlib import Path
import subprocess,sys,datetime,hashlib,json,os
E=Path(__file__).resolve().parent
name=sys.argv[1];cwd=Path(sys.argv[2]);command=sys.argv[3:]
log=E/('qa-telemetry-'+name+'.tap');meta=E/('qa-telemetry-'+name+'.json')
assert not log.exists() and not meta.exists()
track=cwd/'miniprogram/utils/track.js'
record=dict(name=name,cwd=str(cwd),command=command,started_at=datetime.datetime.now().astimezone().isoformat(),track_sha256=hashlib.sha256(track.read_bytes()).hexdigest())
with log.open('wb') as f:
 p=subprocess.Popen(command,cwd=cwd,stdout=f,stderr=subprocess.STDOUT)
 record['pid']=p.pid;meta.write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n');code=p.wait()
record.update(ended_at=datetime.datetime.now().astimezone().isoformat(),exit_code=code,process_reaped=True,log=log.name,log_sha256=hashlib.sha256(log.read_bytes()).hexdigest())
meta.write_text(json.dumps(record,ensure_ascii=False,indent=2)+'\n');print(json.dumps(record,ensure_ascii=False))
sys.exit(code)
