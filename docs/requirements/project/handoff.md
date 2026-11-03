# 项目外壳与跨模块专项（project）· 当前交接状态

> 建立于 2026-11-02（迁移批 C · 方案 #53/§4.3）。跨团接入按 [交接约定](/Users/LXH/.zcode/skills/fused-mp-req-team/references/handoff-contract.md)。本模块承载工具箱外壳、冷启动/默认工具、今日总览与项目级视觉/体验系统；就绪状态依据批 C 各席位实际产出核对（证据指针见各节）。

- **项目与恢复入口**：project_root `/Users/LXH/claude/CC Helper`；context_path `docs/requirements/WORKING-CONTEXT.md`；decision_log_path `docs/requirements/history/decisions.md`
- **需求与本交接**：requirements_path [`./prd.md`](prd.md)（原 PRD §4.4/§5.8/§5.9 + §4.1 P7/P36，批 C 拆分新建；**当前版本 2026-11-03-2**：D-170 §5.9 F9.2 补第 7 块「全部物品 · 共 N 件」出口——实现端与原型已有、规格补登记；上一轮 2026-11-03-1）；专项需求 [`./requirements/F-01-原型优化-暖纸调性与今日总览.md`](requirements/F-01-原型优化-暖纸调性与今日总览.md)（原需求摘要迁入 T21 整理；**当前版本 2026-11-03-4**：round-2 注记回扫 PJ-RV-04——A-2 指针行块数 6→7〔含 D-170 第 7 块〕；上一轮 2026-11-03-3：TERM-01 头部时点路径注记〔D-180〕；2026-11-03-1）；requirements_handoff_path 本文件
- **原型与平台依据**：
  - prototype_path = 仓库根 [`prototype/index.html`](../../../prototype/index.html)（工具箱/今日总览外壳部分，H5 评审形态；本模块无独立原型入口）；小程序实装 `miniprogram/pages/{tools,overview}/index`
  - design_direction_path = [`./prototypes/design-direction.md`](prototypes/design-direction.md)（43 行；选择状态**授权决定（待关联）**；视觉验证 **NOT-VERIFIED**；未决清单 6 条现况：①③④⑤ 已收口（D-175/D-177/D-179①②）、② 已补绘（2026-11-03-2 · D-176，设计师自评已记、评审官 round-2 目视见各模块 reviews）、⑥ 选择状态仍开放——清单原文归设计师回扫）
  - design_tokens_path = [`./prototypes/design-tokens.md`](prototypes/design-tokens.md)（1596 行合并稿，设计系统 §2–§7 主源 + 视觉定稿有效部分→§10；本次迁移未改任何令牌值；§2.1/§2.2 两端 71 令牌各恰 1 处）
  - 体验规范 = [`./prototypes/ux-spec.md`](prototypes/ux-spec.md)（1633 行；**minicheck 运行时解析**，§6.1 表/emoji 码点/字形清单/85vh 段落逐字冻结）
  - platform_risks_path = [`./platform-risks.md`](platform-risks.md)（181 行：P1–P8 平台机制禁止项 + 响应式/安全区 + B2 H7/H9；H7 已拍板**维持现状**〔D-175〕）
  - research = [`./research.md`](research.md)（外部参考样例指针登记；**§四 = L3-UX01 · L3 清单补录草案（2026-11-03，D-181，待用户勾选）**）

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求（外壳层） | `./prd.md` | r66 稿口径（工具箱/冷启动/注册表自 r28 多轮落地，今日总览 r66–r69 落地）· 2026-11-03-2（D-170：F9.2 补第 7 块「全部物品 · 共 N 件」出口，PJ-RV-01 关闭）· 2026-11-03-1（§5.9 F9.2 块 4 措辞同步 D-063、F9.2 确立为总览块清单唯一权威，PJ-RV-02） | 文本编辑器；ADR-001（D-027）为架构依据 |
| 需求（原型优化专项） | `./requirements/F-01-…md` | 需求摘要 2026-10-29 稿 + T21 整理（§〇 基线段/C-4 回执/D-1 旧值表剥入 `./history/requirements-changes.md`）· 2026-11-03-1（头部验收编号体系说明 PJ-RV-03；A-2 块清单改指针 PJ-RV-02）· 2026-11-03-3（TERM-01：头部时点路径注记，D-180）· 2026-11-03-4（round-2 注记回扫 PJ-RV-04：A-2 指针行块数 6→7） | 文本编辑器；验收 G/A/B/C/D 组（不适用 `F-0X-AC-nn`，与 DoD 107–122 无映射，见 F-01 头部说明） |
| 视觉系统 | `./prototypes/{design-direction,design-tokens,ux-spec}.md` | 迁移版 2026-11-02（内容基线 r65 定稿 + r66–r70 修正） | 文本编辑器；令牌对账锚=expiry/prd.md §8.1/§8.2 |
| 原型 | `prototype/index.html`（外壳部分） | 与 expiry 共用同一文件；变更记录止于 v1.5/r24（断档说明见 `../expiry/history/prototype-changes.md`） | 浏览器；当前版本未走查未目视 |

