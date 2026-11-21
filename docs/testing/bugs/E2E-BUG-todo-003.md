# E2E-BUG-todo-003：正常待办写入和清除已完成会静默删除旁存坏记录

分类：产品实现；状态：ready-for-regression。②BUG映射/状态：DEV-review-20261117-01/TEST15原ID，②已闭环；整链closed：否。
发现：TEST-review-20261119-01 / round-1-E1 / TC044-e1-mixed；执行席/root/round1_e1_mini，2026-11-20 Asia/Shanghai。关联E2E-TC-review-044及既有坏源扩测集。

## A. 回流合规区

1. 依据：设计v1.3 `todo/F-01-AC-20/a2`、`project/F-01-A29`坏记录保全参数；project/prd.md:128规定无效记录不能被静默排除后伪零，architecture v2.1 §3.5:95规定数组内坏记录保留、不由过滤后回写，todo损坏源继续错误/重试而非自动重置。既有todo-001仅覆盖读取显示，todo-002仅覆盖不完整导出，本条记录实际持久化删除。
2. 预期与实际：存储含`tasks=[null,B,C]`时，编辑合法B首次失败后，随后完成合法C只能改变C的done/doneAt，不能静默清洗旁存null。实际第一次失败后原string中的null、B、C全部保留；真实点击C完成触发第二次正常setStorage，存储变为产品object，仅余B/C，null消失；冷启动后仍缺null。B完全保持旧值，C除done/doneAt外保持不变，不把本例说成失败编辑内容潜伏提交。
3. 环境与基线：原工程`/Users/LXH/claude/CC Helper/miniprogram`，AppID wxf4ae013f03f2847c，SDK3.18.0，CLI0.3.11/Codex、automator0.13.0/9420。198文件`inputs/source-baseline.json`，HEAD9000bd6402f5e5ab037e79ccf58f4644b5e257bd与冻结未提交快照；E1预检生产无漂移，K6+extra exact。
4. 复现：0600精确快照→合成null+语音B+手动C，独立id→真实列表进入B编辑并输入→定点首todo写fail→实际保存，读取原raw与失败提示→解除故障并返回真实列表→点击C的task-tick完成→新读同一键及B/C→冷启动回读→精确恢复。第二次写之前没有夹具覆盖；边界日志只有第一setStorage命中故障，第二次为正常业务写。
5. 证据：`cycles/TEST-review-20261119-01/fixtures/round-1-e1/TC044-e1-mixed-{fixture,failed,second-complete,cold-read}.json`；`TC044-e1-mixed-cold-before-cold-boundary.json`；`TC044-mixed-confirmation.json`逐项记录failureHit=1、otherFaults=[]、BExact=true、COnlyDoneAndDoneAt=true、nullBefore=true、nullAfter=false、coldExact=true；执行报告`results-mini-e1-20261119-01.md`的044最终更正段。string→object的类型变化本身不作为缺陷，关键是数组成员不可逆消失。
6. 正证与方法边界：失败编辑没有随C的后续写落盘；合法输入独立补证记录实际input/textarea为最新用户内容，无重输重试后同id保存，dataForm旧值是观测口径问题。对象消失给提示且不重建、返回可操作列表已有正证。脚本误将已成为object的返回值再次JSON.parse属于测试资产错误；在后续修正夹具写入前已失败，先读实值再恢复，原反例时序和冷读均保留，不计产品异常。
7. E2扩测（2026-11-20）：TC010新增首写失败后，真实取消C完成的第二正常写再次删除旁null；`fixtures/round-1-e2/TC010-e2-add-mixed-confirmation.json`记录faultHits=1、otherFaults=0、sideFieldsExact=true、仅done/doneAt改变、nullColdMissing=true、failedAddAbsent=true。失败新增没有潜伏提交；原选择器因C已完成不可达的测试资产问题已保留，先查询后经完成tab真实取消完成，没有盲目重放。003仅共享project A21/a3坏源新增贡献据此FAIL，今日日期picker仍是独立缺口。
8. E2状态扩测：`fixtures/round-1-e2/todo-state-confirmation.json`分别对应013完成、014撤销、014取消完成；三组首故障各命中1/其他0，失败tasks精确不变，后续真实完成C仅改done/doneAt，A及重复后继等非C合法记录exact、失败动作不潜伏，但null均丢失且cold仍缺。各组原始before/failed/second/cold-read及boundary保留，不能把单一完成样本外推为所有动作已测。
9. E2清理扩测：015混合null+已完成+未完成源，受控取消和首写失败K6 exact；真实页面按钮触发受控确认成功后，只剩合法未完成任务，旁null也被过滤。`fixtures/round-1-e2/TC015-e2-mixed-check.json`及同前缀before/after/boundary记录remaining与独立新增草稿`E2独立新草稿`保留。该正证不抵销坏记录丢失；原生确认和清理后旧撤销事件仍未验证。
10. E2队列交错扩测：024 todo-fail在合法完成写已准入、清理等待期间放行该写，随后清理失败补偿，null已随完成写被过滤，补偿及cold均保持缺失。`fixtures/round-1-e2/TC024-e2-todo-fail-check.json`记录held=1、maintenanceDuring/keyBlocked/pendingCleared=true、todoNullPreserved=false、coldExact=true；合法任务仍在且完成状态保留，主库记录和key exact。不是声称清理失败动作自行删除null，也不把明确全清success应删除全部的分支算成本缺陷。字段最小确认见执行席最终汇总。
11. E2 019旧撤销的新增mixed取消/失败分支：真实清理确认挂起后，真实完成A生成后继，授权夹具仅追加null且保原任务/后继，再返回取消或失败回调，原文仍精确；123ms/120ms内真实点击撤销，A正确恢复未完成、后继删除、B精确保留，但null过滤。`TC019-e2-{cancel,fail}-check.json`及对应undone/cold/boundary支持；本例不证明成功清理后的旧事件可触发，该缺口仍BLOCKED。024最小确认`TC024-todo-confirmation.json`补充hold时raw exact、准入hold→清理确认→放行写→清理删除失败的严格时序及targetChangedKeys仅done/doneAt。

