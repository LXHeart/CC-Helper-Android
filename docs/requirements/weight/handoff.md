# 瘦了么（weight）· 当前交接状态

- 起草：2026-11-02 · 文档迁移批 B（fused-mp-req-analyst，方案 #40；待主理人终审署名）
- 项目与恢复入口：project_root `/Users/LXH/claude/CC Helper` / context_path [`docs/requirements/WORKING-CONTEXT.md`](../WORKING-CONTEXT.md) / decision_log_path [`docs/requirements/history/decisions.md`](../history/decisions.md)
- 需求与本交接：requirements_path [`docs/requirements/weight/prd.md`](prd.md) **v0.2（2026-11-02 迁移补记升版；v0.1 · 2026-10-25 首版，三轮授权拍板期间未升版）** / requirements_handoff_path 本文件
- 原型与平台依据：prototype_path [`prototypes/prototype.html`](prototypes/prototype.html) v0.1 / design_direction_path [`prototypes/design-direction.md`](prototypes/design-direction.md) / design_tokens_path [`prototypes/design-tokens.md`](prototypes/design-tokens.md)（两份均为最小有据版，2026-11-02 设计席落位）/ platform_risks_path [`platform-risks.md`](platform-risks.md)（WT-P01~P04，2026-11-02 平台席落位）

## 就绪总览（两态分记，T23）

| 维度 | 状态 | 依据 |
|---|---|---|
| **需求就绪** | **就绪（v0.1 起草、六项范围均按授权拍板生效）** —— Q-01~Q-06 六项为**授权代理拍板**（用户 2026-10-26 指示「让主流程继续」= 授权按推荐项开工），**未经用户逐条确认**（确认层开放，WORKING-CONTEXT 未决表 CONFIRM-01 / 台账 D-144） | prd.md §7.2；台账 D-127、D-128、D-129、D-133 |
| **评审** | **NOT-VERIFIED** —— 本模块**从未发生正式需求评审**（v0.1 起草后未经评审即分三阶段实现；ADR-004 亦未经正式评审） | prd.md 文档状态两态分记；ADR-004 状态行；无任何评审记录可引 |
| **已实现** | **是（r52–r59 三阶段 + r60 收尾）** —— 阶段一 L1 `utils/weight.js`（r52）→ 阶段二手动闭环 7 页 `pages/weight/*`（r54–r58）→ 阶段三语音通道 `/pages/weight/voice`（r59）；工具箱第 5 张卡页面层合并渲染（不进 `core.TOOLS`，D-128）；埋点白名单九事件登记（core.js:1020-1034 实测）；schemaVersion=4、导出顶层键 11、路由 36 条含 7 条 weight 页（2026-11-02 实测） | ADR-004 状态行；[history/requirements-changes.md](history/requirements-changes.md) r52 条目；本席 2026-11-02 实测（conversations 批 B weight 小节） |
| **关键未验** | **取整口径原型侧（Q3 / D-005，见下节）、L3 真机全部条目** | 本文件「当前评审与走查」「未验证」 |

> 「需求文档从未正式评审、六项为授权拍板」是**确认层事实**；「已实现并多轮上线」是**实现现实**——两态并存、分别登记，实现完毕 ≠ 用户已确认 ≠ 已评审（同 ADR-004 状态行口径）。

## ⚠️ 待用户拍板：取整口径（Q3 / D-005 / T22）

- **矛盾**：PRD B1.5 = **截断**（67.55 → 67.5，r52 钉死 · D-129），与生产实现 `miniprogram/utils/weight.js:177`（`Math.floor`）**一致**；但原型 `prototypes/prototype.html` 的 `roundToTenth`（:383-385，`Math.round`）与断言脚本 `tools/unit-assert.js:119-121`（期望 67.55 → **67.6**）仍按**被 r52 否决的旧口径（四舍五入）**。
- **后果**：`node docs/requirements/weight/tools/unit-assert.js` 当前 **53 通过 / 0 失败**（2026-11-02 本席实跑），但其中 B1.5 相关断言按旧口径写——**「53 条全绿」不覆盖 B1.5**，不能作为取整口径已验的证据（CHANGELOG r52 §七与 prototype-changes 的旧宣称同此更正）。
- **处置**：按 Q3 保守默认（D-005），本迁移批**未改**原型与断言；待用户在「改原型+断言为截断并重算期望值重跑」与「改 PRD 判据」间拍板（方案推荐前者）。已同步登记于 WORKING-CONTEXT 未决表 **MIG-Q3** 与 prd §6.1 B1.5、F-02 F02-B2/F02-Q2 的现状注记。

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | [`prd.md`](prd.md) + [`requirements/F-01~F-07`](requirements/) | v0.2（r52–r59 按此实现） | 文本阅读 |
| 原型 | [`prototypes/prototype.html`](prototypes/prototype.html) | v0.1（2026-10-25；12 个 view-id；需求 v0.1） | 双击即开（零依赖零构建；2026-10-25 浏览器走查过核心路径） |
| 调研 | [`research.md`](research.md) | R-01~R-20（2026-10-25；原名《调研底账》，2026-11-02 改名迁入） | 文本阅读 |
| 词汇表 | [`GLOSSARY.md`](GLOSSARY.md) | 13 个模块术语（原名 `GLOSSARY-瘦了么.md`，2026-11-02 改名迁入；冲突以根表为准） | 文本阅读 |
| 决策存档 | [`history/decisions/ADR-004`](history/decisions/ADR-004-瘦了么工具的一期范围与识别通道复用.md) | 已按范围实施完毕（r52→r59，状态行 2026-11-02 补记） | 文本阅读 |