## 按功能就绪情况

| F-ID / 规格 | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| prd.md §4.4 工具箱架构与冷启动 | 授权决定（待关联）D-027（ADR-001 转述「用户拍板 2026-10-22」） | 就绪·已实现 | 默认工具规则/占位不可点 | NOT-VERIFIED（需求侧无评审记录） |
| prd.md §5.8 F8 工具箱（P7） | 同上；百宝箱合并渲染一张卡（D-086）、不可设默认（D-087） | 就绪·已实现 | — | NOT-VERIFIED |
| prd.md §5.9 今日总览（P36） | 授权决定（待关联）D-051；D-065/D-066 代理默认方案；块 4 文案「前后 7 天」D-063；第 7 块「全部物品」出口补登记 D-170 | 就绪·已实现（r66–r69；第 7 块实现本就存在，规格补登记） | 不设默认、零新增埋点（D-065） | NOT-VERIFIED；2026-11-03-2 F9.2 补第 7 块（D-170，PJ-RV-01 关闭）后**待复核** |
| F-01 原型优化专项（A 今日总览/B 工具箱分组/C 图表/D 换肤） | D-048/D-050/D-051 均「授权决定（待关联）」 | 就绪·已实现（r65–r71） | 视觉方向选择状态待关联（design-direction 文首） | **历史评审：phase4 质量审查 PASS_WITH_FIXES**（冻结快照 7232ccb3，行号为快照语义；`./history/reviews/2026-10-30-phase4-质量审查.md`）——不沿用为当前版本 PASS；2026-11-03-1 头部与 A-2 修正后**待复核**（PJ-RV-02/03） |

## 需求就绪 · 待②实现（2026-11-03-2 起）

> 本模块当前**无直接待②实现项**：D-167（todo 设置页「待办」区块 + 备份 `exportPayload` 补 `todo` 键——本模块设置页 P4 与导出执行页 P35 的行级同步见 `../expiry/prd.md` §4.1）与 D-168（todo/weight 权限被拒弹窗补「去设置」）的 ② 工作登记在 todo / weight；全量见 [`../todo/handoff.md`](../todo/handoff.md) 与 [`../weight/handoff.md`](../weight/handoff.md)「需求就绪 · 待②实现」。D-170 第 7 块出口为规格补登记（实现已有，无 ② 工作）。

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd.md + F-01 当前稿（prd 2026-11-03-2 / F-01 2026-11-03-3） | **NOT-VERIFIED**（2026-11-03 整体梳理评审 round 1 结论 NOT-VERIFIED、无阻塞项；PJ-RV-02/03 已按 A 档修正、PJ-RV-01 已按 D-170 收口〔F9.2 补第 7 块〕，均待评审官复核；2026-11-03-3 为纯指针/草案登记〔TERM-01 / L3-UX01 / PRJ-HIST01〕，不改验收语义） | `./history/reviews/2026-11-03-overall-review-round-1.md`；历史：phase4 质量审查 PASS_WITH_FIXES（快照语义，P1-A/P2-5/P2-6 规格侧待修项已在 F-01:410-413/design-tokens 同步，盘点 design.md §3-18） |
| 原型行为 | prototype/index.html 外壳部分 + 小程序 tools/overview | **NOT-VERIFIED**（当前版本） | 历史：r66 视觉走查 `./history/walkthroughs/2026-10-29-r66-原型优化走查.md`（headless 截图，旧版本） |
| 原型视觉 | 全部 35 页（D-048 范围） | **NOT-VERIFIED**（本次迁移未渲染、未目视） | design-direction.md「当前视觉验证」；design-tokens.md「视觉验证状态」；批 C 设计师实测仅令牌一致性（§2.1/§2.2 equal、两端 mismatch 0）与 ux-spec 解析锚一致（UX-A-22 identical） |
| 平台 | P1–P8 / RS / SA / H7 / H9 | **按条分态**：P1–P7 已闭环（第四闸在守，平台席逐条 grep 实测）；P8 闸门盲区；H7 已拍板维持现状（D-175，闭环）；H9 已闭环 | `./platform-risks.md` 各条「落实状态」 |

