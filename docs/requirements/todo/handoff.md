# 待办工具 · 当前交接状态

> 跨团接入按三团交接约定，沿用项目实际路径。本文件随 2026-11-02 文档迁移补建（此前交接状态散在 prd §4「交接状态」列与 §9，已收拢至此；收拢前原文见 `history/requirements-changes.md` 附录）。需求正文唯一当前稿为 [`prd.md`](prd.md)（v0.4，业务规则自 v0.3 起无变化）。

- 项目与恢复入口：project_root = `/Users/LXH/claude/CC Helper`；context_path = `docs/requirements/WORKING-CONTEXT.md`；decision_log_path = `docs/requirements/history/decisions.md`（D-111~D-125 为 todo 相关条目）。
- 需求与本交接：requirements_path = `docs/requirements/todo/prd.md`（v0.4，2026-11-02）；requirements_handoff_path = 本文件。
- 原型与平台依据：prototype_path = `docs/requirements/todo/prototypes/prototype.html`（v1.1，单文件自包含）；design_direction_path / design_tokens_path = `docs/requirements/todo/prototypes/{design-direction,design-tokens}.md`（2026-11-02 同批由视觉设计师新建的最小有据版，项目级权威在 `docs/requirements/project/prototypes/` 下两份，本模块不复制令牌表）；platform_risks_path = `docs/requirements/todo/platform-risks.md`（2026-11-02 同批由平台席新建；订阅消息 T-10 / 隐私接口 T-13 / 插件边界 T-20 等的当前风险以此文件为准，本文件不代述）。

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | `prd.md` + `requirements/F-01~F-08` | prd v0.4（规则无变化的状态回写版；上版 v0.3 = 2026-10-25） | 浏览器 / 编辑器打开 Markdown |
| 原型 | `prototypes/prototype.html` | v1.1（需求依据 prd v0.3，规则未变） | 双击即开，无构建、无外部依赖；日期算法回归 `node docs/requirements/todo/tools/date-assert.js` |
| 实现 | `miniprogram/pages/todo/*` 等 | r62 起上线（`core.js` 中 `todo` = `status:"live"`） | 微信开发者工具导入 `miniprogram/` |

## 按功能就绪情况

> 「用户确认状态」逐条对应决定台账 D-ID；✅=用户明确选择或授权决定、🤔=有依据可逆假设、⏳=待确认。「当前评审依据」一列如实：**本模块需求与原型从未经用户正式评审（Q-05 开放）**，一轮评审反馈 3 条已并入 v0.2（记录见 `history/requirements-changes.md`），不构成整册评审通过。

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 录入 | ✅ 主路径（D-111 手动+语音）· ✅ D-113（选择器/无快捷项）· 🤔 O-01 草稿跨会话、O-02 自动补到期日 | 就绪（已实现，pages/todo/add） | 语音路径依赖 F-06 抽取器 | NOT-VERIFIED（从未正式评审） |
| F-02 列表与分组 | ✅ 分段（授权决定，D-120 A-02/A-03）· ⏳ D-118「来源标记整体不进列表」口径扩展待用户确认 | 就绪（已实现，pages/todo/index） | — | NOT-VERIFIED |
| F-03 完成与撤销 | ✅（D-119 取消完成）· 🤔 O-05 撤销窗口 5 秒暂定 | 就绪（已实现） | — | NOT-VERIFIED |
| F-04 到期与提醒 | ✅ 能力受限如实（D-124 沿用 §16.2 #24 不做推送）· ⏳ Q-06 设置页披露文案、Q-07 角标口径 | 就绪；**不得承诺「到点会提醒」** | 平台风险见 platform-risks.md（T-10/T-11） | NOT-VERIFIED |
| F-05 重复任务 | 🤔 A-04 四档封顶（D-114/D-120）· 🤔 O-08/O-09 | 就绪（P1，已实现） | 回归断言 date-assert 18/0 守卫（本席 2026-11-02 实跑） | NOT-VERIFIED（需求）；日期算法断言绿 |
| F-06 语音抽取与核对 | ✅ D-115（只用 MiniMax 直连）· ✅ D-116（核对后再保存） | 就绪（已实现，pages/todo/capture + utils/todo-ai.js） | 开工前置：复用既有隐私声明（T-13，未声明接口直接禁用） | NOT-VERIFIED |
| F-07 存储与导出 | ✅ D-117（只导出 JSON）· ✅ D-122（清理类入口放设置页，**见下方差异 ③**） | 就绪（存储已实现，todo-store.js；导出入口见差异 ③） | — | NOT-VERIFIED |
| F-08 工具注册与入口 | ✅ D-111/D-123 · ⏳ D-121 工具箱排序待复核（**见下方差异 ②**） | 就绪（已实现并 live） | — | NOT-VERIFIED |

编号映射说明（不重编号，按迁移方案 §3.4 登记）：本模块 AC-ID 为 `F-0n-AC-nn` 风格；开放问题编号 O-01~O-13 与假设 A-01~A-08 混用「开放问题」表位；Q 编号在 prd（Q-01~Q-05）与 F-04（Q-06/Q-07）两个空间延续使用，以「文件路径 + 编号」区分；prd §8 的 R-01~R-07 是产品风险，与调研证据 T-ID（research.md）、平台风险（platform-risks.md）分文件空间，R-ID 三义以路径区分。

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd v0.4 / F-01~F-08 | **NOT-VERIFIED** | 从未经用户正式评审（Q-05 开放）；2026-10-25 一轮评审反馈 3 条已并入 v0.2（用户明确要求），不等于整册通过 |
| 原型行为 | prototype v1.1 | NOT-VERIFIED（历史走查为通过，本次未复验） | 2026-10-25 浏览器实操走查 v1.0 19 条 + v1.1 追加 8 条 = 27 条路径、0 error / 0 warning（明细 `history/prototype-changes.md`；操作人 = 当时文档作者，本席 2026-11-02 未复跑浏览器走查，仅实跑 date-assert） |
| 原型视觉 | 8 视图 / 桌面浏览器画布 | NOT-VERIFIED | 无截图证据留存；视觉方向与令牌见 `prototypes/{design-direction,design-tokens}.md`（设计师同批新建） |
| 平台 | 录音隐私接口 / 订阅消息 / 插件边界 | NOT-VERIFIED | 见 `platform-risks.md`（平台席 2026-11-02 新建；本席未联网复核官方口径，底账 T-10/T-13/T-20 为 2026-10-25 一手核实） |

