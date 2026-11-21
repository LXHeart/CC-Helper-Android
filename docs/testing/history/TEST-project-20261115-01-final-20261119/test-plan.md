# 测试计划：TEST-project-20261115-01（唯一当前稿）

- 验收对象：DEV-project-20261113-01 交付（微信小程序「CC Helper」六模块增量）
- 范围/版本：需求=六模块需求 **2026-11-06-3**（expiry F-01~F-07 等 59 AC + project prd F9.x/A16~A33 + ledger/todo/weight 增量族）；原型=**2026-11-06-4 修订1**（`prototype/index.html`，15154 行）；契约=**N/A**（零后端，D-010）；模型=data-model.md v1.1（schema v4→v5 迁移 M1~M11）
- 源码快照：git HEAD `e848f53`（工作区 clean，2026-11-15 核对；全部未 push，用户决定）；②交接基线 `8e2ab07`（同一提交链终态，e848f53=8e2ab07 后交接文档提交）
- 实际构建/部署标识：无部署；模拟器编译版本执行期 open_project_window 后实测登记（②口径：WeChatLib 3.18.0 + 端口 9420）
- 测试资产版本：**v1.1**（2026-11-15 终版）；变更记录：v1.0（2026-11-15 设计档）→ **v1.1**（2026-11-15）=登记两条主理人口径裁决（视口判据/Q-T-04）与 Q-T-01/03/04 状态关闭（见「主理人口径裁决登记」）；TC 集与选集口径不变，原「必测 54+未选 12」的执行终态落为 66 全部落地（6 采信+6 round-2 实测），五态终值与逐 TC 对账见 coverage v1.1；旧周期三件套已归档 `docs/testing/history/2026-10-28-defect-fix-e2e/`
- 项目工作共识：`docs/requirements/WORKING-CONTEXT.md`（C-016 为③恢复点）；决定台账：`docs/requirements/history/decisions.md`（D-185~D-214 相关）；当前state：`docs/testing/cycles/TEST-project-20261115-01/state.md`
- 输入与依赖实际路径：见 WORKING-CONTEXT「②③接入映射」逐模块表（六模块 prd/handoff/prototype/design-tokens/platform-risks）；开发交接：`docs/development/project/handoff-dev.md`（四要件✅、AC 回链索引、L3/未验证清单、残留 R-3~R-7/S-1/S-2/OBS-1/2）
- ②评审：`docs/development/project/reviews/DEV-project-20261113-01/`（wf3-correct/security/testing + wf3-verdict CONDITIONAL-PASS，条件已满足）；②证据根：`docs/development/project/tests/DEV-project-20261113-01/`（qa-batch0/1/2、t003/t004、t-expiry/ledger/todo/weight-001、kit/、fix-qa2/、fix-wf3/、closeout/）
- legacy CR：`docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-handoff.md`（只读收档，CR 结论不作执行证据）

## 范围、必需项与深度

- requested_scope：**全周期**（冒烟→多轮→三态裁决）；本次停止条件：三态验收结论（裁决官）或用户限定停止
- depth：**core**（选定主链路+全部 P0/P1+高风险负向/权限/关键状态；保留业务闭环写操作）；适用端：**小程序**（模拟器为主；Web/API 裁剪——本项目无 Web 端、零后端，API 层仅 wx.* 本地边界与 wx.request 识别链路 mock 口径）
- 验收对象（②交付范围，逐项）：
  1. IA 原子切换：今日总览第一页+左侧抽屉+四快捷；工具箱页与原生 tabBar 退役（D-186/D-213）
  2. schema v4→v5 迁移（D-187；单向、幂等、零写盘、白名单 14 键）
  3. 统一应用设置中心（D-210：5 组 chips + `?focus=` 直达 + 来源返回 + 子页化）
  4. 五模块增量（D-199~D-211：expiry 七功能 / ledger D-200/201/206 / todo D-207/168 / weight D-203/204/168 / kit 适配）
  5. 修复轮×2 回归（BUG-QA2-1/2/4、F17、R-1/R-2）
  6. ③独有：375×812 视口截图（用户 IDE 切机型配合）、跨模块跨端闭环、v4 真实库模拟器端到端