## B. 管理字段

- defect_severity=P1：普通业务写入会不可逆过滤既存坏条，违反原文保全并降低后续诊断/恢复能力。当前确认对象仅为null，未声称合法B/C被删除或其他坏字段已发生同样损失。
- 处置优先级：高；置信度：确认（真实第二写、故障命中、逐对象差异、冷读一致）；负责人②开发团，经用户转交。
- 风险接受：无；003/010/013/014/015/019/024/044 FAIL（分别按实际贡献）；原生日期picker、确认、精确撤销时钟和清理后旧事件缺口仍单列，正向贡献不抹去本失败。
- 影响与扩测：原计划E2的003/010新增、013/014状态/后继、015/019清除与撤销等坏源写保护继续，逐实际入口核保全，不能用本次一次C完成代签全部。E1混合编辑后的合法源恢复与同id保存贡献保留；②采信/③历史有效均0，无撤销项。不凭当前反例断言所有普通写都删除坏条。
- 修复尝试：无②新修复基线，连续/累计有效修复失败0/0；测试资产解析与输入观测补证不计修复尝试。
- 未延期、未拒绝、未关闭；A/B可转交，根因待②定位。
- E2扩测消费：003/010/013/014/015已在原48选集中落FAIL，不另加TC或新BUG；019及其他尚未执行参数仍保具体去向。单槽执行席/root/round1_e2_mini已逐组精确恢复，仍持资源继续独立项。


### TEST15修复接入（当前管理状态，2026-11-20T17:02:13.142247+08:00）

