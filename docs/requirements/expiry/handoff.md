# 保质期管家（expiry）· 当前交接状态

> 建立于 2026-11-02（迁移批 C · 方案 #53/§4.3）。跨团接入按 [交接约定](/Users/LXH/.zcode/skills/fused-mp-req-team/references/handoff-contract.md)。就绪状态依据批 C 各席位实际产出核对登记（见各节证据指针），不凭方案假设。

- **项目与恢复入口**：project_root `/Users/LXH/claude/CC Helper`；context_path `docs/requirements/WORKING-CONTEXT.md`；decision_log_path `docs/requirements/history/decisions.md`（D-001 起）
- **需求与本交接**：requirements_path [`./prd.md`](prd.md)（r66 稿 · 3473 行 `wc -l` 2026-11-02 13:44 稿，批 C 拆分整理版）；requirements_handoff_path 本文件；功能子文档 `./requirements/F-01…F-07.md`（规格原文逐字搬运，AC 映射到 §13 DoD，合计 59 条 AC 行）
- **原型与平台依据**（直接指针，①派发简报通常只带本文件）：
  - prototype_path = **仓库根 [`prototype/index.html`](../../../prototype/index.html)**（工程入口，规范允许既有工程沿用原位置；配套 `prototype/core.js`（L1 纯逻辑层，61 成员=51 函数+8 常量+2 存取器）与 `prototype/dist/保质期管家-原型.html`）。expiry **不建**模块级 prototypes/ 目录
  - design_direction_path / design_tokens_path = **项目级权威** [`../project/prototypes/design-direction.md`](../project/prototypes/design-direction.md)（选择状态「授权决定（待关联）」）、[`../project/prototypes/design-tokens.md`](../project/prototypes/design-tokens.md)（71 令牌唯一设计规格源）——expiry 无模块级副本；对账锚为本模块 prd.md §8.1/§8.2
  - platform_risks_path = [`./platform-risks.md`](platform-risks.md)（原官方口径台账，17 条 OF/U 核实底账，DoD 89 双向对账对象）

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | `./prd.md` + `./requirements/F-01…F-07.md` | r66 稿（批 C 拆分版 2026-11-02；版本头双态「已实现多轮 / 需求从未正式评审」） | 文本编辑器；§12 埋点与 §13 DoD 全表保留在 prd.md（D-003），DoD 107–122 归属指针见 §13 前言 |
| 原型 | `prototype/index.html`（H5 评审形态） | 原型变更记录止于 v1.5/r24（`./history/prototype-changes.md`，尾部含 r27–r66 断档说明） | 浏览器直接打开；**当前版本未走查、未目视（见下）** |

## 按功能就绪情况