## 按功能就绪情况

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 体重首页与快速记录 | 授权拍板生效（D-127 范围内）；🤔 视觉细节未评审 | 就绪（已实现 r52–r58） | — | NOT-VERIFIED（从未正式评审） |
| F-02 手动记一次体重 | Q-01 一天多条已拍板（D-127）；取整=截断已拍板（D-129） | 就绪（已实现 r52–r58）；⚠️ **原型/断言取整口径待拍板（Q3/D-005，不阻塞生产实现）** | Q3 用户拍板 → 改原型+断言并重跑 | NOT-VERIFIED |
| F-03 语音记一次体重 | Q-03 流程性门槛已拍板（D-127）；阶段三收窄三处已定（D-131） | 就绪（已实现 r59）；准确性**无专属 AC**，L3 真机清单如实留「待验」 | 真机语料校准随 L3 执行（用户） | NOT-VERIFIED |
| F-04 趋势与统计 | 授权拍板生效；🤔 图表视觉未评审 | 就绪（已实现 r52–r58；口径与 unit-assert 断言一致，实跑 53/0） | — | NOT-VERIFIED |
| F-05 目标与进度 | Q-05 进一期已拍板（D-127，不做提醒） | 就绪（已实现 r52–r58） | — | NOT-VERIFIED |
| F-06 记录管理 | 授权拍板生效 | 就绪（已实现 r52–r58） | — | NOT-VERIFIED |
| F-07 设置与工具入口 | 授权拍板生效；「设为默认工具/冷启动直达」**一期不适用**（D-128，主动不做附理由） | 就绪（已实现 r52–r58） | 二期触发条件三条（prd §5.1.1） | NOT-VERIFIED |

## 当前评审与走查

| 维度 | 适用范围/当前版本 | 结论 | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd v0.2 全模块 | NOT-VERIFIED（从未正式评审；六项授权拍板生效） | prd 文档状态；台账 D-127 |
| 原型行为 | prototype.html v0.1 核心路径（工具箱→首页→手动→单位切换→语音→趋势） | NOT-VERIFIED（有 2026-10-25 **制作者自查走查**：修掉 7 处真缺陷、已验路径与未验清单在 [history/prototype-changes.md](history/prototype-changes.md)；无独立复核） | 原型席自查记录（2026-10-25） |
| 原型视觉 | 12 个 view-id / 1280×720 桌面视口 | NOT-VERIFIED（未目视复核；原型 `--wt-*` 青绿系为 r52 时点自选、早于 r65 暖纸，属待对齐事实——见 [design-direction.md](prototypes/design-direction.md)） | 设计席文档登记（2026-11-02） |
| 平台 | 语音链路（麦克风/合法域名/隐私指引）与存储、命名 | NOT-VERIFIED（本地代码级已核；官方外部口径 ⏳ 待核实：隐私指引声明、合法域名后台配置） | [platform-risks.md](platform-risks.md) WT-P01~P04（平台席，2026-11-02） |