- 必需 AC 及必需断言：见 coverage.md「断言与证据映射」与「AC 汇总」（范围内可判定适用 AC A=104；每条 AC 的必需断言以①需求现行稿验收表原文为准，本计划不复制全文仅索引）
- ③必测 TC：**54 条** = 冒烟 10 + 全部 P0（21）+ 全部 P1（32）+ 补测档 expiry-005（P2，②业务态证据缺）——冒烟与 P0/P1 重叠按唯一 TC 去重后 54；含③独有 project-023/024 与条件项 project-021（v1.0 设计口径；执行终态见 coverage v1.1）
- 可选项（本轮未选 12 条 P2，见三档表）：project-011/013、expiry-004/010/011/012、ledger-010、todo-003/006/009/011、weight-006——其中 6 条+kit 补充有②适用证据列采信候选，其余 6 条列 round-2 候选（无据不采信）（执行终态：6 条采信批核生效、6 条 round-2 候选于 run05 实测，见 coverage v1.1）
- Non-goals：白盒/单测/构建门禁（②与工程闸门职责）；生产上线/提审/push（用户）；真机项（用户 L3 清单 §21 执行，H-04 禁代填）；MA7 逐点口径（需求侧裁定中，③按 F-04 现行「一条参考线」口径测）；B14/B17（主理人裁定延后 T-006，注释/原型演示器非验收对象）；业务代码修改（缺陷经用户转交②）
- E14 全量清空「部分失败」UI 运行态：automator mock 互斥（removeStorage 函数 mock 与 showModal mock 互斥，②已证），单测 CR-009A 两用例兜底 → 列**条件项**（project-021；v1.1 注：Q-T-01 已解除——run02 批1 发现并经主理人授权的 OBS-9 路径〔应用上下文键名分支注入×IDE mock 共存〕于 run04 解锁执行，project-021 PASS 终态）

## 三档与采信计划

