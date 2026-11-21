from pathlib import Path
import json, hashlib, datetime, collections
B=Path(__file__).resolve().parent
C=B.parent.parent
R=C/'rounds/regress-test15/results-mini-segment2-20261120.md'
S=C/'screenshots/regress-test15/segment2'
now=datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=8))).isoformat()
def save(name,data):
 p=B/name
 assert not p.exists(),name
 p.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n');p.chmod(0o600)
def sha(p):return hashlib.sha256(p.read_bytes()).hexdigest()
# Five-state here remains conservative where a selected package carries an unresolved mandatory boundary.
packs=[
('R15-003-T02','BLOCKED','list-save、empty-save均业务PASS：自动回同列表/今天/没定日期，新id视口rect相交、仅增1、旁项exact','两成员图片独立视觉待判；总览保存todo004旧FAIL不受本包影响'),
('R15-028-T01','BLOCKED','cross-source-cancel：总览取消/列表续稿/原tab滚动取消/总览续稿/零写全PASS；empty-cancel：空列表取消/续稿/零写全PASS','两成员继续草稿可见判据待视觉；焦点仍旧BLOCKED'),
('R15-013-T01','BLOCKED','A拒写及cold、独立可达C拒写及cold、修合法源真实A成功均PASS','A失败后错误态隐藏C，原要求连续A→C仍不可达；拆成员方法待设计核'),
('R15-013-T02','BLOCKED','同页两真实行补证A hold/B排队/A fail/B success/cold/A retry均PASS','双真实页面重叠未建立：第二页loading无B控件；同页不代签双页'),
('R15-014-T01','PASS','a2先确认重复A完成且后继1/pending0，再加null真实有效undo拒写与cold PASS；修源重建undo正控PASS','原attempt后继未落盘而抢读的FAIL保留为方法无效，不是修复回归'),
('R15-014-T02','BLOCKED','A取消完成坏源拒写/cold、独立C拒写/cold、修源仅A恢复PASS','连续A→C错误态不可达；拆成员方法待设计核'),
('R15-014-T03','BLOCKED','重复后继1→undo删除、连续A/B仅撤最新B、已完成checkbox无动作、展开取消、自然超时/cold全PASS','精确4999/5000ms原BLOCKED保留'),
('R15-014-T04','PASS','合法undo首fail1→C第二正常完成→cold保A/后继→重新产生合法undo并成功均PASS','本包局部正证，不代整个014'),
('R15-014-T05','PASS','合法取消完成首fail1→C第二正常完成→cold A未恢复→实际重试仅恢复A及计数均PASS','本包局部正证，不代整个014'),
('R15-015-T01','BLOCKED','坏源拒写/cold；合法fail→编辑C/草稿→cold→retry；独立成功仅清done/cold；old168h近7天0但旧done2被删且保C/新草稿均PASS','真实原生确认和成功清后不可达旧undo旧BLOCKED'),
('R15-018-T01','BLOCKED','cancel/fail/success三个成员raw与旁键、三原表单逐页回栈顶、cold均PASS；success草稿失效；a4列表入口cancel/fail续同草稿均PASS','native确认及a4可见判据待判；旧快捷修源重入overview观察未解，不判丢稿或路由正常'),
('R15-019-T01','BLOCKED','cancel/fail两成员：已形成有效undo→null→清理结果→5秒内真实旧undo拒写/raw/cold exact均PASS','原生确认、成功清后旧合法undo不可达旧BLOCKED'),
('R15-021-E01','BLOCKED','四模块mixed+合成key cancel/success两成员：取消exact及草稿保留，成功K6清除/草稿失效，cold空库无复活均PASS','原生确认旧BLOCKED；取消草稿读取先修同id TODO合法源，随后还原mixed才cold，未用cold续草稿'),
('R15-024-Q01','PASS','legal已准入A完成hold→全清首删fail→release，快照含已完成A/旁项/cold；mixed A准入拒写→清理fail保null/cold，均PASS','受控确认出口；单A已准入依赖独立成立，不以013同页补证代双页'),
('R15-024-Q02','PASS','scan hold→全清fail/success各一次；维护时新增/key入口受阻、无迟到提示、pending0；fail含已准入prefs快照恢复、success cold无复活','原fail others=false为快照时点oracle错误；时间线/journal精确核正后追加PASS，原FAIL不删'),
('R15-025-Q03','PASS','导出main读hold→全清首删fail→release：跨维护无clipboard伪完整产物、raw/cold exact、队列终止','受控导出/确认边界，零真实clipboard外发'),
('R15-024-T01','PASS','mixed真实开启后关闭，提交后唯一toggle、公共字段正确/enabled字符串false/无item_count或内容、实际checked/raw false；第二阈值事件0/cold false','无清理交错原复现正证，与T03失败分列'),
('R15-024-T02','BLOCKED','关闭首fail1时实际checked/raw true/事件0；同页retry hold事件0，release后唯一toggle；第二阈值/cold false，业务逻辑PASS','原截图未拍到目标控件与失败提示，必需提示外观待有效证据；不送错误图，不新增GUI重放'),
('R15-024-T03','FAIL','clear-fail与clear-success两成员hold阶段事件0；关闭主写提交notify之外analytics=false后队列结束，analytics_toggle均0（期望1），普通事件0；cold分支事实保留','原E2E-BUG-expiry-004范围未通过，由root重开；不是新编号；成功全清后的cold默认值不代关闭提交值'),
('R15-024-T04','PASS','reportEvent边界throw：实际控件/raw仍false且渲染完成；下一阈值写/cold false与旁项exact','受控reportEvent，不证明第三方实际投递'),
('R15-047-E01','PASS','普通scan首fail命中1，无假提示→不重扫真实阈值第二写→cold原alerted/ack/handled→重入成功1提示→再次0提示','同因链未seed重置，受控存储故障'),
('R15-047-E02','PASS','终局归档首fail1→不重扫第二阈值写/cold handled空→真实重入归档1提示→再次0','同因链未seed重置'),
('R15-047-E03','PASS','同步throw命中1→第二阈值写/cold不携失败alerted→真实重试成功/无假成功提示','throw独立于异步fail成员'),
('R15-047-E04','PASS','阈值7→15 hold，home scan排队；前序fail后按7重算10天物品、位持久、重入无重复','与成功前序E05独立'),
('R15-047-E05','PASS','同阈值hold前序success，scan按15重算10天物品、位持久、重入无重复','与失败前序E04独立'),
('R15-047-E06','BLOCKED','a2真实home失败准备→bell scan hold→离页释放无迟到toast/错页；重入10正常5停/提交一致；15条scroll800→详情→原page/scroll PASS','返回列表可见判据待视觉；原件R15-047-E06-a2统一映射本包；首raw改源未改内存hold0的方法无效保留'),
('R15-047-E07','BLOCKED','ack/restore/all三动作各fail→阈值第二写/cold原位→真实retry PASS；详情无restore/中心行可恢复；all后3物品保留/总3临期3/badge0','全停状态可见判据待视觉'),
('R15-047-E08','FAIL','notify失败raw保持true，原链阈值15/cold保护、cold后真实关闭记位无提示/重新开启不补旧均PASS；DND内不归档/解除后归档1提示保物品PASS；a2实际switch未回滚FAIL','attribute="false"字符串、property=false布尔、pageData/raw=true；同page6336约294秒稳定仍关闭；root新expiry005；原控件原地即时retry未测，独立视觉待判'),
]
assert len(packs)==28 and len(set(x[0] for x in packs))==28
extras=[('I-024-01','PASS','非demo1+demo1，持久开启后阈值事件item_count:number1及session_id/device_id正确'),('I-024-02','PASS','demo-only与empty两个独立成员item_count:number0及公共字段正确'),('I-024-03','PASS','持久off普通事件0；enable-fail时0；enable-hold及阈值排队期间0，持久enable后才允许普通事件')]
events=[json.loads(x) for x in (B/'execution.jsonl').read_text().splitlines()]
members=[]
for x in events:
 if x['op']=='result' and x['id']!='preflight':
  y=dict(x);y['normalizedPackageId']='R15-047-E06' if x['id']=='R15-047-E06-a2' else x['id'];members.append(y)