- 当前视觉方向：`./prototypes/design-direction.md`——Default (Neutral Modern) 骨架 + Warm Editorial 排版 + 样例暖纸色板；采用依据 D-022/D-050/D-051/D-048（全部「授权决定（待关联）」，未关联用户实际答复原文；影响整体观感的新选择须先向用户核实）
- 总评：**NOT-VERIFIED**（范围：外壳层需求、F-01 专项、视觉系统当前版本）
- 已实际验证（机器层）：令牌两端一致（批 C 设计师脚本 `tok_check`：§2.1/§2.2 equal、count 71/71、原型 `:root` 与小程序 `page{}` mismatch 0）；ux-spec 被解析段落与原文 identical（`ux_anchor_check`）；合并前原文快照 cmp 一致；全项目 L2 冒烟 r64 18/18
- 未验证：视觉目视；35 页真机
- 平台证据：platform-risks.md P1–P7 断言行号（minicheck :893/:723/:6021·6125·6255/:6019·6123/:784/:550）平台席 2026-11-02 实测
- 非阻塞遗留（design-direction「未决项」6 条 + 设计师待追加）：①~~H7 模块头部条未落地~~ 已收口（2026-11-03 D-175 维持现状，见 platform-risks H7）；②~~kit 原型仍 r51 绿系~~ **已补绘**（2026-11-03-2 · D-176：kit 原型 `:root` 换暖纸值，设计师自评已记、评审官 round-2 目视见 kit reviews §六）；③~~收入色板令牌化随 ledger F05-Q2~~ 已收口（2026-11-03 D-177 以生产为准，色值登记于 ledger design-tokens）；④~~工具名两端不一致~~ 已收口（D-179① 按实现改规格——design-tokens §5.5 无衬线 18px；原型 `:267-269` 已改，2026-11-03-2 补绘，评审官 round-2 目视确认）；⑤~~原型 FAB/主按钮阴影仍 plum~~ **已改暖棕**（D-179②：`prototype/index.html:543/:654` 用 `--shadow-e3`/`--shadow-fab` 整串，2026-11-03-2 补绘，round-2 代码核验＋目视；design-tokens §2.5 偏差注记归设计师回扫）；⑥选择状态待关联；另 ux-spec §6.3 八条 L3 建议仅 L3-28 入清单（L3-UX01 补录草案已起，D-181）
- 模拟限制：无真机渲染；样例 HTML 本次未重新目视（借鉴结论来自原设计系统记载）

## 当前差异与下一步

- 规格↔实现差异：H7 已收口（2026-11-03 D-175：**维持现状**＝全局默认导航栏；B2 自绘头部条「未实施 · 搁置」，「每模块一个头部色」不再作为规格或对账依据，见 platform-risks H7）；工具名/阴影两处已按 D-179①② 执行完毕（2026-11-03-2 补绘：规格端 design-tokens §5.5 按实现改、原型端 `:267-269`/`:543`/`:654` 已改，设计师自评已记、评审官 round-2 目视见 project reviews §六；design-tokens §2.5/§5.5 状态注记归设计师回扫）。
- 文档侧两项均已收口（2026-11-03-3 · D-180）：需求摘要时点附录已移归 `./history/prototype-changes.md`（PRJ-HIST01）；PRD §8.1 已改「design-tokens = 设计源 / 本节 = 闸门对账锚」口径（TERM-01，见 expiry 模块日志）。
- 下一步：批 E 已同步 minicheck 对 ux-spec/design-tokens 的读取路径（2026-11-02 完成）；视觉目视验证另立走查轮（需截图提供者与复核人；收入色终值随走查轮定，D-177；四模块原型补绘执行归原型师，D-176）。

## 运行观察与改进

不可得（文档迁移批 C 交接产物，无本周期运行数据）。
