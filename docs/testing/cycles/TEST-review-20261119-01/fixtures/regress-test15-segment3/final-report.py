import json,pathlib,hashlib,datetime,collections,re,os
B=pathlib.Path(__file__).resolve().parent;C=B.parent.parent;R=C/'rounds/regress-test15/results-mini-segment3-20261120.md'
rows=[
('047-E09','FAIL','notify/dnd/continuous各首fail控件回滚、原地一次retry、阈值第二写/cold','三个控件均与raw不一致；retry写回原值未完成意图；数据保全P。expiry005扩展，修复尝试0；visual01三判待判但逻辑FAIL已成立'),
('017-L01','BLOCKED','bad单条首页、预开合法同id详情、统计公开返回错误/raw零写','逻辑P；visual02读取失败文字待判'),
('017-L02','PASS','bad+12345首页/统计/分类分摊/坏目标详情，其他三卡/raw','全部当前成员P；不是过滤坏条后部分汇总'),
('017-L03','BLOCKED','not-a-date未知置底、当前/历史月排除、严格总览、真实编辑空日期禁用/raw','逻辑P；visual02日期未知待判；旧disabled类型方法FAIL已纠正a3'),
('017-L04','PASS','2026-02-30独立未知组/排序、当前历史月排除、编辑入口、raw','当前a3全部P'),
('017-L05','PASS','字符串12345+整数1模块123.46、严格总览/App备份拒绝、类型保留','全部P'),
('017-W01','BLOCKED','latest badG首页/列表/统计/目标详情错误、raw与旁记录','逻辑P；visual02错误文案待判'),
('017-W02','PASS','previous badG首页错误、其他卡独立、raw','全部P'),
('017-W03','PASS','可靠字符串67500+整数65000模块/差值/MA7、严格总览/导出、raw','全部P'),
('009-L01','PASS','原坏源同页修复→main新读246.90；独立IO fail1→同页retry main读','全部P，零业务写'),
('009-W01','BLOCKED','latest/previous各同页main读与130斤/-5斤；IO fail1/retry；cold对照','逻辑P；visual02 latest数值/差值与previous数值/差值四判待判'),
('009-T01','PASS','原错误页修源→真实retry→TODO目标新读/A+B/raw零写','a3有效；旧路由/selector方法尝试保留'),
('012-L01','PASS','合法与bad旁金额两成员：首fail保稿/来源→DND第二写/cold→retry双tap唯一12345分及返程','两链全部P；cold后重建原输入再retry不声称跨cold草稿保持'),
('012-L02','BLOCKED','预开目标+bad旁：受控cancel/fail→DND第二写/cold→独立success仅删目标','受控逻辑P；原生确认缺口继承'),
('043-L01','PASS','not-a-date同id入口/禁存/cancel→今天首fail→DND/cold→retry元字段保留；月分类来源','全部P；历史月/food原pageId/type/drill返回P；原生picker旧整TC缺口保留'),
('043-L02','PASS','2026-02-30同id今天修正、未知清除、原来源/当前历史月重算及旁账顺序','全部P；原生picker旧整TC缺口保留'),
('028-W01','BLOCKED','24条scroll500新增热区≥44、真实tap、135斤受控voice辅助返回、取消同list/scroll、再开空值今日偏好','逻辑P；visual03入口可见待判；旧原生单位/日期子层缺口保留'),
('029-W01','BLOCKED','非空list135斤首fail保稿→sameform hold/disabled/第二tap1→release67500→cold；新id定位a2','逻辑P；新row top96/bottom141/window721；visual03保存中文字待判；旧空rect方法FAIL保留'),
('029-W02','BLOCKED','voice同id编辑cancel/fail→阈值/cold→retry hold双tap1→元字段/旁记录/新日期组/新建无残留','逻辑P；编辑实际kg134=134000g，旧67000预期方法误设已纠正；visual03保存中文字待判'),
('029-W03','PASS','新增实际50字完整/可存、唯一67500保存/cold note exact','全部P'),
('029-W04','PASS','新增实际51字截50、提示出现、控件与form一致、其他字段保留','全部P'),
('029-W05','PASS','新增实际60字截50、提示出现、控件与form一致、其他字段保留','全部P'),
('029-W06','PASS','编辑51及60各截50提示→cancel0写→合法50 fail保稿/retry同id/cold→空0保存元字段旁记录','全部离散成员P'),
('029-W07','PASS','home/空list/stats/overview四来源各67500保存、来源pageId/目标id/返程/旁条','四成员P'),
('026-W01','BLOCKED','kg及jin67500真实保存复用；mixedbad kg→jin→kg历史克/旁条/cold；辅助返回','本地逻辑P；原生单位二次确认未补'),
('031-M01','BLOCKED','ledger修正、todo完成/undo、weight新增/编辑/删除、scanfail阈值、受控全清；0/1/多/历史','14原件独立四卡oracle全部P（history文案a2）；原生全清缺口继承。mainRead额外方法断言经root核定不产生产品FAIL/新B'),
('042-W01','BLOCKED','screen375×812/window721、空disabled真实tap0写、合法填值不滚动rect、actualsave','逻辑P；visual03保存按钮可见待判'),
('048-W01','BLOCKED','预开目标+badG旁：cancel/fail→unit第二写/cold→只删目标；末条真空态/可新建/目标设置','全部受控逻辑P；原生确认缺口继承')]
assert len(rows)==28
counts=dict(collections.Counter(x[1] for x in rows))
records=[]
for l in (B/'execution.jsonl').read_text().splitlines():
 d=json.loads(l)
 if d.get('op')=='result':records.append(d)