- 用户已转交②并提供最终修复交接；②原ID闭环，以[handoff-dev](../../development/project/handoff-dev.md)与[最终裁定](../../development/project/reviews/DEV-review-20261117-01/test15-verdict-recheck-2.md)为依据。③当前ready-for-regression，整链closed=否，尚无本次独立回归结果。
- 所在修复组最新基线attempt：TEST15-DATA-FIX-02（原FIX-01保留）；1255清单现场exact，冻结副本及完整目录源码在`../cycles/TEST-review-20261119-01/inputs/regression-test15-20261120/`。
- 原A/B发现事实及C建议保留为旧基线记录；其“未转交/无修复”等时点措辞由本节更新，不抹去历史。③有效修后回归失败当前0；②DATA-FIX01关联AD020、FIELDS-FIX01关联GATE01各1次源码失败保持原归属，不能逐BUG重复计数；原升级层级不重置。

### TEST15③已执行事实（待独立裁定）

- 消费时点：2026-11-20T21:36:18.042632+08:00；本轮真实模拟器/受控wx边界，基线source-baseline262及production35不变；本条仍ready-for-regression，原复现/影响是否足够由最终裁决官独立核，不由root预关。
- 已执行：010、013–015、018/019/021/024、044对应参数。坏源新增/编辑/完成/撤销/取消完成拒写保原null，独立可达A/C及cold经v1.7/v1.8方法核定；合法首fail→第二写/cold→retry数据保护通过，清理受控分支保全。原真实双页重叠、精确时窗、成功清后旧undo及native确认等仍有明确缺口；不得仅按整个TC阻塞推断本缺陷仍失败，也不得先关闭。
- 原件：[本轮对账](../cycles/TEST-review-20261119-01/rounds/regress-test15/report.md)，段1、2对应results-mini与fixtures（同名参数）；视觉原样JSON及image/response摘要在同round。全段恢复已核，无真实外发/相册写；源文件及原暂存未变。
- 方法与计数：测试资产校准的早期红保留，不计产品/修复失败；本条未新增已确认修后FAIL，有效修复失败当前仍0。已有②组失败/升级沿原，不均摊或重置。所属完整TC未验边界保留到最终覆盖对账。

## C. 修复与复测建议（裁决官）

裁决官：判得明 /root/final_adjudication；2026-11-20；适用TEST-review-20261119-01设计v1.5及当前198文件冻结基线。以下建议不改变A/B事实、严重度或需求。

1. **问题摘要**：null旁记录在首失败写后仍保留，却被下一正常待办写入过滤且冷启动仍缺；清除已完成及旧撤销也有对应反例。合法B/C等未操作对象未被删除，失败编辑/新增本身未潜伏提交。
2. **定位**：已独立比对TC044 fixture→failed→second-complete→cold-read及三种todo-state原件；故障仅首写命中，第二真实动作只应改目标done/doneAt。具体读取副本/写回根因待②定位。TC024严格时序是已准入完成写先滤null、后清理失败补偿；不得误归为清理失败主动删除。
3. **修法建议**：普通写、状态迁移、导出与显式清理须按各自允许范围处理异常源；不得将展示归一化的过滤结果无提示写回。②确定是拒绝受损源普通写还是实现契约许可的无损更新，并证明失败副本不会污染下一事务；不可通过放宽原文保全规则关闭本单。
4. **修改目的**：阻止普通用户操作降低既存数据的可恢复性，确保每次提交只改变允许对象/字段。
5. **复测标准**：新基线逐原动作回003/010新增、044编辑、013完成、014撤销/取消完成、015清除已完成、019清理取消/失败后有效旧撤销、024队列交错；各核原始集合、首故障命中/第二动作时间线、目标与后继/旁记录及冷读，禁止链中seed重置掩盖丢失。明确全清success可删明示范围；清理fail须保已准入合法更新且不静默丢null。再回合法源跨页竞争/唯一新增与核心冒烟。原生日期/确认、精确4999/5000及成功清后旧事件仍是独立必需缺口。
