#!/usr/bin/env python3
"""Read-only evidence/document checks; writes only a verification report under R2."""
import pathlib,json,hashlib,re,subprocess,collections,datetime
R=pathlib.Path(__file__).resolve().parents[1];REPO=R.parents[3]
E=R/'evidence/continuation';errors=[];checks={}
def need(condition,message):
 if not condition:errors.append(message)
def get(p):return json.loads(p.read_text())
C=get(E/'candidates.json');P=get(E/'proposals.json');S=get(E/'cc-state-summary.json')['areas']
ids={c['id'] for c in C};pi={p['id']:p for p in P}
need(len(ids)==len(C)==61,'Candidate IDs must be 61 unique entries')
need(ids=={f'R2-{i:02}' for i in range(1,62)},'Candidate numbering not contiguous')
need(set(pi)==ids and len(P)==61,'Proposal coverage mismatch')
expected={f'{a}#{i}' for a in ['qianji','wooden-letter','habit','ticktick'] for i in range(12)}|{f'{a}-ui#{i}' for a in ['qianji','wooden-letter','habit','ticktick'] for i in range(10)}
sources={s for c in C for s in c['sources']}
need(expected<=sources,'Missing one or more of the 88 app/UI source candidates')
need(sources-expected=={'cc-state:a7-settings'},'Unexpected CC-derived source mapping')
bjs={x for c in C for x in c['oldBj']};sbjs={x['bj'] for a in S for x in a['checks']}
need(bjs==sbjs=={f'BJ-{i:02}' for i in range(1,42)},'BJ-01 to BJ-41 not fully reconciled')
checks['coverage']={'candidates':len(C),'proposals':len(P),'appAndUiSources':len(sources&expected),'ccDerivedSources':len(sources-expected),'priorBjs':len(bjs),'priorBjsReviewed':len(sbjs),'areas':len(S)}
# Each owned proposal section exists exactly once and all eight fields are present.
owned={};fieldNames=['结论','CC 现状','差距','建议','改动范围与工作量','优先级与依赖','验收要点','证据']
for f in (R/'proposals').glob('*.md'):
 text=f.read_text();parts=re.split(r'^### (R2-\d{2})\s',text,flags=re.M)
 for i in range(1,len(parts),2):
  pid=parts[i];body=parts[i+1];need(pid not in owned,'Duplicate proposal section '+pid);owned[pid]=f.stem
  need(all('**'+x+'**' in body for x in fieldNames),'Missing proposal fields '+pid)
  need(pi[pid]['area']==f.stem,'Wrong owner '+pid)
need(set(owned)==ids,'Missing owned proposal sections')
# App sources appear in reports, and UI mappings match the registry.
for app in ['qianji','wooden-letter','habit','ticktick']:
 for suffix,num in [('',12),('-ui',10)]:
  name=app+suffix;txt=(R/'apps'/f'{name}.md').read_text()
  for i in range(num):need(f'| {name}#{i} |' in txt,'Missing source section '+name+'#'+str(i))
# Dependency graph must be acyclic. Recommended items cannot depend on rejected ones or later batches.
visiting=set();seen=set()
def visit(pid):
 need(pid not in visiting,'Dependency cycle at '+pid)
 if pid in visiting or pid in seen:return
 visiting.add(pid)
 for dep in pi[pid]['deps']:
  need(dep in pi,'Unknown dependency '+dep)
  if dep in pi:visit(dep)
 visiting.remove(pid);seen.add(pid)
for p in P:
 visit(p['id'])
 need((p['priority']!='不做')==bool(p['batch']),'Incorrect batch status '+p['id'])
 if p['batch']:
  need(p['verdict'] not in ['与现行决定冲突','已有无需做','证据不足'],'Ineligible recommendation batched '+p['id'])
  for dep in p['deps']:
   need(bool(pi[dep]['batch']) and pi[dep]['batch']<=p['batch'],'Dependency scheduled after dependent '+p['id'])
checks['priorities']=dict(collections.Counter(p['priority'] for p in P));checks['verdicts']=dict(collections.Counter(p['verdict'] for p in P))
checks['dependencies']={'edges':sum(len(p['deps']) for p in P),'cycles':False,'activeRecommendations':sum(bool(p['batch']) for p in P)}
# Roadmap table must preserve per-item status/priority/size/dependencies/batch.
road=(R/'OPTIMIZATION-ROADMAP.md').read_text();sec=road.split('## 三、优化项总表')[1].split('## 四、')[0]
rrows={}
for line in sec.splitlines():
 if re.match(r'\| R2-\d',line):
  cells=[x.strip() for x in line.strip('|').split('|')];rrows[cells[0]]=cells
need(set(rrows)==ids,'Roadmap table coverage mismatch')
for p in P:
 row=rrows.get(p['id'],[])
 if len(row)>=8:
  need(row[3]==p['verdict'] and row[4]==p['priority'] and row[5]==p['size'],'Roadmap decision mismatch '+p['id'])
  need(row[6]==('、'.join(p['deps']) or '无'),'Roadmap dependency mismatch '+p['id'])
  need(row[7]==(str(p['batch']) if p['batch'] else '不排期'),'Roadmap batch mismatch '+p['id'])