| AC/断言族、P-ID | 档：抽样/补测/③独有 | ③选中TC | 未选TC及理由 | ②证据路径/原版本/当前适用性 | 采信审核人 |
|---|---|---|---|---|---|
| F9.1 冷启动/无 tabBar/底栏两键（expiry） | 抽样重验 | project-001、expiry-001 | — | qa-batch1 TC-205 前置/TC-201/202（9b19494）；qa-batch2 A1（4f3c565）；l2-smoke C7（8e2ab07 终态 18/18）| 主理人（验得真） |
| F9.2/A24/A31 内容顺序/7日条 | 抽样重验 | project-005 | — | qa-batch1 TC-206~208 视觉+静态（375×2+390×2 目视） | 同上 |
| F9.7/A16/A17 四快捷/来源返回 | 抽样重验 | project-003 | — | qa-batch1 TC-203/204a（204b 胶囊点击 NOT-RUN→条件项） | 同上 |
| F9.8/A5/A12~A15 抽屉 | 抽样重验（F17 修复回归必测） | project-002、project-011 | project-011 连点未选：②qa-batch1 A20 运行态证据完整适用 | qa-batch1 TC-210/A20；fix-qa2 f17-drawer-post（2484ae8 修复轮） | 同上 |
| F9.3/A25~A27 聚合口径 | 抽样重验 | project-006/007/008/009 | — | qa-batch1 TC-210 种子数值断言（10+20分/10000分/50分等） | 同上 |
| F9.4/A28 查看按钮 | 抽样重验 | project-004 | — | qa-batch1 TC-210b 四按钮 | 同上 |
| F9.5/A29/A30 失败态/现算 | 抽样重验 | project-010、project-023（闭环③独有） | — | qa-batch1 TC-205（坏待办键注入+冷启动） | 同上 |
| A20 连点 | 采信候选（未选） | — | project-011 | qa-batch1 A20（连点开关/关闭/快捷不叠加） | 主理人批前核原 run 件 |
| 4.4.4/F-07 v4→v5 迁移 | **补测**（模拟器端到端②NOT-RUN） | project-012 | — | qa-batch0 TC-114 NOT-RUN（Node 桩逻辑层 M1~M11 PASS≠模拟器端到端）；l2-smoke C7 仅覆盖 defaultTool 重放链 | 主理人 |
| data-model §5.2 降级往返 | 采信候选（未选） | — | project-013 | qa-batch1 B 项 TC-209（隔离副本 v4 代码写回→v5 读残留丢弃，双段） | 主理人批前核原 run 件 |
| D-210 设置中心分组/focus | 抽样重验 | project-014 | — | t004 smoke-1（focus 6/6）/smoke-2（97c4ee7）；qa-batch2 E13/F15 | 主理人 |
| F-05-AC-10 来源返回（expiry） | 抽样重验 | project-015 | — | qa-batch2 A1（设置→focus=expiry→返回保活） | 同上 |
| todo F-07-AC-09/12 来源返回 | 抽样重验 | project-016 | — | t004 smoke-3（来源返回带状态） | 同上 |
| 子页返回中心再回来源 | 抽样重验 | project-017 | — | t004 smoke-2/4/5（chips 子页+入口接线） | 同上 |
| expiry F-07-AC-02/03/04/05/12、todo F-07-AC-03/05/08 备份契约 | 抽样重验（UI 主断言③实测；存储侧②证据作补充不计采信） | project-018 | — | qa-batch0 export-contract 5/5+v4 e2e（Node 桩）；t004 check-export-backup-contract 22/22 | 主理人 |
| F-05-AC-11/13、F-07-AC-13 清空取消/失败 | 抽样重验 | project-020 | — | qa-batch0 AC-13/14 存储侧；fix-wf3 R-2（幂等复查） | 同上 |
| F-05-AC-12/F-07-AC-14、todo F-07-AC-14、weight F-07-AC-19 清空成功+会话失效 | 抽样重验（R-1/BUG-QA2-2 修复链回归必测） | project-019 | — | fix-wf3 sim/verify-r1（三页表单失效）+verify-r2；fix-qa2 bug2-todo-post | 同上 |
| R-3 部分失败分支 UI | 条件项（补测，环境受限） | project-021 | — | 单测 CR-009A 两用例（failures 点名/幂等）；UI 运行态②mock 互斥未驱动 | 主理人（问用户） |
| expiry F-07-AC-07/DoD52 导出隐私授权 | 抽样重验 | project-022 | — | wf3-security 静态 PASS（agreePrivacyAuthorization+requirePrivacyAuthorize 前置）；运行态③补 | 主理人 |
| expiry F-01-AC-11 筛选空态 | 抽样重验 | expiry-002/003 | — | qa-batch2 A4-1（摘要）；wf3-correct AC 抽查（静态） | 同上 |
| expiry F-01-AC-12/F-04-AC-05 删分类 | 未选（无②运行态证据） | — | expiry-004：round-2 候选 | wf3-correct 静态 PASS；minicheck 守卫 | — |
| expiry F-01-AC-13 已处理开关 | **补测**（②业务态未造，仅位置已验） | expiry-005 | — | qa-batch2 A4-3 位置 PASS/业务态方法受限 | 主理人 |
| expiry F-02-AC-25 提示条 | 抽样重验（BUG-QA2-1 修复回归必测） | expiry-006/007 | — | qa-batch2 A4-2 非连续 PASS；fix-qa2 bug1-expiry-post | 同上 |
| expiry F-03-AC-03 编辑回详情 | 抽样重验 | expiry-008 | — | qa-batch2 A3 两轮（同 id i_mwfpc2zpyqoe） | 同上 |
| expiry F-03-AC-04/05 删除（关键状态迁移） | 抽样重验 | expiry-009 | — | wf3-correct 静态+单测 | 同上 |
| expiry F-03-AC-06 日期无效 | 未选（无②运行态） | — | expiry-010：round-2 候选 | wf3-correct 静态；单测 | — |
| expiry F-04-AC-03/05 分类弹层/删空分类 | 未选 | — | expiry-004/011：round-2 候选 | 同 F-01-AC-12 | — |
| expiry F-06-AC-06 提醒空态 | 采信候选（未选，静态守卫证据） | — | expiry-012 | minicheck F-06-AC-06 正钉+负向（188 项闸）+wf3-correct 静态 | 主理人批前核对 |
| ledger D-200 首页族 | 抽样重验 | ledger-001 | — | t-ledger-001 运行态+六闸 622/622；qa-batch1 A25 | 主理人 |
| ledger F-02 保存/金额边界 | 抽样重验 | ledger-002 | — | t-ledger-001；qa-batch2 F16 真实入口重灌 | 同上 |
| ledger D-206 备注弹窗五情形 | 抽样重验（②真机 9 截图） | ledger-003 | — | t-ledger-001 真机 9 截图五情形全过 | 同上 |
| ledger F-02-AC-20/F-01-AC-12 编辑回详情 | 抽样重验 | ledger-004 | — | wf3-correct 静态 PASS；t-ledger-001 | 同上 |
| ledger F-01-AC-10/13 删除 | 抽样重验 | ledger-005 | — | wf3-correct；t-ledger-001 删除回来源 | 同上 |
| ledger D-201/F-05-AC-08/13 统计边界 | 抽样重验 | ledger-006 | — | qa-batch2 B5 三情形运行态 | 同上 |
| ledger stats 修复回归（占比卡/trendTitle/长金额） | 抽样重验 | ledger-007 | — | qa-batch2 B6；t-ledger-001 修复前截图+护栏 | 同上 |
| ledger F-02-AC-21/F-06-AC-11/13 去设置保活 | 抽样重验 | ledger-008 | — | qa-batch1 TC-203（navigateTo 兜底口径） | 同上 |
| ledger F-06-AC-07/08/12 模块级清空 | 抽样重验（R-1 修复回归必测） | ledger-009/011 | — | wf3-verdict AD-01（fix-wf3 verify-ledger-module）；wf3-security 静态 | 同上 |
| ledger B3 两行 | 未选 | — | ledger-010：round-2 候选 | t-ledger-001 实现+六闸；qa-batch2 F15 部分 | — |
| todo F-01-AC-15/16 草稿/重新开始 | 抽样重验 | todo-002 | — | qa-batch2 C8（mock showModal 两分支） | 主理人 |
| todo F-01-AC-17 编辑隔离 | 采信候选（未选） | — | todo-003 | t-todo-001 单测（t-todo-001-pages.test.js Node 页面级） | 主理人批前核对 |
| todo F-01-AC-20 保存失败/对象消失 | 抽样重验 | todo-004 | — | t-todo-001 单测；minicheck export 页禁写锚 | 同上 |
| todo D-207/F-01-AC-21/F-02-AC-17 居中 | 抽样重验+③独有 375 视口 | todo-005、project-024 | — | qa-batch2 390 实测左右留白 103px 相等；t-todo-001 居中实测 | 同上 |
| todo F-02-AC-13 筛选空态 | 未选 | — | todo-006：round-2 候选 | t-todo-001 | — |
| todo F-07-AC-01/02/05/08 导出 | 抽样重验 | todo-007 | — | qa-batch0 契约；t-todo-001 导出四路径；wf3-security 隐私前置 | 同上 |
| todo F-07-AC-04/10 清空待办（BUG-QA2-2 回归） | 抽样重验 | todo-008 | — | fix-qa2 bug2-todo-post（栈外草稿失效）+护栏 3 条 | 同上 |
| todo F-07-AC-11 清除已完成 | 采信候选（未选） | — | todo-009 | t-todo-001 单测（含清除损坏数据链路） | 主理人批前核对 |
| R-2 清空待办空库幂等 | 抽样重验（修复回归必测） | todo-010 | — | fix-wf3 sim/verify-r2（置灰/不弹框/幂等成功）+护栏 3 条 | 同上 |
| todo F-01-AC-07/D-168 权限三件套 | 未选（②仅静态证据） | — | todo-011：round-2 候选（mock authorize 拒绝可驱动） | wf3-security 静态 PASS | — |
| weight F-02-AC-12/13/14/15 记一次闭环 | 抽样重验 | weight-001 | — | t-weight-001 手点 19 步 18 图；qa-batch2 F16 | 主理人 |
| weight F-02-AC-11 单位切换 | 抽样重验 | weight-002 | — | t-weight-001 单测+手点 | 同上 |
| weight F-04 MA7 呈现（BUG-QA2-4 回归） | 抽样重验 | weight-003 | — | fix-qa2 bug4-weight-stats-post（legend+虚线）+护栏 4 点 | 同上 |
| weight F-04-AC-10/11/16/17/18 趋势 | 抽样重验 | weight-004 | — | t-weight-001 单测+手点 | 同上 |
| weight 空态设置入口（B4 补齐） | 抽样重验 | weight-005 | — | t004 smoke-5；t-weight-001 | 同上 |
| weight F-05-AC-15/16 目标草稿 | 采信候选（未选） | — | weight-006 | t-weight-001 单测（targetDirty/convertTargetDraft） | 主理人批前核对 |
| weight F-07-AC-14/17 设置返回 | 抽样重验 | weight-007 | — | t-weight-001 手点；t004 | 同上 |
| kit F-01 目录/搜索/新 IA 兼容 | 抽样重验（②10/10 全绿→③抽 3） | kit-001 | 其余 7 工具页采信②回归证据（本轮不重跑） | kit/kit-regression-summary（97c4ee7，10/10+console 零 error） | 主理人批前核对 |
| 375×812 视口（多模块） | **③独有**（需用户 IDE 切机型配合） | project-024（+todo-005 联动） | — | ②L3 未验（CLI 无机型切换） | 主理人 |
| 跨模块闭环写→重算 | **③独有** | project-023 | — | ②分模块证据不拼闭环 | 主理人 |

