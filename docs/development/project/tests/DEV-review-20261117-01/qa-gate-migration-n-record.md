# DEV-review-20261117-01 验证执行 PROJECT-GATES-02-N

日期/执行人：2026-11-17，QA「测得全」。fix_attempt_id：PROJECT-GATES-02，段3数字同步切片。范围依据：主理人授权现有 REGISTRY 数字及 `docs/requirements/handoff.md` §3.3基线值；13个变异锚另段。N=2，无再委派。

本段 PASS：README 4处、handoff 登记6处和基线2处，共12处数字更新。术语表未改。后检无漂移/跳过，真实 minicheck 188/188、自检272/272、单测959/959、kit断言4162通过，子进程实际 exit0。该结果不代表最终六门槛或独立验收完成。

环境：macOS本地 Node v22.22.3/npm10.9.8；HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`；实际工作区基线见下列清单。纯Node自动执行，原门禁所用合成wx/宿主边界沿用；没有GUI、模拟器、真机或外部链路操作。

| AC/依据 | TC-ID | 实际方法与预期/结果 | 证据（同目录前缀 qa-gate-migration-n-） | 状态 |
|---|---|---|---|---|
| DoD91/103、既有countFiles/countTest口径 | TC-N-01 | 独立Python枚举253工程文件、52个.test.js；排除隐藏项及两种IDE配置，含测试和资产。实际TAP959条；minicheck按LF为12307行 | independent-counts-before.json、check-after-child-4.stdout、numeric-diff-verification.json | PASS |
| --check零写盘 | TC-N-02 | 前检3登记文档SHA不变；报10登记+2基线漂移，外层exit0不当作无漂移 | registered-docs-before.json、check-before.stdout/.json、before/ | PASS |
| 授权数字范围 | TC-N-03 | 84登记唯一捕获逐项定位；只屏蔽授权数字后全文完全一致；10登记+2基线，所有新数字与独立值相等 | numeric-diff-verification.json、incremental.patch、before/、after/ | PASS |
| DoD91/103、收敛 | TC-N-04 | 写盘第2轮收敛；后检无漂移或跳过；其余正文未动 | write.stdout/.json、check-after.stdout/.json | PASS |
| 当前实际运行及原红回归 | TC-N-05 | 前检minicheck186/188、自检269/272；后检188/188及272/272。当前单测959/959，fail/skip/cancel/todo均0；kit4162 | 各次child-1..5.stdout/.json；results.json汇总真实exit与起止 | PASS |
| 切片保留边界 | TC-N-06 | 稳定975输入仅README/handoff两文件变化；可执行436、生产36和S9b证据159逐文件保持；HEAD/index不变 | input/output/executable-baseline.json、release.json | PASS |

改动覆盖：README与handoff的工程数240→253（含基线共4处）、单测文件42→52（含基线共3处）、单测条数693→959（4处）、minicheck行数11824→12307（1处）。完整机械差异已经实际查看；未改文案、断言或业务代码。现有“源码文件”标签沿用，但其口径实际包括测试和资产，不能当作253个生产源码文件。

运行事实：check-before为16:48:00.463932–16:48:51.645881 +08:00；write为16:49:20.155958–16:50:05.475209；check-after为16:51:06.007781–16:51:51.919139。三次均按原同步器行为串行运行内置minicheck、自检（工具自己测两次）、node --test和kit断言，没有另起独立全套。`run.py`仅记录；`observe.cjs`只在同步器根进程记录原execFileSync结果，原参数、选项、返回值及抛错保持，不设置子进程预加载或计数缓存。真实命令为 `node --require <observe.cjs> tools/sync_docnums.js [--check]`，详情在每次JSON。

原红：自检DoD91基线漂移、DoD103登记数字漂移、103无成功登记；minicheck两红为连带selfcheck失败与DoD103。后检同检查全部通过。外层sync的exit0本身不能证明通过。原工具前两测量明确ignore stderr，记录为不可得；其他stderr按原execFileSync行为保留外层及可得异常输出，未宣称完整捕获全部孙进程stderr。

历史959 TAP未冒充当前证据：相较原npm输入，i18n及三份kit界面文件已变化；本次内置单测重新真实执行。独立数字核对脚本首次因查值表未处理 `#main-only` 后缀exit1；核实 `tools/docnums.js:749-752` 的完整仓库限定后正确归一，未放宽数字范围或断言，原错误与修正记入numeric-diff-verification.json。这是测试方法自修，不是新增生产缺陷，也未宣称审C已认可。

冻结：原输入975、输出975（不包含root活动WORKING-CONTEXT；handoff-dev/activity不在该清单），输出聚合 `e0d1e2bb558fef04f7d3cb9ebd726bb89d63b46789da70a595803900cf348e7c`。可执行436聚合仍 `090927dfff9004055113e8d9230955e1de3c6f0420fc700213097989a1d2874a`；S9b证据159与生产36也保持原聚合，见release.json。完整工作区git diff前后快照仅辅助审阅，含root既有编辑，不代替本段incremental.patch。

工具备份 `/tmp/docnums-backup-1794905360308` 两文件逐字等于本段before副本；after副本与当前一致。evidence-manifest.json覆盖本段稳定证据，自身除外；原始stdout/stderr/JSON已结束冻结，无活动running文件。

当前结论：6 PASS /0 FAIL /0 BLOCKED；本段数字同步所需验证满足。13个变异锚、全量变异、最终六门槛串行和原生UX QA为NOT-RUN，不在本段范围。既有业务缺陷状态由主理人及独立QA处理，本段不关闭。实现失败计数无新增；方法查值修正不计生产修复失败。

切片交接：无GUI占用，无在途门禁，无启动或停止服务，无外部业务数据副作用；HEAD/index未改，无commit/push/reset/stash。源码与本段材料停写，主理人消费record、results、incremental.patch及manifest后安排13锚下一段。
