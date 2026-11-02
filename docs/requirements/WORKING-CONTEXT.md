# 工作共识（WORKING-CONTEXT）

- 适用项目：CC Helper（微信小程序工具箱：保质期管家 expiry + kit 百宝箱/ledger 记账/todo 待办/weight 瘦了么）· 项目根 `/Users/LXH/claude/CC Helper`
- 当前主题：**文档迁移与整理**（对齐三团规范目录，2026-11-01 起；方案 `.zcode/doc-migration/迁移方案.md`，批次 0→A→B→C→D→E→F）
- 建立批次：批 A（2026-11-02）；批 C #53 更新映射；**批 E 末（2026-11-02）更新到迁移后终态**：全部目标路径已落位（本席 `ls/find/test -e` 实测）、台账串行追加至 D-163、未决表并入批 B–E 各席登记项。快照时点见「活动任务检查点」。

## 项目与恢复指针

| 字段 | 值 |
|---|---|
| project_root | `/Users/LXH/claude/CC Helper` |
| ① 需求团包根 | `/Users/LXH/.zcode/skills/fused-mp-req-team` |
| ② 开发团包根 | `/Users/LXH/.zcode/skills/fused-mp-dev-team` |
| ③ 测试团包根 | `/Users/LXH/.zcode/skills/fused-mp-test-team` |
| context_path | 本文件 `docs/requirements/WORKING-CONTEXT.md` |
| decision_log_path | `docs/requirements/history/decisions.md`（D-001 起，批 A 建立 148 条，批 E 末追加 D-149~D-163，现 163 条） |
| conversation_log_path | `docs/requirements/history/conversations/`（本次迁移：`2026-11-01-doc-migration.md`） |
| 术语表 | `docs/requirements/GLOSSARY.md`（**已落位**·批 C，`wc -l` 801 行） |
| 回滚依据 | `.zcode/doc-migration/backup-2026-11-01/`（目录备份；**无 git 级回滚**——D-004/Q2 用户未授权 commit） |

## ②③接入映射（handoff-contract 规范字段）

### 逐模块映射（六模块）

