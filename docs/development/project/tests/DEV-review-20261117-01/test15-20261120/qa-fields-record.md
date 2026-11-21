# TEST15 账目与体重 QA 记录

cycle-id DEV-review-20261117-01；fix_attempt_id TEST15-FIELDS-FIX-01；QA /root/qa_test15_intake；2026-11-20。七BUG回归，源/③状态只读；正式测试与qa-fields-*独占。D-223 / N2，无再委派。输入源码21项 aggregate eefc0f3c6cc4ee8483203d5ead026f99d6c0d4885dffb328b5b034b033d9d878，已verify PASS；前数据段无影响不重跑。源依据为ledger/weight PRD2026-11-16-4、TEST15 contract v1.0 §2.2/2.3/6；原型2026-11-06-4修订1。

## 执行前固定覆盖（初始状态保留；最终结果见执行结果）

| diff文件族/行为 | BUG/源AC | TC-ID | 方法/观察时点 | 初始结果 |
|---|---|---|---|---|
| utils/ledger + ledger index/stats/detail js/wxml + ledger i18n：坏金额/排序字段错误 | ledger003 / F01-AC09,A29 | TF01/TF02 | Node原量/混合多消费者与正控；原生错误→同页retry→主键新读→输出 | NOT-RUN |
| ledger add/index/stats/detail：坏日期可修与最新对象合并 | ledger002 / F01-AC09异常 | TF03/TF04/TF05 | 两无效日底组/月排除；真行编辑取消/首写fail→无关写→cold；实际选日期重试保存→原详情；队列merge/删除竞态 | NOT-RUN |
| ledger add返回路由 | ledger001 / F02-AC10,A21 | TF06 | 原overview实例/滚动取消零写；真实新增123.45成功当前月；home/history/edit方法影响 | NOT-RUN |
| utils/weight + index/list/stats/detail js/wxml + i18n：坏字段错误 | weight005 / F01-AC14,A29 | TF07/TF08 | bad最新/上一条、多消费者；同页retry主键新读130斤/-5斤；0/1/多/kg/jin/严格摘要导出 | NOT-RUN |
| weight list wxml/wxss + list.js来源定位 | weight002 / F02-AC22 | TF09 | 非空24条scroll500→真实新增135斤→单位取消→受控voice候选真确认/同表单→取消回同列表scroll；重开新表→保存定位；overview保存home | NOT-RUN |
| weight add.js/wxml保存 | weight003 / F02-AC17 | TF10 | 原生输入保存hold→button.disabled属性/第二tap→唯一提交；fail保稿重试；编辑同id | NOT-RUN |
| weight add.js/wxml备注 | weight004 / F02-AC19 | TF11/TF12 | 0/50/51/60真实input值/form/toast/其余字段；编辑取消/50/清空成功；失败后无关写/cold旁条exact | NOT-RUN |

## 组合闭合表（同一计划更新最终结果）

| 分支 | 入口/返回/新读/终态必须齐备 | 执行结果 |
|---|---|---|
| 日期A取消 | 未知行→detail→edit日期空禁存→取消回同detail→主键字节exact | PASS；qa-fields-ledger-edit-unknown.json / checkpoint1脚本detailId断言 |
| 日期A失败 | 实际选合法日→save fail命中1→原edit保稿→设置阈值15→cold→坏源/旁条原值exact | PASS；qa-fields-ledger-date-failed.json、date-failed-boundary.json、date-cold.json；TF04双参数 |
| 日期A成功 | 重入同id编辑实际选日→save→同detail→新读只改date/edited→返回list/history未知仍可达 | PASS；qa-fields-ledger-date-saved-detail.json、history-unknown.json；TF05出队merge/消失 |
| ledger总览取消/保存 | 原overview实例+scroll→取消无写；再新建123.45→ledger当前月→新读唯一12345分 | PASS；qa-fields-ledger-overview-cancel.json、ledger-overview-saved.json；TF06 |
| weight错误恢复 | bad latest与previous→错误；源纠正→同index retry→主键新读130/-5，无写 | PASS；qa-fields-weight-latest-error/previous-error/recovered.json、weight-retry-after-boundary.json；TF07 |
| list辅助取消 | 24条scroll500→list-add→135斤→单位取消→voice真实入口/受控候选/真实确认→同add保手填→cancel原list500→新读24条 | PASS；qa-fields-weight-unit-cancel/voice-review/voice-return/list-cancel-scroll.json；同add5485/list5484、scroll500 |
| list失败/hold成功 | 重开empty/today/jin→135/备注60截50→save fail保稿→hold再save禁用/第二tap无新增→release原list定位新id→新读25条→cold | PASS；qa-fields-weight-list-reopen/save-failed/fail-enabled/saving-control/list-saved/saved-location/saved-cold.json |
| weight编辑 | 同id note60截50取消零写；50成功/清空成功保元字段；首fail→无关写→cold坏旁条exact | PASS；qa-fields-weight-edit-fifty/edit-cleared.json及原生脚本取消断言；TF12失败保全与元字段cold |

