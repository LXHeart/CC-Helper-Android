from pathlib import Path
import json, hashlib,struct
cycle=Path('docs/testing/cycles/TEST-review-20261119-01').resolve(); base=cycle/'fixtures/round-1-e1'; shots=cycle/'screenshots/round-1-e1'
source=str(cycle/'inputs/design-v1.3/test-cases.md')
# Exact execution frames, each self-inspected through native view_image; not a visual verdict.
batches=[
('E1-V1',[
('025','TC025-e1-todo-null-V01','TC025-e1-todo-null-after-unavailable','todo纯null异常存储；独立导出页无可复制控件',[(False,'025/null-display','todo坏源显示已知todo001；TC025坏源导出a2无payload边界','纯null异常源不应呈现为正常的本机0条待办；仅判断当前可见空态，不推断存在复制或导出成功。')]),
('029','TC029-e1-50-V01','TC029-e1-50-edited','同id编辑60字取消后改为新字50次，实际保存后详情',[(False,'029/note-display','weight/F-02-AC-19/a2，边界保存功能辅助图；计数与同id以持久化原件为准','详情能看到已保存备注和已修改来源；不由截图估算50字或证明截断。')]),
('043','TC043-e1-current-V01','TC043-e1-current-source','语音账A改234.56/当日/交通后返回当前月首页',[(True,'043/edited','ledger/F-02-AC-13/a1','当前月列表目标234.56元账可见已修改标记。')]),
('043','TC043-e1-history-V01','TC043-e1-history-source','从上一月餐饮钻取编辑后移至本月；返回上一月整月为空，钻取区不再显示',[(True,'043/history-empty','ledger/F-02-AC-20/a1','仍为2026年10月，月空态有记一笔出口；不要求截图显示隐藏的分类钻取框。')]),
('044','TC044-e1-input-control-V03','TC044-e1-input-control-failed','标题备注实际控件输入最新值后，受控首写失败仍在编辑页；控件value另有原件',[(True,'044/retained-fields','todo/F-01-AC-20/a1','编辑页可见E1失败后最新标题与E1失败后最新备注。')]),
('044','TC044-e1-vanished-V02','TC044-e1-vanished-after','编辑中授权夹具移除该id，真实点击保存返回缺失详情；无重造对象',[(True,'044/missing','todo/F-01-AC-20/a1','明确提示这条待办已经不在了，并可见回到列表出口。')])]),
('E1-V2',[
('045','TC045-e1-norm-invalid-V01','TC045-e1-norm-invalid-invalid','规范对象日期组全空，真实食品列表进入日期信息不足详情；不是bad污染',[(True,'045/invalid-repair','expiry/F-03-AC-06/a1','明确显示日期无效及编辑修正入口。'),(True,'045/invalid-countdown','expiry/F-03-AC-06/a1','日期信息不足详情使用无效/横杠状态，不呈现虚构倒计时或恢复提醒按钮。')]),
('045','TC045-e1-norm-invalid-V02','TC045-e1-norm-invalid-saved','上述同id真实自绘日历选择2026-11-23，保存后详情；业务日2026-11-20',[(True,'045/repaired-date','expiry/F-03-AC-06/a1','日期信息不足物品修正后详情显示2026-11-23及3天倒计时。')]),
('045','TC045-e1-invalid-calendar-V02','TC045-e1-invalid-calendar-observed','三日期组含bad字符串的持久化污染样本，真实打开direct日历；不是规范invalid主例',[(False,'045/pollution-observation','探索性污染鲁棒性观察；规范AC06合法对象边界之外；expiry002预留未确认','日历应显示可读年月和日期格而非NaN/null；仅判观察现象，不据此判规范AC06失败或新增必需门槛。')]),
('046','TC046-e1-alerts-V01','TC046-e1-alerts-deleted','受控confirm重试删除A成功，实际返回提醒中心，仅药品B保留',[(True,'046/alerts-source','expiry/F-03-AC-05/a1','提醒中心显示药品TR19-E1-046-B、2天及对应操作。')]),
('046','TC046-e1-last-V01','TC046-e1-last-deleted','全库末条删除后返回保留食品筛选的首页；截图为筛选空态，非清除筛选后的空态',[(True,'046/filtered-empty','expiry/F-03-AC-05/a1','当前食品筛选无物品且仍可见底部加号入口；该图不证明入口已点击。')])]),
('E1-V3',[
('047','TC047-e1-all-V01','TC047-e1-all-saved','真实全部停止动作成功后提醒中心；A/B/C共3已停止，invalid/handled不入队列',[(True,'047/stopped','expiry/F-06-AC-06/a1','空态明确无需要提醒物品及3件已停止、可在下方恢复，不称所有物品有效。')]),
('047','TC047-e1-notify-off-V02','TC047-e1-notify-off-alert','真实设置关闭提醒后进入中心；停止记录C仍在下方',[(True,'047/notify-off','expiry/F-06-AC-04/a1','中心空态明确显示已关闭到期提醒。')]),
('048','TC048-e1-home-V01','TC048-e1-home-deleted','删A后实际返回体重首页，B昨天68000g，显示单位jin，目标60000g保留',[(True,'048/home-recompute','weight/F-06-AC-15/a2','首页上次记录136斤、目标120斤、还差16斤与剩余B一致，无伪0体重。')]),
('048','TC048-e1-list-V01','TC048-e1-list-deleted','删今日分组末条A，实际返回列表只余昨天B',[(True,'048/group-last','weight/F-06-AC-15/a2','列表显示昨天136斤（68公斤）剩余记录，已无今天A分组。')]),
('048','TC048-e1-last-V01','TC048-e1-last-deleted','删全库唯一记录A，实际返回记录列表空态；目标保留另由设置原件证明',[(True,'048/empty-outlet','weight/F-06-AC-15/a2','记录页明确还没有记录，同时可见记一笔与回到首页出口。')])])]
manifest={'run':'E1-20261119-01','status':'pending independent visual','sourceBaseline':str(cycle/'inputs/source-baseline.json'),'baselineFiles':198,'actualBuild':'原IDE运行工程；AppID wxf4ae013f03f2847c / SDK3.18.0 / 未build；preflight+final-check同198源码','batchLimit':8,'batches':[],'noVerdictByExecutor':True,'nativeSource':'官方wechatide simulator_screenshot；未裁剪/编辑原图；尺寸由PNG及官方返回交叉核','boundary':'受控wx回调仅证明客户端；本清单不证明原生确认、真实平台授权；无瞬态toast视觉判据。固有截图的圆角屏幕外缘少量IDE背景不遮产品目标。'}
for batch,rows in batches:
 images=[]; criteria=[]
 for tc,stem,state,framing,cs in rows:
  f=shots/(stem+'.png'); raw=f.read_bytes(); w,h=struct.unpack('>II',raw[16:24]); sf=base/(state+'.json')
  if not sf.exists():
   choices=list(base.glob(stem.rsplit('-V',1)[0]+'*.json'))
   raise FileNotFoundError(str(sf)+' candidates '+str([x.name for x in choices]))
  sd=json.loads(sf.read_text()); capture=base/(stem+'-capture.json'); cap=json.loads(capture.read_text())
  assert (w,h)==(cap['result']['imageWidth'],cap['result']['imageHeight'])
  images.append({'caseId':tc,'file':str(f),'sha256':hashlib.sha256(raw).hexdigest(),'width':w,'height':h,'actualStateAndTiming':framing,'framingSource':str(sf),'stateTime':sd.get('time'),'page':sd.get('path'),'captureEvidence':str(capture),'selfCheck':'执行席已用view_image实际读取；目标页面/可见状态匹配，无遮挡产品目标的无关工具层；产品本身内容完整保留。仅截图自检，未作专业视觉判定。'})
  for mandatory,ident,ac,c in cs:
   criteria.append({'caseId':ident,'case':tc,'file':str(f),'mandatory':mandatory,'expectedSource':source+' :: E2E-TC-review-'+tc+' :: '+ac,'framingSource':str(sf),'criterion':c})
 assert len(images)<=8
 manifest['batches'].append({'batch':batch,'images':images,'criteria':criteria})
manifest['totalUniqueImages']=sum(len(b['images']) for b in manifest['batches']);manifest['totalCriteria']=sum(len(b['criteria']) for b in manifest['batches'])
(base/'visual-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2))
print({'images':manifest['totalUniqueImages'],'criteria':manifest['totalCriteria'],'batches':[len(b['images']) for b in manifest['batches']]})
