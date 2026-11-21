from pathlib import Path
import json,hashlib,struct
cycle=Path('docs/testing/cycles/TEST-review-20261119-01').resolve();base=cycle/'fixtures/round-1-e2';shots=cycle/'screenshots/round-1-e2'
rows=[
('017','TC017-e2-recovery-weight-V01-null','TC017-e2-recovery-weight-initial','017/weight-delta-null','weight/F-01-AC-12; F-01体重首页第31/60行变化量要求；root已确认为weight005','体重首页的较上次变化量应为可读数值，不应显示null。','坏weightG与67500g合法记录并存；真实从总览查看体重后，源未修正；TR19-E2-positive-w / TR19-E2-repair-w',True),
('017','TC017-e2-recovery-weight-V02-legal','TC017-e2-recovery-weight-cold-positive-read','017/weight-delta-positive','weight/F-01-AC-12；两个同业务日记录67500g/65000g，显示jin','体重首页较上次变化量显示-5斤。','原坏对象仅weightG修正65000后cold再真实进入体重，作为冷启动合法正控，不代签同页恢复',False),
('021','TC021-e2-success-V01','TC021-e2-success-after','021/mixed-clear-done','expiry/F-05-AC-12/a1','设置页明确显示已清空全部数据的完成说明。','mixed四模块源真实全清，受控confirm成功后设置稳定态；只看完成说明，不证明原生确认或存储',True),
('022','TC022-e2-final-unknown-V01','TC022-e2-final-unknown-first','022/outcome-unknown','expiry/F-07-AC-13/a1与F-07-AC-14/a1','未知结果时明确显示清空结果尚未确认，不显示清空成功。','最终日志删除已落盘但回调fail，复查getStorage及getStorageInfo失败；真实retry之前，maintenance=true/clearDone为空',True)]
images=[];criteria=[]
for tc,stem,state,ident,expect,criterion,framing,mandatory in rows:
 f=shots/(stem+'.png');raw=f.read_bytes();w,h=struct.unpack('>II',raw[16:24]);sf=base/(state+'.json');s=json.loads(sf.read_text());capture=base/(stem+'-capture.json');cap=json.loads(capture.read_text());assert (w,h)==(cap['result']['imageWidth'],cap['result']['imageHeight'])
 images.append({'caseId':tc,'attempt':'E2-20261119-01/'+stem.rsplit('-V',1)[0],'file':str(f),'sha256':hashlib.sha256(raw).hexdigest(),'width':w,'height':h,'actualStateAndTiming':framing,'framingSource':str(sf),'stateTime':s.get('time'),'page':s.get('path'),'captureEvidence':str(capture),'selfCheck':'执行席已通过view_image读取原图；页面/目标/时点与状态原件匹配，无遮住产品目标的无关工具层。未编辑原图，产品内容保留；仅截图自检。'})
 criteria.append({'caseId':ident,'case':tc,'file':str(f),'mandatory':mandatory,'expectedSource':expect,'framingSource':str(sf),'criterion':criterion})
m={'run':'E2-20261119-01','status':'pending independent visual','actualBuild':'原IDE miniprogram；AppID wxf4ae013f03f2847c / SDK3.18.0；198源码，未build','sourceBaseline':str(cycle/'inputs/source-baseline.json'),'batchLimit':8,'totalUniqueImages':4,'totalCriteria':4,'noVerdictByExecutor':True,'nativeSource':'官方wechatide simulator_screenshot；原图未裁剪/改动','excluded':[{'file':str(shots/'TC021-e2-cancel-V01.png'),'reason':'镜头在设置顶部，未覆盖取消状态专属目标，不送作取消确认视觉证据；取消行为由原始存储/边界日志与B有效视觉贡献证明'}],'batches':[{'batch':'E2-V1','images':images,'criteria':criteria}]}
(base/'visual-manifest.json').write_text(json.dumps(m,ensure_ascii=False,indent=2));print('4 images / 4 single visible criteria / no executor verdict')