- 抽样总体：②有完整运行态/静态适用证据的 PASS 断言集（qa-batch0 14+qa-batch1 21+qa-batch2 12+fix-qa2/fix-wf3 pre-post+t-kit 10/10+t-* 单测与手点）
- 分层与比例：P0/P1 全选（53/53）；P2 按风险抽：高风险补测项全选（expiry-005），低风险 6 条采信候选+6 条 round-2 候选；kit 10 页抽 3（30%，代表媒体型/文本型/静态型三类）
- 选择理由：core 深度=主链路+P0/P1+高风险负向/权限/关键状态；②证据完整且版本适用（8e2ab07 终态链内）的低风险项允许采信，③不重复全跑
- 样本失败扩测范围与触发：任一样本 FAIL → 撤销同模块/同角色/共同依赖（storage/设置中心/抽屉导航）的待采信状态，扩大到同影响面全集；影响不明扩到该抽样组全量（该模块全部未选项转必测），记录决定（执行注：weight-007 FAIL 已核与 weight-006 采信面不相交，无采信撤销；扩测处置见 coverage v1.1）
- 引用②证据不生成③PASS；采信与实测分列。门禁遵循 `/Users/LXH/.zcode/skills/fused-mp-test-team/references/evidence.md`（本轮 7 组采信已于 2026-11-15 批核生效，落行见 coverage v1.1）