corrections=[
 {'id':'R15-017-L03','original':'edit-reachable','authoritative':'R15-017-L03-a3-edit-check.json','status':'PASS','reason':'disabled属性返回string true，旧严格boolean比较方法误设'},
 {'id':'R15-029-W01','original':'save-list-locate','authoritative':'R15-029-W01-locate-a2-check.json','status':'PASS','reason':'wx属性selector空rect不代表越界；a2正常保存#row-id实测完整可见'},
 {'id':'R15-029-W02','original':'same-id-metadata','authoritative':'R15-029-W02-unit-corrected-check.json','status':'PASS','reason':'form kg/input134应134000g，原67000g误预期'},
 {'id':'R15-031-M01','original':'undo-action-source/allclear-action-source','authoritative':'R15-031-M01-oracle-index-a2.json','status':'PASS','reason':'root核源：每次原wx同键新读取对照满足031；额外产品mainRead不属义务'},
 {'id':'R15-031-M01','original':'weight-history/oracle-a1','authoritative':'R15-031-M01-weight-history-oracle-a2.json','status':'PASS','reason':'源文案上次记录；原上次体重误写'}]
visual=[]
for n in ['01','02','03']:
 manifest=json.loads((B/f'visual-manifest-{n}.json').read_text())
 for c in manifest['criteria']:visual.append({'batch':n,'caseId':c['caseId'],'criterion':c['criterion'],'file':c['file'],'sha256':c['imageSha256'],'status':'BLOCKED','reason':'待独立视觉席，不自签图像PASS'})
summary={'cycle':'TEST-review-20261119-01','run':'regress-test15-segment3-20261120','selection':'v1.8','packages':[{ 'id':'R15-'+a,'status':b,'members':c,'limits':d} for a,b,c,d in rows],'counts':counts,'originalSupplementExcluded':'R15-024-T02/failure-visible-supp：logic PASS, visual01待判；不增加28包','executionResults':records,'methodCorrections':corrections,'visual':visual,'oracle':'R15-031-M01-oracle-index-a2.json','finalRestoration':'restoration.json','source':'source-final.json','controller':'controller-release.json','pendingTasks':[]}
(B/'member-index-final.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2))
with R.open('a') as f:
 f.write('\n## 段3收口（待独立视觉判定）\n\n28个参数包：**15 PASS / 12 BLOCKED / 1 FAIL / 0 NOT-RUN / 0 N/A**。这是参数包，不是28TC；所有离散成员见前述即时行和 member-index-final.json。原024-T02取图补件独立列出，不增包。②采信0。\n\n|参数包|当前状态|已执行离散成员|限制与有效证据|\n|---|---|---|---|\n')
 for a,b,c,d in rows:f.write(f'|R15-{a}|{b}|{c}|{d}|\n')
 f.write('\n### 031独立计算与方法核定\n\n14个真实总览原件都按其当时storage新读独立计算。金额先累加整数分；体重按业务date及同日createdAt取最近两条，先减整数克再换算；待办按未完成/今日/逾期；物品按未处理/实际日期/阈值。0/1/多、历史账与历史体重、同日两条/0差值及坏旁记录删后错误状态均有原件。不调用生产聚合函数。ledger修正2时点、todo完成与undo、weight新增/编辑/删除、scan fail后阈值cold、全清各完成点均有四卡对照。\n\n031的undo/allclear原mainRead=false只是额外方法预期：root已核A21/A30读取公开当前状态，测试用原wx同键新读对照满足031，不要求产品每次onShow重读main。009仍单独满足产品真实retry目标键新读。历史体重oracle a1误写“上次体重”，源字段表明确“上次记录”；a2按同一原件修正并核1月1日/今天还没记，原方法FAIL保留。\n')
 f.write('\n### 图像与旧能力边界\n\nvisual-manifest-01为E09三个失败开关及原024-T02失败toast共4图4判；02为L01/L03/W01与009latest/previous数值及差值共5图7判；03为028入口、029W01/W02保存中、042保存按钮共4图4判。每图已实际读图核页面/对象/时点，无工具遮盖；产品自身toast保留。尚未独立判，不把逻辑PASS或截图自检升级为视觉PASS。\n\n官方MCP未暴露，CLI currentPage既有两次超时耗尽未重试；沿官方automator0.13.0/9420控制、CLI刷新及截图。原生确认/日期picker/单位二次确认/焦点/去设置能力缺口继承，受控确认/voice候选不证明真实第三方/麦克风链路。无真实请求、AI、分享、剪贴板、相册写入。未执行工程测试或build/npm；仅②现产物受控refresh并核源码快照。\n')
 f.write('\n### 最终恢复与交接\n\n21:04:54+08 fresh快照K6+extra逐存在位/类型/值exact。原analytics=true恢复保持reportEvent受控、readOnly重读，原库未cold。pending/holds/aiPending/modalPending/outbound均0；hooks空、Date时钟探针不存在；maintenance与_reloadPending=null空闲、overview单栈。所有本次wx引用恢复；控制器断开，IDE20224保留。无测试录音/媒体创建（仅假path与受控回调）；截图是本席保留证据。原262源文件及.git/index哈希exact；未修改源码/正式测试/共享状态。\n\n用户侧待办仅旧原生/真实外部能力验证，具体边界沿公共卡；本段无待提交业务对象、未知写、残留Mock或未决task。E09共享开关失败沿expiry005回传root，未修业务、不自行关缺陷；未新增修复回归次数。最终原件：restoration.json / final-safety.json / final-runtime-precise.json / unhook-proof.json / source-final.json / controller-release.json。私密快照0600保留供核查，公开索引不含原值。\n')
print(counts)
