from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from html.parser import HTMLParser
from urllib.request import Request, urlopen
from urllib.parse import urljoin
import json, hashlib, datetime

ROOT = Path(__file__).resolve().parent
SOURCES = {
 'today-home': 'https://today.ai/',
 'today-appstore': 'https://apps.apple.com/us/app/today-personal-ai-assistant/id6760608312',
 'today-candidate-appstore': 'https://apps.apple.com/us/app/today-ai-personal-agent/id6767525653',
 'muse-home': 'https://muse.ai/',
 'muse-design': 'https://muse.ai/blog/how-we-designed-muse',
 'muse-spaces': 'https://about.fb.com/news/2026/11/introducing-spaces-customize-muse-app/',
 'cue-home': 'https://cue.im/',
 'ohai-home': 'https://www.ohai.ai/',
 'lindy-home': 'https://www.lindy.ai/',
 'dola-home': 'https://heydola.com/',
 'toki-home': 'https://toki.com/',
 'structured-home': 'https://structured.app/',
 'structured-start': 'https://help.structured.app/en/articles/380546',
 'structured-inbox': 'https://help.structured.app/en/articles/338178',
 'todoist-home': 'https://www.todoist.com/',
 'todoist-quick': 'https://www.todoist.com/help/todoist/features/use-task-quick-add-in-todoist-va4Lhpzz',
 'todoist-dates': 'https://www.todoist.com/help/todoist/features/schedule-a-date-and-time-for-your-todoist-tasks-q7VobO',
 'dayone-home': 'https://dayoneapp.com/',
 'dayone-templates': 'https://dayoneapp.com/guides/tips-and-tutorials/templates/',
}

class Parser(HTMLParser):
 def __init__(self):
  super().__init__(); self.skip = 0; self.text=[]; self.images=[]; self.links=[]; self.title=[]; self.in_title=False
 def handle_starttag(self, tag, attrs):
  a=dict(attrs)
  if tag in ('script','style'): self.skip+=1
  if tag=='title': self.in_title=True
  if tag=='img': self.images.append(a)
  if tag=='a' and a.get('href'): self.links.append(a['href'])
  if tag in ('p','div','h1','h2','h3','li','br','section','article'): self.text.append('\n')
 def handle_endtag(self,tag):
  if tag in ('script','style'): self.skip=max(0,self.skip-1)
  if tag=='title': self.in_title=False
 def handle_data(self,data):
  if self.in_title: self.title.append(data)
  if not self.skip and data.strip(): self.text.append(data.strip()+' ')

def fetch(item):
 name,url=item
 r={'id':name,'url':url,'accessed_at':'2026-12-04 Asia/Shanghai','method':'urllib GET; official public HTML; no login or execution'}
 try:
  req=Request(url,headers={'User-Agent':'Mozilla/5.0'})
  with urlopen(req, timeout=35) as resp:
   raw=resp.read();r.update(status=resp.status,final_url=resp.url,bytes=len(raw))
  markup=raw.decode('utf-8','replace'); p=Parser();p.feed(markup)
  (ROOT/f'international-{name}.html').write_text(markup)
  (ROOT/f'international-{name}.txt').write_text('\n'.join(x.strip() for x in ''.join(p.text).splitlines() if x.strip()))
  r.update(title=''.join(p.title),sha256=hashlib.sha256(raw).hexdigest(),images=p.images,links=p.links)
 except Exception as e:r['error']=repr(e)
 return r

if __name__=='__main__':
 with ThreadPoolExecutor(max_workers=3) as pool: results=list(pool.map(fetch,SOURCES.items()))
 (ROOT/'international-source-manifest.json').write_text(json.dumps(results,ensure_ascii=False,indent=2))
 for r in results: print(r['id'],r.get('status'),r.get('error',''),r.get('title',''),len(r.get('images',[])))