## 方法与边界

Node只替身外部wx异步IO，业务/存储队列/页面方法为真实模块；原生使用wechatide0.3.11/Codex与automator0.13.0/9420，SDK3.18.0，先fresh私密键快照0600。原库analytics=true恢复仅受控reportEvent+readOnly reload+新读，合成analytics=false可cold。受控voice仅候选回调，不证明录音或真实AI。视觉另记qa-fields-visual.md，实际读同状态原型/实现。未执行不得标PASS；原始失败日志保留。独立C/S/T及③尚未执行，不修改原open/不通过、Q-TR-001或AD016/017。

## 执行结果

**本次七BUG所需QA验证满足，7 PASS / 0 FAIL / 0 BLOCKED / 0 NOT-RUN（限派发必需范围）。** 正式测试254/254 PASS，无skip/cancel；新增18项包含在254中，不能重复相加。原源码副本5PASS/13FAIL用于验证新测试能捕获原症状，不计本轮失败。两自然检查点合计6组原生业务链PASS；第2检查点首轮一次接口方法无效保留，不算实现失败。独立C/S/T及③尚未执行，QA不关闭③BUG。

日期/执行人：2026-11-20，/root/qa_test15_intake。原生第1段09:13:49–09:15:15 +08；第2段首次09:15:58左右至09:16:26恢复、有效run2见运行日志09:17至09:18:18；最终只读释放核验09:23:02 +08。精确UTC时间见冻结JSONL，脚本日志未附逐行shell时间时不补造。

代码输入/输出：作者mini-fields-code-baseline与QA独立qa-fields-code-baseline均21项，aggregate `eefc0f3c6cc4ee8483203d5ead026f99d6c0d4885dffb328b5b034b033d9d878`。Node v22.22.3，正式新增1文件manifest `qa-fields-test-baseline.json` aggregate `c204c19f210ba5c10a6a5b54f47f56934c77f8d4c7c4e87d40f19190995a5c9f`；8套件+3夹具的实际测试输入11文件manifest `qa-fields-test-input-baseline.json` aggregate `04059d7285dc698691b9213f8b0b9c4bbfd2c485a8513e1d2c09a828743758c6`。测试差异qa-fields-test-diff.patch；预期依据/方法自修qa-fields-migration.md。

实际运行工程 `/Users/LXH/claude/CC Helper/miniprogram`；CLI0.3.11/Codex状态equal/loginExpired=false/cliTokenRequired=false，旧9420授权连接继承；automator0.13.0，最终现场SDK3.18.0/375×721。`qa-fields-status.json`为私密状态原件，`qa-fields-current-page.json`新读overview。合成数据入库后官方refresh、页面行为与manifest联合绑定当前源码，refresh本身不作为业务通过。无后台/HTTP接口新增；模块纯本地，不把模拟器声明为真机。