> 用户确认状态统一口径：需求稿从未正式评审（prd.md 版本头双态），历史裁决多为「授权决定（待关联）/历史摘要」（台账 §二）；已实现状态多轮落地、逐条以 prd.md §13 DoD 为准。视图对照见各 F 文档头部「视图」行（P1–P6 ↔ `pages/{home,add,detail,category,settings,alert}/index`；F-07 为数据层无独立页面）。

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 首页（10 AC） | 历史摘要/授权待关联（从未正式评审） | 就绪（规格定稿并多轮实现） | #6 排序已决（D-035）、#18 已决（D-042） | NOT-VERIFIED |
| F-02 添加与识别（21 AC） | 同上；#23 已决（D-016/D-015/D-017 用户原话链） | 就绪 | F2.7.1 规格钉在 prd.md（T02），F-02 以指针引用 | NOT-VERIFIED |
| F-03 详情（2 AC） | 同上 | 就绪 | **#21 恢复提醒入口归 v1.1（未决，D-045）** | NOT-VERIFIED |
| F-04 分类（2 AC） | 同上 | 就绪 | — | NOT-VERIFIED |
| F-05 设置（9 AC） | 同上；密钥自配口径 D-011（待关联） | 就绪 | — | NOT-VERIFIED |
| F-06 提醒（4 AC） | 同上；放弃订阅消息 D-019 | 就绪 | **#8 v1.1 是否恢复订阅消息（未决，须显式授权破零云函数）** | NOT-VERIFIED |
| F-07 数据持久化（11 AC） | 同上 | 就绪 | 导出 11 键闭集已决（§16.2 #21 行） | NOT-VERIFIED |
| §12/§13 公共（埋点/DoD 全表） | 同上 | 就绪（保留在本模块 prd.md + 归属指针，D-003） | DoD 107–122 属 kit/weight/ledger/todo（§13 前言指针） | NOT-VERIFIED |

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd.md r66 稿（批 C 拆分版） | **NOT-VERIFIED**（需求稿从未正式评审） | prd.md 版本头双态；台账 §二；expiry/history/ 下无 reviews/ |
| 原型行为 | prototype/index.html 当前版本 | **NOT-VERIFIED**（走查记录止于 v1.5/r24，其后原型变更见断档说明） | `./history/prototype-changes.md`（批 A #6 迁入+T28 补记）；批 C 分析师拆分验证（零丢失核对通过）非走查 |
| 原型视觉 | 同上 | **NOT-VERIFIED**（未渲染、未目视） | 项目级 design-direction.md「当前视觉验证 NOT-VERIFIED」 |
| 平台 | 17 条 OF/U 核实底账 | **已核实/待核实按条登记**（U 类兜底如实） | `./platform-risks.md`（批 C 平台席：DoD 89 全断言复刻 283 项 PASS）；修订流水在 `./history/platform-changes.md` |

- 当前视觉方向：项目级 `../project/prototypes/design-direction.md`（D-022/D-050/D-051，「授权决定（待关联）」）
- 总评：**NOT-VERIFIED**（范围：本模块全部需求与原型，r66 稿口径）
- 已实际验证（机器层，非评审）：①DoD 89 台账↔§14.4 双向对账（批 C 复刻 283 项 PASS）；②全项目 L2 页面级冒烟 r63 16/16、r64 18/18（`../history/requirements-changes.md` r63/r64 条目、`docs/development/project/history/2026-10-29_31-闸门基线与r66-r71轮次记录.md`）；③§16.2 解析器同款逻辑拆分后复测：20 已决+2 未决（#8/#21）、编号行 22、集合不变（批 C 分析师实测）
- 未验证：**L3 真机全量未验**（`docs/testing/L3真机验收清单.md` §0 基线 14 条 + §5~§20 二期补充 98 条 = 112 条口径，:39 r61 更正；清单已迁 docs/testing/·批 D #55，由用户执行、agent 不得代填）；当前原型版本行为与视觉；密钥真机链路
- 平台证据：见 platform-risks.md 逐条「核实状态」三态
- 非阻塞遗留：①prd.md §4.1 注释块「目录项合计 16 个」与实测 KIT_ITEMS 29 分叉（原文保留，待主理人拍板，见 conversations 批 C 分析师小节待追加 4）；②ux-spec §6.3 七条 L3 建议项未入清单（归批 D/用户）
- 模拟限制：H5 原型仅为评审形态（r24 明确，非交付目标）；L3 真机项全部未执行

## 当前差异与下一步

- 本模块需求↔实现：多轮落地、无已知阻塞差异；文档侧唯一已知分叉为上方「目录项 16/29」（注释行，无断言锚）。
- 视觉侧跨模块未决（影响本模块头部观感）：**H7 模块头部条自绘方案未落地、现状冲突，待用户拍板**（`../project/platform-risks.md` §五 H7；D-070/D-148）。
- 下一步：批 D 迁移 L3 清单后保持本表「L3 未验」口径；用户逐条确认 CONFIRM-01 范围内待确认项（WORKING-CONTEXT 未决表）。

## 运行观察与改进

不可得（本文件为文档迁移批 C 交接产物，无本周期运行数据）。
