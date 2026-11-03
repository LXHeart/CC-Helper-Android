# 记账（ledger）· 当前交接状态

- 起草：2026-11-02 · 文档迁移批 B（fused-mp-req-analyst，方案 #28；待主理人终审署名）
- 项目与恢复入口：project_root `/Users/LXH/claude/CC Helper` / context_path [`docs/requirements/WORKING-CONTEXT.md`](../WORKING-CONTEXT.md) / decision_log_path [`docs/requirements/history/decisions.md`](../history/decisions.md)
- 需求与本交接：requirements_path [`docs/requirements/ledger/prd.md`](prd.md) **v0.1（2026-10-25 起草；2026-11-03-1 小改：横向 R-22 重述；2026-11-03-2：F05-Q2 关闭〔统计色板以生产为准，D-177〕+ F-03 语音侧注记随 D-168 收口，规则无变化；2026-11-03-3：prd 未动，platform-risks 1 处 + prototypes/design-tokens 1 处旧称谓统一〔TERM-01 · D-180〕；2026-11-03-5：收入色终值落定 #436d54〔round-3 目视证据 + 主理人定稿，design-tokens「五」〕）** / requirements_handoff_path 本文件
- 原型与平台依据：prototype_path [`docs/requirements/ledger/prototypes/prototype.html`](prototypes/prototype.html) v0.1 / design_direction_path、design_tokens_path、platform_risks_path 见下方「平台与视觉依据」

## 就绪总览（两态分记，T17）

| 维度 | 状态 | 依据 |
|---|---|---|
| **需求就绪** | **就绪（v0.1 未定稿）** —— 范围三项（只做流水 / 识图两类素材 / 统计三件套）由**问卷自动选中的推荐项**起草并按推荐项实现，**未经用户逐条确认** | prd.md §7.2 Q-01 / §9.1；台账 D-107（系统自动选定）、D-108（按推荐项实现的代理决定）、D-144（未决快照） |
| **评审** | **NOT-VERIFIED** —— 本模块**从未发生正式需求评审**（v0.1 起草后未经评审即于 r62–r64 实现） | prd.md 文档状态；无任何评审记录可引 |
| **已实现** | **是（r62–r64）** —— 注册表 `ledger` 已 `status:"live"`（`miniprogram/utils/core.js` `TOOLS`）；`app.json` 6 条 `pages/ledger/*` 路由；`utils/ledger.js` 按 prd §6.1~§6.6 落成 | core.js（实测 2026-11-02）；docs/requirements/history/requirements-changes.md r62 段 |
| **关键未验** | **真机权限路径、识图准确率校准**（见「未验证」节） | 本文件「当前评审与走查」 |

> 「v0.1 未定稿」是**需求文档状态**；「已按推荐项实现并上线」是**实现现实**——两个事实并存、分别登记，实现完毕 ≠ 用户已确认（同 ADR-003 状态行口径）。

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | [`prd.md`](prd.md) + [`requirements/F-01~F-06`](requirements/) | v0.1（未升版；r62–r64 按此实现） | 文本阅读 |
| 原型 | [`prototypes/prototype.html`](prototypes/prototype.html) | v0.1（需求 v0.1） | 双击即开（零依赖零构建；已验证可开，2026-10-25 走查） |
| 调研 | [`research.md`](research.md) | R-01~R-20（2026-10-25；原名《调研底账》，2026-11-02 改名） | 文本阅读 |

## 按功能就绪情况

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 记账首页与账目列表 | ⚠️ 未逐条确认（D-107 推荐项起草）/ 🤔 视觉细节 | 就绪（已实现 r62–r64） | 真机走查未做 | NOT-VERIFIED（从未评审） |
| F-02 手动记一笔 | ⚠️ 同上 / 🤔 键盘形态 | 就绪（已实现 r62–r64） | —— | NOT-VERIFIED |
| F-03 语音记账 | ⚠️ 同上（一次多笔不做为推荐项）· ✅ D-168（语音侧「去设置」规格**维持**，实现差异 LP-01 随真机核对后回写） | 就绪（已实现 r62–r64） | 真机麦克风路径未验（LP-01） | NOT-VERIFIED；2026-11-03-2 注记随 D-168 收口后**待复核** |
| F-04 识图记账 | ⚠️ 两类素材为问卷自动选中推荐项（F-04 原文「用户已选定」已于 2026-11-02 更正，T18） | 就绪但 **AC-05 / AC-06 判定受阻**（Q-02 字段契约未实测） | 真实素材校准（10 张截图 + 5 张小票）后回写 | NOT-VERIFIED；2026-11-03-1 权限拒绝行按 D-165 模板重述后**待复核**（横向 R-22） |
| F-05 统计报表 | ⚠️ 「只做月」为问卷自动选中推荐项（F05-Q1 原文「用户已选推荐项」已于 2026-11-02 更正，T18）· ✅ 统计色板以生产为准（F05-Q2 关闭，D-177；收入色终值已落定 `#436d54`，2026-11-03-5 round-3） | 就绪（已实现 r62–r64） | —— | NOT-VERIFIED（需求侧 round-2 PASS；真机项仍开放）；2026-11-03-5 round-3 视觉证据补齐（12 张重拍 + 合并桶/收入视图补拍 pass，judge 见 `history/reviews/2026-11-03-overall-review-round-3.md`） |
| F-06 工具入口与设置 | ⚠️ 可否设默认待 Q-06 | 就绪（转正已随 r62 执行） | —— | NOT-VERIFIED |
| F-07 分类体系 | ⚠️ 固定 16 类为推荐项 | 就绪（分类 id 唯一权威 = F-02 表） | —— | NOT-VERIFIED |