| BUG / AC / 原溯源TC | QA TC / 实际方法 | 预期与实际 / 原始证据 | 最终结果及边界 |
|---|---|---|---|
| ledger-001 / F02-AC10、A21 / TC002/012 | TF06，原生overview新增/取消 | 真输入123.45选food保存→ledger首页，唯一12345分；取消回原overview5457及原scroll。qa-fields-ledger-overview-{cancel,saved}.json、native-ledger-result.json；home/history/edit来源用正式方法补齐 | PASS；取消为原生navigateBack，成功为真实save |
| ledger-002 / F01-AC09异常 / TC017/043 | TF03/04/05，原生实条修正，异步IO/队列受控 | not-a-date/2026-02-30底部2条，当前1笔123.45、历史1元不混入；edit日期空禁存、cancel同detail零写。首写fail1→阈值15→cold原数组exact→重新实条编辑选日保存同id，保source/rawText/createdAt/邻条顺序。qa-fields-ledger-{unknown,edit-unknown,date-failed,date-cold,date-saved-detail,history-unknown}.json；target-run2 TF03–05 | PASS；两种日期失败链/排队最新元字段/目标消失Node补齐 |
| ledger-003 / F01-AC09、A29 / TC017/009 | TF01/02，多消费者方法+原生错误重试 | 单条/mixed bad及边界无伪0；index/stats/detail均error，健康weight仍工作。numeric string模块兼容/严格总览与export拒绝且源raw不变；真实同page5476 retry主键读1恢复246.90。qa-fields-ledger-amount-{error,retry}.json、ledger-retry-after-boundary.json；TF01/02 | PASS；未伪称全局拒写或自动修原源 |
| weight-005 / F01-AC14、A29 / TC009/017 | TF07/08/12，多消费者方法+原生retry | bad最新/上一条error/card=null，源修后同page retry主键读1得130斤、-5斤；index/list/stats/detail，0/1/多/kg/jin，字符串MA7与严格出口分离；坏旁条编辑fail→无关写→cold exact。qa-fields-weight-{latest-error,previous-error,recovered}.json、weight-retry-after-boundary.json；TF07/08/12 | PASS；源改正只用于新读资格证明，不冒充用户修日期 |
| weight-002 / F02-AC22 / TC028/029 | TF09，真实长列表→单位确认取消→辅助→返回；方法来源影响 | 24条scroll500按钮88×44；135斤单位kg确认cancelModal后仍135斤；真实voice入口、受控候选、真实确认回填→同add保135斤，默认日期/空备注按候选填入；cancel同list5484/500，重新empty/today/jin。成功67500g回同list且新id在viewport；overview真实保存回home。qa-fields-weight-{unit-cancel,voice-review,voice-return,list-cancel-scroll,list-reopen,saved-location,overview-saved}.json | PASS；受控回调不证明系统录音/真实AI |
| weight-003 / F02-AC17 / TC029 | TF10，真实保存hold/控件属性/第二tap | 第一次fail恢复可用且保稿，第二次hold pending1/button.disabled='true'，第二tap held仍1；release新增唯一67500g，coldexact；edit同id成功。qa-fields-weight-{save-failed,fail-enabled,saving-control,list-saved,saved-cold}.json、native-checkpoint2-run2.log | PASS；只替身wx.setStorage边界，不替身页面保存逻辑 |
| weight-004 / F02-AC19 / TC029 | TF11/12，真实input与toast/表单；方法失败交错 | 0/50/51/60→控件与form0/50/50/50，51/60 toast各1、单位/数值/日期不变；编辑60截50取消零写→合法50同id保存→清空同id保存/coldexact；失败→无关写保坏旁条由TF12补。qa-fields-weight-note-{0,50,51,60}.json及各after-boundary、weight-edit-{fifty,cleared}.json | PASS；未扩emoji计数政策 |

正式影响命令（只执行所选8文件，无全工程门禁）：

```sh
node --test miniprogram/tests/ledger.test.js miniprogram/tests/weight.test.js miniprogram/tests/t-ledger-001-pages.test.js miniprogram/tests/t-weight-001-pages.test.js miniprogram/tests/review-a2-pages.test.js miniprogram/tests/review-a3-overview.test.js miniprogram/tests/review-a3-02-intent.test.js miniprogram/tests/review-test15-fields.test.js
```

原始输出qa-fields-impact.tap；254测试=236既有+18新增。原生命令分别node qa-fields-native-checkpoint1.cjs、node qa-fields-native-checkpoint2.cjs（位于本目录）；执行日志checkpoint1.log与checkpoint2-run2.log。修前Node命令/副本路径见qa-fields-before-run.json。QA未改生产源、旧正式断言或tools；未依赖新增包。