## 主理人口径裁决登记（v1.1 新增）

> 执行期主理人裁定，设计师登记入档；影响判据口径，不改变 TC 集本身。

1. **裁决①：375×812 视口判据口径**（主理人 2026-11-15 配合轮四项裁决之一，见 state.md last_completed 与 run06 预检披露）——「375×812=机型分辨率」：**windowWidth=375 为有效判据**；windowHeight=屏幕高−状态栏 47−导航栏 44 为**结构性常量**，任何机型不可满足字面 812（配合轮实测：用户切 iPhone 12/13 mini，screenWidth/Height=375×812、windowWidth=375、windowHeight=721=812−47−44；前四轮 390×844 机型 windowHeight 同构=753）。project-024/todo-005 按 375 宽窄屏视口判定成立（run06 19/19 必需断言 PASS；判据字面偏差已在 run06 如实登记备查）。
2. **裁决②：Q-T-04（金额 0 提示文案）已裁定关闭**（用户 2026-11-15：「记账金额输0提示范围就行」=认可 B1.3 口径，见 state.md 未决Q-ID 节）——ledger-002-D 实测「金额要在 0.01 ~ 9,999,999.99 之间」（0 判为超范围而非空值，与 B1.3 及②单测 `ledger.test.js`「0 元与超上限都拒绝」一致）**不记缺陷**；AC F-02-AC-06 字面表述微调留①下一周期顺手改，③仅登记。
3. **随附状态更新**：Q-T-01（部分失败 UI 态）**已解除**——run02 发现 OBS-9 候选路径（应用上下文键名分支注入与 IDE mock 可共存），经主理人授权后 project-021 于 run04 解锁执行 PASS；Q-T-03（工程隔离方式）**已裁定**——直用 `miniprogram/` 真实工程（单栈）；Q-T-02（胶囊点击）**维持未答复**→该断言 NOT-RUN 登记于 N/A 清单，候选入用户配合清单。

## 风险与用例安排

