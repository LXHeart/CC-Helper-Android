# 项目外壳与跨模块专项（project）· 当前交接状态

> 建立于 2026-11-02（迁移批 C · 方案 #53/§4.3）。跨团接入按 [交接约定](/Users/LXH/.zcode/skills/fused-mp-req-team/references/handoff-contract.md)。本模块承载工具箱外壳、冷启动/默认工具、今日总览与项目级视觉/体验系统；就绪状态依据批 C 各席位实际产出核对（证据指针见各节）。

- **项目与恢复入口**：project_root `/Users/LXH/claude/CC Helper`；context_path `docs/requirements/WORKING-CONTEXT.md`；decision_log_path `docs/requirements/history/decisions.md`
- **需求与本交接**：requirements_path [`./prd.md`](prd.md)（原 PRD §4.4/§5.8/§5.9 + §4.1 P7/P36，批 C 拆分新建，205 行）；专项需求 [`./requirements/F-01-原型优化-暖纸调性与今日总览.md`](requirements/F-01-原型优化-暖纸调性与今日总览.md)（原需求摘要迁入 T21 整理，545 行）；requirements_handoff_path 本文件
- **原型与平台依据**：
  - prototype_path = 仓库根 [`prototype/index.html`](../../../prototype/index.html)（工具箱/今日总览外壳部分，H5 评审形态；本模块无独立原型入口）；小程序实装 `miniprogram/pages/{tools,overview}/index`
  - design_direction_path = [`./prototypes/design-direction.md`](prototypes/design-direction.md)（43 行；选择状态**授权决定（待关联）**；视觉验证 **NOT-VERIFIED**；6 个未决项）
  - design_tokens_path = [`./prototypes/design-tokens.md`](prototypes/design-tokens.md)（1596 行合并稿，设计系统 §2–§7 主源 + 视觉定稿有效部分→§10；本次迁移未改任何令牌值；§2.1/§2.2 两端 71 令牌各恰 1 处）
  - 体验规范 = [`./prototypes/ux-spec.md`](prototypes/ux-spec.md)（1633 行；**minicheck 运行时解析**，§6.1 表/emoji 码点/字形清单/85vh 段落逐字冻结）
  - platform_risks_path = [`./platform-risks.md`](platform-risks.md)（181 行：P1–P8 平台机制禁止项 + 响应式/安全区 + B2 H7/H9；**H7 现状冲突待用户拍板**）
  - research = [`./research.md`](research.md)（外部参考样例指针登记）

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求（外壳层） | `./prd.md` | r66 稿口径（工具箱/冷启动/注册表自 r28 多轮落地，今日总览 r66–r69 落地） | 文本编辑器；ADR-001（D-027）为架构依据 |
| 需求（原型优化专项） | `./requirements/F-01-…md` | 需求摘要 2026-10-29 稿 + T21 整理（§〇 基线段/C-4 回执/D-1 旧值表剥入 `./history/requirements-changes.md`） | 文本编辑器；验收 G/A/B/C/D 组 |
| 视觉系统 | `./prototypes/{design-direction,design-tokens,ux-spec}.md` | 迁移版 2026-11-02（内容基线 r65 定稿 + r66–r70 修正） | 文本编辑器；令牌对账锚=expiry/prd.md §8.1/§8.2 |
| 原型 | `prototype/index.html`（外壳部分） | 与 expiry 共用同一文件；变更记录止于 v1.5/r24（断档说明见 `../expiry/history/prototype-changes.md`） | 浏览器；当前版本未走查未目视 |

## 按功能就绪情况