## 平台风险回链与未验证范围

| P-ID/风险 | TC与实际覆盖 | 状态/限制 |
|---|---|---|
| WT-P03、expiry OF01/02、A29 | TF04/10/12，真实模拟器异步主写fail/hold，队列屏障、第二动作、合成cold；Node同因参数 | PASS 本次客户端分支；真实配额/永久介质/多设备未验，不关闭平台风险 |
| project P7/R0/HZ/CT/SA/LAY，模块令牌 | TF03/09/10/11，真实tap/input/原生确认取消、9张实现图实际读取，44px新入口/56px保存实测 | PASS 本段状态；详情全页、多屏、读屏、真机系统键盘/焦点未验 |
| WT-P01/02、ledger LP01/02/03及AD016 | TF09受控识别候选，实际voice入口与确认回填，合成key、request/uploadFile禁止，最终边界调用0 | PASS 客户端辅助往返；真实录音/AI/HTTPS/授权未执行，沿原状态 |
| Q-TR-001、S1/OBS及AD016/017 | 本次未改变相关参数/原证据义务 | 原BLOCKED/未关闭状态保持；不以本段通过推导旧缺口解除 |
| 后端/管理端/schema迁移/新依赖 | 本次diff为21个本地模块字段/页面/i18n文件，无此种改动 | N/A，QA按TEST15 contract§1及实际diff评估；不是宣称全项目N/A |

视觉详见qa-fields-visual.md：新状态/入口限定通过；原型布局差异、旧ledger列表负号缺失、缺同态原型的等价基准均明确，未签全页像素还原。源平台文档部分版本描述已陈旧，当前运行版本以release原件为准，不复制旧schema事实。

## 缺陷与失败归属

七项既有BUG均在上述输出基线QA回归PASS，责任mini，审查及③验收仍待主理人分派。ledger002/003、weight005为AD004关联字段扩展，其余来源/UI沿原qa-intake，不据共用文件重计旧CR。fix_attempt_id TEST15-FIELDS-FIX-01；本席观察到实现失败0，不自定新的development/integration有效失败次数；主理人按原轮次账结算。QA run1三项方法问题及原生callMethod问题保留原件，详migration；不把方法无效当修复失败，也不自称审T已通过。

## 完整性、恢复与退出

`qa-fields-final-verification.json`：作者/QA本段源码、QA新增测试/测试输入、前段8源码/6正式测试六份manifest均verify exit0；前段数据源/测试不变，故未重跑其256历史通过数。git cached diff与initial-index.patch字节完全一致；QA不stage/commit/stash/reset。new file测试patch附原字节，diffCheck0。作者最终CSS/source冻结后QA未改其21文件。

原库私密快照qa-fields-private-original.json为当次新取，mode0600，不输出原数据。两检查点及方法失败均finally restore：K6/extra existence/type/value exact=true，受控reportEvent下readOnly reload再逐键新读；原analytics=true不做cold。合成analytics=false的cold单列，不混恢复。最终qa-fields-checkpoint2-restore-boundary.json pending0；qa-fields-release.json现场09:23:02 +08：overview单栈，hook undefined、maintenance null、reloadPending false，SDK3.18.0，控制器finally disconnect/exit0，无未决确认框/在途写/未知副作用。原IDE和9420保留供后续图片段，**GUI/CLI/SDK操作权现释放给root，本席停止执行与写入后结束。**

冻结：checkpoint1-runtime.jsonl为1–42行；checkpoint2-run1-runtime.jsonl保原方法失败段；checkpoint2-runtime.jsonl为最终1–99行（含历史与续段），final qa-fields-runtime.jsonl不再追加。stage恢复各有独立checkpoint副本。qa-fields-evidence-index.json只列产物与SHA256，不列私密原值；status及private-original不纳可分享索引。

下一步：主理人消费本回执与新增测试补丁，再安排mini图片两BUG和独立C/S/T；本次七BUG必需QA没有推迟项。项目最终工程门禁、原旧问题及由用户发起的独立③不在本席签字范围。

