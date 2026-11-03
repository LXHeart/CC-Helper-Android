# 评审记录 · 百宝箱（kit）· 2026-11-03-overall-review · round 1

- **评审官**：挑得准（fused-mp-req-team 评审席）；派发入口 `fused-mp-req-team`（整体梳理评审）
- **性质**：整体梳理评审（找不一致与优化空间），非某次交付的验收评审
- **输入版本**：kit/prd.md v0.11（292 行，实读）；requirements/F-01~F-11（抽读 F-01 / F-04 及各文件锚点）；handoff.md（实读）；platform-risks.md（未逐条实读，以 handoff 登记）；prototypes/prototype.html + prototypes/core.js（静态抽核：`:root` 令牌、KIT_ITEMS/CATS、目录渲染与返回条）；prototypes/{design-direction,design-tokens}.md（实读）
- **验证方式限制**：本次**无渲染截图**、未跑闸门、未启动服务；原型行为维度为**静态核验**（HTML 结构 / JS 状态与绑定 / 文案与 AC 对照抽样）；原型视觉维度无法独立目视 → 按已有登记引用并标 NOT-VERIFIED

## 范围 / F-ID

F-01 ~ F-11 全部（索引与结构层面）；抽读 F-01（目录与搜索）、F-04（拼图，KIT-Q04 锚点）；埋点 §6.6（KIT-Q05）；平台风险以 KIT-P01~P08 汇总口径引用。

## 各维度适用与不适用检查

| 维度 | 适用范围 | 本次执行 | 说明 |
|---|---|---|---|
| 需求 | prd v0.11 + F-01~F-11 结构、目标/AC 映射、未决项 | 检查清单全项过（结构层面）；F 子文档抽读 | 无渲染需求 |
| 原型行为 | prototype.html v0.11 + core.js | **静态核验**（抽样）：`:root`、KIT_ITEMS 目录数据、页面骨架与返回条、目录渲染逻辑 | 未做浏览器走查 |
| 原型视觉 | prototype.html v0.11 | **未目视**（无截图能力本次） | 仅核实 `:root` 仍为 r51 绿系 |
| 平台 | KIT-P01~P08 | 未实测（不在本次范围） | 引用 handoff/platform-risks 现状 |

## 实际证据（本席独立核验）

1. **VIS-01 仍成立（本席今日实测）**：`kit/prototypes/prototype.html:9` `:root` 为 `--bg:#F4F8F5; --primary:#3F8265` 绿系；与 `design-tokens.md:14-30`「未跟随 r65 暖纸换色」的登记一致。四原型同款状态见 ledger 评审 R-21 附件说明（横向集中件）。
2. **KIT-Q04 仍成立**：`kit/prd.md:245`（§7.2 Q-04）与 `requirements/F-04-拼图工具集.md:5`（实现按 F04-B2「按比例等分」执行、评审时定稿）锚点均在，状态未变。
3. **KIT-Q05 仍成立**：全仓 grep `kit_open|kit_tool_open|kit_export|kit_fail` 仅命中 7 个**文档**文件（prd/handoff/conversations/WORKING-CONTEXT/迁移方案/盘点/备份），`miniprogram/` 零命中，台账无「不做」决定 → 「规格已定、未实现、无决定」状态不变。
4. **原型目录数据与实现同源**：`prototypes/core.js:44-74` `KIT_ITEMS` 覆盖一期 10 项 + r41~r48 批次至农历（r49~r51 项在后续行），与实现端 29 项、`app.json` 10 条 kit 路由（handoff 实测）同构；目录项注册不进 `core.TOOLS`（KIT-B1~B3）在 `prototype/core.js:58-63` TOOLS 表（无 kit 条目）与合并渲染口径一致。
5. **kit 原型无 view-id 体系**（`design-direction.md:28` 自记）；kit F 文档 AC 采用 `AC-0n` 风格、不带视图列 → AC↔视图映射比其余三模块更弱（横向项 ledger R-21）。
6. 文档结构健康：prd 为「概览+索引」形，§4 索引 11 行全指向存在的 F 文件；§7.2 Q-01 问句已带「实际已走到 29 项，确认时按当前目录为准」的时效注（prd:243）——无过时选项误导。
7. 决策追溯抽查：D-076 终局不做 13 项、D-084 二维码选型、D-086/D-087/D-088 导航口径均在 prd §2.2/§5.1/§9.2 有落点；D-022 视觉方向在 kit design-direction 登记为「授权决定（待关联）」——与项目级选择证据口径一致，未发现「用户已选」被无据断言。

## 已知未决项核实（本模块）

| 项 | 结论 | 依据 |
|---|---|---|
| KIT-Q04 拼图切图比例 | **仍成立** | prd.md:245 + F-04:5 锚点在，待用户评审时定 |
| KIT-Q05 埋点 4 事件去留 | **仍成立** | 今日全仓 grep 实测：仅文档命中，实现/决定双缺 |
| VIS-01（kit 部分） | **仍成立** | prototype.html:9 绿系实测；对齐改造仍未获决定 |

## 分维度结论

| 维度 | 结论 | 理由 |
|---|---|---|
| 需求 | **PASS**（梳理级） | 结构完整、映射齐全、未决项登记如实；仅 1 条低价值建议（R-23），无新增阻塞 |
| 原型行为 | **NOT-VERIFIED** | 本次仅静态抽核；handoff 记录无覆盖 v0.11 全量的独立走查（L1 断言 4162 项绿 ≠ 页面行为走查） |
| 原型视觉 | **NOT-VERIFIED** | 无截图未目视；且与项目当前暖纸方向不一致（VIS-01） |
| 平台 | **NOT-VERIFIED** | KIT-P01~P08 多数 ⏳；L3 真机 41 行 0 行真机通过（handoff awk 统计） |

**总评：NOT-VERIFIED**（驱动项：原型视觉 + 原型行为 + 平台；需求维度无阻塞）。

## 未验证项

- 原型 v0.11 渲染画面与交互全量走查（本次静态抽样不替代）；视觉品质判断（无截图）；L3 真机全量；platform-risks ⏳ 项。

## 问题表

| R-ID | 维度 | 级别 | 证据（file:line） | 影响 | 责任成员 | 状态 |
|---|---|---|---|---|---|---|
| R-23 | 需求 | 建议-低价值 | `requirements/F-01-工具目录与搜索.md:66-71` AC-01~06 覆盖搜索/分类/占位/断言，但 prd.md:36 G-1「≤2 次点击到达任一小工具」无可观察 AC 落点 | 目标 G-1 无法按 AC 判定达成；用户评审时无验收抓手 | 需求分析师 | 待处理 |
| R-24 | 原型行为 | 建议-低价值 | `prototypes/design-direction.md:28`「原型未建 view-id 体系」；kit F 文档 AC 不带视图列 | 走查证据无法锚定视图，与 ledger/todo/weight 的 view-id 口径进一步分裂（横向见 ledger 评审 R-21） | 原型席 | 待处理 |

（VIS-01 / KIT-Q04 / KIT-Q05 为已登记未决项，见上「已知未决项核实」，不重复编号。）

## 下一步

1. 用户评审时逐条拍板 Q-01（按 29 项目录追认）/ Q-02（名字）/ Q-04（切图比例）/ KIT-Q05（埋点补实现或定不做）→ 过则记 v1.0 基线。
2. VIS-01 若拍板补绘，kit 原型随 ledger/todo/weight 并案处理（含字体栈差距，design-tokens.md:31）。
3. 横向项见 ledger 评审 R-21~R-25（view-id 体系、权限文案、清空粒度、语音落库模式、来源标记）。