| TC/AC/P | 用例优先级P0-P3 | 必需/可选 | 风险高/中/低及依据 | 冒烟 | 依赖TC/对象 | 席位/轮次 |
|---|---|---|---|---|---|---|
| project-001 冷启动/退役 | P0 | 必需 | 高：IA 原子切换入口（D-186/D-213），错则全局导航崩 | 是 | 无 | 小程序席·smoke |
| project-002 抽屉五入口+F17 | P0 | 必需 | 高：五模块唯一管理入口；F17 样式修复回归 | 是 | 001 | 同上 |
| project-003 四快捷直达 | P0 | 必需 | 高：最短记录闭环入口（A16/A17） | 是 | 001 | 同上 |
| project-004 四查看按钮 | P1 | 必需 | 中：下钻落点与旧筛选反例（A28） | 否 | 001 | round-1 |
| project-005 内容块顺序 | P1 | 必需 | 中：越界块（7日条/全部物品）不渲染（A24/A31） | 否 | 001 | round-1 |
| project-006~009 聚合四卡 | P1×4 | 必需 | 高：口径错误=总览说谎（A25~A27/物品行）；整数分/单位换算边界 | 否 | 001+各模块种子 | round-1 |
| project-010 单卡失败态 | P0 | 必需 | 高：故障不伪装 0（A29），隐私/如实铁律 | 否 | 001+坏键注入 | round-1 |
| project-011 连点 | P2 | 可选 | 低：②A20 证据适用 | 否 | 002 | 未选（采信候选） |
| project-012 v4→v5 模拟器端到端 | P0 | 必需 | 高：数据迁移损毁不可逆；②模拟器端到端 NOT-RUN | 是 | 无（先于其他种子） | smoke |
| project-013 降级往返 | P2 | 可选 | 低：②TC-209 隔离副本证据适用 | 否 | 012 | 未选（采信候选） |
| project-014 设置中心分组/focus | P0 | 必需 | 高：D-210 单一中心；focus 容错 | 否 | 001 | round-1 |
| project-015/016/017 来源返回×3 | P1×3 | 必需 | 高：草稿/筛选丢失=用户数据感知丢失 | 否 | 014 | round-1 |
| project-018 App 备份契约 | P0 | 必需 | 高：密钥出设备=隐私事故（F-07-AC-05）；12 键完整性 | 是 | 014 | smoke |
| project-019 全量清空成功 | P0 | 必需 | 高：R-1/BUG-QA2-2 修复链+四模块空态+会话失效 | 否 | 018（同轮后段） | round-1 |
| project-020 清空取消/失败 | P0 | 必需 | 高：失败谎报=隐私承诺违背 | 否 | 019 | round-1 |
| project-021 部分失败 UI（条件项） | P1 | 条件必需 | 中：mock 互斥；单测 CR-009A 兜底 | 否 | 019 | 条件解除后（已解除，run04 执行 PASS） |
| project-022 导出隐私授权 | P1 | 必需 | 高：v1.0 隐私链路唯一执行点（DoD 52） | 否 | 018 | round-1 |
| project-023 跨模块闭环（③独有） | P0 | 必需 | 高：②分模块证据不拼闭环 | 否 | 001+四模块种子 | round-2 |
| project-024 375×812 视口（③独有-用户配合） | P1 | 必需（需配合） | 中：非功能约束+F17/居中断言的窄屏边界 | 否 | 用户切机型窗口 | 配合轮 |
| expiry-001 底栏两键 | P0 | 必需 | 高：ov-tabbar XPath 穿透链（A1） | 是 | project-001 | smoke |
| expiry-002/003 筛选摘要/空态 | P1 | 必需 | 中：F-01-AC-11 主断言 | 否 | 001 | round-1 |
| expiry-004 删分类 | P2 | 可选 | 低：静态+守卫证据 | 否 | — | 未选（round-2 候选） |
| expiry-005 已处理开关业务态 | P2 | 必需（补测） | 中：②业务态未造；入口位置已验 | 否 | 造已处理物品 | round-1（补测档） |
| expiry-006/007 提示条两路径 | P1/P0 | 必需 | 高：BUG-QA2-1 修复回归（连续路径） | 否 | 筛选态物品 | round-1 |
| expiry-008 编辑回详情 | P1 | 必需 | 中：A3 抽样重验 | 否 | 物品 id | round-1 |
| expiry-009 删除回来源/失败 | P1 | 必需 | 高：删除=不可逆操作+状态迁移 | 否 | 008 | round-1 |
| expiry-010 日期无效 | P2 | 可选 | 低：静态+单测 | 否 | — | 未选（round-2 候选） |
| expiry-011 分类弹层负向 | P2 | 可选 | 低 | 否 | — | 未选（round-2 候选） |
| expiry-012 提醒空态 | P2 | 可选 | 低：minicheck 正钉+负向守卫 | 否 | — | 未选（采信候选） |
| ledger-001 首页摘要族 | P0 | 必需 | 高：D-200 全族主链 | 否 | 账目种子 | round-1 |
| ledger-002 记一笔+边界 | P0 | 必需 | 高：写闭环+金额负向 | 是 | 001 | smoke |
| ledger-003 备注弹窗五情形 | P1 | 必需 | 中：②真机 9 截图重验 | 否 | 002 | round-1 |
| ledger-004 编辑回详情 | P1 | 必需 | 中 | 否 | 002 | round-1 |
| ledger-005 删除回来源 | P1 | 必需 | 高：全库仅 1 笔→全空态链 | 否 | 004 | round-1 |
| ledger-006 D-201 三情形 | P0 | 必需 | 高：统计边界=月份谎报风险 | 否 | 跨月种子 | round-1 |
| ledger-007 stats 修复回归 | P1 | 必需 | 中：两基线缺陷修复（wx:if 链/trendTitle） | 否 | 006 | round-1 |
| ledger-008 去设置保活 | P1 | 必需 | 高：表单丢失感知 | 否 | 002 | round-1 |
| ledger-009 模块级清空 | P0 | 必需 | 高：范围隔离（不清他模块/密钥）+0 条禁用+失败如实 | 否 | 账目种子 | round-1 |
| ledger-010 B3 两行 | P2 | 可选 | 低：信息如实展示 | 否 | — | 未选（round-2 候选） |
| ledger-011 R-1 模块清空失效 | P1 | 必需 | 高：修复回归（表单/识别临时态失效） | 否 | 009 | round-1 |
| todo-001 新增闭环 | P0 | 必需 | 高：最短写闭环 | 是 | 无 | smoke |
| todo-002 草稿/重新开始 | P1 | 必需 | 高：C8 重验+草稿铁律 | 否 | 001 | round-1 |
| todo-003 编辑隔离 | P2 | 可选 | 低：单测证据 | 否 | — | 未选（采信候选） |
| todo-004 保存失败/对象消失 | P1 | 必需 | 高：界面不说谎 | 否 | 001 | round-1 |
| todo-005 居中（含 375） | P1 | 必需 | 中：用户报告过的对齐缺陷（D-207） | 否 | project-024 联动 | 配合轮 |
| todo-006 筛选空态 | P2 | 可选 | 低 | 否 | — | 未选（round-2 候选） |
| todo-007 导出四路径 | P0 | 必需 | 高：数据出口+密钥铁律 | 否 | 001 | round-1 |
| todo-008 清空待办（BUG-QA2-2） | P0 | 必需 | 高：修复回归+栈外草稿 | 否 | 002 | round-1 |
| todo-009 清除已完成 | P2 | 可选 | 低：单测证据 | 否 | — | 未选（采信候选） |
| todo-010 R-2 空库幂等 | P1 | 必需 | 高：修复回归（不谎报） | 否 | 008 | round-1 |
| todo-011 权限三件套 | P2 | 可选 | 中：②仅静态；mock 可驱动 | 否 | — | 未选（round-2 候选） |
| weight-001 记一次闭环 | P0 | 必需 | 高：写闭环+同日/未来边界 | 是 | 无 | smoke |
| weight-002 单位切换确认 | P1 | 必需 | 中：数值语义保护 | 否 | 001 | round-1 |
| weight-003 MA7 回归 | P0 | 必需 | 高：BUG-QA2-4 修复回归（视觉+数据） | 否 | 多条种子 | round-1 |
| weight-004 趋势窗口 | P1 | 必需 | 中：口径边界 | 否 | 003 | round-1 |
| weight-005 空态设置入口 | P1 | 必需 | 中：B4 缺口补齐验收 | 否 | 清空体重数据 | round-1 |
| weight-006 目标草稿 | P2 | 可选 | 低：单测证据 | 否 | — | 未选（采信候选） |
| weight-007 设置返回保窗口 | P1 | 必需 | 高：F-07-AC-14 来源返回 | 否 | 004 | round-1 |
| kit-001 百宝箱抽样回归 | P1 | 必需 | 中：新 IA 兼容代表验证 | 是 | project-002 | smoke |