## 需求就绪 · 待②实现（2026-11-03-2 起）

> 本模块当前**无直接待②实现项**：D-168 在 ledger 侧为「规格『去设置』**维持**」（F-03 异常表原文未改），实现与规格的差异（LP-01：语音权限被拒现为说明 + 「改用手动填」出口、无「去设置」按钮）**随真机核对后回写**，规格不从实现倒推——若真机核对维持差异，经主理人裁定后再定是否补实现。跨模块同款小节与 D-167/D-168 的 ② 工作全量登记见 `../todo/handoff.md`「需求就绪 · 待②实现」。

## 需求 view-id ↔ 实现页面对照（原型 11 个 view-id → 实现 6 页 + 共享页；评审面板/录音态/选图浮层为页内状态，不占 view-id；image-review fail/normal 两态共用）

| view-id（原型） | 实现页面（app.json 实测 6 条） | 说明 |
|---|---|---|
| `mp-toolbox-entry` | `/pages/tools/index`（共享工具箱页） | 记账卡片已 live 可点 |
| `mp-ledger-home` | `/pages/ledger/index` | 首页汇总 + 当月列表 |
| `mp-ledger-add` | `/pages/ledger/add` | 手动记一笔 |
| `mp-ledger-category-picker` | `/pages/ledger/add` 内浮层 | 不占独立路由 |
| `mp-ledger-voice-example` / `mp-ledger-voice-review` / `mp-ledger-image-review` | `/pages/ledger/capture` | **capture 为语音 + 识图合一采集页**（示例 / 核对浮层同页承载；与 F-03 / F-04 分列两功能不冲突，视图映射以本表为准） |
| `mp-ledger-stats` | `/pages/ledger/stats` | 分类下钻**在本页内展开**，不新开路由 |
| `mp-ledger-category-detail` | `/pages/ledger/stats`（页内下钻） | 同上 |
| `mp-ledger-entry-detail` | `/pages/ledger/detail` | 账目详情与编辑 |
| `mp-ledger-settings` | `/pages/ledger/settings` | 设置 |

## 当前评审与走查

| 维度 | 适用范围/当前版本 | 结论 | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd v0.1 · 2026-11-03-2 全部 F | **NOT-VERIFIED**（从未正式验收评审；2026-11-03 整体梳理评审 round 1 结论 NOT-VERIFIED、无阻塞项，横向 R-21~R-25 集中登记于本模块评审文件，R-22 已按 A 档重述、待评审官复核；**2026-11-03-2 F05-Q2 关闭与 F-03 注记收口后，F-03/F-05 待复核**） | `history/reviews/2026-11-03-overall-review-round-1.md` |
| 原型行为 | prototype.html v0.1（2026-10-25） | **PASS**（范围＝三条录入通道主路径与异常路径、统计、下钻、降级、删除确认） | 浏览器实际走查（原型师），走查表见 [`history/prototype-changes.md`](history/prototype-changes.md)；发现并修复 8 个缺陷（P1~P8，P8 由视觉核对发现） |
| 原型视觉 | v0.1 全部视图 | **NOT-VERIFIED（部分）** —— 仅统计页取得视觉截图（环形图 → 发现 P8）；其余视图为 DOM/文本层核对，**未逐页视觉比对** | 同上文件「模拟边界」节如实登记 |
| 平台 | 真机能力与合规 | **NOT-VERIFIED** —— 真机麦克风/相册权限拒绝路径、微信后台 request 合法域名、30 秒录音上限的真实计费行为、真实小票识别准确率**全部未验** | 待 platform-risks.md 落位后逐项核对 |