| 模块 | requirements_path | requirements_handoff_path | prototype_path | design_direction_path | design_tokens_path | platform_risks_path |
|---|---|---|---|---|---|---|
| expiry | `docs/requirements/expiry/prd.md`（**已落位**·批 C：拆分自 `docs/PRD.md`，r66 稿 3473 行；F1–F7→`requirements/F-01…F-07.md` 7 份已落位，合计 59 AC；§12/DoD107–122 保留加归属指针 D-003；§16.2 行式冻结 D-009） | `docs/requirements/expiry/handoff.md`（**已落位**·批 C #53 新建，头部直落 prototype/design/platform 指针） | `prototype/index.html`（仓库根工程入口，**已落位**——规范允许既有工程沿用原入口；另 `prototype/core.js`、`prototype/dist/`） | `docs/requirements/project/prototypes/design-direction.md`（项目级权威，expiry 无模块级副本；**已落位**·批 C，选择状态「授权决定（待关联）」） | `docs/requirements/project/prototypes/design-tokens.md`（同左，**已落位**·批 C；PRD §8.1 为对账锚） | `docs/requirements/expiry/platform-risks.md`（**已落位**·批 C：原 `docs/官方口径台账.md` 已迁入，17 条 OF/U 结构不动；修订流水 `expiry/history/platform-changes.md`） |
| project | `docs/requirements/project/prd.md`（**已落位**·批 C 拆分新建 205 行：PRD §4.4/§5.8/§5.9/§4.1 P7·P36 + ADR-001 规格；专项 `requirements/F-01-原型优化-暖纸调性与今日总览.md` 已落位） | `docs/requirements/project/handoff.md`（**已落位**·批 C #53 新建）；`research.md`（**已落位**·批 C #53，sample HTML 外部参考指针登记） | 仓库根主原型 `prototype/index.html` ＋ `docs/requirements/project/prototypes/ux-spec.md`（**已落位**·批 C，1633 行：原 `docs/design/03-体验规范.md`，**minicheck 运行时解析、格式逐字不动**；tools/ 读取路径同步归批 E） | `docs/requirements/project/prototypes/design-direction.md`（**已落位**·批 C，43 行：设计系统 §0–§1+01 提案结论指针；视觉验证 NOT-VERIFIED，6 未决项） | `docs/requirements/project/prototypes/design-tokens.md`（**已落位**·批 C 合并生成 1596 行：设计系统 §2–§7 主源+03-视觉定稿有效部分；项目级唯一权威；两端 71 令牌 equal 实测） | `docs/requirements/project/platform-risks.md`（**已落位**·批 C 新建 181 行：体验规范 §3.4/§3.5/§4+设计系统 §7.3 P1–P8+B2 H7/H9；**H7 现状冲突待用户拍板**） |
| kit | `docs/requirements/kit/prd.md`（**已落位**·批 B 整理） | `docs/requirements/kit/handoff.md`（**已落位**·批 B） | `docs/requirements/kit/prototypes/prototype.html`（**已落位**；`prototypes/core.js` 闸门绑定**原位不动**） | `docs/requirements/kit/prototypes/design-direction.md`（**已落位**·批 B：最小有据版，指针对接 project） | `docs/requirements/kit/prototypes/design-tokens.md`（**已落位**·批 B，**不复制令牌表**） | `docs/requirements/kit/platform-risks.md`（**已落位**·批 B：compressImage 语义待核/相册写入/canvas 4096/getRandomValues/L3 未验，标 ⏳） |
| ledger | `docs/requirements/ledger/prd.md`（**已落位**·批 B 整理） | `docs/requirements/ledger/handoff.md`（**已落位**·批 B） | `docs/requirements/ledger/prototypes/prototype.html`（**已落位**） | `docs/requirements/ledger/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/ledger/prototypes/design-tokens.md`（**已落位**·批 B；支出红/收入绿/16 类色板为事实令牌登记处） | `docs/requirements/ledger/platform-risks.md`（**已落位**·批 B：真机麦克风/相册拒绝路径/request 合法域名/30s 计费） |
| todo | `docs/requirements/todo/prd.md`（**已落位**·批 B 整理） | `docs/requirements/todo/handoff.md`（**已落位**·批 B） | `docs/requirements/todo/prototypes/prototype.html`（**已落位**） | `docs/requirements/todo/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/todo/prototypes/design-tokens.md`（**已落位**·批 B，以指针对接） | `docs/requirements/todo/platform-risks.md`（**已落位**·批 B：订阅消息 T-10/隐私接口 T-13/插件边界 T-20） |
| weight | `docs/requirements/weight/prd.md`（**已落位**·批 B 整理） | `docs/requirements/weight/handoff.md`（**已落位**·批 B；**D-005/Q3 取整待拍板**登记在该文件） | `docs/requirements/weight/prototypes/prototype.html`（**已落位**；`tools/unit-assert.js` 原位） | `docs/requirements/weight/prototypes/design-direction.md`（**已落位**·批 B：最小有据版） | `docs/requirements/weight/prototypes/design-tokens.md`（**已落位**·批 B；3 个 `--wt-*` 模块令牌登记处） | `docs/requirements/weight/platform-risks.md`（**已落位**·批 B：R-1 敏感信息出网/R-3 存储格式/R-6 名字撞车） |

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

> 全量 163 条见 `history/decisions.md`（批 E 末已并入批 B–E 追加项 D-149~D-163）；此处仅保留当前任务最活跃索引。

| D-ID | 生效结论简述 | 影响模块/F-ID | 权威正文位置 |
|---|---|---|---|
| D-001/D-002 | 完整迁移 + 工作区当前稿保护（绝不 reset/checkout/stash） | 全仓 | 台账一组；方案首部 |
| D-010 | 零云函数：设备直连+用户自配密钥（DoD 97 用户级约束） | 全项目架构 | expiry/prd.md §14（**已落位**·批 C） |
| D-019 | 放弃订阅消息，恢复须显式授权（#8 留未决） | expiry F-06 | 台账 D-019；expiry/prd §16.2（已落位） |
| D-022 | r65 暖纸调性定稿（梅子紫 #4d3045，身份色 12 冻结） | 全项目视觉 | project/prototypes/design-tokens.md（**已落位**·批 C） |
| D-027 | 工具箱导航层级与默认工具规则（ADR-001） | project | ADR 映射表 |
| D-076 | 扩品终局收口：13 项不做，重开须用户点名 | kit/全项目 | 台账 D-076；kit/prd §2.2（批 B T16 已登记） |
| D-077 | 记账/待办重开并已落地（「继续把记账和待办做完」） | ledger/todo | 台账 D-077 |
| D-129 | weight 取整=截断（67.55→67.5）；原型/断言侧旧口径**待拍板** | weight F-02 | 台账 D-129；本文件未决表 MIG-Q3 |