save('member-original-index.json',{'schema':1,'time':now,'note':'All original member facts, including invalid-method FAIL and BLOCKED, are retained; use final-summary corrections, not green check counts. attempt1 in historical writer is a fixed label; a2/a3/a4 prefixes identify actual follow-up attempts.','members':members})
summary={'schema':1,'time':now,'scope':'TEST15 segment2 28 parameter packages plus 3 direct impact checks; not whole TC or cycle acceptance','packages':[dict(zip(['id','status','memberFacts','remainingOrBoundary'],x)) for x in packs],'extraChecks':[dict(zip(['id','status','memberFacts'],x)) for x in extras],'packageCounts':dict(collections.Counter(x[1] for x in packs)),'extraCounts':{'PASS':3},'originalMembers':'member-original-index.json','source':'source-preflight.json / compiled-runtime.json / source-final.json','restoration':'restoration.json / unhook-proof.json / final-runtime-precise.json / controller-release.json','guiReleasedAt':'2026-11-20T19:15:33+08:00','newCodeFixes':0}
save('final-summary.json',summary)
remaining=[
 {'id':'E08-immediate-retry','status':'NOT-RUN','facts':'原notify同run fail→阈值15 success→cold exact→cold后的真实关闭→home记位无提示→重开不补旧；不是原控件即时retry。a2是新独立seed，仅回滚+稳定读图，随后恢复，未再做第二写/cold/retry。','next':'root交设计最小影响审核expiry005；不自动扩大本轮'},
 {'id':'native-and-precision','status':'BLOCKED','facts':'原生确认/日期picker/焦点等旧能力预算继承；014精确4999/5000，015/019成功清后旧undo未解；本段不重探'},
 {'id':'013-two-pages','status':'BLOCKED','facts':'第二真实页面loading，双页B不可点击；同页A/B只作补证'},
 {'id':'013T01-014T02-C','status':'BLOCKED','facts':'首A错误态后C隐藏，独立预开C成员有效；连续C方法边界待设计审核'},
 {'id':'018-quick-route','status':'BLOCKED','facts':'a2/a3快捷修源重入仍overview，无草稿控件；不可据此断言丢稿，也不证明快捷路由正常；a4真实列表两成员续稿有效'},
 {'id':'024T02-visual','status':'BLOCKED','facts':'图仅通用设置上部，目标统计开关/失败toast不在画面；保原图，不送判；逻辑actual switch/raw/event另有正证'},
 {'id':'visual-review','status':'BLOCKED','facts':'10张合格取景分2批，独立视觉席未判；执行自检不等于视觉PASS'},
]
save('remaining-boundaries.json',remaining)
# Immutable screenshot manifests: one visible criterion per item; no GUI is accessed here.
selection=str(C/'inputs/regression-test15-20261120/design-v1.7/regression-test15-selection.md')
baseline={'sourceBaseline':str(C/'inputs/regression-test15-20261120/source-baseline.json'),'sourceBaselineSha256':sha(C/'inputs/regression-test15-20261120/source-baseline.json'),'runtime':str(B/'compiled-runtime.json'),'environment':'IDE20224 / official automator0.13.0 / SDK3.18.0 / window375x721; actual TEST15 build; no code fixes'}
defs=[
('003-list-new-visible','R15-003-T02-list-save-a1-V01.png','今天页的没定日期区域显示新建项TR19-R15-list-save。','todo/F-01-AC-01/a1', 'R15-003-T02-list-save-after.json; R15-003-T02-list-save-geometry.json'),
('003-empty-new-visible','R15-003-T02-empty-save-a1-V01.png','今天页的没定日期区域显示新建项TR19-R15-empty-save。','todo/F-01-AC-01/a1','R15-003-T02-empty-save-after.json; R15-003-T02-empty-save-geometry.json'),
('028-cross-draft-visible','R15-028-T01-cross-source-cancel-a1-V01.png','本次列表新建页明确显示正在继续上一笔草稿。','project/F-01-A17/a1; todo/F-01-AC-15/a1','R15-028-T01-cross-source-cancel-list-draft.json'),
('028-empty-draft-visible','R15-028-T01-empty-cancel-a1-V01.png','空列表取消后再进新建页，明确显示正在继续上一笔草稿。','project/F-01-A17/a1; todo/F-01-AC-15/a1','R15-028-T01-empty-cancel-draft.json'),
('018-cancel-draft-visible','R15-018-T01-a4-list-cancel-a4-V01.png','局部清理取消后从列表新增页明确显示正在继续上一笔草稿。','todo/F-07-AC-10/a1; project/F-01-A30/a3','R15-018-T01-a4-list-cancel-draft.json'),
('018-fail-draft-visible','R15-018-T01-a4-list-fail-a4-V01.png','局部清理删除失败后从列表新增页明确显示正在继续上一笔草稿。','todo/F-07-AC-10/a1; project/F-01-A30/a3','R15-018-T01-a4-list-fail-draft.json'),
('047E06-return-list-visible','R15-047-E06-a2-a1-V01.png','详情返回后的提醒中心画面显示原滚动区间对象TR19-R15-scroll-5。','expiry/F-06-AC-05/a1','R15-047-E06-a2-back.json; R15-047-E06-a2-scroll-before.json; R15-047-E06-a2-scroll-check.json'),
('047E07-stopped-count-visible','R15-047-E07-all-a1-V01.png','全部停止提醒成功后，提醒中心明确显示已停止提醒3件。','expiry/F-06-AC-06/a1; expiry/F-06-AC-07/a1','R15-047-E07-all-retry.json'),
('047E08-failed-switch-on','R15-047-E08-notify-a2-attribute-a2-V01.png','首次关闭写入失败后，即将到期提醒开关仍呈开启外观。','expiry/F-06-AC-04/a1; expiry PRD:680 写盘失败界面开关与落盘保持一致','R15-047-E08-notify-a2-attribute-failed.json; R15-047-E08-notify-a2-attribute-control.json'),
('047E08-stable-switch-on','R15-047-E08-notify-a2-stable-a2-V02.png','同页失败后的稳定状态，即将到期提醒开关仍呈开启外观。','expiry/F-06-AC-04/a1; expiry PRD:680 写盘失败界面开关与落盘保持一致','R15-047-E08-notify-a2-stable-state.json; R15-047-E08-notify-a2-stable-control.json'),
]
criteria=[]
for cid,filename,criterion,ac,capture in defs:
 p=S/filename
 for f in capture.split('; '):assert (B/f).exists(),f
 criteria.append({'caseId':cid,'criterion':criterion,'file':str(p),'imageSha256':sha(p),'expectedSource':selection+' | '+ac,'sourceAC':ac,'captureSource':str(R)+' | '+ '; '.join(str(B/f) for f in capture.split('; ')),'baseline':baseline,'references':[],'executorSelfCheck':'目标页/对象/时点已核；原生view_image已读，仅取景自检，非独立视觉判定'})
