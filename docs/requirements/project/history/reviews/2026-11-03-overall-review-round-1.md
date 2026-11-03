# 评审 · project（项目外壳层）整体梳理 round 1

- cycle-id：`2026-11-03-overall-review`（round 1 / 用户原话「再整体梳理一遍现有需求和原型，看一下是否有可以调整优化的地方」）
- 评审官：挑得准（fused-mp-req-team 评审官席）
- 性质：整体梳理评审（找优化空间），非验收某次交付
- 方式与限制：**只读静态核验**——未渲染原型、未目视任何画面、未实跑任何闸门；ux-spec.md 为 minicheck 运行时解析文件，本轮只读不改
- 与 expiry 模块同轮评审的分工：`../../expiry/history/reviews/2026-11-03-overall-review-round-1.md` 承载 expiry 主模块；本文件承载 project 外壳层（P7/P36、项目级视觉/导航规格、跨模块视觉未决）

## 一、输入版本（2026-11-03 实读）

| 文件 | 规模 | 读法 |
|---|---|---|
| `docs/requirements/project/prd.md` | 205 行 | 全读 |
| `requirements/F-01-原型优化-暖纸调性与今日总览.md` | 546 行 | 全读 |
| `prototypes/design-direction.md` | 43 行 | 全读 |
| `prototypes/design-tokens.md` | 1596 行 | 定向读（§2.5 阴影、§5.5 分组导航、章目录） |
| `prototypes/ux-spec.md` | 1633 行 | 定向读（§6.2/§6.3/§7，:1495-1554） |
| `platform-risks.md` | 181 行 | 全读 |
| `handoff.md` | 58 行 | 全读 |
| `prototype/index.html` | ~3455 行 | 定向读（renderTools :1505-1566、renderOverview :1778-1929、.fab :541-546、.btn-primary :651-657、weekstrip 样式与 `data-ui*` 状态缝） |
| `prototype/core.js` / `miniprogram/utils/core.js` | TOOLS 表 | 定向核对（:58-63 一致） |
| `miniprogram/app.json`、`pages/tools/index.wxss`、6 页 index.json | — | 定向核对（H7/VIS-02①） |
| `../history/decisions.md`（D-059/D-063/D-065/D-066/D-141 等）、`history/requirements-changes.md`、`history/prototype-changes.md`、`history/reviews/`（phase4 + 体验体检） | — | 定向核对（R-ID 占用、PRJ-HIST01） |

## 二、范围 / F-ID

- prd.md：§4.1（P7/P36 两行）、§4.4（注册表/冷启动/设默认/数据归属）、§5.8 F8（F8.1–F8.6）、§5.9 F9（F9.1–F9.6）
- requirements/F-01：原型优化专项 A（今日总览）/ B（工具箱分组）/ C（图表卡片）/ D（换肤）+ G/A/B/C/D 四组验收
- 项目级视觉三件套（design-direction / design-tokens / ux-spec）+ platform-risks（P1–P8、R-0/HZ/CT/CTEX/SA/LAY、H7/H9）

## 三、各维度适用与检查情况

| 维度 | 适用 | 本轮实际做了什么 | 结论 |
|---|---|---|---|
| 需求 | 适用 | prd 全读 + F-01 全读 + 三件套定向读；选择依据核验（design-direction 文首「授权决定（待关联）」与 decisions.md D-022/D-050/D-051/D-048/D-063 现状）；块口径交叉核对 | **NOT-VERIFIED** |
| 原型行为 | 适用（静态核验） | tools 页 4 段结构与 DoD 94 引导文案逐字（:1548-1565，TAB 置空 :1565 符合 C11/B7）；overview 块结构/全局口径不写回（:1779-1791）/评分卡空态不显示假分（:1807-1816）/快速开始 3 格 aria-label 含「仅在小程序端」（:1844-1855）/「全部 N 件 →」仅 >5 条（:1871）；`data-ui*` 状态缝与焦点管理（:2678-2689） | **NOT-VERIFIED**（静态抽查一致，整体走查未做） |
| 原型视觉 | 适用但缺能力 | 未渲染、未目视；引用已登记偏差（VIS-②代码级复核命中、H7 实测命中） | **NOT-VERIFIED** |
| 平台 | 适用 | H7 现状复核（6 页 index.json 无 `navigationStyle`、app.json:42 全局 `#f5f0e8`）；P1–P7 落实状态引既有 grep 记录（本轮未重跑）；P8 盲区知悉 | **NOT-VERIFIED**（H7 待拍板；闸门未复跑） |

**总评：NOT-VERIFIED。** 无阻塞项（无 REVISE 依据）；但视觉方向选择证据未关联用户原始答复（design-direction.md:6 自述，影响「整体观感新选择须先向用户核实」的效力）、当前版本无视觉目视、无当前版本走查、H7 平台事实待拍板——维持 NOT-VERIFIED。

## 四、实际证据（静态核验命中项）