## 当前未决与依赖

| Q-ID | 问题 | 前置依赖 | 影响/是否阻塞 | 下一步 |
|---|---|---|---|---|
| PRD-#8 | 订阅消息 v1.1 是否恢复 | 恢复须显式授权打破零云函数（D-010/D-019） | expiry 提醒；不阻塞 v1.0 | 用户拍板 |
| PRD-#21 | 详情页「恢复提醒」归 v1.1 | — | expiry F-03；不阻塞 | v1.1 排期 |
| LEDGER-Q01 | 记账范围三项逐条确认（流水/两类素材/三件套，现按推荐项实现 D-107/D-108） | 用户逐条确认 | ledger；不阻塞现状 | 用户确认 |
| LEDGER-Q02 | 生产统计色板 vs 设计系统 §6.2 OKLab 目标板分叉（生产含绿族、合并桶 #c3b8a8；§6.2 用生产 camelCase id 却未被采用）；「支出红 #C4453B 未进生产」「收入色 生产 #436d54 ≠ 原型 #2E7D5B」同轮——批 B 设计席登记（conversations :205） | 挂 F05-Q2「评审确认具体色值」（F-05:113） | ledger 统计观感/令牌；不阻塞 | 随 F05-Q2 评审拍板 |
| TODO-Q02 | 是否共享待办 | — | todo；不阻塞 | 用户拍板 |
| TODO-Q03 | **todo 导出/清空入口用户不可达**：`pages/todo/export` 已注册（app.json:37）但全仓无导航引用、设置页无规格所述待办区块（D-122 规格落点）——批 B 分析席实测（conversations :347） | 用户/主理人三选一：补设置页区块 / 待办工具内加入口 / 改 F-07 口径 | todo F-07 AC 可达性；不阻塞主流程 | 拍板后实现侧或规格侧二改一 |
| TODO-Q04 | 工具箱排序规格-实现不一致：F-08「待办排第 2」vs `core.js:59-62` 实测 保质期管家→记账→待办→倒计时（D-121 补证） | 用户/主理人拍板以哪侧为准 | todo F-08、project/prd 工具箱顺序；不阻塞 | 拍板（台账 D-121 ⚠️ 待复核） |
| B-001 | 「先别提醒→到期自动归档」产品决策（现按现状验收 D-141） | 用户产品决策 | expiry 提醒链路；不阻塞 | 用户拍板 |
| Q-A23 | B2 模块头部条（navigationStyle:"custom" 自绘 56px）：**规格未落地、现状冲突，待用户拍板**（批 C 平台席实测 6 页 index.json 均无、app.json 全局 #f5f0e8；`project/platform-risks.md:157-160` H7；D-070/D-148） | 用户在「维持现状/按 B2 实施」间拍板 | project 视觉（含各模块头部观感）；不阻塞 | 用户拍板；拍板前「每模块一个头部色」不得当已实现事实引用 |
| MIG-Q3 | 瘦了么取整口径：原型 roundToTenth+unit-assert（现状四舍五入，53 条全绿不覆盖 B1.5）与 PRD B1.5 截断（D-129）矛盾——**本迁移不改，待用户拍板**（D-005；专节登记 weight/handoff.md:19） | 用户在「改原型+断言为截断并重算重跑」/「改 PRD 判据」间拍板 | weight 原型/断言侧；不阻塞生产实现（weight.js:177 已是 Math.floor） | 用户拍板（方案推荐前者） |
| VIS-01 | **四模块原型未随 r65 暖纸换色**：kit（r51 绿系）/ ledger（r62 绿）/ todo（v1.1 绿）/ weight（r52 冷绿）四原型 `:root` 均旧绿系，实现端已全暖纸字面量——批 B 四位设计席分别实测登记（conversations :160/:205-206/:233/:251）；weight 另含 `--wt-*` 3 令牌去留与 BMI 条换 `--band-*`、todo 另含 `.num` Outfit 外链 | 用户/主理人拍板是否补绘（迁移方案无此安排） | 四模块原型与全站观感分裂、handoff 走查口径；不阻塞生产 | 拍板（四席建议并案处理） |
| VIS-02 | 两端不一致 ⏳ 子项（D-154/D-156 生效决定的遗留）：①工具名 小程序 `tools/index.wxss:177` 36rpx 无衬线栈 vs 规格 衬线 17px；②原型 `.fab`/`.btn-primary` 仍 plum 阴影（`prototype/index.html:543/:654`）vs V5 仅暖棕 | 各自改实现或改规格 | project 视觉一致性；不阻塞 | 随视觉走查轮处理（design-tokens §5.5/§2.5） |
| TERM-01 | 权威关系措辞：PRD §8.1「唯一规格来源」是否改（现口径 design-tokens=设计源、PRD §8.1/§8.2=闸门对账锚，D-154 组同轮登记）；另批 E 前端席登记**约 60 处纯称谓引用**（「体验规范 §x」「视觉定稿 §1.6.1」「调研底账 K-04」等）是否统一改称谓/节号——**勿在批 F 前当作漏改** | 主理人拍板（PRD 归分析师、miniprogram 注释归 §5.3） | 文档措辞一致性；不阻塞 | 拍板后一次性处理 |
| L3-UX01 | ux-spec §6.3 的 8 条 L3 建议仅 L3-28 入清单（#16/L65-1~3），余 7 条未收录——是否补进清单 | 用户决定（清单归用户执行） | L3 清单覆盖面；不阻塞 | 用户拍板（ux-spec.md:1513） |
| KIT-Q04 | F-04 拼图切图比例：等分 vs 保持原比例（原悬在 F-04 结论状态，批 B 移入 prd §7.2 Q-04，kit/prd.md:245） | 用户评审时定 | kit F-04；不阻塞已交付实现 | 待评审 |
| KIT-Q05 | kit 埋点 4 事件去留（kit_open/kit_tool_open/kit_export/kit_fail，prd §6.6；全仓 grep 零命中、台账无「不做」记录） | 用户二选一：补实现 / 定为不做 | kit 埋点；不阻塞 | 用户拍板（handoff「非阻塞遗留」已登记） |
| LP-02 | ledger 识图权限拒绝路径规格-实现差异：F-04:109 承诺「拒绝→提示+去设置」vs 实现 `capture.js:568-577` fail 一律静默（不区分取消/拒绝）、i18n 仅语音权限文案 | 主理人转分析师裁定：(a) 实现解析 fail.errMsg 区分 cancel/auth deny / (b) F-04 改「拒绝等同取消、静默返回」 | ledger F-04 真机体验；不阻塞 | 裁定后二改一 + 真机回填（platform-risks.md LP-02） |
| PRD-DIR01 | expiry/prd.md:329 注释「目录项合计 16 个」与实测 `KIT_ITEMS` 29 分叉（原文保留，无断言锚） | 主理人拍板改注释或保留时点说明 | expiry prd 注释；不阻塞 | 拍板（conversations :405） |
| ADR-F01 | ADR-003 头部「影响范围 F-01~F-07」与 README/现状梳理「F-01~F-06」F 数口径差异（ledger 实有 6 份 F 文档） | 主理人核对后统一表述（ADR 正文未改） | ADR-003 措辞；不阻塞 | 拍板（conversations :105） |
| PRJ-HIST01 | project/history/prototype-changes.md 建立后，需求摘要时点附录是否从 requirements-changes.md 移归（#50 剥离物现落 requirements-changes.md「二、」节） | 主理人定（两个 history 文件所有权分属分析师/req-designer） | project history 组织；不阻塞 | 拍板（conversations :403） |
| CONFIRM-01 | 各模块按推荐项实现的拍板（主 PRD Q-01~03/瘦了么 Q-01~06/记账三项等，D-144 快照）待用户逐条确认 | 用户逐条确认 | ledger/todo/weight/expiry 文档状态；不阻塞已上线功能 | 用户分批确认 |
| MIG-GIT-01 | `.zcode/doc-migration/backup-2026-11-01/` 整体未被 .gitignore 排除（内部靠 worktree 副本内嵌 .gitignore 逐文件挡密钥，git-index 等多文件呈 `??`），将来 `git add -A` 会把备份卷入提交 | 主会话/用户拍板是否把 `.zcode/` 加入 .gitignore | 迁移回滚设施；不阻塞迁移 | 拍板后处理（批 A 修正轮登记，D-146 关联） |
| MIG-E01 | `tools/_chief_snapshot_r15.py:32` 拷贝清单硬编码已迁走的 `docs/decisions/ADR-001-…` 旧路径（未被闸门调用，误运行 ENOENT）——方案 §5.1 盘点遗漏；**批 E 实测未处理**（本席 grep :32 仍在，无失效注释） | 批 F 或主理人在该脚本头部加失效注释/移除该行（不改 tools 180 文件数） | tools；不阻塞 | 转批 F/主理人 |