- **总评**：NOT-VERIFIED（范围：全模块；对应 prd v0.2 / prototype v0.1）。
- **已实际验证**：`tools/unit-assert.js` 53/53（2026-11-02 实跑；⚠️ 不含 B1.5 截断口径，见上）；原型 2026-10-25 自查走查路径见 prototype-changes「二、已验证通过的路径」。
- **未验证**：① L3 真机全部瘦了么条目（`docs/L3真机验收清单.md` 瘦了么节，全部 ⬜ 待验——清单由**用户执行、agent 不得代填**）；② 真机语料下的单位识别准确性（Q-03 收口后仍需实测观察）；③ 375×812 视口吸底（F-02-AC-20，原型未验）；④ 语音 6 种异常态的原型逐个实走（逻辑在代码里、未逐个走查）。
- **模拟限制**（原型 2026-10-25，原文见 prototype-changes「三」）：真实 ASR 与语义抽取（零网络请求、预设 7 场景）；真实存储读写（内存模拟，故障注入仅验证界面切换）；真实导出（未接，仅入口与说明）；真机布局（仅桌面视口走查）。
- **平台证据**：WT-P01（敏感信息出网，本地防线已核、隐私指引声明 ⏳）、WT-P02（`api.minimaxi.com` 合法域名发布前置 ⏳）、WT-P03（存储格式）、WT-P04（名字撞车，D-133 处置沿用+App 内注明）。
- **非阻塞遗留**：原型视觉待对齐（design-direction 已登记，与 kit/todo/ledger 原型同款未决）；F02-Q3「长按清空」等评审可加项未决。

## view-id ↔ 实现页面对照（12 视图 → 7 页 + 共享工具箱页）

| view-id（原型） | 实现页面（`miniprogram/pages/`） | 说明 |
|---|---|---|
| `mp-toolbox` | `tools/index`（共享） | 瘦了么第 5 张卡为**页面层合并渲染**（`weight.WT_TOOL`，不进 `core.TOOLS`，D-128；tools/index.js 实测） |
| `mp-weight-home` / `mp-weight-empty` | `weight/index` | 空态为同页状态，非独立路由 |
| `mp-weight-add` | `weight/add` | |
| `mp-weight-unit-picker` | `weight/add` 页内弹层 | 单位选择器非独立路由 |
| `mp-weight-voice` / `mp-weight-voice-review` | `weight/voice` | 核对浮层为**页内浮层**（阶段三定案 §9.2.3 / D-131）；跨页带值走 `utils/weight-handoff.js` 内存范式 |
| `mp-weight-list` | `weight/list` | |
| `mp-weight-entry-detail` | `weight/detail` | |
| `mp-weight-stats` | `weight/stats` | |
| `mp-weight-target` | `weight/settings` 页内区块 | 目标设置在 F-07 设置页内（F-05），非独立路由 |
| `mp-weight-settings` | `weight/settings` | |

> 路由现状：`app.json` 36 条，其中 `pages/weight/*` 7 条（index/add/stats/list/detail/settings/voice，2026-11-02 实测）。

## 编号与口径说明（H-01：不重编号）

- **AC 双风格并存**：子文档内部用 `AC-01…`，跨文档引用用 `F-0X-AC-NN`（如 `F-02-AC-08`）；两套指同一批条目，**不重编号**。
- **R 三义并存**：prd §8 `R-1~R-8` = 产品风险；research.md `R-01~R-20` = 调研证据；platform-risks.md `WT-P01~P04` = 平台风险（收编 R-1/R-3/R-6）——以**文件路径 + 编号**区分。
- **D 两层并存**：ADR-004 内 `D1~D11` 为该文档局部编号；项目台账 `D-126~D-133`、`D-005` 为全项目唯一 D-ID（映射见台账「ADR 映射表」）。
- **Q 两层并存**：prd §7.2 `Q-01~Q-06`（已拍板）与各子文档 `F0X-QN`（部分已随拍板收口，见各文件「开放问题」表）；WORKING-CONTEXT `MIG-Q3` 为迁移期未决（取整口径）。

## 当前差异与下一步

1. **Q3 / D-005 取整口径待用户拍板**（见专节）——拍板后改原型 `roundToTenth` + `unit-assert` 期望值并重跑（推荐），或改 PRD B1.5 判据。
2. **CONFIRM-01**：Q-01~Q-06 六项授权拍板待用户逐条确认（不阻塞已上线功能）。
3. **原型视觉对齐**：模块原型（r52 青绿系）与项目暖纸方向（D-022）的差距待拍板（design-direction「待对齐事实」；与 kit/todo/ledger 原型同款未决，可并案处理）。
4. **发布前置**（用户操作）：mp 后台《用户隐私保护指引》声明麦克风与第三方传输去向（WT-P01）、`api.minimaxi.com` 合法域名加白（WT-P02）；L3 真机验收全批待执行。

> 需求就绪 ≠ 已授权生产变更 ≠ 真机能力已验证。本文件只保留当前结论；历史评审与操作记录通过 [history/](history/) 定位。
