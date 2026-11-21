# TEST-review-20261119-01 · 执行与问题索引

当前为开发DEV-review-20261117-01交付后的独立core验收，原执行批与独立视觉已完成，覆盖终核新增两项本地可跑统计义务待补证，verdict=pending。此文件由主理人维护索引，不替代执行席结果或裁决官验收报告。当前阶段、活动席位、资源及下一步以[state](state.md)为准；唯一项目入口为[WORKING-CONTEXT C-020](../../../requirements/WORKING-CONTEXT.md)。

用户授权D-222及本任务续跑指令；N=2含root、最多一个活动子席。范围CR001–015、DQ001及共享依赖；生产源码198文件快照、原Git暂存状态保留。本轮无业务代码修改、无工程门禁、无真实付费识别或真机相册写入。

## 证据与计数权威入口

- [测试计划](../../test-plan.md)、[用例](../../test-cases.md)、[断言覆盖](../../coverage.md)：设计席唯一当前稿；v1.0/v1.1/v1.2/v1.3冻结件在inputs，版本间增量可追溯。
- [冒烟对账](rounds/smoke/report.md)与[第1轮对账](rounds/round-1/report.md)：逐TC最新状态及后续去向，不能按attempt数量累加TC。
- [A批结果](rounds/round-1/results-mini-a-20261119-01.md)、[B批结果](rounds/round-1/results-mini-b-20261119-01.md)、[C批结果](rounds/round-1/results-mini-c-20261119-01.md)、[D批结果](rounds/round-1/results-mini-d-20261119-01.md)、[E1批结果](rounds/round-1/results-mini-e1-20261119-01.md)、[E2批结果](rounds/round-1/results-mini-e2-20261119-01.md)：执行事实以最终更正/逐断言原件为准。
- A独立视觉[原样回传](rounds/round-1/visual-judge-a-20261119-01.jsonl)与[来源记录](rounds/round-1/visual-judge-a-20261119-01-provenance.json)：8图6PASS/2FAIL；smoke独立视觉8业务判据PASS；都不抵消原生控件缺口。
- [源码与暂存状态复核](inputs/after-a-source-index-check.json)：198生产文件无漂移、原staged patch不变。C最终[K6与运行资源](fixtures/round-1-c/final-check.json)及root[源码与暂存复核](inputs/after-c-source-index-check.json)均通过；A最终[K6与运行资源](fixtures/round-1-a/final-check.json)已恢复；B已完成[恢复](fixtures/round-1-b/final-check.json)，root[复核](inputs/after-b-source-index-check.json)源码与暂存无漂移。

D最终恢复[运行记录](fixtures/round-1-d/final-check.json)及root[源码/暂存核验](inputs/after-d-source-index-check.json)均通过。D全部17视觉判据16PASS/1FAIL（含1辅助PASS），032/034核销；当前48TC为14PASS/16FAIL/18BLOCKED/0NOT-RUN，E1及独立视觉已完成，E2已完成/恢复，E2独立视觉已完成，设计终核在途，裁决待续。

## 当前已确认缺陷

| BUG | 级别 | 可观察偏差 | 状态/转交 |
|---|---|---|---|
| [ledger-001](../../bugs/E2E-BUG-ledger-001.md) | P2 | 总览新增账目保存金额正确，但返回总览而非要求的记账首页 | open；待用户转② |
| [ledger-002](../../bugs/E2E-BUG-ledger-002.md) | P2 | 坏日期账目缺日期未知组和校正入口，呈正常月空态 | open；待用户转② |
| [ledger-003](../../bugs/E2E-BUG-ledger-003.md) | P1 | 无法计算金额被显示为0元，并计入账目条数/汇总 | open；待用户转② |
| [todo-001](../../bugs/E2E-BUG-todo-001.md) | P2 | 整条空记录被静默过滤，总览与列表显示正常空态 | open；待用户转② |
| [todo-002](../../bugs/E2E-BUG-todo-002.md) | P1 | App备份与独立待办导出过滤坏记录后仍提示复制成功，输出不完整 | open；待用户转② |
| [todo-003](../../bugs/E2E-BUG-todo-003.md) | P1 | 新增/编辑/状态动作失败后的下一正常写及清完成过滤旁null，冷启动仍缺 | open；待用户转② |
| [weight-002](../../bugs/E2E-BUG-weight-002.md) | P2 | 非空体重记录列表缺新增入口，无法开始长列表新增与语音辅助链 | open；待用户转② |
| [weight-003](../../bugs/E2E-BUG-weight-003.md) | P2 | 保存中按钮未禁用；已验证数据防重仍只落一条记录 | open；待用户转② |
| [weight-004](../../bugs/E2E-BUG-weight-004.md) | P2 | 60字备注完整保留后禁保存，未按明确AC停在50字并提示；探索确认，v1.3纳TC029的AC19/a1、a2 | open；待用户转② |
| [weight-005](../../bugs/E2E-BUG-weight-005.md) | P2 | 坏体重与合法记录并存时首页显示null斤及变化量null，合法冷对照正常 | open；待用户转② |
| [kit-001](../../bugs/E2E-BUG-kit-001.md) | P2 | 九格导出文件名使用跨批工作序号，重复导出后未对应本批1–9格号 | open；待用户转② |
| [kit-002](../../bugs/E2E-BUG-kit-002.md) | P2 | 水印页只有九个单点位置，缺少需求规定的平铺入口 | open；待用户转② |
| [expiry-003](../../bugs/E2E-BUG-expiry-003.md) | P1 | 提醒扫描写失败后，下一阈值写将alerted/handledAt失败修改持久化，冷启动仍在 | open；待用户转② |
| [expiry-001](../../bugs/E2E-BUG-expiry-001.md) | P2 | App备份失败后同页点击不重新读取，合法源恢复后仍失败；冷启动可导出 | open；待用户转② |
| [expiry-004](../../bugs/E2E-BUG-expiry-004.md) | P2 | 坏物品并存时关闭统计已落盘，却未产生规定的关闭事件；合法正控正常 | open；待用户转② |