- **F8 与原型一致**：4 段结构（品牌头 :1549-1555 / 今日总览入口卡 :1556-1560 / 分组导航 :1543-1547 / 引导文案 :1562-1564）；分组表 `TOOL_GROUPS`（:1439/:1448）与 F8.2 三组逐名一致；工具箱不渲染底部导航（:1565 `TAB.innerHTML=""`）。
- **F9 与原型基本一致**：overview 全局口径（:1779-1791，局部派生列表不写回 UI 状态 = F9.4）；评分卡空态「还没有数据」+「记下第一件物品」不显示假分（:1807-1816 = F9.3）；「即将过期」取前 5、「全部 N 件 →」（:1859-1871 = F9.2 块 3）；「前后 7 天」7 日条复用 `weekStripHTML`（:1874-1875、:1904-1906）；记账/待办区为「仅小程序端/还没记过账」引导态（:1877-1887 = F9.5 不造假数据）。**例外：尾部多一个规格未登记的「全部物品」区（见 PJ-RV-01）。**
- **D-063 落地**：7 日条标题实为「前后 7 天」（:1905），与 decisions.md:101（「近 7 日」→「前后 7 天」）一致；非颜色线索（虚线/删除线/「已过」/「—」/「今天」反白）样式齐备（:414-434）。
- **注册表一致性**：core.js TOOLS（expiry/ledger/todo/countdown）↔ prd §4.4.1 逐名一致；`resolveDefaultTool` 容错（core.js:71-74）符合 §4.4.2 末行。
- **现有评审资产**：project/history/reviews/ 已有两份（2026-10-28 体验体检 P-xx/K-xx 号、2026-10-30 phase4 质量审查 P0/P1/P2 号，快照语义并自注行号已漂移）——本轮新编号用 PJ-RV- 前缀避免撞号。

## 五、需求文档结构健康度（本次梳理专项）

1. **project/prd.md（205 行）**：干净的「归属拆分」形态——正文只留外壳层规格，其余以指针指向 expiry/kit/weight/ledger/todo 各 prd；:152-154 有连续两个 `---` 分隔线的排版瑕疵（无害）。
2. **requirements/F-01（546 行）**：需求摘要体；§〇 基线/C-4 回执/D-1 旧值表/附录时点已剥离至 history/requirements-changes.md（:3 头注），剥离链完整。**注意点**：①它同时是「需求规格」和「施工/验收清单」（G/A/B/C/D 四组验收），编号体系与 expiry 模块 `F-0X-AC-nn` 不同——建议文件头加一行 AC 体系说明（见 PJ-RV-03）；②总览内容块口径与 prd §5.9 F9.2 不同源（见 PJ-RV-02）。
3. **design-tokens.md（1596 行）**：唯一权威定位清晰（§2 两端 71 令牌、§3 对比度实测、§7.3 平台禁止项、§10 身份色冻结）；与 PRD §8.1 的双头表述问题归 TERM-01（已登记，expiry 评审文件 §六核实仍成立）。
4. **ux-spec.md**：minicheck 逐字冻结文件（handoff.md:11），本轮未动；其 §6.3 的 8 条 L3 建议收录现状 = L3-UX01（已登记，仍成立，不新登记）。
5. **history 组织（PRJ-HIST01）**：prototype-changes.md 已建立（CHG-P-001，:1-13 去向表）；需求摘要时点附录仍留在 requirements-changes.md §四（:169-171）——两文件所有权划分待主理人定，**仍成立**。

## 六、已知未决项逐项核实（本轮证据时点 2026-11-03）

| 登记项 | 现状证据 | 判断 | 建议处理 |
|---|---|---|---|
| Q-A23 / H7 头部条 | project/platform-risks.md:157-164（落实状态「待处理」）；本席实测：`miniprogram/pages/{home,add,detail,category,settings,alert}/index.json` grep `navigationStyle` 零命中、app.json:42 全局 `#f5f0e8` | **仍成立** | 用户在「维持现状/按 B2 实施」间拍板；拍板前「每模块一个头部色」不得当已实现事实引用（design-tokens §10.5 同口径） |
| VIS-02 ①工具名字体栈 | miniprogram/pages/tools/index.wxss:177 `.tool-name{font-size:36rpx;…}` 无衬线栈；规格侧 design-tokens §5.5 与原型 :267-269（转述）为衬线 17px | **仍成立** | 二改一，随视觉走查轮 |
| VIS-02 ②原型 plum 阴影 | prototype/index.html:543（`.fab` `rgba(77,48,69,.42)`）、:654（`.btn-primary` `rgba(77,48,69,.28)`）；design-tokens §2.5:253/:257 规定 `--shadow-e3`/`--shadow-fab` 暖棕整串，:262 已登记此偏差 | **仍成立** | 原型侧改用令牌整串 |
| TERM-01 权威措辞 | expiry/prd.md:946「唯一规格来源」未改；本模块 design-tokens/ux-spec/platform-risks 内旧称谓引用合计 ~16 处（活文档） | **仍成立** | 主理人拍板后一次性处理 |
| L3-UX01 | ux-spec.md:1509-1524 自述：8 条仅 L3-28 入清单（#16/L65-1~3），余 7 条 0 命中 | **仍成立** | 用户决定是否补录 |
| PRJ-HIST01 | 见 §五.5 | **仍成立** | 主理人定 requirements-changes.md 与 prototype-changes.md 的所有权边界 |
| design-direction 未决 6 项（模块内登记） | design-direction.md:35-41：①H7 未落地 ②kit 原型 r51 绿系 ③收入色板随 ledger F05-Q2 ④工具名两端不一致 ⑤FAB/主按钮 plum 阴影 ⑥选择状态待关联——本轮逐条复核 ①④⑤命中、②③未见反转证据、⑥仍在（文首 :6） | **6 项全部仍成立** | 按各自归属处理；⑥关联 CONFIRM-01，用户逐条确认前不作为「用户已选」依据 |

