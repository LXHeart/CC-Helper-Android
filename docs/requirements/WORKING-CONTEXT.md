# 工作共识（WORKING-CONTEXT）

- 适用项目：CC Helper（微信小程序工具箱：保质期管家 expiry + kit 百宝箱/ledger 记账/todo 待办/weight 瘦了么）· 项目根 `/Users/LXH/claude/CC Helper`
- 当前主题：**C-006 IA 重构变更轮（D-185~D-187：去倒计时占位 / 今日总览=冷启动第一页含五入口〔百宝箱一行合并卡〕/ 设默认工具全量移除）**（2026-11-03 深夜；cycle `2026-11-03-overall-review` 延续。规格六模块 + L3 + 主原型 2026-11-03-7〔3550→3427〕+ 闸门脚本 5 文件改写 + 13 死变异重锚全部落地，**六闸全 exit 0**；round-5 评审收口（唯一 REVISE 已修、五维其余 PASS）；40 文件未 commit——沿用户「先不提交」口径待授权）。前序：C-004/C-005 收口、CONFIRM-01 三批清单待答、cycle 主体已推送（0775a01 → origin/main）。上一主题「文档迁移与整理」已收口并合入 main（`git log` 42abf8c + 6af0c60）。
- **侧聊中继（2026-11-03，用户放行）**：用户两条新需求交**主对话**承办——①**去掉倒计时模块**；②**页面重构：「今日总览」设为进小程序的第一页**，记账 / 待办 / 瘦了么 / 保质期四模块入口在今日总览中俱备，并**设法把百宝箱（kit）也放进今日总览**（涉 ADR-001 导航层级 D-027、D-169 固定排序含倒计时、KIT-B1~B3「目录不进 core.TOOLS / 合并一张卡 / 不可设默认」架构边界——影响面归分析师先行）。**分析师现在即可派全新代理续接**（用户侧聊授权；沿既有教训——旧代理配额耗尽一律不续，派全新）。本侧聊未动任何需求 / 原型 / 台账文件，仅此中继行。
- 建立批次：批 A（2026-11-02）；批 C #53 更新映射；**批 E 末（2026-11-02）更新到迁移后终态**：全部目标路径已落位（本席 `ls/find/test -e` 实测）、台账串行追加至 D-163、未决表并入批 B–E 各席登记项。快照时点见「活动任务检查点」。

## 项目与恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC Helper` |
| ① 需求团包根 | `/Users/LXH/.zcode/skills/fused-mp-req-team` |
| ② 开发团包根 | `/Users/LXH/.zcode/skills/fused-mp-dev-team` |
| ③ 测试团包根 | `/Users/LXH/.zcode/skills/fused-mp-test-team` |
| context_path | 本文件 `docs/requirements/WORKING-CONTEXT.md` |
| decision_log_path | `docs/requirements/history/decisions.md`（D-001 起，批 A 建立 148 条，批 E 末追加 D-149~D-163，迁移后直接写入 D-164 起，现 187 条〔D-182~D-184 = C-004；D-185~D-187 = C-006 IA 重构三件：去倒计时/今日总览第一页/设默认移除〕） |
| conversation_log_path | `docs/requirements/history/conversations/`（迁移：`2026-11-01-doc-migration.md`；整体梳理评审与 A 档：`2026-11-03-overall-review.md`） |
| 术语表 | `docs/requirements/GLOSSARY.md`（**已落位**·批 C，`wc -l` 801 行） |
| 回滚依据 | `.zcode/doc-migration/backup-2026-11-01/`（目录备份；**无 git 级回滚**——D-004/Q2 用户未授权 commit） |

## ②③接入映射（handoff-contract 规范字段）

### 逐模块映射（六模块）