- 权限/隐私专项（无资金/多租户；单机无账号）：绑定 F-07-AC-05（密钥不导出）、F-07-AC-07/DoD52（隐私授权按钮）、F-06-AC-07/08（模块清空范围）、S-1（kit 剪贴板前置，周期外既有→探索观察，不编号 TC）
- 阶段计划：planning（本套）→ smoke（10 条冒烟；出口=适用必需项 PASS 后放行 round-1）→ round-1（必测主体 44 条）→ round-2（③独有闭环+FAIL 扩测+探索+配合轮 375×812）→ fix/regress（缺陷经用户转交②后回归）→ 裁决（判得明三态）
- 探索性会话（不编号 TC）：OBS-1（空态文案与 fab 重叠）、OBS-2（详情环心大小字重复）、S-1（kit 剪贴板隐私前置观察）、D12（缩略图 X 轴口径观察，需求侧）；记录范围/时间/置信度

## 环境、资源与预检

- 环境ID/负责人：本机 macOS（darwin 27.0.0 arm64）+ 微信开发者工具（进程在跑、项目窗口未开、9420 未监听——②交接待态）；③小程序执行席 open_project_window 后独占；wechatide CLI v0.3.11 skill-call（clientName=ZCode，loginExpired=false，versionRelation=equal，cliTokenRequired=false；本会话无微信 MCP→走 CLI）；Node + miniprogram-automator 0.13.0（②已用 XPath 穿透 ov-tabbar）
- 模式/Mock 实际值（执行档登记后生效）：业务逻辑/存储真实（模拟器 wx storage）；确认弹窗=mockWxMethod('showModal')（②口径：真实弹窗挂起会卡死 IDE modal 队列）；日期 picker=page.setData 驱动（原生控件不可注入，保存走同一校验路径）；toast=mock 捕获；语音/识图不接真实第三方（密钥边界：缺密钥态真实呈现；识别链路 mock 或列条件）；时钟注入不可用（A19→L3）
- 被测小程序版本：miniprogram/ @ e848f53；project.config.json 为 gitignored IDE 副产物不得入库
- GUI 持有者：小程序执行席单席独占串行（N=6 内 GUI 无论名额均单席）；无 Web/API 并发
- 数据与会话归属：模拟器当前数据=②交接「等效基线（expiry 1/weight 3+身高/ledger 1/todo 0）」执行期实测核对；③种子策略=脚本 setStorageSync 合成数据（前缀 E2ET-），每用例/组开头重置，收尾恢复等效基线或清空（沿用旧周期 l2-smoke 式自管；是否复制临时工程隔离由主理人执行期定——设计中仅列数据依赖与清理要求）
- 启动停止/健康检查：open_project_window→pages/overview/index→端口 9420；结束不 quit（交回主理人）；console 监听 mp.on('console'/'exception') 零 error 作为每轮健康项

