# TEST-review-20261119-01 · 执行与问题索引

当前任务：**TEST15限定回归执行中，verdict=pending**。D-224范围原15BUG+直接影响+核心冒烟，沿D-222/N2；原15BUG中expiry004已因清理交错漏事件重新打开，其余待适用回归核销；②已闭环，③独立修后结果逐项见[本轮对账](rounds/regress-test15/report.md)；本轮新发现[todo-004](../../bugs/E2E-BUG-todo-004.md)与[expiry-005](../../bugs/E2E-BUG-expiry-005.md)，旧15条是否关闭须待各自适用回归及独立裁定。当前版本、能力、派发和恢复以[state](state.md)为准；旧结论和三件套已冻结在inputs/regression-test15-20261120/before。

## 原基线已完成轮次报告（历史）

开发DEV-review-20261117-01交付后的独立core验收，范围CR001–015、DQ001及公共依赖。原执行批、独立视觉、计划探索及覆盖终核发现的两项统计补证均已完成；设计v1.5已冻结，独立裁决已完成，**verdict=不通过**。此索引由root维护，不替代专业结果或裁决官验收报告。恢复入口[state](state.md)，唯一项目共识[WORKING-CONTEXT C-020](../../../requirements/WORKING-CONTEXT.md)。

D-222本机可逆测试授权及本任务续跑指令持续适用；N=2含root，全树最多一个活动子席。本轮未修改业务源码，未执行工程/单测/构建门禁，未真实调用付费识别或写入真机相册。受控wx接口结果只证明客户端边界。

## 当前计数与权威证据

| 对象 | 当前结果 | 口径 |
|---|---|---|
| 必需用例 | 48 = 14 PASS / 16 FAIL / 18 BLOCKED / 0 NOT-RUN | P0用例15、P1用例33，全部选中；不按attempt累加 |
| 冒烟 | 6 = 2 PASS / 2 FAIL / 2 BLOCKED | 出口未整体放行，仅继续独立支路 |
| 第1轮 | 42 = 12 PASS / 14 FAIL / 16 BLOCKED | 含043–048扩测；复合用例仍逐子断言披露 |
| 确认产品缺陷 | 15 = 4 P1 / 11 P2 | 均未解决；无②修复基线，有效失败尝试0 |
| 独立视觉 | 67 = 59 PASS / 8 FAIL | 62必需、5辅助；不与TC/AC相加 |
| 源AC | 93 = 15满足 / 20不满足 / 56待验证 / 2 N/A | 适用91；②采信/③历史引用均0 |
| 断言 | 138 = 67 PASS / 23 FAIL / 46 BLOCKED / 0 NOT-RUN / 2 N/A | v1.5已冻结，原134映射不删 |

- 设计权威：[计划](../../test-plan.md)、[用例](../../test-cases.md)、[覆盖](../../coverage.md)；inputs保v1.0至v1.4补证前冻结历史。
- 逐用例权威：[冒烟对账](rounds/smoke/report.md)、[第1轮对账](rounds/round-1/report.md)与[机械核销](inputs/rounds-current-reconciliation.json)。原结果为smoke及round-1目录的A/B/C/D/E1/E2 results，最新更正不覆盖首轮反例。
- [视觉有效索引](inputs/visual-current-reconciliation.json)关联原样JSON/provenance/图片。smoke2个能力自验不计业务，C-V05初次inconclusive历史保留；[摘要字段更正](inputs/visual-hash-field-correction.json)只修root索引，原图片与判定未变化。
- [缺陷索引](inputs/defect-current-reconciliation.json)仅本期15项；旧weight001和预留expiry002不计本期确认缺陷。
- B探索924054ms/21轮、C600794ms/28变体、D601701ms/74变体已完成，D含408导出捕获；准备/恢复/等待不计净交互，原件在各批fixtures。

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


全部A/B已具备可转交证据；15/15 C区由独立裁决官完成，A/B原始事实未改。未收到②修复交接，无regressed或整链关闭项，无延期/风险接受决定。根因与修法由②定位，③保留真实入口、同对象落盘/冷读、失败命中和影响复测要求。

## 最小补证与证据边界

TC024新增F05AC04/a2、a3由E2实际补齐：[补证交接](fixtures/round-1-e2/analytics-final-supplement-handoff.json)。首次关闭主写失败命中1，raw/UI仍开启、事件0、失败提示；同页真实重试成功回调先于唯一analytics_toggle，payload为session_id/device_id/enabled字符串false，没有item_count/物品内容/key。关闭后真实阈值15动作无普通事件。局部正证不抵消mixed场景漏关闭事件expiry004或todo003，整024仍FAIL。

045采用规范全日期空的信息不足invalid，真实修正/同id/来源/冷读及独立视觉齐备，PASS；bad污染字符串NaN为观察，不确认expiry002。017可计算金额字符串与总览整数输入边界分别核，不新增错误缺陷。ledger/weight重入主库读取0不能称恢复通过。021/022清理成功后冷启动建立默认空main/prefs，不视为旧业务复活；023prepare未持久journal不冒称有日志。

Q-TR-001：items非数组的旧重置要求与当前单卡错误/原文保全终态冲突，等待①/用户澄清。Q-TR-002已由设计回源核为todo001，不再是未决需求。

尚未完成的必需边界包括原生确认/日期picker/选图及原生去设置、启动首读前注入和逐业务API故障、精确4999/5000业务时钟、成功清理后可达的旧撤销事件、控件焦点、真机相册/真实AI，以及坏源下不可达内部扫描/编辑恢复分支。对应TC保留BLOCKED或FAIL内缺口；[具体解除条件](fixtures/round-1-e2/remaining-boundaries.md)及各results可追溯。受控回调不抵销原生或外部缺口。

## 恢复与下一步

最后本地补证于2026-11-20 05:28:39 +08完成[恢复核验](fixtures/round-1-e2/analytics-final-supplement-restoration.json)：K6+额外存储精确，官方刷新新runtime复读，旧/新hook均undefined，maintenance空，总览单页、pending/unknown空，控制进程0，GUI已释放，原IDE保持打开。root 05:31:36独立复核[198源码及原暂存内容不变](inputs/after-final-supplement-source-index-check.json)；[40非私有补证资产摘要](inputs/analytics-supplement-evidence-index.json)已保存。

[独立验收报告](../../acceptance-report.md)已签署“不通过”；[裁决来源](inputs/final-adjudication-provenance.json)已登记。当前phase=round-1-fix/status=blocked。③不修改业务代码、不自动派②；用户转交缺陷后，待新修复基线与影响说明再续原复现、影响用例和核心冒烟回归。完整周期尚未通过，不置done/completed。
