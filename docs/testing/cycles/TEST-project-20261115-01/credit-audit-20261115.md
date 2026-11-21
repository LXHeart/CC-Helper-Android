# 采信批核记录：TEST-project-20261115-01（2026-11-15）

- 批核人：③主理人「验得真」（依据 fused-mp-test-team SOP：采信②证据需核原 run 件+编号锚+双向映射+版本适用性）
- 对象：设计师三件套 v1.0 登记的采信候选 7 组（6 个③TC 组 + kit 页族），约 24 断言
- ②证据根：`docs/development/project/tests/DEV-project-20261113-01/`；②交接基线 8e2ab07；③实测基线 e848f53（同链未 push）
- **更正注记（2026-11-15 裁决官复核发现，主理人确认）**：下表「③TC」列中 6 个采信 TC 的优先级误标为 P1——以计划三档表与 coverage v1.1 终账为准，均为 **P2**（属 v1.0 未选 12 条内的采信候选，非③必测 P0/P1 顶替）。笔误不影响批核结论（原 run 件/锚点/版本适用性核验均针对断言内容与优先级无关）；正确分级见 coverage v1.1。

## 一、结论总览：**7 组全部批准采信**

| # | ③TC（模块/优先级） | 采信断言面 | ②原证据锚 | 版本适用性判定 | 结论 |
|---|---|---|---|---|---|
| 1 | project-011（P1）连点防护 | 抽屉连点单实例、快捷连点单层 | `qa-batch1/qa1-agg-run.log:11`「A20 PASS: 抽屉连点单实例、快捷连点单层(stack 实测)」 | fix-qa2(2484ae8) 对 overview 仅 wxss 样式；fix-wf3(8e2ab07) 未触 overview 行为文件；③ smoke project-002/003 同面实测（连续开关/四快捷导航）佐证同族行为成立 | **批准** |
| 2 | project-013（P1）白名单降级往返 | 降级后往返落盘无残留、业务无损 | `qa-batch1/test-record.md:51` TC-209 隔离复跑（storage 白名单收窄，往返后三键落盘比对） | 两轮 fix 生产 diff 均未触 `utils/storage.js`/`utils/core.js`（白名单逻辑所在）——git diff 文件清单核对在案 | **批准** |
| 3 | expiry-012（P1）提醒中心空态分叉 | 空态按原因分叉文案 | `fix-wf3/gate-2-minicheck.txt:153`「提醒中心空态按原因分叉」（2026-11-14 18:44 终态 minicheck） | **以终态 minicheck 为准**（root 下 `green-minicheck-final` 是 11-13 批中快照，见交接反馈） | **批准** |
| 4 | todo-003（P1）编辑草稿隔离 | 编辑 B 草稿不影响新建草稿 A | `fix-wf3/gate-0-npm-test.txt:2978` `ok 494 - D-203 · 按 id 隔离：编辑 B 的草稿不影响新建草稿 A（F-01-AC-17）`（终态 690/690，fail=0，文件 `miniprogram/tests/t-todo-001-pages.test.js` 在运行 glob 内） | fix-wf3 曾改 `utils/todo-store.js`（R-2 草稿下沉），但终态套件在该 fix 之后重跑全绿 → 证据即终态基线 | **批准** |
| 5 | todo-009（P1）清除已完成隔离 | 清除已完成→未完成条目不受影响 | `fix-wf3/gate-0-npm-test.txt` `ok 598 - 清除已完成→未完成条目不受影响`（同上终态 690/690） | 同上 | **批准** |
| 6 | weight-006（P1）目标草稿隔离 | 设置·目标草稿隔离（D-203/F-05-AC-15） | `fix-wf3/gate-0-npm-test.txt` `ok 536 - 设置·目标草稿隔离`（同上终态 690/690；文件 `t-weight-001-pages.test.js` 在 glob 内） | fix-qa2 改 `pages/weight/stats.*`（MA7），目标草稿断言在 add/settings 面，不相交；**E2E-BUG-weight-001 不撤销**（该缺陷=趋势入口路径，与本组断言面不相交，缺陷立案时已核查） | **批准** |
| 7 | kit-001 其余 7 页（P2 页族） | 十页回归中③未实测的 7 页 | `kit/kit-regression-summary.txt` + `kit-9-tools-regression.{json,log}`（T-kit-001 @97c4ee7 工作区执行，对应提交 b74b663，十页 10/10） | `git log 97c4ee7..8e2ab07 -- pages/kit/` 仅 b74b663（T-kit-001 自身）→ kit 页在②终态与 97c4ee7 期零差异；③冒烟已实测 kit-001 首页 1 页，其余 7 页采信（kit 第 10 页=③冒烟已测页去重后计 7） | **批准** |

分母口径：批准后周期五态将更新为 PASS 57+6=63 / FAIL 1 / NOT-RUN 2（配合轮 project-024、todo-005）/ N/A 清单 12 未变；66 自洽（63+1+2=66，N/A 12 在「未选」分列）。正式五态落行与双向映射登记由设计师随 coverage v1.1 执行（本记录为批核输入）。

## 二、版本适用性核对明细（fix diff 与证据覆盖面相交性）

- fix-qa2（2484ae8）生产文件 9 个：`pages/overview/index.wxss`（样式）、`pages/weight/stats.*`（MA7 参考线+图例）、`pages/todo/*`（撤销条/草稿）、`app.wxss` 等——与组 1（overview 行为）、组 6（weight add/settings 面）断言面均不相交或仅为样式面。
- fix-wf3（8e2ab07）生产文件 11 个：`utils/todo-store.js`、`pages/expiry/*`、`pages/todo/*`、`tools/minicheck.js` 等——组 4/5 所依赖的行为面虽被改动，但采信锚定在**改后重跑的终态 690 套件**（fix-wf3 目录 gate-0 即 8e2ab07 时点），证据与终态基线一致，无适用性缺口；组 3 的 minicheck 锚同理取终态件。
- 组 2 的 `utils/storage.js`/`core.js` 在两轮 fix 中零改动（`git diff --name-only 97c4ee7..8e2ab07` 核对）。

## 三、交接反馈（不立缺陷，登记给②下一周期）

1. **root 下 `*-final.txt` 命名误导**：`tests/DEV-project-20261113-01/` 根目录的 `green-npm-test-final.txt`（575/575）与 `gate-minicheck-final`（11-13）是**批中期快照**；真终态证据在 `fix-wf3/gate-0-npm-test.txt`（690/690）与 `fix-wf3/gate-2-minicheck.txt`（2026-11-14 18:44）。③批核以子目录终态件为准采信不受影响，但「final」命名与内容不符，建议②收口件改名或在 handoff 里注明指路，避免后续采信方误锚。
2. （随组 6）`t-weight-001` 未覆盖「趋势→设置」来源路径=E2E-BUG-weight-001 的盲区根因，已在缺陷 A 区登记，供②修复时补用例。

## 四、双向映射（设计师 coverage v1.1 登记素材）

③TC → ②证据：project-011→qa1-agg-run.log:11（A20）；project-013→test-record.md:51（TC-209）；expiry-012→fix-wf3/gate-2-minicheck.txt:153；todo-003→fix-wf3/gate-0-npm-test.txt:2978（ok 494）；todo-009→同文件 ok 598；weight-006→同文件 ok 536；kit-001 页族→kit/kit-regression-summary.txt（b74b663）。
②证据 → ③TC（反向）：A20→project-011；TC-209→project-013；minicheck 提醒空态锚→expiry-012；ok 494/536/598→todo-003/weight-006/todo-009；T-kit-001→kit-001 页族。