- 当前视觉方向：模块沿用项目级暖纸视觉体系（r65 换暖纸拍板，项目权威在 `docs/requirements/project/prototypes/`，批 C 落位）；模块级最小有据版（支出红 / 收入绿 / 16 类色板事实令牌）归批 B 设计师席位。
- 总评：**NOT-VERIFIED**（需求从未评审；原型行为 v0.1 一轮走查 PASS，视觉部分覆盖）。
- 已实际验证/对账：prd §6.7 埋点 9 事件与 `miniprogram/utils/core.js` `TRACK_ALLOWED`/`TRACK_ENUMS` r62 逐字段对账一致（ledger CHANGELOG v0.1 段记录）；`unit`/`date-assert` 类断言不属本模块。
- 未验证：见「平台」行 + 模拟限制。
- 平台证据：平台类未验证项原散于 prd §8 R-4 与原型走查「模拟边界」，由本批平台席位收编入 `platform-risks.md`（落位前以本节登记为准）。
- 非阻塞遗留：F01-Q1/Q2、F02-Q1/Q2、F03-Q1~Q3、F04-Q2~Q4、F05-Q3、F06-Q1~Q3 各开放问题均登记「评审确认」，随 Q-01 一并在用户评审时过；**F05-Q2 已关闭**（2026-11-03 D-177：统计色板以生产为准，色值登记于 `prototypes/design-tokens.md`；收入色终值已落定 `#436d54`——2026-11-03-5 round-3 目视 + 主理人定稿，依据见 `prototypes/design-tokens.md`「五」）。
- 模拟限制：**语音与识图在原型中是模拟的**（界面已标注「模拟识别」，不连真实接口）；账目存内存、刷新即回种子数据；走查只证明交互与业务表达，**不证明**真实 ASR / 多模态 / 存储正确。

## 编号说明（不重编号，以「文件路径 + 编号」区分）

- **AC-ID**：本模块用 `F-0n-AC-nn` 风格（如 F-02-AC-15）；与 kit（`AC-0n`）、weight/todo 的混排风格并存，不重编号（方案 §3.4）。
- **R-ID 三义**：`research.md` R-01~R-20＝调研证据；`prd.md` §8 R-1~R-8＝产品风险；三团 R-ID＝评审问题——一律带文件路径区分。
- **D-ID**：prd §9.2 D1~D8、ADR-003 内 D1~D5 为历史局部编号，保留原语境；全项目唯一台账 D-001 起（本模块相关 D-105 / D-107 / D-108 / D-110 / D-077）。

## 平台与视觉依据（路径登记）

| 字段 | 路径 | 状态 |
|---|---|---|
| platform_risks_path | `docs/requirements/ledger/platform-risks.md` | **已落位**（2026-11-02 本席核到：req-platform 席位建，LP-01~LP-06；真机权限拒绝路径 / request 合法域名 / 30s 计费 / 识图校准全部如实标「待核实」） |
| design_direction_path / design_tokens_path | `docs/requirements/ledger/prototypes/{design-direction,design-tokens}.md` | **归本批 req-designer 席位**（最小有据版 + 指针对接 project 级权威，不复制令牌表）；**本文件定稿时点未核到该两文件**，主理人终审时核对落位情况 |
| development_root | `docs/development/`（批 E 落位） | ledger 无②产物（无架构/契约/周期记录）；development_handoff_path=unknown（本项目开发走 WorkBuddy/评审轮，非 fused-mp-dev-team，见 WORKING-CONTEXT）；contract_path=N/A（零后端） |

## 当前差异与下一步

1. **用户评审 prd v0.1**（重点 Q-01 范围三项、Q-03 账户、Q-05 删除不可撤销、Q-06 默认工具）→ 过则升 v1.0 基线；不过则按用户改法更新（原 §9.7 第 1 条，状态未变）。
2. **F-04 真实素材校准**（Q-02：10 张真实账单截图 + 5 张真实小票）→ 回写 F-04-AC-05 / AC-06（原型侧无法替代）。
3. **LP-02 已裁定并落地**（D-165，用户 2026-11-03 选 (a)）：`capture.js` 的 `wx.chooseMedia` fail 改为按 `ledger.classifyPickFail(errMsg)` 分三类——取消静默、权限被拒弹「需要相册权限才能识图记账」+「去设置」/「改用手动填」、其他失败 toast「没能打开相册或相机，请重试」；与 F-04 异常表一致。L1 单测已覆盖分类；**真机拒绝路径与 `wx.openSetting` 行为仍待 L3 实测**。
4. ~~按 §9.6 清单把「记账从占位转正」纳入实现排期~~ **已完成**（r62–r64；原清单剥离存档于 [`history/requirements-changes.md`](history/requirements-changes.md) 批 B 条目）。
5. **F05-Q2 已关闭**（2026-11-03 D-177）：统计色板以生产为准，色值由设计师登记于 `prototypes/design-tokens.md`（收入色终值已落定 `#436d54`，2026-11-03-5 round-3 目视 + 主理人定稿）；**F-03 语音侧 LP-01** 真机核对后回写（D-168 维持规格「去设置」，规格不从实现倒推）。

> 需求就绪不等于授权开发或真机验证完成。本模块当前无「需求与原型未同步」的差异项（LP-02 已于 2026-11-03 对齐，仅剩真机实测）。

## 运行观察与改进

不可得（本文件为迁移批起草，无本轮运行统计；后续交接按需追加）。
