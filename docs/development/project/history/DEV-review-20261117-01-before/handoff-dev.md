# DEV-project-20261113-01 · ② 开发周期交接（handoff-dev）

- 周期：DEV-project-20261113-01（fused-mp-dev-team，D-212 授权，2026-11-13 启动）
- 需求基线：六模块需求 2026-11-06-3 / 原型 2026-11-06-4 修订1（15154 行）
- 交接基线：git commit `8e2ab07`（本文件与其后收口提交为终态）；**全部提交未 push（主理人 Git 唯一提交人，不自动 push）**
- 交付范围：IA 原子切换（今日总览第一页+左侧抽屉+四快捷，工具箱页与原生 tabBar 退役 D-186/D-213）、schema v4→v5 迁移（D-187）、统一应用设置中心（D-210，5 组 chips+`?focus=` 直达）、五模块本轮增量（D-199~D-211）、B 组需求侧回写、QA批2 补验与两轮缺陷修复
- 流程：WF1（架构/任务书冻结）→ WF2（T-001~006+五模块，五批）→ QA（批0/批1/批2）→ WF3（三审+两轮修复+评审官终审 CONDITIONAL-PASS）→ 交接（本文）

## 一、四要件核对

| 要件 | 状态 | 证据 |
|---|---|---|
| ① CR 阻塞清零 | ✅ | WF3 正确性 REVISE×2（R-1/R-2）修复轮闭环（`fix-wf3/`）；测试 REVISE（留痕）17 条转红实验闭环（`fix-wf3/mutation-red/SUMMARY.txt`）；QA批2 三 P2+F17 修复轮闭环（`fix-qa2/`）；评审官终审 `reviews/DEV-project-20261113-01/wf3-verdict.md` = **CONDITIONAL-PASS** |
| ② QA 必需验证 PASS | ✅（带边界） | QA批0（PASS 14）、批1（PASS 21）、批2（PASS 12/FAIL 2→修复轮闭环/NOT-RUN 1 归单测/L3 3）；修复后回归由修复轮运行态证据覆盖 |
| ③ 适用平台红项 PASS | ✅ | 热区 ≥44px（minicheck UX-A-01，188 项全绿）；隐私授权流/密钥出口/清空范围/信息如实——WF3 安全审查 **PASS（0 REVISE / 2 SUGGEST）** `wf3-security.md` |
| ④ AC 回链 PASS | ✅（索引见下） | 每任务 00-ac-status.md 逐 AC 对照 + QA 运行态验证；WF3 正确性席 AC 抽查 16 项 15 PASS + 1 项转 REVISE 已修复闭环 |

**终审条件 1 执行（8e2ab07 终态重跑）**：L2 冒烟 **18/18 ✅**；全量变异 **661/661 抓到 · 漏网 0 · 变异坏 0 · 锚点失配 0 ✅**（2026-11-15 主理人实跑，输出存 `tests/DEV-project-20261113-01/` 收口证据）。**CONDITIONAL-PASS 条件全部满足 → 交接定稿，周期 COMPLETE。**

## 二、AC 回链索引（逐条明细在各任务证据目录）

| 模块/任务 | AC 族 | 证据 |
|---|---|---|
| T-project-001/002（存储迁移+备份） | schema v5 M1~M11、exportBackup 契约、清空范围 | `qa-batch0/`（v4 端到端无损/零写盘/幂等/降级 17/17） |
| T-project-003（IA 切换） | F9.1~9.8、A24~A33 | `t003/` + `qa-batch1/`（PASS 21） |
| T-project-004（设置中心） | F-05-AC-10~13、F-07-AC-12~14、D-167 | `t004/`（备份契约 22/22、focus 6/6、来源返回） |
| T-expiry-001 | F-01-AC-11/12/13、F-02-AC-25、F-03-AC-03/05/06、F-04-AC-03/05、F-06-AC-06、长内容、清空后失效 | `t-expiry-001/`（AC 对照 12 需改全落地） |
| T-ledger-001 | D-200/201/206 全族、B3 两行、VIS-WALK-⑤R | `t-ledger-001/`（备注五情形/D-201 三情形） |
| T-todo-001 | F-01-AC-15~21、F-02-AC-13/16/17、F-07-AC-09~14、D-207/168 | `t-todo-001/`（居中实测/导出四路径） |
| T-weight-001 | F-07-AC-17~19、D-203/204/168、空态设置入口 | `t-weight-001/`（手点 19 步 18 图） |
| T-kit-001 | 零功能改动核对+回归 | `kit/`（十页 10/10） |
| 修复轮×2 | BUG-QA2-1/2/4、F17、R-1/R-2 | `fix-qa2/`、`fix-wf3/`（pre/post 双证据+17 转红） |

## 三、L3 / 未验证清单（解除条件）

| 项 | 原因 | 解除条件 |
|---|---|---|
| 375×812 视口截图（多模块） | CLI/automator 无机型切换 | 人工 IDE 切机型补拍（建议 ③ 或用户） |
| 真机：权限永久拒绝恢复、键盘遮挡吸底键、原生权限弹窗、分享文件面板、语音真实识别、进程级冷启动落点、最低基础库 catch 回退（S-2） | 模拟器能力边界 | 用户 L3 真机清单（清单 §21，L66×7 + 本轮新增项） |
| E14 全量清空「部分失败」UI 运行态 | automator mock 互斥（9 变体验证） | 单测覆盖 CR-009A 两用例；如需 UI 态留人工构造 |
| MA7 逐点移动平均 vs 一条参考线 | F-04/原型口径为参考线，若需求侧要逐点曲线 | 需求侧裁定后回 ② |