| F-ID / 规格 | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| prd.md §4.4 工具箱架构与冷启动 | 授权决定（待关联）D-027（ADR-001 转述「用户拍板 2026-10-22」） | 就绪·已实现 | 默认工具规则/占位不可点 | NOT-VERIFIED（需求侧无评审记录） |
| prd.md §5.8 F8 工具箱（P7） | 同上；百宝箱合并渲染一张卡（D-086）、不可设默认（D-087） | 就绪·已实现 | — | NOT-VERIFIED |
| prd.md §5.9 今日总览（P36） | 授权决定（待关联）D-051；D-065/D-066 代理默认方案 | 就绪·已实现（r66–r69） | 不设默认、零新增埋点（D-065） | NOT-VERIFIED |
| F-01 原型优化专项（A 今日总览/B 工具箱分组/C 图表/D 换肤） | D-048/D-050/D-051 均「授权决定（待关联）」 | 就绪·已实现（r65–r71） | 视觉方向选择状态待关联（design-direction 文首） | **历史评审：phase4 质量审查 PASS_WITH_FIXES**（冻结快照 7232ccb3，行号为快照语义；`./history/reviews/2026-10-30-phase4-质量审查.md`）——不沿用为当前版本 PASS |

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd.md + F-01 当前稿 | **NOT-VERIFIED**（当前版本无需求侧评审） | 历史：phase4 质量审查 PASS_WITH_FIXES（快照语义，P1-A/P2-5/P2-6 规格侧待修项已在 F-01:410-413/design-tokens 同步，盘点 design.md §3-18） |
| 原型行为 | prototype/index.html 外壳部分 + 小程序 tools/overview | **NOT-VERIFIED**（当前版本） | 历史：r66 视觉走查 `./history/walkthroughs/2026-10-29-r66-原型优化走查.md`（headless 截图，旧版本） |
| 原型视觉 | 全部 35 页（D-048 范围） | **NOT-VERIFIED**（本次迁移未渲染、未目视） | design-direction.md「当前视觉验证」；design-tokens.md「视觉验证状态」；批 C 设计师实测仅令牌一致性（§2.1/§2.2 equal、两端 mismatch 0）与 ux-spec 解析锚一致（UX-A-22 identical） |
| 平台 | P1–P8 / RS / SA / H7 / H9 | **按条分态**：P1–P7 已闭环（第四闸在守，平台席逐条 grep 实测）；P8 闸门盲区；**H7 待处理（现状冲突）**；H9 已闭环 | `./platform-risks.md` 各条「落实状态」 |

- 当前视觉方向：`./prototypes/design-direction.md`——Default (Neutral Modern) 骨架 + Warm Editorial 排版 + 样例暖纸色板；采用依据 D-022/D-050/D-051/D-048（全部「授权决定（待关联）」，未关联用户实际答复原文；影响整体观感的新选择须先向用户核实）
- 总评：**NOT-VERIFIED**（范围：外壳层需求、F-01 专项、视觉系统当前版本）
- 已实际验证（机器层）：令牌两端一致（批 C 设计师脚本 `tok_check`：§2.1/§2.2 equal、count 71/71、原型 `:root` 与小程序 `page{}` mismatch 0）；ux-spec 被解析段落与原文 identical（`ux_anchor_check`）；合并前原文快照 cmp 一致；全项目 L2 冒烟 r64 18/18
- 未验证：视觉目视；35 页真机；H7 头部条替代实现是否存在
- 平台证据：platform-risks.md P1–P7 断言行号（minicheck :893/:723/:6021·6125·6255/:6019·6123/:784/:550）平台席 2026-11-02 实测
- 非阻塞遗留（design-direction「未决项」6 条 + 设计师待追加）：①H7 模块头部条未落地（D-070/D-148）；②kit 原型仍 r51 绿系；③收入色板令牌化随 ledger F05-Q2；④工具名两端不一致（小程序 36rpx 无衬线栈 vs 规格衬线 17px）；⑤原型 FAB/主按钮阴影仍 plum（`prototype/index.html:543/:654`）；⑥选择状态待关联；另 ux-spec §6.3 八条 L3 建议仅 L3-28 入清单
- 模拟限制：无真机渲染；样例 HTML 本次未重新目视（借鉴结论来自原设计系统记载）

## 当前差异与下一步

- 规格↔实现差异：**H7**（B2 规格「必须自绘头部条」vs 现状 6 页无 `navigationStyle:"custom"`、app.json 全局暖纸色）——待用户在「维持现状/按 B2 实施」间拍板，拍板前「每模块一个头部色」不得当已实现事实引用；工具名/阴影两处两端不一致（⏳，design-tokens §5.5/§2.5）。
- 文档侧待主理人定：需求摘要时点附录是否移归 `./history/prototype-changes.md`（分析师待追加 2）；PRD §8.1「唯一规格来源」措辞是否改（设计师待追加 6）。
- 下一步：用户拍板 H7；批 E 同步 minicheck 对 ux-spec/design-tokens 的读取路径与注释；视觉目视验证另立走查轮（需截图提供者与复核人）。

## 运行观察与改进

不可得（文档迁移批 C 交接产物，无本周期运行数据）。