| 模块 | requirements_path | requirements_handoff_path | prototype_path | design_direction_path | design_tokens_path | platform_risks_path |
|---|---|---|---|---|---|---|
| expiry | `docs/requirements/expiry/prd.md`（**已落位**·批 C：拆分自 `docs/PRD.md`，r66 稿 3473 行；F1–F7→`requirements/F-01…F-07.md` 7 份已落位，合计 59 AC；§12/DoD107–122 保留加归属指针 D-003；§16.2 行式冻结 D-009） | `docs/requirements/expiry/handoff.md`（**已落位**·批 C #53 新建，头部直落 prototype/design/platform 指针） | `prototype/index.html`（仓库根工程入口，**已落位**——规范允许既有工程沿用原入口；另 `prototype/core.js`、`prototype/dist/`） | `docs/requirements/project/prototypes/design-direction.md`（项目级权威，expiry 无模块级副本；**已落位**·批 C，选择状态「授权决定（待关联）」） | `docs/requirements/project/prototypes/design-tokens.md`（同左，**已落位**·批 C；PRD §8.1 为对账锚） | `docs/requirements/expiry/platform-risks.md`（**已落位**·批 C：原 `docs/官方口径台账.md` 已迁入，17 条 OF/U 结构不动；修订流水 `expiry/history/platform-changes.md`） |
| project | `docs/requirements/project/prd.md`（**已落位**·批 C 拆分新建 205 行：PRD §4.4/§5.8/§5.9/§4.1 P7·P36 + ADR-001 规格；专项 `requirements/F-01-原型优化-暖纸调性与今日总览.md` 已落位） | `docs/requirements/project/handoff.md`（**已落位**·批 C #53 新建）；`research.md`（**已落位**·批 C #53，sample HTML 外部参考指针登记） | 仓库根主原型 `prototype/index.html` ＋ `docs/requirements/project/prototypes/ux-spec.md`（**已落位**·批 C，1633 行：原 `docs/design/03-体验规范.md`，**minicheck 运行时解析、格式逐字不动**；tools/ 读取路径同步归批 E） | `docs/requirements/project/prototypes/design-direction.md`（**已落位**·批 C，43 行：设计系统 §0–§1+01 提案结论指针；视觉验证 NOT-VERIFIED，6 未决项） | `docs/requirements/project/prototypes/design-tokens.md`（**已落位**·批 C 合并生成 1596 行：设计系统 §2–§7 主源+03-视觉定稿有效部分；项目级唯一权威；两端 71 令牌 equal 实测） | `docs/requirements/project/platform-risks.md`（**已落位**·批 C 新建 181 行：体验规范 §3.4/§3.5/§4+设计系统 §7.3 P1–P8+B2 H7/H9；**H7 现状冲突待用户拍板**） |
| kit | `docs/requirements/kit/prd.md`（**已落位**·批 B 整理） | `docs/requirements/kit/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-kit`；模块 `prototypes/prototype.html` 已退役 git rm，`prototypes/core.js` 闸门绑定**原位不动**、全文已内联进主原型） | `docs/requirements/kit/prototypes/design-direction.md`（**已落位**·批 B：最小有据版，指针对接 project） | `docs/requirements/kit/prototypes/design-tokens.md`（**已落位**·批 B，**不复制令牌表**） | `docs/requirements/kit/platform-risks.md`（**已落位**·批 B：compressImage 语义待核/相册写入/canvas 4096/getRandomValues/L3 未验，标 ⏳） |
| ledger | `docs/requirements/ledger/prd.md`（**已落位**·批 B 整理） | `docs/requirements/ledger/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-ledger`；模块 `prototypes/prototype.html` 已退役 git rm） | `docs/requirements/ledger/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/ledger/prototypes/design-tokens.md`（**已落位**·批 B；支出红/收入绿/16 类色板为事实令牌登记处） | `docs/requirements/ledger/platform-risks.md`（**已落位**·批 B：真机麦克风/相册拒绝路径/request 合法域名/30s 计费） |
| todo | `docs/requirements/todo/prd.md`（**已落位**·批 B 整理） | `docs/requirements/todo/handoff.md`（**已落位**·批 B） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-todo`；模块 `prototypes/prototype.html` 已退役 git rm） | `docs/requirements/todo/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/todo/prototypes/design-tokens.md`（**已落位**·批 B，以指针对接） | `docs/requirements/todo/platform-risks.md`（**已落位**·批 B：订阅消息 T-10/隐私接口 T-13/插件边界 T-20） |
| weight | `docs/requirements/weight/prd.md`（**已落位**·批 B 整理） | `docs/requirements/weight/handoff.md`（**已落位**·批 B；**D-005/Q3 取整待拍板**登记在该文件） | `prototype/index.html`（**D-188 · 2026-11-04-1 并入主原型**，容器 `#pg-weight`；模块 `prototypes/prototype.html` 已退役 git rm，`tools/unit-assert.js` 原位） | `docs/requirements/weight/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/weight/prototypes/design-tokens.md`（**已落位**·批 B；3 个 `--wt-*` 模块令牌登记处） | `docs/requirements/weight/platform-risks.md`（**已落位**·批 B：R-1 敏感信息出网/R-3 存储格式/R-6 名字撞车） |

> 已落位=文件现存在于该路径。**批 E 后全部映射目标已落位**（批 B 四模块 → 批 C expiry/project → 批 D 项目级 handoff 与 L3 清单 → 批 E testing/development/快照与 tools 路径同步），「迁移中」标注已于批 E 末清零；各映射的版本/确认依据见各模块 handoff.md 头部。

### 项目级字段

| 字段 | 值 | 说明/依据 |
|---|---|---|
| development_root | `docs/development/`（**已落位**：批 C #51/#52 迁入 `project/history/`，批 E #56–#59 迁入 `kit/tests/{r48,r49,r50-r51}/` 与 `weight/tests/r52/`，本席 `find -type d` 实测齐全） | 现状：kit/weight 的 `tests/{r轮次}/` 验证记录（②tests 性质）与 `project/history/`（含 snapshots/ r61、r62 闸门证据；批 C 迁入的闸门基线轮次记录与变异闸技术总结两份；**`2026-11-01-工程教训摘录.md`——方案 #67/T36 批 E 遗漏未建，2026-11-03 复核发现后由本席补建**，34 条编号+2 条未编号教训逐字摘自 `.workbuddy/memory/2026-10-31.md`、另 10-29 通用教训 6 条/10-30 踩坑 6 条，引文逐行 `grep -F` 核对一致；原文留 .workbuddy）。**无②架构/契约/任务书/周期产物**（本项目零后端、无②周期）。项目级②档案统一放 `docs/development/project/history/`，与 dev 规范树 `{模块}/…` 的偏差在此登记（方案 S5） |
| development_handoff_path | **unknown** | 无②交接。理由：本项目开发走 WorkBuddy/评审轮，非 fused-mp-dev-team ②周期 |
| contract_path | **N/A** | 零后端无接口契约。评估人：fused-mp-dev-architect；依据 PRD §14 零云函数（D-010） |
| development_reviews_path | **unknown** | handoff-contract:17 定义为②评审 `docs/development/{模块}/reviews/{development_cycle}/`；本项目无②评审周期。**验证记录（tests/）不是评审产物，不得冒填**（方案 B5） |
| testing_root | `docs/testing/`（**已落位**：批 D 迁入 L3 清单+更正链、批 E #62 迁入 .e2e 全部 34 文件并删空目录，D-006；本席 `find` 实测 cycles/L3/test-plan/test-cases/coverage/history 齐全） | ⚠️ `docs/testing/L3真机验收清单.md` 是**人工真机验收执行清单：由用户执行、agent 不得代填已验**；它不是③周期 coverage 资产，**不得归档进 cycles/**（方案 §4.1 S5） |
| state_path | `docs/testing/cycles/2026-10-28-defect-fix-e2e/state.md`（**已落位**·批 E #62） | 周期已 **done**（verdict: pass，34/34；fullstack-e2e 协议） |
| development_cycle | **无关联 DEV 周期** | 该周期为 fullstack-e2e 协议自收口，无③裁决官、无②周期（cycles/report.md 已注明协议来源，批 E 新汇编） |
| legacy_code_review_path | `docs/testing/cycles/2026-10-28-defect-fix-e2e/inputs/code-review/2026-10-25-full-review-handoff.md`（**已落位**·批 E #62） | 2026-10-25 全项目审查交接（CR-001~016+R-001+B-001），保留原文件名 |
| runtime_capabilities | 见「产物与恢复指针·本会话实测」 | 迁移会话实测记录，随批次更新 |