# Static providers: complete and distinct per app; all receivers retained in matrix.
matrix=(R/'widgets/matrix.md').read_text();counts={};receivers=[]
for app,expectedN in [('qianji',16),('wooden-letter',11),('habit',6),('ticktick',28)]:
 ws=get(R/'evidence/apk'/app/'widgets.json')['widgets'];counts[app]=len(ws);need(len(ws)==expectedN,'Provider count mismatch '+app)
 for x in ws:
  receivers.append(x['receiver']);need(x['receiver'].split('.')[-1] in matrix,'Provider omitted from matrix '+x['receiver'])
need(len(receivers)==len(set(receivers))==61,'Provider duplicate or missing')
checks['providers']=dict(counts,total=len(receivers))
# Validate every relative Markdown link, including authored evidence indexes ignored by validate.mjs.
mdfiles=[f for f in R.rglob('*.md') if 'tools' not in f.relative_to(R).parts and ('evidence' not in f.relative_to(R).parts or 'device-20261207' in f.parts or f.parent==E)]
linkCount=0;codeRefs=set()
for f in mdfiles:
 text=f.read_text()
 for x in re.findall(r'\]\(([^\s)]+)\)',text):
  if re.match(r'(?:https?:|mailto:|#)',x):continue
  dest=x.split('#')[0];linkCount+=1
  need((f.parent/dest).resolve().exists() or (R/dest).exists(),f'Broken link {f.relative_to(R)}: {x}')
 for path,line in re.findall(r'\b((?:cc_helper_app|docs/android)/[A-Za-z0-9_./-]+):(\d+)',text):
  key=(path,int(line));codeRefs.add(key);fp=REPO/path
  need(fp.is_file(),f'Invalid source reference {path}:{line}')
  if fp.is_file():need(int(line)<=len(fp.read_text(errors='replace').splitlines()),f'Line out of range {path}:{line}')
checks['references']={'relativeLinksChecked':linkCount,'uniquePathLineReferencesChecked':len(codeRefs),'markdownFilesChecked':len(mdfiles)}
# Device artifact identities and no accidental account text in new evidence.
dev=R/'evidence/device-20261207';images=sorted(dev.glob('*.png'))
need(len(images)==14,'Expected 14 phone captures')
for image in images:
 jp=image.with_suffix('.json');need(jp.exists(),'Missing structure '+image.name)
 if not jp.exists():continue
 txt=jp.read_text();expectedPkg='org.isoron.uhabits' if image.name.startswith('habit-') else 'cn.ticktick.task' if image.name.startswith('tick-') else 'com.One.WoodenLetter' if image.name.startswith('wood-') else 'com.mutangtech.qianji'
 need(expectedPkg in txt,'Wrong app evidence '+jp.name)
 need(not re.search(r'\d{3}\*{4}\d{4}',txt),'Account identifier in '+jp.name)
checks['device']={'pngCount':len(images),'matchingStructureFiles':sum(x.with_suffix('.json').exists() for x in images),'packageIdentityChecked':True,'accountRedactionRecorded':(dev/'redaction.json').exists(),'lastObservedForeground':'com.miui.home','verificationScope':'read-only navigation; no business mutation or background-state equivalence claim'}
# Protect the pre-existing worktree content, regardless of whether it was committed.
before=get(E/'protected-before.json')['files'];changed=[];missing=[]
for path,digest in before.items():
 p=REPO/path
 if not p.is_file():missing.append(path)
 elif hashlib.sha256(p.read_bytes()).hexdigest()!=digest:changed.append(path)
need(not changed and not missing,'Protected contents changed or missing')
checks['protectedFiles']={'count':len(before),'unchanged':len(before)-len(changed)-len(missing),'changed':changed,'missing':missing}
# Reviews are actual reviewer artifacts, not generated PASS stubs.
reviews={}
for name in ['review-apps.json','review-proposals.json','review-ui.json']:
 p=E/name
 if p.exists():
  d=get(p);reviews[name]={'status':d.get('status',d.get('verdict')),'openIssues':d.get('openIssues',[])}
  need(reviews[name]['status'] in ['PASS','通过'],'Review not closed: '+name)
 else:reviews[name]={'status':'MISSING'};need(False,'Missing review '+name)
checks['reviews']=reviews
report={'checkedDate':'2026-12-07','status':'IN_PROGRESS','scope':'Research documents and protected file content only; not product testing','checks':checks,'errors':errors}
# Make the self-link resolvable before running the original validator.
(E/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
cmd=['node',str(R/'tools/validate.mjs'),str(R),'--repo',str(REPO),'--round1',str(R.parent/'app-benchmark-2026-12-07'),'--areas',','.join(a['id'] for a in S)]
x=subprocess.run(cmd,capture_output=True,text=True)
try:d=json.loads(x.stdout)
except json.JSONDecodeError:d={'ok':False,'errors':[x.stderr or x.stdout]}
(E/'structure-validation.json').write_text(json.dumps(d,ensure_ascii=False,indent=2)+'\n')
need(x.returncode==0 and d.get('ok'), 'Original structure validator failed: '+'; '.join(d.get('errors',[])))
report['checks']['structure']={'exit':x.returncode,'errors':d.get('errorCount',len(d.get('errors',[]))),'warnings':d.get('warningCount'),'details':'structure-validation.json'}
report['status']='PASS' if not errors else 'REVISE';report['errors']=errors
(E/'verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({'status':report['status'],'checks':checks,'errors':errors},ensure_ascii=False,indent=2))
raise SystemExit(0 if not errors else 1)
