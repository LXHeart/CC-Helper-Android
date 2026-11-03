# 评审记录 · 待办（todo）· 2026-11-03-overall-review · round 1

- **评审官**：挑得准（fused-mp-req-team 评审席）；派发入口 `fused-mp-req-team`（整体梳理评审）
- **性质**：整体梳理评审（找不一致与优化空间），非某次交付的验收评审
- **输入版本**：todo/prd.md v0.4（320 行，实读）；requirements/F-01~F-08（抽读 F-07 全文、F-08 排序节、F-01/F-06 锚点）；handoff.md（实读）；prototypes/prototype.html（静态抽核：视图 ID 登记、`:root`、JSON 导出视图）；prototypes/{design-direction,design-tokens}.md（实读）；横向项集中登记于 ledger 评审 R-21~R-25
- **验证方式限制**：本次**无渲染截图**、未跑闸门、未启动服务；原型行为维度为**静态核验**；原型视觉维度标 NOT-VERIFIED

## 范围 / F-ID

F-01 ~ F-08 全部（索引层面）；抽读 F-07（存储与导出，TODO-Q03 锚点）、F-08（工具箱排序，TODO-Q04 锚点）。

## 各维度适用与不适用检查

| 维度 | 适用范围 | 本次执行 | 说明 |
|---|---|---|---|
| 需求 | prd v0.4 + F-01~F-08 结构、AC、未决项 | 检查清单全项过（结构层面）；F 文档抽读 | — |
| 原型行为 | prototype v1.1 | **静态核验**（抽样）：视图 ID 登记行（:228）、`:root` 27 变量、JSON 导出视图（:652 jsonbox）、画布外底暖调（design-tokens 登记） | 未复走浏览器；2026-10-25 有记录走查 27 条路径 0 error |
| 原型视觉 | prototype v1.1 | **未目视**（无截图） | `:root` 绿系实测（:12） |
| 平台 | TP-01~TP-04 | 未实测 | 引用 handoff/platform-risks 现状 |

## 实际证据（本席独立核验）

1. **VIS-01 仍成立（本席今日实测）**：`todo/prototypes/prototype.html:12` `:root` `--primary:#3F8265` 绿系；`.num` Outfit 外链（`design-tokens.md:29` 登记）未处置。
2. **TODO-Q03 仍成立，且后果比登记时更重（新证据，见 R-08）**：`miniprogram/app.json:37` `pages/todo/export` 已注册；本席 grep `todo/export` 在 `miniprogram/` 仅此 1 处命中，无导航引用——入口不可达不变。**新证据**：`miniprogram/utils/core.js:308-323` `exportPayload` 顶层键 11 个（schemaVersion/exportedAt/threshold/notify/dnd/analytics/categories/items/weights/weightSettings/ledgerEntries），**无 todo 键** → todo 数据**既不在 App 备份导出里，独立导出页又不可达**：当前 todo 数据没有任何可达的导出路径，设备丢失 = 待办全丢（todo prd §8 未列此风险；ledger/weight/expiry 均随备份带走）。F-07-AC-01~05/08 全部锚定 `mp-todo-export` 视图 → 整组 AC 当前不可观察。
3. **TODO-Q04 仍成立**：`todo/requirements/F-08-工具注册与入口.md:26-27` 规格原定「保质期管家→待办→记账→倒计时」待复核；`prototype/core.js:58-63`（与实现 `core.js` 逐字节同构）TOOLS 实际顺序 expiry→ledger→todo→countdown，实测一致。
4. **TODO-Q02 仍成立**：prd §7.2 Q-02（:271）开放，二期再议。
5. F-06 O-11（抽取器参数化文档口径未回写）维持 handoff「当前差异与下一步」6 登记。
6. **视图 ID 仅舞台说明**：`prototype.html:228` 一行列出 8 个 view-id，DOM 内无锚点（grep `id="mp-` 零命中）——与 ledger R-21 横向项同款。
7. 文档结构健康：prd「概览+索引」、两态分记清晰、D-112/D-118 解释性口径如实标注；F-07 导出格式拍板（D-117）理由完整；handoff 的 view-id ↔ 页面对照表含「当前不可达」如实标注（:62）。逾期中性色规则（`--warn` 系而非危险红）在 prd/design-direction/实现端三处同口径（design-tokens.md:9）。