## 个人协作偏好

| ID | 当前明确偏好 | 适用范围 | 用户依据 D/C-ID |
|---|---|---|---|
| — | 当前无登记（用户明确表达的沟通/交付/阅读偏好尚未登记；候选观察见项目习惯节） | — | — |

## 项目习惯

| ID | 当前约定 | 适用范围 | 依据 |
|---|---|---|---|
| H-01 | 编号不重编：F/AC/Q/K/T/R/O/B/L 保留原号；R-ID 三义（调研证据/产品风险/评审问题）以文件路径区分；新决定 D-ID 自 D-001 独立编号 | 全项目 | 方案 §0.3/§3.4；handoff-contract 字段语义节 |
| H-02 | 历史快照与「误述-更正链」**原文一字不改保留**（r60 纪律：「原文一字不改地保留（那是『我犯的错』的记录）」）；剥离只搬不删 | history/* | CHANGELOG r60:473-475；方案 §0.2 |
| H-03 | 「台账」为内部术语，**用户可见文案禁用** | 用户可见文案 | D-028（PRD.md:2112-2113） |
| H-04 | L3 真机验收清单**由用户执行、agent 不得代填已验** | 测试资产 | L3 清单:7-8 |
| H-05 | 测试/探针类文件**不进 `tools/`**（tools 文件数 180 被 DoD 103 守卫，防文件数漂移） | 工具放置 | D-143；现状梳理.md:167 |
| H-06 | CHANGELOG 为 v/r 双轨编号（v1.1–v2.1 需求轮 + r27–r64 实施轮）；历史条目内旧路径不追改，登记映射 | 历史流水 | 盘点 expiry-records §2-11；T30 将补头部说明段 |
| H-C01（候选观察，**未经用户确认为习惯**） | r60/r61 工程纪律三则：①L3 条数声称必须机器核对 ②新守卫必须配负向测试 ③审计器与真闸门冲突先怀疑工具 | 工程验证方法 | D-145（CHANGELOG r61:332-371） |

## 当前关键决定索引

> 全量 **187 条**见 `history/decisions.md`（D-164 起迁移后直接写入；D-182~D-184 = C-004；D-185~D-187 = C-006 IA 重构）；此处仅保留当前任务最活跃索引。

| D-ID | 生效结论简述 | 影响模块/F-ID | 权威正文位置 |
|---|---|---|---|
| D-001/D-002 | 完整迁移 + 工作区当前稿保护（绝不 reset/checkout/stash） | 全仓 | 台账一组；方案首部 |
| D-010 | 零云函数：设备直连+用户自配密钥（DoD 97 用户级约束） | 全项目架构 | expiry/prd.md §14（**已落位**·批 C） |
| D-019 | 放弃订阅消息，恢复须显式授权（#8 留未决） | expiry F-06 | 台账 D-019；expiry/prd §16.2（已落位） |
| D-022 | r65 暖纸调性定稿（梅子紫 #4d3045，身份色 12 冻结） | 全项目视觉 | project/prototypes/design-tokens.md（**已落位**·批 C） |
| D-027 | 工具箱导航层级与默认工具规则（ADR-001） | project | ADR 映射表 |
| D-076 | 扩品终局收口：13 项不做，重开须用户点名 | kit/全项目 | 台账 D-076；kit/prd §2.2（批 B T16 已登记） |
| D-077 | 记账/待办重开并已落地（「继续把记账和待办做完」） | ledger/todo | 台账 D-077 |
| D-164 | weight 取整=**四舍五入**（67.55→67.6），用户 2026-11-03 拍板，取代 D-129 截断；代码/单测/变异/原型/断言五处一致 | weight F-02 | 台账 D-164 |
| D-166 | 执行整体梳理评审 **A 档 8 条文档修正**（EX-RV-01/02/03、PJ-RV-02/03、kit R-23、weight R-21、ledger R-22）；仅改文档、行为零改动；六文档闸门 exit 0 | expiry F-01/02/04、project prd §5.9 + F-01、kit F-01、weight prd + F-03、ledger F-03/04、todo F-01/06 | 台账 D-166；各模块 requirements-changes |
| D-167~D-181 | **用户 2026-11-03 全量拍板（「全部按照你的建议来」）**：TODO-Q03 设置页区块+备份键、R22-Q01 权限三件套、TODO-Q04 以实现为准、§5.9 第 7 块、B-001 维持、#8 不恢复（§16.2 原子同步）、#21 归 v1.1、共享待办不做、H7 维持现状（B2 搁置）、VIS-01 四原型补绘暖纸（已落）、LEDGER-Q02 生产色板回写、KIT-Q05 埋点不做、VIS-02 随轮、第四组批处理（TERM-01/PRD-DIR01/ADR-F01/PRJ-HIST01/gitignore/MIG-E01/REV-01）、CONFIRM-01+L3 草案启动（KIT-Q04 留用户体验后定） | 六模块全域 | 台账逐条；round-2 复审见各模块 reviews round-2 |

## 当前未决与依赖

> 2026-11-03 全流程 + C-004 + C-005 后：原 25 行未决项中 **25 项已关闭**（20 项由 D-167~D-181、ROUND3-01/LEDGER-INC 随 round-3、L3-UX01/KIT-Q04 随 D-183/D-184、CONFIRM-01 第一批 D-182、VIS-WALK 随 round-4 视觉走查补拍批——①~④ 全收口、⑤ 部分收口）。下表只列**仍开放**项。

| Q-ID | 问题 | 前置依赖 | 影响/是否阻塞 | 下一步 |
|---|---|---|---|---|
| CONFIRM-01 | **第一批 weight 9 条已全认可（D-182）→ weight PRD v1.0 定稿。第二/三/四批清单已出齐待答（C-005）**：ledger 11 条（`ledger/handoff.md` 「CONFIRM-01 第二批」）→ todo 15 条（`todo/handoff.md` 「第三批」，#9 现状未做、认可「做」则补规格交 ②）→ kit 12 条（`kit/handoff.md` 「第四批」，Q-01 目录 29 项 + Q-02 命名「百宝箱」为核心，全认可则「未定稿」消除） | 用户逐条答「认可 / 要改」 | 三模块 PRD 定稿；不阻塞已上线功能 | 用户作答（三批可一次答齐或分批） |
| IMPL-② | **需求就绪 · 待②实现**（权威登记：`todo/handoff.md`、`weight/handoff.md` 同名节）：D-167 设置页「待办」区块 + `exportPayload` 补 `todo` 键；D-168 todo/weight 权限弹窗补「去设置」；另 `app.wxss:99` 衬线选择器组（D-179①）、miniprogram 注释内旧称谓（D-180 界外）、`kit/prototypes/core.js:15/:243` 旧称谓；**C-006 增量（D-185~D-187）**：core.TOOLS 删 countdown 行 + i18n `toolCountdown` + tools wxss 注释、`pages/tools` 删除 + app.json overview 提首 + 今日总览五入口区、defaultTool 全链移除（app.js 分流/设置页 UI/存储键/导出 schema **v4→v5 bump + 迁移**/受牵连测试 ~10 文件改写） | 用户派 fused-mp-dev-team | 用户可见行为；不阻塞需求侧 | 用户决定何时开 ② 周期 |
| TERM-01-R | 残留 1 处：`expiry/prd.md:2894` §14.2 方案 B 行「见 §16.2 #8」旧措辞被变异锚 M306 整行锁定——**主理人裁定接受残留**（指针仍解析到已决项） | 不处理 | 无 | 关闭（接受） |
| VIS-R24 | 数字字体栈跨模块未统一：weight `.num` 等宽栈 vs todo 无衬线+`tabular-nums`（设计师映射显式保留，weight design-tokens :33） | 下一视觉走查轮裁定 | 跨模块观感细节；不阻塞 | 下一视觉轮 |
| VIS-WALK-⑤R | round-4 剩余建议级：stats-income 环心金额行宽紧贴环孔内缘——**实现期留意**（不阻塞、无规格改动） | 随 ② 实现处理 | 观感细节 | ② 周期 |
| SPEC-SYNC-IA | C-006 后三份视觉稿陈旧引用未清（design-direction 工具箱 6；design-tokens 工具箱 8/倒计时 16/设默认 4；ux-spec 除头注外 工具箱 10/倒计时 2/设默认 2）+ 建议 shot_prototype 补 `05-overview-empty` 空态图 | 随 ② 后统一轮（本轮已加头注指向 D-186） | 视觉稿与现 IA 措辞漂移；不阻塞规格与闸门 | 下一文档/视觉轮 |
| A11Y-MOD | **D-189 缺口①：并入模块侧 44px 热区未按 DoD 39 复核**（并入未改模块设计；百宝箱 `.mini` 28px、`.navback` 30px 等 <44px 控件在整合原型内原样保留）；本轮已自动补 `:focus` 焦点环（DoD 59） | 各模块需求目录单独走查（ledger/todo/weight/kit） | 模块内可达性；不阻塞整合原型走查 | 下一模块走查轮 |
| PJ-R6-03/06 | round-6 建议级：① `__MERGE_NAV__.show()` 运行时 hidden 翻转**无断言无变异**（现靠截图+实点兜底）；② todo 段 `m_pad`（index.html:10938）死代码含 `String(n).pad(…)` 不存在方法、调用即 TypeError——**主理人已溯源 HEAD：原模块文件 :262 逐字同源，并入前既有、非 D-188 引入**，按「合并不改模块行为」纪律未修 | 下一闸门强化轮 / todo 模块走查轮 | 建议级；不阻塞 | 随下一轮 |
| GATE-HARDEN | **闸门强化遗留两项**（C-007 变异假绿事件产出）：① JS 侧尚无 `mainScript` 提取器——模块 JS 与主原型 JS 同处一个内联 script，JS 子串断言理论上同样可被模块模板字符串影子护住（当前四模块无同名模式，**无实际失明**）；② 「JSON 断言对 undefined 值键恒盲」规则未入册——下一个把某字段从 DB 删除的功能变更会再造 M103 式盲点（须源码级判据） | 下一闸门强化轮（随六闸改版同批） | 防御性；不阻塞当前轮 | 随下一轮 |
| DD-⑥ | 视觉方向采用依据 D-022/D-050/D-051 均「授权决定（待关联）」——用户原始答复未关联（project design-direction 未决 ⑥，round-1/2 评审均标） | 用户确认或提供原始选择证据 | 视觉方向选择证据；不阻塞 | 可随 CONFIRM-01 批次一并确认 |
| LP-02 | ledger 识图权限拒绝路径已按 D-165 实现，待 L3 真机 | 真机 | ledger F-04 | L3 真机（用户执行，清单 §21 已扩至 119 条） |
| V1.1-BOX | 归档 v1.1 项（不阻塞、不需拍板）：PRD-#21 详情页恢复提醒（D-173）、B-001 提醒-归档语义重看（D-171）、ledger F-03 语音侧规格「去设置」vs 实现差异（LP-01 真机核对后回写） | v1.1 排期 | — | v1.1 |

