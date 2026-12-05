from pathlib import Path
from urllib.parse import urljoin
from concurrent.futures import ThreadPoolExecutor
import json, subprocess, hashlib

ROOT=Path(__file__).resolve().parent.parent
sources={r['id']:r for r in json.loads((ROOT/'evidence/international-source-manifest.json').read_text())}
selected=[
 ('today-home',1,'today-chat'),('today-home',7,'today-memory-top'),('today-home',8,'today-memory-bottom'),
 ('today-home',20,'today-proactive'),('today-home',23,'today-tasks'),
 ('muse-design',4,'muse-activity'),('muse-design',5,'muse-goals'),('muse-design',6,'muse-approval'),('muse-design',7,'muse-ideas'),
 ('cue-home',146,'cue-group'),('ohai-home',33,'ohai-daily'),('ohai-home',37,'ohai-calendar'),
 ('structured-home',26,'structured-phone'),('structured-home',38,'structured-plan'),
 ('todoist-home',1,'todoist-entry'),('dayone-home',10,'dayone-timeline'),('dayone-home',12,'dayone-calendar')]

def fetch(t):
 key,idx,name=t;r=sources[key];im=r['images'][idx];url=urljoin(r['url'],im['src']);path=ROOT/'assets'/f'international-{name}.image'
 proc=subprocess.run(['curl','-L','--fail','--silent','--show-error','--max-time','40','--retry','1','-A','Mozilla/5.0','-o',str(path),url],capture_output=True,text=True)
 a={'id':name,'source_id':key,'source_url':r['url'],'asset_url':url,'alt':im.get('alt',''),'accessed_at':'2026-12-04 Asia/Shanghai','download_exit_code':proc.returncode}
 if proc.returncode==0:
  a.update(path=str(path.relative_to(ROOT)),bytes=path.stat().st_size,sha256=hashlib.sha256(path.read_bytes()).hexdigest())
 else:a['error']=proc.stderr.strip()
 return a

with ThreadPoolExecutor(max_workers=3) as pool: rows=list(pool.map(fetch,selected))
(ROOT/'evidence/international-image-manifest.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2))
for r in rows:print(r['id'],r['download_exit_code'],r.get('bytes'),r.get('error',''))