## 产物与恢复指针

- 主 PRD/目标子文档：`docs/requirements/expiry/prd.md`（**已落位**·批 C，3473 行；原 `docs/PRD.md` 已离位）；各模块 prd 见接入映射表
- 原型/当前交接：expiry=仓库根 `prototype/index.html`；四模块=各自 `prototypes/prototype.html`；交接文档=六模块 handoff.md（四工具模块批 B、expiry/project 批 C #53）+ 项目级 `docs/requirements/handoff.md`（**已落位**·批 D #54，原 `docs/现状梳理.md` 已 git mv 并清更正链）
- 视觉方向与采用依据：`docs/requirements/project/prototypes/{design-direction,design-tokens}.md`（**已落位**·批 C；采用依据 D-022/D-050/D-051 均「授权决定（待关联）」）；ux-spec 同目录已落位（minicheck 解析路径已由批 E 同步，D-149/D-151）；外部参考样例指针 `project/research.md`（批 C #53）
- 沟通与决定台账：`history/decisions.md`（D-001~D-163；**批 E 末已按方案 §6 例外③把批 B–E 待追加项串行追加完毕**，此后新决定直接入台账）＋ `history/conversations/2026-11-01-doc-migration.md`（C-001 起逐批追加，现含批 A–E 全部席位小节）
- 已保存到：C-001；D-001~D-163（批 A 145 → +D-146~148 修正轮 → +D-149~D-163 批 E 末追加；另 D-009/D-070/D-121 状态或正文批 E 修订）；本文件（批 A 建立、批 C #53 与批 E 末两次更新）
- 未完成同步或验证：① **迁移目标路径已全部落位**（批 E 后 `docs/` 顶层仅剩 development/reference/requirements/testing 四目录，本席 `ls` 实测；`.e2e` 已迁空删除）；② tools/ 闸门脚本路径同步**批 E 已完成**（13+1 脚本，含 T11 六处 needMini/MINI_READS、DoD 91 四处原子同步、docnums 8 条树锚重写）；③ 快闸批 E 串行实测**全部 exit 0**：selfcheck 272/272 → dod_coverage 0 阻塞（DoD 122 条）→ minicheck 184 项全绿 → mutation-precheck 661/661 锚点、0 死变异 → npm test 572/572 → verify-optimize 20 项 → t11-check 69/69（conversations :549，各席实跑）；**mutation-check 仍未跑**（任务书留批 F 统一）；④ 台账 path:line 为 2026-11-01 盘点时点锚，行号随迁移漂移以内容锚为准；⑤ D-147 悬空清单已收口：批 E T31 全仓断链扫描修复 72 处、活文档断链 0；ADR-003 前瞻链接自愈（本席 `test -e` 实测 resolves OK）；⑥ D-009 计数已更正 20+2（见台账行）
- 下一步：批 F 终验（统一跑 mutation-check + 遗留核对：MIG-E01 脚本失效注释、TERM-01/PRD-DIR01/ADR-F01 等措辞拍板项）；用户拍板未决表开放项（Q3/H7/VIS-01/CONFIRM-01 为大宗）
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
| 批F / 待派 | 终验：统一跑 mutation-check（全批禁跑后首次）；MIG-E01 等遗留核对 | 依赖批 E 收口 | — | — | **未开始** | — | mutation-check 由脚本统一跑（任务书约定） |

> 批次状态以各执行席位回写为准；本表是索引不是证据。恢复顺序：本文件 → decisions.md（按 D-ID）→ conversations 最新小节 → 目标模块 prd/handoff。