## 七、问题表（新编号自 PJ-RV-01 起；P-xx/K-xx/P0/P1/P2 已被既有两份评审占用，规避）

| R-ID | 维度 | 级别 | 证据（file:line，2026-11-03 实读） | 问题与建议 | 影响 | 责任 | 状态 |
|---|---|---|---|---|---|---|---|
| PJ-RV-01 | 原型行为 | 建议 | prototype/index.html:1916-1918：overview 尾部渲染第 7 块「全部物品 · 共 N 件 / 回到保质期管家 →」；project/prd.md:167-173（F9.2）只列 6 块、F-01 A-2（:229-296）亦无此块 | 实现比规格多出一个区块，规格未登记（内容是诚实引导态，非造假数据，风险低但属「规格-实现分叉」）。建议二选一：①把「全部物品」出口区补进 prd §5.9 F9.2（作为块 7 或并入 F9.1 出口描述）；②在 prototype-changes.md 登记为有意增量。归属 overview（project 模块），不计入 expiry 评审 | view P36；F9.2 完整性 | 原型师 + 需求分析师（主理人定方向） | 待处理 |
| PJ-RV-02 | 需求 | 建议 | ①prd.md:171（F9.2 块 4）仍写「**近 7 日**」，而 D-063（decisions.md:101）已定文案「前后 7 天」、原型 :1905 实为「前后 7 天」；②F-01 A-2 块清单（块①–⑤+可选⑥）无「近 7 日/前后 7 天」块，与 prd F9.2 六块清单不同源（7 日条在 F-01 只出现在 C-2，作用对象是 expiry 首页） | 同一聚合页的内容块在两份文档里两套口径，且 prd 残留 D-063 前的旧措辞。建议：以 prd §5.9 为总览块唯一权威，F9.2 块 4 措辞改「前后 7 天」（D-063 口径），并在 F-01 A-2 加一行指针「总览最终块清单以 prd §5.9 为准（含 D-063 后新增的前后 7 天块）」 | F9.2/F9.4 对账；P36 验收口径 | 需求分析师 | 待处理 |
| PJ-RV-03 | 需求 | 建议-低价值 | F-01 验收用 G1–G13/A1–A9/B1–B8/C1–C9/D1–D10 编号（:419-493），无 `F-01-AC-nn` 行；expiry 等模块 AC 均为 `F-0X-AC-nn` 并有 DoD 映射列 | 跨模块对账时易把 project F-01 误判「无 AC 映射」。不必改编号（G/A/B/C/D 已被 phase4 评审与闸门引用，改号成本高）。建议：文件头加一行说明「本专项验收沿用 G/A/B/C/D 组编号，不适用 F-0X-AC-nn 体系；对应关系见 §四」，并声明与 DoD 107–122 无映射 | 跨模块 AC 对账可读性 | 需求分析师 | 待处理 |

无阻塞项。

## 八、未验证项

1. 原型 tools/overview（及受影响的其他视图）当前版本整体行为走查与视觉目视——需另立走查轮（截图提供者 + 独立复核人）。
2. 35 页（D-048 范围）的暖纸落地全面目视；kit/ledger/todo/weight 四原型未随 r65 换色（VIS-01，归四模块，本轮未复核其反转迹象）。
3. P1–P7 断言存在性本轮引既有 grep 记录未重跑；mutation-check 全批未跑（留批 F）。
4. ux-spec 被解析段落与原文逐字一致性（`ux_anchor_check`）本轮未复跑，引批 C 记录。
5. 截断说明：design-tokens.md 仅读 §2.5/§5.5 与章目录、ux-spec.md 仅读 :1495-1554；prototype/index.html 的 add/detail/settings/categories/alerts 渲染体未读——未读范围不在「已核验」结论内。

## 九、下一步建议

1. H7（Q-A23）与 design-direction 未决⑥（选择证据关联）是本模块两件「须用户拍板」的大头，建议随 CONFIRM-01 一并处理。
2. PJ-RV-01/02/03 均为低风险文档修正，可与 expiry 侧 EX-RV-01/02/03 同批处理（注意 ux-spec 冻结区不可顺手改）。
3. 视觉走查轮应至少覆盖：tools（4 段/分组/身份色图标位）、overview（评分卡两层环/7 日条/快速开始）、home（统计卡/物品卡/引导条）三页，作为当前方向代表页面。