上述均有A/B证据，C区待独立裁决官；尚无②修复交接，所有有效修复失败计数0/0。原始数据保留事实按各缺陷披露，不将显示错误说成数据物理丢失。不自动派②修复，不将未测写成产品失败。

## 未决与执行边界

Q-TR-001：items非数组的旧重置要求与当前单卡错误/原文保全要求终态冲突，保留相关BLOCKED，其他分支继续。Q-TR-002已经设计席查现行需求及旧迁移规则核销为todo-001，不再视为待用户选择的需求冲突。

系统确认/日期picker/选图的实际交互、启动第一读前故障注入、精确4999/5000业务时钟、控件级焦点、真实相册与真实AI仍按各TC保留具体缺口。受控wx回调只证明明示的客户端业务贡献。本地可跑项已完成；具体不可测项与用户侧外部补证条件在对应TC/dispatch中列明。

F-read/commit失败触发扩测由v1.2登记；v1.3纳备注AC后为48TC/91源AC/134断言。当前逐TC门槛为14PASS/16FAIL/18BLOCKED/0NOT-RUN，045经规范invalid补证和E1-V2独立视觉后核销PASS；bad污染NaN观察保留，不计规范AC06失败，expiry002未确认。原42新增可跑参数已由E2逐项完成，具体不可测边界保留；设计v1.3的D/E前计数是历史快照，不是当前结论。A/B/C/D/E1/E2已完成全部各自可执行段与恢复，覆盖终核及独立裁决尚未完成。

计划探索B924054ms/21轮、C600794ms/28变体、D601701ms/74变体已完成，准备/恢复不计净交互；无需E增造探索时长。独立视觉有效67判据为59PASS/8FAIL，含5辅助判据；全部原样回传和provenance均已消费。原生系统交互、真实相册与AI缺口按各用例记录，不由受控回调抵销。

E2最终恢复和独立复核：[final-check](fixtures/round-1-e2/final-check.json)、[源码与暂存核验](inputs/after-e2-source-index-check.json)、[完整交接](fixtures/round-1-e2/completion-handoff.json)、[剩余边界](fixtures/round-1-e2/remaining-boundaries.md)。E2独立视觉已消费，当前仍等待设计覆盖终核与裁决官结论。

E2执行与独立视觉均completed/已消费：18TC2P/9F/7B，新增weight005与expiry004，todo003范围扩展；全48 14PASS/16FAIL/18BLOCKED/0NOT-RUN，15确认缺陷。E2四图四判据3PASS/1FAIL（3必需中2P1F，1辅助PASS），全期67可见判据59P/8F，其中62必需/5辅助；raw/provenance与image hash核对齐。E2 final-check及root after-e2-source-index-check核198源码/index不变、K6+extra精确恢复、无pending/unknown/控制进程。GUI无人持有。

设计终核新增最小补证：TC024关闭首写失败不发事件；合法关闭的payload/时序（device_id及enabled，禁item_count/物品内容）。原48TC状态不变，最终断言分母待v1.4正式回传。派发卡dispatch/analytics-final-supplement.md。

- TC024最小补证原件已到：failure-check故障命中1、raw/UI true、K6 exact、事件0；success-check同页hold事件0、success callback-enter15/exit17→event19，raw/UI false、唯一事件payload含session_id/device_id/enabled字符串false，无item_count/内容/key。阈值15普通动作analytics保持false/event0，cold相同。PRD1393通用session_id/1395仅排item_count，不能误判其为多报字段。恢复原件05:28:39 K6+extra exact、hooks undefined、源/index unchanged、pending空；等待执行席最终交接后交设计消费。原024 FAIL及15BUG不变。
