"""Isolated negative controls: execute the selected real minicheck checks unchanged.
Only dispatch filtering is inserted in the temporary copy; skipped checks are NOT PASS.
Each source defect must parse and fail its intended assertion, against a green baseline.
"""
from pathlib import Path
import json,hashlib,subprocess,tempfile,os,datetime,difflib
E=Path(__file__).resolve().parent; ROOT=Path.cwd()
TMP=Path(tempfile.mkdtemp(prefix='test15-gates-repair-controls-'))
manifest=json.loads((E/'qa-gates-repair-step2-baseline.json').read_text())
for f in manifest['files']:
 p=TMP/f['path'];p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes((ROOT/f['path']).read_bytes())
selectors=['L1 单测**至少覆盖八组','i18n 键完整性（**按作用域**','提醒扫描入口 `scanAll()`','埋点的**「使用数据」','首页 `home_view` **只在','提醒中心空态**按原因','「先别提醒」是物品级','到期终局提示：','埋点口径剔除示例数据','修改阈值后：','r29 · 小程序端 home_view']
mini=TMP/'tools/minicheck.js'; original=mini.read_text()
needle='function check(name, fn){\n  CHECKS++;'
assert original.count(needle)==1
mini.write_text(original.replace(needle,needle+'\n  if (!JSON.parse(process.env.QA_CHECK_SELECT).some(x => name.startsWith(x))) return;'))
records=[]
def now():return datetime.datetime.now().astimezone().isoformat()
def run(cid,select,expected='',file=None,old=None,new=None):
 before=None;parse=None;patch=None
 if file:
  target=TMP/file;before=target.read_text();assert before.count(old)==1,(cid,before.count(old),old)
  after=before.replace(old,new);target.write_text(after)
  patch='qa-gates-repair-five-target-'+cid+'.patch'
  (E/patch).write_text(''.join(difflib.unified_diff(before.splitlines(True),after.splitlines(True),fromfile=file,tofile=file)))
  if file.endswith('.js'):
   parsed=subprocess.run(['node','--check',str(target)],capture_output=True,text=True)
   parse=parsed.returncode
   assert parse==0,(cid,parsed.stderr)
 log=E/('qa-gates-repair-five-target-'+cid+'.log');assert not log.exists()
 env={k:v for k,v in os.environ.items() if not k.startswith('MUTATION_') and not k.startswith('MINICHECK_')}
 env['QA_CHECK_SELECT']=json.dumps([selectors[i] for i in select],ensure_ascii=False)
 start=now()
 with log.open('w') as out: p=subprocess.run(['node','tools/minicheck.js'],cwd=TMP,env=env,stdout=out,stderr=subprocess.STDOUT)
 text=log.read_text();failures=[x for x in text.splitlines() if x.startswith('  ✗ ')]
 passes=[x for x in text.splitlines() if x.startswith('  ✓ ')]
 ok=(p.returncode==0 and len(passes)==len(select)) if not expected else (p.returncode==1 and bool(failures) and expected in text)
 record=dict(id=cid,selected=[selectors[i] for i in select],expected_failure=expected,status='PASS' if ok else 'FAIL',exit_code=p.returncode,started_at=start,ended_at=now(),parse_exit=parse,failures=failures,pass_count=len(passes),log=log.name,log_sha256=hashlib.sha256(log.read_bytes()).hexdigest(),patch=patch,source_file=file,source_after_sha256=hashlib.sha256((TMP/file).read_bytes()).hexdigest() if file else None,process_reaped=True)
 records.append(record)
 if file:target.write_text(before)
 (E/'qa-gates-repair-five-target-results.json').write_text(json.dumps(dict(temp_directory=str(TMP),method='temporary check dispatch selection; selected check bodies/production APIs unchanged except explicit defect',baseline=manifest['aggregate_sha256'],records=records),ensure_ascii=False,indent=2)+'\n')
 print(cid,record['status'],failures,flush=True)
 assert ok,cid
run('green',list(range(11)))
expected={'M191':([2],'非 Promise'),'M209':([3],'带了 `item_count`'),'M212':([4],'加载态'),'M263':([8],'`item_count` 应剔除示例件'),'M280':([4,9],'没有渲染出列表')}
for m in json.loads((E/'qa-gates-repair-five-export.json').read_text())['mutations']:
 select,message=expected[m['id']]
 run(m['id'],select,message,m['file'],m['from'],m['to'])
