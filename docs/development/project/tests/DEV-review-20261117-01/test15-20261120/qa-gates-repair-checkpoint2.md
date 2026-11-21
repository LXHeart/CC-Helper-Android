# TEST15 工程门禁修复检查点2

2026-11-20 / QA。root已消费checkpoint1后授权本段；生产/正式测试/契约未动，唯一工具差异是既定五条变异from/to。架构v2.2、IF09 v1、任务书v1.1；checkpoint1开头笔误已机械更正。

**现场661锚全部唯一可用；实际五项定向变异5抓到/0漏网/0坏产物/0失配，exit0。** 全661实际变异NOT-RUN。

- 469稳定输入 `qa-gates-repair-step2-baseline.json`，aggregate `1601472312c27ee93ba7f910e9f13c6cf29426eca8700870b3c8ee630155f00c`。前后exact；本段工具行数未变，README/handoff无需再同步。
- `qa-gates-repair-05-mutation-precheck-run1.log/json`：11:17:15.646–11:17:58.395 +08，pid57553已回收，661可用/0失配/0不唯一/0缺文件，exit0。未启用缓存读取。
- `qa-gates-repair-07-targeted-mutation-run1.log/json`：11:18:28.745–11:21:40.834 +08，pid58167已回收，exit0。唯一env：`MUTATION_ONLY=M191,M209,M212,M263,M280`，`MUTATION_PARALLEL=1`；启动行实得5/661，未变异基线全绿后依次执行五项，官方四账完整。实际runner自行创建/清理隔离副本，无工作区生产变异。
- `qa-gates-repair-five-export.json`：当前runner实际导出661，显式选中5；每个from只出现1次，独立`node --check`均exit0，记录源/产物SHA。精确diff `qa-gates-repair-mutation-check.patch`，旧工具前字节已留存。
- 官方runner默认只显示首个失败，M191/M209/M280先命中L1断言，不能据此假定目标minicheck已覆盖。因此对**同一导出from/to产物**另运行目标守卫；`qa-gates-repair-five-target-results.json`、`qa-gates-repair-five-target-controls.py`与五target日志/patch明确目标错误。基线11/11 PASS、5反例均目标FAIL（控制结果PASS），语法均通过；这与官方真实子集互补，不冒称全量执行。

| ID / 来源 | 新锚等价反例 | 目标执行错误 |
|---|---|---|
| M191 / IF09同步外形 | scanAll(onSettled)把委托结果包Promise，回调仍保留 | 必须同步返回非Promise对象 |
| M209 / DoD51 | analytics_toggle绕过omit+白名单count条件，实际读取items并写payload.item_count | analytics_toggle带了item_count，关闭统计承诺被破坏 |
| M212 / DoD47 | onShow在ready回调前注入home_view | 加载态已上报1次 |
| M263 / DoD42 | payload.item_count赋值不筛demo | 实得3、预期1 |
| M280 / DoD9 | 仅移除完成回调this.render，保scan与showScanTips/report | 首次列表缺失、阈值初始统计为空；另checkpoint1 threshold-return-render只禁止返回重算时捕获旧0,0,2，证明返回断言有效 |

边界记录：Node22.22.3下直接PIPE捕获MUTATION_EXPORT遇到stdout退出截断，JSON从char46370起未闭合；改为regular-file FD捕获后完整661可解析（与现有precheck内置方式一致）。未改runner导出/筛选/清理协议；后续复制此文件FD方式即可，无需新框架。

`qa-gates-repair-scope-verification.json`独立核生产35=`b6c7aa7a…e79cd`、正式测试10=`d52836ab…6d4e`、架构3=`31667f86…2b2b`均exact。`qa-gates-repair-impact.json`列从原稳定C至今仅handoff、CSS及两个工具4文件差异；最终应复验selfcheck/DoD/minicheck，当前预检可沿用同一稳定输入。npm1045及optimize28沿用理由已逐项写明。等待root消费后做最终受影响门禁/材料收口；无C/S/T或③裁定。