## 产物与恢复指针

- 主 PRD/目标子文档：`docs/requirements/expiry/prd.md`（**已落位**·批 C，3473 行；原 `docs/PRD.md` 已离位）；各模块 prd 见接入映射表
- 原型/当前交接：expiry ＋ 四模块统一=仓库根 `prototype/index.html`（**D-188 · 2026-11-04-1 整合原型**：四模块并入 `#pg-*` 容器、今日总览五入口真导航；四份模块 `prototypes/prototype.html` 已 git rm，kit `core.js`/各模块 design 文档原位保留）；交接文档=六模块 handoff.md（四工具模块批 B、expiry/project 批 C #53）+ 项目级 `docs/requirements/handoff.md`（**已落位**·批 D #54，原 `docs/现状梳理.md` 已 git mv 并清更正链）
- 视觉方向与采用依据：`docs/requirements/project/prototypes/{design-direction,design-tokens}.md`（**已落位**·批 C；采用依据 D-022/D-050/D-051 均「授权决定（待关联）」）；ux-spec 同目录已落位（minicheck 解析路径已由批 E 同步，D-149/D-151）；外部参考样例指针 `project/research.md`（批 C #53）
- 沟通与决定台账：`history/decisions.md`（D-001~D-181 + D-110/D-070 注记；D-164 起直接写入）＋ `history/conversations/2026-11-01-doc-migration.md`（迁移 C-001 起）＋ `history/conversations/2026-11-03-overall-review.md`（本轮 C-001~C-003；**C-003 含 round-3 原型师任务书全文，恢复用**）
- 已保存到：迁移 C-001、本轮 C-001~C-007（C-003 含 round-3 恢复执行记录；C-004 三件拍板 + 提交推送；C-005 剩余代理可做项全清——三批清单 + round-4 视觉走查 + WT-S1；C-006 IA 重构收口〔round-5 五维过、a823957 已提交推送〕；C-007 五原型合并收口〔2026-11-04，含四任始末/情报抢救/round-6 REVISE 已修全记录〕）；D-001~D-189；六模块 reviews round-1 + round-2（12 份）+ round-3 两份 + round-4 视觉走查一份 + round-5 IA 一份 + **round-6 合并一份**（2026-11-04，REVISE 已修）；本文件（批 A 建立 → 批 C/E → 2026-11-03 A 档 → 全流程大扫 → round-3 收口 → C-004 → C-005 → C-006 → C-007）
- 未完成同步或验证：① **迁移目标路径已全部落位**（批 E 后 `docs/` 顶层仅剩 development/reference/requirements/testing 四目录，本席 `ls` 实测；`.e2e` 已迁空删除）；② tools/ 闸门脚本路径同步**批 E 已完成**（13+1 脚本，含 T11 六处 needMini/MINI_READS、DoD 91 四处原子同步、docnums 8 条树锚重写）；③ 快闸批 E 串行实测**全部 exit 0**：selfcheck 272/272 → dod_coverage 0 阻塞（DoD 122 条）→ minicheck 184 项全绿 → mutation-precheck 661/661 锚点、0 死变异 → npm test 572/572 → verify-optimize 20 项 → t11-check 69/69（conversations :549，各席实跑）；**mutation-check 仍未跑**（任务书留批 F 统一）；④ 台账 path:line 为 2026-11-01 盘点时点锚，行号随迁移漂移以内容锚为准；⑤ D-147 悬空清单已收口：批 E T31 全仓断链扫描修复 72 处、活文档断链 0；ADR-003 前瞻链接自愈（本席 `test -e` 实测 resolves OK）；⑥ D-009 计数已更正 20+2（见台账行）
- 下一步：①用户答 CONFIRM-01 **第二/三/四批**（三批清单已出齐：ledger 11 / todo 15 / kit 12，各模块 handoff；DD-⑥ 可一并答）或开 ② 周期（IMPL-②）/ 下一视觉轮（VIS-R24）/ 模块走查轮（A11Y-MOD + PJ-R6-03/06）；②L3 真机 119 条由用户按 H-04 执行；③C-006/C-007 均已收口（六闸全绿〔C-007 含变异 661/661〕、round-5/round-6 评审过），**C-004+C-005+C-006+C-007 增量未 commit——沿用户「先不提交」口径，待授权**；④cycle 主体已推送（`0775a01` + `a823957` → origin/main）。
- 本会话实测（2026-11-04 C-007 五原型合并轮，主理人）：四任脚本化合并（前三任教训链见 conversations C-007）产出 `prototype/index.html` **15305 行**（恰 1 内联 script / 4 pgroup / 「仅小程序端」0 / view-id 唯一集合零丢失——comm 对账空）；**变异闸经历假绿→拆穿→真绿**（四任初报 661/661 系闸门运行期改文件致文档漂移假击杀；主理人定向复验抓出 M26/M28/M103 真漏网——影子规则/MODULE_CLASSES 误豁免/D-187 轮既盲，四任类修复 mainCss 提取器 + 八处断言改判 + M103 源码级判据后**六闸全 EXIT=0、661/661 真绿**，主理人独立复验 selfcheck 9445 行 EXIT=0 + 三条定向 3/3 抓到）；行数锚同步 handoff（15305/**9445**/6374）/README/本文件；文档指针收口 16+22 文件（分析师）+ 主理人 2 处 + 四模块 requirements-changes 登记；断头工具 2 条改道（date-assert 18/0、unit-assert 53/0 实跑）；U+FFFD 本轮全部写盘文件 0；截图 9 张 `/tmp/shots-2026-11-04-merge/` 四任逐张目视 + round-6 评审官独立逐张目视双过；**未 commit**。
- 本会话实测（2026-11-03 整体梳理评审与 A 档，主理人）：评审六文件 `wc -l` 67–92 行均存在；A 档后 `git diff --stat` 27 文件 +135/−51、U+FFFD 零命中、受保护文件零被动；文档闸门串行 exit 0：selfcheck ✅、dod_coverage 无阻塞、docnums、minicheck 守卫全过、mutation-precheck 661/661 无死变异、verify-optimize 20 项；**未跑** mutation-check 完整变异（文档修正不改锚点，不触发）、npm 单测（无代码改动）、t11-check（迁移期探针，tools 未动）；**未渲染/目视任何页面**（评审视觉维度全 NOT-VERIFIED）。
- 本会话实测（2026-11-03 全流程，主理人）：派发七席位 10 次（平台席 1、分析师 3、设计师 1+2 续、原型师 1、评审官 2+2；其中首轮分析师/设计师撞 5h 配额 07:16 中断但已写盘、07:21 重置后新代理回读核验补齐；round-3 原型师两次派发均「exceed quota limit」09:4x）；主理人亲做 §16.2 原子同步（prd :3444 已决行式 / 根 handoff §6.4 21 条、§6.5 1 条 / selfcheck DoD 97 断言 :5966-5985 / `sync_docnums` 回填 9283→9292）、.gitignore、MIG-E01 注释、D-070 注记；六闸终态 **exit 0**（selfcheck 全过、dod_coverage ✓272/✗0——首跑 ✗2 为瞬时抖动重跑即过、docnums、minicheck 全过、mutation-precheck 661/661、verify-optimize 20）；行数守卫 index.html 3455 / prd 3473 / 根 handoff 455 / GLOSSARY 801 全部不变；81 文件 U+FFFD 零命中（本轮主理人与分析师各自写入时共出现 ~9 处乱码，均当场修复——见记忆 zcode-write-mojibake）；截图 21 张 `/tmp/shots-20261103/`（主原型 1440×1000、模块 780×1688 @2x）由原型师产出、设计师自评 20 张、评审官①目视 5 张、评审官②目视 12 张；**主理人未独立目视**。
- 本会话实测（2026-11-03 round-3 恢复轮，主理人，新会话）：恢复核验无部分产出后派全新原型师（首派 500 死于开工前、重派完成）+ 全新评审官①②并行；主理人抽验九项与原型师回传吻合（行数守卫/两动作/版本注/R-25 注记/blur 原位/core.js 零改动/U+FFFD/24 张图/钩子分支）；收入色定稿前 grep tools/ 确认 `#436d54` 断言均属生产侧无冲突；**六闸串行复跑全部 exit 0**（selfcheck 全过 → dod_coverage 无阻塞 → docnums → minicheck 全过 → mutation-precheck 661/661 无死变异 → verify-optimize 20 项，本轮无抖动）；U+FFFD 全部写入文件（7 文件 + 原型师 10 文件）零命中；行数守卫 index.html 3455 / ledger prototype 1550 / expiry prd 3473 / GLOSSARY 801 不变；git 终态 67 M + 16 新建 = 83 文件（`git ls-files --others` 实数，目录折叠致 status 短格式 77 行）；**未 commit**。主理人仍未独立目视截图（视觉判定归两位评审官，均回传逐图 JSON 证据）。
- 本会话实测（2026-11-03 C-005 收尾轮，主理人）：分析师三批清单逐节核对（ledger 11/todo 15/kit 12，「不代用户确认」口径一致；todo #9 现状未做如实登记）；原型师补拍 8 张自测五项过、主理人抽验行数漂移三处（3455→3550 / 1550→1594 / 1527→1551）并同步根 handoff 两锚（selfcheck DoD 91/103 消红）；评审官 round-4 8/8 pass 零 REVISE、WT-S1 建议级由主理人当轮修复（platform-risks:65 改述，grep 实测 prd 全文「用户指定」0 命中佐证）；六闸复跑全 exit 0（selfcheck / dod_coverage / mutation-precheck 661/661 / verify-optimize 20 / **minicheck 含 docnums 对账**——docnums 直跑为纯模块空转，不再单列；minicheck 其间一次 exit 1 为瞬时抖动，连复三次 0，与 C-004 记录的抖动签名一致）；U+FFFD 增量 38 文件（36 M + 2 新）零命中；git 终态对 0775a01：36 M + 2 新 = 38 文件、+501/−92；**未 commit（用户明示）**。主理人未独立目视截图（视觉判定归评审官，回传逐图证据已落 round-4 评审文件）。
- 本会话实测（2026-11-03 C-006 IA 重构轮，主理人）：首轮并行派发撞 5h 账户上限（分析师亡于中途留 5 文件、原型师空转 62 分钟被停）；22:30 重置后重派二任——分析师回读核验前任全保留（仅补 ledger F-06 半句）+ 续派 4 次单点收口（Q-06/键数 15→14×4/save 21×3/DoD 60「2 处检查返回值」/escapeHTML 23+格式）；原型师完成重构 + 续派 2 次（闸门脚本 5 文件 +378/−269、13 死变异重锚/换守 661 守恒 + 副本 13/13 杀死验证、escapeHTML 登记行 + DoD 87/89 放宽实质不变）。主理人抽验关键声明均吻合；六闸串行终跑全 exit 0（其间无抖动）；npm 单测未跑（miniprogram/ 零改动）、全量 mutation-check 未跑（数小时级，13 条锚点已单独杀死验证，六闸纪律历来跑 precheck）；行数守卫终态 index.html 3427 / expiry prd 3473 / L3 469 / GLOSSARY 801 / 根 handoff 455 / selfcheck.js 9365 / mutation-check.js 6368；U+FFFD 39 文件零（含 tools 侧顺带修 1 处 HEAD 历史乱码）；未 commit。
- 本会话实测（runtime_capabilities）：批 A 快照与修正轮、批 C #53 轮记录见 conversations 本席前两小节。**批 E 末轮（2026-11-02，本席）**：`ls docs/`=development/reference/requirements/testing（现状梳理.md/L3/验证记录/snapshots 均已离位）；`.e2e` 不存在；`find docs/testing -maxdepth 2` 见 cycles/L3清单/test-plan/test-cases/coverage/history 齐全、`docs/development/{kit/tests/{r48,r49,r50-r51},weight/tests/r52,project/history/snapshots}` 齐全；`expiry/history/snapshots/` 17 项目录；README:129 已是「14 条」（批 E #65 已改）；todo 5 处根表链接已收口（F-07:8/F-08:6/GLOSSARY-待办:4/research.md:295-296 实测解析 OK）；ADR-003 `../../../GLOSSARY.md` 自愈 resolves OK；`tools/_chief_snapshot_r15.py:32` 旧路径仍在、无失效注释（MIG-E01 未处理）。**未测试**：本席未跑任何闸门（批 E 各席已实跑如上；mutation-check 归批 F）；未渲染/目视任何页面