- 当前视觉方向：`prototypes/design-direction.md`（沿用项目级暖纸方向；原型 CSS 令牌与小程序端一致性由设计师登记）。
- 总评：**NOT-VERIFIED**（范围：全部 8 个功能与原型 v1.1）。
- 已实际验证（本席 2026-11-02 实跑）：`node docs/requirements/todo/tools/date-assert.js` → 18 通过 / 0 失败（覆盖月末对齐 / 每年 2-29→2-28 / 逾期顺延不漂移 / 无到期日不生成）。
- 未验证：L3 真机验收清单「待办」节（用户执行，agent 不代填）；真机麦克风权限与录音行为；真实 MiniMax ASR/抽取效果；导出文件在微信内的落地路径（`wx.shareFileMessage`）；`wx.setStorage` 真实读写与容量；原型 v1.1 走查未复验（见上）。
- 平台证据：适用风险及当前依据见 `platform-risks.md`。
- 非阻塞遗留：F-08-AC-01 / AC-05 / AC-07 以「待办为占位工具」为前置，r62 转 live 后不可复现，仅存历史口径（`history/requirements-changes.md` 附录）；F-06 O-11（抽取器参数化实现方式）按 r62 实现既成事实，文档口径未回写。
- 模拟限制：原型**不连接任何真实接口**——语音识别、日期计算、导出全部前端模拟；原型只验证需求表达与交互自洽，不证明真实 ASR 准确率或真机表现；原型 `:7` 引 Google Fonts CDN（断网回落系统字体，功能不受影响）。

## 需求 view-id ↔ 实现页面对照（8 视图 ↔ 5 页 + 1 共享页）

| view-id（原型） | 实现页面 | 说明 |
|---|---|---|
| `mp-toolbox` | `pages/tools/index`（工具箱，共享页，非 todo 目录） | 卡片角标 = 未完成总数（F-04-AC-06） |
| `mp-todo-list` | `pages/todo/index` | 三 tab + 分段 + 聚合提示条 + 撤销条 |
| `mp-todo-empty` | `pages/todo/index`（空态分支） | 非独立页面 |
| `mp-todo-add` | `pages/todo/add` | 录入 + 草稿恢复 |
| `mp-todo-voice` | `pages/todo/capture?mode=voice`（示例页→录音） | |
| `mp-todo-voice-review` | `pages/todo/capture`（核对浮层） | 术语以根 GLOSSARY「核对浮层（Review Sheet）」为准 |
| `mp-todo-detail` | `pages/todo/detail` | 来源行 / 取消完成 / 编辑入口 |
| `mp-todo-export` | `pages/todo/export`（P35） | **已注册（app.json:37）但全仓无导航引用，当前不可达——见差异 ③** |

L1 层：`utils/todo.js`（日期与重复算法，以 date-assert 为基准对拍）+ `utils/todo-ai.js`（抽取）+ `utils/todo-store.js`（独立 storage）；i18n `todo-data.js`。r62 时点记录 62 test（`docs/requirements/history/requirements-changes.md` r62 条目；本席 2026-11-02 未运行 `npm test`）。

## 当前差异与下一步

需求与实现尚未同步之处（本席只登记不裁定，需求不从实现倒推）：

1. ⏳ **D-118 口径扩展待用户确认**：「来源标记整体不进列表」是本方对用户原话「不需要展示来自语音」的解释性扩展；若用户要保留「自动生成」标记，改回一处条件渲染即可。
2. ⏳ **D-121 工具箱排序**：规格原定「保质期管家→待办→记账→倒计时」（F-08），实现注册表实际「保质期管家→记账→待办→倒计时」（`core.js:59-62`）。待用户/评审裁定以哪边为准。
3. ⏳ **F-07 导出入口形态**：规格 = 设置页新增「待办」区块（D-122，保持工具「快」）；实现 = 独立页 `pages/todo/export`（P35）已在 app.json 注册，但 `pages/settings` 无待办区块、全仓无导航指向该页（2026-11-02 grep 实测）→ **导出/清空入口当前用户不可达**；「清除已完成」入口在列表页（与 F-02 一致）。待裁定：补设置页区块入口、或在待办工具内加入口、或改 F-07 口径。
4. ⏳ Q-05 正式评审（解法：用户评审 prd v0.4 + 原型 v1.1 → 定稿）；Q-02 共享待办二期再议。
5. ⏳ F-04 的 Q-06（设置页加「不会到点提醒」披露文案，建议做）与 Q-07（角标口径未完成总数 vs 到期数）。
6. F-06 O-11（`extract(text, schema)` vs 独立函数）r62 已按某种方式实现，文档口径待按实现事实回写（本席未核实现细节）。
7. L3 真机验收「待办」节全部未验（用户执行）。

## 运行观察与改进

不可得（本文件为 2026-11-02 文档迁移补建，无本期运行数据）。