## 已知未决项核实（本模块）

| 项 | 结论 | 依据 |
|---|---|---|
| TODO-Q02 共享待办 | **仍成立** | prd:271 开放，二期再议 |
| TODO-Q03 导出/清空入口不可达 | **仍成立 + 后果加重**：todo 数据当前无任何可达导出路径 | app.json:37 唯一命中；core.js:308-323 备份键无 todo（本席新实测） |
| TODO-Q04 工具箱排序规格-实现不一致 | **仍成立** | F-08:26-27 vs core.js:58-63 实测 |

## 分维度结论

| 维度 | 结论 | 理由 |
|---|---|---|
| 需求 | **PASS**（梳理级） | 结构完整、未决登记如实；R-08 为高价值建议（建议尽快随 TODO-Q03 拍板），无新增阻塞 |
| 原型行为 | **PASS**（静态核验） | 抽核一致；有 2026-10-25 记录走查在案；date-assert 18/0（handoff 实跑）；F-07 组 AC 因入口不可达不可观察（归 TODO-Q03/R-08） |
| 原型视觉 | **NOT-VERIFIED** | 无截图未目视；绿系分裂（VIS-01）+ Outfit 外链 |
| 平台 | **NOT-VERIFIED** | 真机麦克风、导出落地路径、订阅消息口径未验（TP-01~TP-04） |

**总评：NOT-VERIFIED**（驱动项：原型视觉 + 平台；需求维度 R-08 建议尽快处理）。

## 未验证项

- 原型 v1.1 全量走查未复验；视觉品质；L3 真机「待办」节；`wx.shareFileMessage` 导出落地路径。

## 问题表

| R-ID | 维度 | 级别 | 证据（file:line） | 影响 | 责任成员 | 状态 |
|---|---|---|---|---|---|---|
| R-08 | 需求 | 建议-高价值（关联 TODO-Q03，后果独立成立） | `core.js:308-323` `exportPayload` 11 键无 todo（本席今日实测）；`app.json:37` 注册 `pages/todo/export` 但全仓无导航引用；`F-07-存储与导出.md:128-135` AC-01~05/08 全锚 `mp-todo-export` | **todo 数据当前没有任何可达导出路径**（不在备份、独立导出不可达）→ 设备丢失即待办全丢，且 F-07 整组 AC 不可观察。建议：TODO-Q03 三选一拍板时把「数据可带走」作为必答项（并入备份键 / 补设置页区块 / 待办工具内入口，三选一并同轮参考 ledger 评审 R-23 统一清空粒度） | 主理人拍板 + 分析师改规格 | 待处理 |
| R-09 | 原型行为 | 建议-低价值 | `prototype.html:228` 视图 ID 仅舞台说明行列出，DOM 无锚点（同 ledger 评审 R-21 横向项） | AC↔原型不可按 id 定位 | 原型席 | 待处理（随 R-21 同轮） |

（TODO-Q02/Q03/Q04 为已登记未决项，见上核实表；R-08 是 TODO-Q03 的**后果加重证据**，独立编号以便追踪，不替代原未决项。）

## 下一步

1. TODO-Q03 拍板（参考 R-08 数据安全后果 + ledger R-23 清空粒度统一）→ 实现侧或规格侧二改一。
2. TODO-Q04 拍板排序口径（以实现为准改 F-08，或调 core.TOOLS 顺序）。
3. D-118 口径扩展、F-04 Q-06/Q-07 随 CONFIRM-01 用户评审过。
4. VIS-01 拍板后并案补绘（含 `.num` Outfit 外链处置）。