| 检查 | 实际结果/证据或N/A依据 | 阻塞项及解除条件 |
|---|---|---|
| 角色账号/多用户/租户 | N/A：单机无账号（D-010 零云函数）；对象归属=本机存储键隔离 | — |
| 验证码/2FA | N/A | — |
| AppID/合法域名/构建产物/体验名单 | 开发者工具本地模拟器；无部署；识别出网仅密钥配置态 | 无阻塞 |
| wechatide 版本/登录/桌面权限/工具注册表 | v0.3.11 实测 ok（2026-11-15 04:3x 主理人） | 无阻塞 |
| 宿主原生视觉通道及基准选择状态 | fused-mp-test-visual-judge（Read 原生读图）可用；方向基准=①授权决定（D-022 暖纸/梅子紫，DD-⑥ 采用依据待关联→视觉方向断言按「与原型/令牌一致性」可测项执行，不判方向验收） | 方向验收缺口 DD-⑥ 不阻塞一致性判定 |
| 单栈/服务占用/实际部署与源码对应 | 无 Docker/服务栈；开发者工具单 GUI 串行 | 无阻塞 |
| 支付/回调/第三方 | N/A（无支付）；识别第三方=mock 边界（同②）；真机语音/分享→用户 L3 | — |
| 375×812 机型切换 | CLI/automator 无机型切换（②已证）；**需用户 IDE 人工切机型配合**③截图判定 | 解除=用户配合窗口（主理人协调）——已解除：用户 2026-11-15 切 iPhone 12/13 mini 配合完成（run06），判据口径按主理人裁决① |
| 部分失败 UI 驱动 | automator mock 互斥（②已证 removeStorage×showModal） | 解除=用户人工构造 或 IDE/automator 修复（Q-T-01）——已解除：OBS-9 应用上下文注入路径（run04） |
| 原生胶囊点击（A17/TC-204b 类） | 平台层 automator 不可触达；机制有注释+截图依据 | 手工可验→用户配合清单候选（Q-T-02） |

## 授权与风险接受（分开记录）

| 操作/环境/目标 | 数据类别、数量/次数上限 | 还原清理方式 | 授权来源D-ID/适用状态 |
|---|---|---|---|
| 模拟器开窗/编译/自动化操作（含真实点击/setData 灌值） | 本机模拟器；合成测试数据（E2ET- 前缀） | 收尾恢复等效基线或清空；截图归档 | 执行档待计划确认时登记（设计档已获=读材料/写三件套） |
| 模拟器 wx storage 写入/清空（含全量清空真实驱动） | 仅本机模拟器存储；每用例重置 | 种子覆盖+收尾恢复/清空+落快照 | 同上 |
| 375×812 视口：用户 IDE 切机型，③截图判定 | 只读截图 | 无副作用 | 用户 2026-11-15 已确认纳入③；执行时序待协调 |
| 真机操作/提审/push/生产写入 | — | — | N/A：用户执行（H-04/L3 清单），③不代填 |

- 低优先级遗留风险接受：无新增（②残留 R-3~R-7/S-1/S-2/OBS-1/2 已登记下一周期/需求侧，③不重复接受）；R-3 部分失败分支 UI 态按条件项处理，单测证据边界如实呈现
- 计划确认来源：用户 2026-11-15（全周期/core/375×812 纳入③/N=6，C-016）
- 未决需求与影响用例（v1.1 状态更新）：Q-T-01（E14 部分失败 UI 态→project-021）**已解除**（OBS-9 路径授权，run04 PASS）；Q-T-02（原生胶囊点击/读屏类平台层验证→project-003 附带断言/todo-011 关联）**维持未答复→断言 NOT-RUN 登记**；Q-T-03（模拟器工程隔离方式）**已裁定=直用 miniprogram/ 真实工程（单栈）**；Q-T-04（金额 0 提示文案）**已裁定关闭**（见「主理人口径裁决登记」裁决②）。①既有未决（CONFIRM-01 三批/D11/D12/MA7/B14/B17）不属③阻塞：MA7 按现行口径测、B14/B17 不测（登记）、D11/D12 探索观察