## 活动任务检查点

| task-id/执行席 | 动作/依赖/对象号 | 开始时间及来源/时区 | 截止或下次检查 | 日志路径 | 运行状态/退出码 | 结果已消费及证据 | 副作用/恢复或取消条件 |
|---|---|---|---|---|---|---|---|
| 批A-记录 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 新建 WORKING-CONTEXT.md、history/decisions.md、history/conversations/2026-11-01-doc-migration.md（方案 §4.1/§4.2/§6 批 A）＋修正轮（DoD 77 备份密钥副本处置 D-146、台账补录 D-146~D-148、ADR 映射表更新） | 2026-11-02 03:00 前后起/任务书/CST | 批 A 收口 | conversations 本席小节+修正轮小节 | **完成**（三文件写入成功；修正后 `node tools/selfcheck.js` 实跑 exit=0） | 待主会话消费（字段齐/存在性核验） | 删除动作仅 1 处：backup 内 `worktree/config/minimax.local.json` 冗余副本（diff 实测与原位逐字节一致，零丢失，D-146） |
| 批A-迁移 / 主理人+席位（#1–#13+T28/T29/T30） | git mv/mv 迁移零闸门对象+断档补记+ADR 状态行 | 2026-11-02/方案 §2.1 | 批 A 收口（selfcheck 仍 0） | conversations 两席位小节（#7–#13、#1–#6） | **已完成**（两席位小节记录 #1–#13 全部落位；selfcheck 修正后 0 实测） | 待主会话消费 | 见方案 §7；untracked 已有 backup-2026-11-01 副本（密钥文件除外，D-146） |
| 批B / 各席位（T12–T19、T31–T33；T22 按 D-005 暂停） | 四工具模块 prd 整理 + handoff/platform-risks/design-direction/design-tokens 新建 | 2026-11-02/方案 §6 | — | conversations 批 B 各席位小节 | **已完成**（批 C #53 时点实测四模块 ×{handoff/platform-risks/design-direction/design-tokens} 全部非空；weight/handoff.md:19 已登记 Q3 取整待拍板） | 本表映射已改「已落位」 | 见方案 §7 |
| 批C-主体 / 架构师·平台把关·需求分析师·视觉设计师（T01、#41–#52） | expiry 拆分（prd+F-01…F-07）、project 拆分新建（prd/F-01/ux-spec/design-direction/design-tokens/platform-risks）、`docs/development/project/history/` 迁入 | 2026-11-02/方案 §6 | 批 E 追加台账 | conversations 批 C 四席小节（:350 起） | **主体完成**（本席 #53 时点实测全部落位；待追加台账条目在各席小节） | 本表映射已改「已落位」 | 见方案 §7；D-009 §16.2 计数待批 E 更正 |
| 批C-#53 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 新建 `expiry/handoff.md`、`project/handoff.md`、`project/research.md`（方案 #53/§4.3）＋ 本文件映射更新 | 2026-11-02 13:44 后/任务书/CST | 批 D 开始前 | conversations 本席「批 C #53 记录」小节 | **完成**（三文件写入成功，就绪状态按批 C 实际产出核对；**台账 decisions.md 本轮未改**，按批 C 纪律） | 待主会话消费 | 无删除动作；只写本席所属文件 |
| 批D / 需求分析师（#54–#55） | `docs/现状梳理.md`→`requirements/handoff.md`（清更正链 12 处）、L3 清单→`docs/testing/`（T06 清理，更正链 25 行留档）；3 项裁量后入台账 D-161~D-163 | 2026-11-02 14:10–14:50 CST | — | conversations 批 D 小节（:461） | **已完成**（冻结区 diff 可逆验证、CLAIM/DoD96/M305 解析重放全过） | 本表映射/未决表已并入其登记 | 无 git commit |
| 批E / 架构师+前端+QA（§5.1–§5.4、#56–#66、T11/T31/T35） | tools/ 13+1 脚本路径同步、#56–#61 迁移、DoD 91 原子同步、T11 白名单（D-149）、T31 断链修复 72 处、miniprogram/prototype 注释 25 文件、.e2e→docs/testing（#62）、README #65；快闸串行 7 项 exit 0 | 2026-11-02 | 批 F 前完成 mutation-check | conversations 批 E 三小节（:497/:512/:532） | **已完成**（selfcheck 272/272、dod 0 阻塞、minicheck 184、precheck 661/661、npm test 572/572、verify-optimize 20、t11-check 69/69，各席实跑；**mutation-check 未跑留批 F**） | 本表 runtime_capabilities 已引用 | 无 git commit；探针/快照原样归档 |
| 批E-台账 / 主理人助理·恢复入口与决定台账（fused-mp-req-analyst） | 台账串行追加 D-149~D-163（合并批 B–E 待追加+成员回传，去重；D-009/D-070/D-121 修订）＋ 本文件更新到迁移后终态 | 2026-11-02 批 E 末 | 批 F 开始前 | conversations 本席「批 E 台账追加」小节 | **完成**（163 条编号连续实测） | 待主会话消费 | 未决事项登记类不入台账编号（甄别清单在小节内） |
| 批E-复核修正 / 同上 | 独立复核抓出方案 #67/T36 遗漏：`docs/development/project/history/2026-11-01-工程教训摘录.md` 宣称已建实未建 → 本席按方案补建（逐字摘录+来源行号）并纠正本文件 :40 宣称 | 2026-11-03 | — | conversations 本席「批 E 复核修正轮」小节 | **完成**（引文 62 行 `grep -F` 逐行命中来源；复核方同时实测 tools/ 路径同步通过：docnums 84 条命中恰 1、selfcheck 旧路径零残留） | 待主会话消费 | 新建 1 文件；未动 tools/ 与冻结区 |
| 批F / 主会话（迁移工作流） | 终验：mutation-check 完整变异 | 2026-11-03 | — | 迁移工作流记录 | **已完成**（661/661 抓到、EXIT 0；fast-forward 合入 main 并推送，`git log` 42abf8c/6af0c60；MIG-E01 未随批 F 处理，仍在未决表） | 已消费 | 迁移工作流收尾 |
| 整体梳理评审 / 评审官①②（fused-mp-req-reviewer ×2 并行） | cycle `2026-11-03-overall-review` round-1：expiry+project / kit+ledger+todo+weight 整体梳理、已知未决项核实、横向一致性 | 2026-11-03 | — | `history/conversations/2026-11-03-overall-review.md` C-001 | **已完成**（六模块 reviews 文件落盘，主理人实测） | 已汇总为 A/B/C 三档向用户汇报 | 只新建评审文件；未渲染 |
| A 档修正 / 分析师（fused-mp-req-analyst）+ 主理人验证 | D-166：8 条文档修正 + 6 模块 requirements-changes/handoff 同步 | 2026-11-03 | — | 同上 C-002 | **已完成**（27 文件；六文档闸门 exit 0，主理人实跑；diff 逐条复核） | 已消费；R22-Q01/PJ-RV-01/REV-01 入未决表 | 未 commit；分析师执行期 3 处乱码 1 处误删已即时修复并经 U+FFFD 扫描确认 |
| 全流程落地 / 平台席·分析师 A·设计师·原型师·分析师 B（D-167~D-181） | H7 收口；产品决定落地 6 模块规格 + handoff「待②实现」节；令牌映射与生产色板回写、§5.5/§6.2；四原型 + 主原型补绘 2026-11-03-2 + 49 锚点 + 21 截图；TERM-01 33 行 + CONFIRM-01 weight 清单 + L3 草案；主理人 §16.2 原子同步 | 2026-11-03 07:16–09:00 CST | — | conversations C-003 | **已完成**（六闸全绿） | 已消费 | 首轮分析师/设计师撞配额中断但已写盘，新代理回读核验；未 commit |
| round-2 复审 + 注记回扫 / 评审官①②·设计师自评·分析师回扫·设计师回扫 | 六模块 reviews round-2（零 REVISE，建议级 ~20 条）；设计师自评 20 张；分析师回扫 EX-RV-04~07/PJ-RV-04/R-27/R-25/R-10 登记；设计师回扫 PJ-RV-05/R-28/R-11/R-25/收入色建议 | 2026-11-03 08:30–09:40 CST | — | 各模块 reviews round-2；prototype-changes/requirements-changes 回扫条目 | **已完成** | 已消费 | TERM-01-R :2894 接受残留 |
| **ROUND3-01** / 原型师（全新代理）+ 评审官①②（全新代理）| R-26 重截 12 张、ledger 收入/stats 下滚补拍、overview focus 复拍、todo R-10/weight R-23/kit 注释小修 → round-3 限定复核 → 收入色终值 | 2026-11-03 上午两次派发 `exceed quota limit`；**新会话当日恢复**（首派遇 500 死于开工前、重派完成） | — | conversations C-003「ROUND3-01 执行记录」 | **已完成**（24 张全 pass、零 REVISE；R-26/PJ-RV-06/R-10 收口；收入色落定 `#436d54`〔2026-11-03-5〕；judge = reviews round-3 两份） | 已消费；**0775a01 已提交并推送** | 移交项归 VIS-WALK |
| **C-004 三件拍板** / 主理人（L3 转誊链 + 四项裁量）+ 分析师（三模块 PRD 落地） | D-182 weight 9 条全认可→PRD v1.0；D-183 L3 七条全选→清单 §21（L66×7）、二期 98→105、合计 112→119（README/根 handoff/expiry prd/清单四处同步）；D-184 KIT-Q04=等分 | 2026-11-03（用户「全认可/L3 七条全选/等分」） | — | conversations C-004 | **已完成**（主理人侧 + 分析师三模块 + 四项裁量〔ADR-004 状态行/platform-risks Q-06/handoff 旧路径/expiry handoff 版本链〕；六闸全 exit 0 含 minicheck 消红；U+FFFD 22 文件零；C-004 增量 22 文件 +139/−81） | 已消费（待复核结论随 round-4 评审文件收口） | 未 commit |
| **C-005 剩余代理可做项全清** / 分析师（三批清单）+ 原型师（视觉补拍 2026-11-03-6）+ 评审官 round-4 + 主理人（WT-S1/行数锚/落盘/闸门） | CONFIRM-01 第二/三/四批清单（ledger 11/todo 15/kit 12）；VIS-WALK ①~④ 收口 + ⑤ 部分；index.html 3455→3550 行数锚同步；C-004 待复核收口 | 2026-11-03（用户「先不提交，把剩余的工作全部做完」） | — | conversations C-005 | **已完成**（评审 8/8 pass 零 REVISE；WT-S1 当轮修复；六闸复跑全 exit 0〔selfcheck/dod/mutation-precheck 661/verify-optimize 20/minicheck——docnums 为纯模块实跑空转，对账在 minicheck〕；U+FFFD 38 文件零；增量 36 M + 2 新 = 38 文件 +501/−92） | 待消费（三批清单 + DD-⑥ 呈报用户） | **未 commit——用户明示先不提交** |
| **C-006 IA 重构** / 分析师×2 任（六模块 PRD + L3 + 批次注记 + 待②）+ 原型师×2 任（主原型 2026-11-03-7 + 闸门脚本 5 文件 + 13 死变异重锚）+ 评审官 round-5 + 主理人（台账 D-185~187/ADR-001/锚同步/对接串/终闸） | D-185 去倒计时占位、D-186 今日总览=第一页五入口（工具箱页退役）、D-187 设默认全量移除（defaultTool/schema v5）；主原型 3550→3427；L3 119/469 不变；expiry prd 3473 守卫全程保持 | 2026-11-03 深夜（用户「去掉倒计时模块 + 今日总览第一页」+ 拍板「默认工具一并移除/工具箱页退役」；首轮两席撞 5h 配额、22:30 重置后重派） | — | conversations C-006 | **已完成**（round-5 评审：规格/原型/闸门/截图/登记链五维——唯一 REVISE PJ-RV-07 已修 + 顺手 PJ-RV-08，建议级 PJ-RV-09 归 ② 任务书、10/11 不阻塞；修后六闸复跑全 exit 0；U+FFFD 零；终态 40 文件 +1136/−1006） | 已收口；judge = project/history/reviews/2026-11-03-overall-review-round-5-ia.md | 未 commit（沿「先不提交」待授权） |

> 批次状态以各执行席位回写为准；本表是索引不是证据。恢复顺序：本文件 → decisions.md（按 D-ID）→ conversations 最新小节 → 目标模块 prd/handoff。