for n,group in enumerate([criteria[:6],criteria[6:]],1):save(f'visual-manifest-{n:02}.json',{'schema':1,'batchId':f'test15-segment2-{n:02}','baseline':baseline,'reader':'root待派独立视觉席','imageChannel':'functions.view_image native pixels; executor self-check only','criteria':group})
selected={x['file'] for x in criteria}
excluded=[]
for p in sorted(S.glob('*.png')):
 if str(p) not in selected:
  reason='原T02图实际读取后确认：通用设置顶部，统计开关/失败提示不在画面；不能证明对应视觉断言' if '024-T02' in p.name else '原a2/a3方法观察图；对应状态为overview而非草稿页，不用于草稿遗失判断；原件保留'
  excluded.append({'file':str(p),'imageSha256':sha(p),'reason':reason,'sentForJudgment':False})
save('visual-excluded.json',excluded)
audit={'time':now,'method':'read existing script and raw boundary files only; no GUI reconnect','originalNotifyRun':{'failure':'R15-047-E08-notify-failed-boundary.json','secondWrite':'R15-047-E08-notify-cold-pre-cold-boundary.json','secondWriteFacts':'first notify=false threshold7 write failed; next notify=true threshold15 succeeded','cold':'R15-047-E08-notify-cold-check.json','off':'R15-047-E08-notify-off-check.json','on':'R15-047-E08-notify-on-check.json','immediateSameControlRetry':'NOT-RUN'},'a2Run':{'scope':'independent seed; first failure only, then read-only same-page stable inspection; no second-write/cold/retry','control':'R15-047-E08-notify-a2-attribute-control.json','stable':'R15-047-E08-notify-a2-stable-control.json'},'DND':'independent member; controlled getHours23 calibrated and restored; R15-047-E08-dnd-clock-restored.json'}
save('E08-chain-audit.json',audit)
parts=['\n## 段2最终交接（追加，保留全部原始失败）\n',f'完成时间：{now}。28参数包与I024三项均有执行事实。下表是本席保守交接五态；PASS只覆盖所列受控参数边界，不代整TC/AC/周期。视觉未判、原生/精确时间/双页等必需缺口保留。没有业务代码修复，a2/a3/a4均为方法校准或补证，不计修复轮次。',
'\n|参数包|交接五态|离散成员与实际事实|剩余/边界|\n|---|---|---|---|']
for row in packs:parts.append('|'+ '|'.join(x.replace('|','／') for x in row)+'|')
parts+=['\n额外直接影响检查（不增加TC/AC/主断言分母）：\n','|检查|五态|离散成员|\n|---|---|---|']
for row in extras:parts.append('|'+ '|'.join(row)+'|')
parts+=['\n原件索引：../../fixtures/regress-test15-segment2/member-original-index.json（每成员原结果/时间/证据，含原FAIL）；final-summary.json是28+3机器可读表。所有数据/脚本/截图摘要见asset-index.json，所有细节以原记录为准。',
'\n方法更正：014-T01首读早于后继落盘，a2校准后有效；024-Q02原others=false以清理申请前prefs缺失为oracle，已准入scan在快照前成功写prefs，journal/恢复值及顺序严格一致，追加更正不覆盖FAIL；018 a2/a3缺控件发生于overview，不能判丢稿，a4真实列表两成员证实同会话续稿；E06 raw源替换未同步内存的hold0尝试无效，a2真实home失败→bell命中后有效，统一映射R15-047-E06。历史写入器固定attempt1是记录缺陷；文件/member的a2/a3/a4区分实际尝试，未覆盖原件。',
'\n产品失败：024-T03两分支均在关闭成功提交后吞掉唯一analytics_toggle，原expiry004范围未通过；root已重开。047-E08 notify失败时控件attribute="false"(string)/property=false(boolean)，pageData/raw=true；同page6336、约294秒后两次重新查询仍false，V01与V02画面均关闭，root已登记expiry005。a2原件保留，失败依据不是data改oracle。',
'\nE08链边界：原notify同run先fail1，随后真实阈值15成功且notify仍true，cold原文与物品位保全；cold后重新进入设置真实关闭成功、home记位不提示、再开启不补旧。它没有验证失败后原控件原地即时再点。a2独立seed只补回滚控件与稳定读图，随后恢复，未做a2第二写/cold/retry。DND为独立成员。详见E08-chain-audit.json与remaining-boundaries.json，交设计最小影响审核，不补造PASS。',
'\n视觉清单：visual-manifest-01.json共6图（003两成员、028两成员、018 a4两成员）；visual-manifest-02.json共4图（E06返回、E07全停3件、E08失败与稳定开关各一）。每项单一可见判据/源AC/当前取景/hash。执行席已实际读图做自检，等待root派独立视觉席。原T02图未拍到目标/提示，外观断言BLOCKED，和4张018旧方法图一起保留在visual-excluded.json，不送判。',
'\n恢复与资源：2026-11-20 19:15:33+08正式交还GUI/CLI/automator。fresh private-original.json保持0600；K6+extra1逐存在位/类型/值exact恢复；受控reportEvent下readOnly reload，原库analytics=true未cold。pending/holds=0，modalPending=false，全部wx原函数引用相等，hooks=[]，clock探针已恢复，maintenance=null，实际_reloadPending=null且reloadSettled=true（源码空闲值null）。262源文件无漂移、Git index hash不变。官方控制器disconnect，无本席活动脚本，保留原IDE20224/9420。没有本次媒体文件清理；证据截图保留。未决写入、Mock、残留测试对象均无。详见restoration.json、unhook-proof.json、final-runtime-precise.json、source-final.json、controller-release.json、pending.json。',
'\n用户侧/后续：原生确认与日期/焦点等旧能力缺口沿原周期回收计划，不重试或伪签；无新增真实外发请求。剩余本轮事项为root串行视觉、设计最小影响/方法边界审核；本席不改共享state/BUG/coverage，不签全周期。\n']
with R.open('a') as f:f.write('\n'.join(parts))
assets=[]
for p in sorted(list(B.iterdir())+list(S.glob('*.png'))+[R]):
 if p.is_file():assets.append({'file':str(p),'bytes':p.stat().st_size,'sha256':sha(p),'private':p.name=='private-original.json'})
save('asset-index.json',{'schema':1,'time':now,'note':'Evidence hash index; not visual proof; private originals remain local. Self excluded.','files':assets})
print(json.dumps({'packages':len(packs),'counts':summary['packageCounts'],'extra':len(extras),'originalMemberRows':len(members),'visualImages':len(criteria),'excluded':len(excluded),'assets':len(assets)},ensure_ascii=False))