## 四、残留与下一周期清单（非阻塞，均已登记）

- **正确性席**：R-3（部分失败分支不失效会话态，SUGGEST）、R-4/R-6/R-7（💭 提示）
- **安全席**：S-1（kit 页剪贴板隐私前置，周期外既有）、S-2（低基础库回退，L3 确认）
- **测试席**：SUGGEST-1（fix-qa2 收尾脚本无输出+cleanup 残留 1 件登记）、SUGGEST-3/4（x>0 假红风险提示、修复轮闸门留痕习惯；**SUGGEST-4「final 命名歧义」2026-11-16 已收口**——`tests/DEV-project-20261113-01/README.md` 勘误加注指路真终态证据，wf3-verdict 勘误裁决+③ credit-audit §三.1 同指）、💭-1
- **观察项**（2026-11-16 ③周期转交确认，不立缺陷）：OBS-1（expiry 空态首屏 fab 遮挡说明文字，三重证据 `docs/testing/cycles/TEST-project-20261115-01/rounds/round-2/results-mini-20261115-05.md`——**是否处置待①定口径，①裁定后归②改布局**）、OBS-2（expiry 详情环心大小字重复/同义三行堆叠，②原「观察」经③升级「确认」，证据 `rounds/round-2/visual-judge-20261115-01.md`）、OBS-13（weight 录入页取消/保存两键零间距，margin 被 `.btn{margin:0}` 覆盖）、OBS-14（todo 撤销条 375 窄屏折行，未截断）
- **DEV-fix-20261115-01 随关单移交**（2026-11-16，周期已 CLOSED）：💭 7 条（R-C-001~003/R-T-001~004，全文 `tests/DEV-fix-20261115-01/fix-handoff.md` §五；**重点 R-T-002：t-todo 手工塞 savedScrollTop、t-ledger/t-expiry 桩仍丢回调——同款保存链路既有盲区，建议下周期推广回调式桩**）；OBS-R1-04（weight 趋势页新顶栏使页面可用高度少 44px——知悉项，现无断言受影响，后续若加「首屏可见内容行数」类断言按新布局核对）
- **需求侧裁定**：D11/D12（weight 缩略图 X 轴口径）、MA7 口径（同上表）
- **主理人裁定「下一周期」项（对评审官待核实的澄清）**：**B14**（`prototype/index.html:4204/:11221` 原型信封示意同步 D-214 生产形）与 **B17**（`prototype/core.js` + `miniprogram/utils/core.js` 6 处注释旧称谓两文件逐字节同改）——两项均在 T-006 收口时裁定延后（改动会作废全量变异基线 80 分钟成本；注释美化与原型演示器非验收对象），登记于 `9b32f2e` 提交信息与 WORKING-CONTEXT。**非未闭环缺陷**。
- **闸门强化轮候选**（与下一周期同批）：DOM-PROBE 方案乙（已标注失效保留，重锚或退役二选一）、GATE-HARDEN 3 项（mainScript 提取器/JSON 盲规则入册/内联 onclick 死引用）
- **precheck 盲区教训**（已入流程）：锚串存在≠变异可观测；改迁移链版本号时 M604/M606 须跟最后一跳挪（工具内注释已写明）

## 五、Git / 环境 / 迁移与恢复

- **提交链**（28 commits，`1a00e72`→`8e2ab07`，全部未 push）：需求收口→WF1→T-001~006+五模块→QA 批→修复轮×2→WF3 报告。交接后由用户决定 push。
- **闸门终态**：npm test **690/690** · 六闸全绿（selfcheck/minicheck 188/dod/precheck 661/verify-optimize 28/docnums）· L2 **18/18** · 全量变异 **661/661 抓到/漏网 0/失配 0**（8e2ab07 终态）
- **schema v4→v5**：单向迁移（load 时），v4 快照端到端无损验证在案（QA批0）；降级读白名单丢弃 defaultTool 键（写回残留已验 QA批1）；无回滚需求
- **模拟器**：开发者工具开窗、pages/overview/index、端口 9420、未 quit；数据等效基线（expiry 1/weight 3+身高/ledger 1/todo 0）
- **环境**：Node/wechatide CLI v0.3.11（clientName ZCode）；XPath 穿透走 node 端 miniprogram-automator；`miniprogram/project.config.json` 为 gitignored IDE 副产物不得入库

## 六、上线与验收边界

- **生产上线/提审/push：由用户执行**，agent 不代填任何提审材料
- **默认下一站：③ fused-mp-test-team 独立验收，由用户发起**（本交接不自动启动）；已验证据可被 ③ 有据采信（各任务证据目录齐备）
- L3 真机清单执行人：用户（清单见 `docs/testing/`）

— 主理人（办得成）签署；WF3 三审报告与评审官终审为本交接的专业判定依据。
