# 当前交接状态 · 百宝箱（kit）

跨团接入按 [交接约定](/Users/LXH/.zcode/skills/fused-mp-req-team/references/handoff-contract.md)，沿用项目实际路径，不按默认值制造文件。
本文件 2026-11-02 由文档迁移批 B 新建（迁移方案 #23 / §4.3）；就绪状态按现有记录如实标注，**没有记录的评审一律 NOT-VERIFIED**。

- 项目与恢复入口：project_root=`/Users/LXH/claude/CC Helper` · context_path=[docs/requirements/WORKING-CONTEXT.md](../WORKING-CONTEXT.md) · decision_log_path=[docs/requirements/history/decisions.md](../history/decisions.md)（kit 相关 D-075 ~ D-104）
- 需求与本交接：requirements_path=[prd.md](prd.md)（**v0.11 · 未定稿**）+ [requirements/F-01 ~ F-11](requirements/) · requirements_handoff_path=本文件
- 原型与平台依据：prototype_path=[prototypes/prototype.html](prototypes/prototype.html)（v0.11，展示型唯一入口；L1 逻辑 `prototypes/core.js`，闸门绑定原位不动）· design_direction_path=[prototypes/design-direction.md](prototypes/design-direction.md) · design_tokens_path=[prototypes/design-tokens.md](prototypes/design-tokens.md) · platform_risks_path=[platform-risks.md](platform-risks.md)
- 证据源与流水：[research.md](research.md)（K-01 ~ K-05 + R-01 ~ R-22）· [history/requirements-changes.md](history/requirements-changes.md) · [history/prototype-changes.md](history/prototype-changes.md) · [history/research-changes.md](history/research-changes.md)

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | [prd.md](prd.md) + 11 份 F 子文档 | v0.11 · 2026-11-03-3（未定稿：范围由问卷自动选中推荐项起草，D-079 ~ D-082，未经用户逐条确认；2026-11-03-3：TERM-01 旧称谓统一——A-03 路径 + platform-risks 11 处 + research 2 处〔D-180〕，规则无变化；2026-11-03-2：§6.6 埋点 4 事件定为**不做**〔D-178〕、Q-04 加注〔D-181〕；2026-11-03-1：R-23 G-1 补 AC-07） | 直接阅读 |
| 原型 | [prototypes/prototype.html](prototypes/prototype.html) | v0.11（`<title>` 实测「百宝箱 · 交互原型 v0.11」），对应需求 v0.11 | 浏览器直接打开本地文件；**本次迁移未实际打开验证** |
| 实现 | `miniprogram/utils/kit.js`（`KIT_ITEMS`）+ `miniprogram/pages/kit/` | 2026-11-02 实测：`KIT_ITEMS` **29** 项、`app.json` 中 `pages/kit/` 路由 **10** 条 | 微信开发者工具（L3 真机未验，见下） |

## 按功能就绪情况

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 工具目录与搜索 | 🤔 方向为问卷自动选中（D-079/D-080）；KIT-B1~B3 有 D-085/D-086/D-087/D-088 | 就绪 · 已交付 | Q-01（目录收录口径）、Q-02（名字「百宝箱」，D-082 待用户）待确认，不阻塞交付 | NOT-VERIFIED（从未正式评审）；2026-11-03-1 新增 AC-07（G-1 验收落点，R-23）后**待复核**；kit-assert / 对拍绿 |
| F-02 图片处理内核 | 🤔 同上；不出网 D-089、诚实报压不到 D-090、内核先抽 D-091 | 就绪 · 已交付 | 压缩参数语义 ⏳（platform-risks KIT-P01）、canvas 4096 假设 ⏳（KIT-P03） | NOT-VERIFIED |
| F-03 图片工具集 | 🤔 同上 | 就绪 · 已交付 | 同 F-02；相册写入拒绝路径 ⏳（KIT-P02） | NOT-VERIFIED |
| F-04 拼图工具集 | 🤔 同上；**Q-04 切图比例待确认** | 就绪 · 已交付 | Q-04 不阻塞交付，**用户实际使用拼图后定**（D-181，2026-11-03） | NOT-VERIFIED；2026-11-03-2 Q-04 加注后**待复核** |
| F-05 计算工具集 | 🤔 同上；BMI 口径 ✅（K-04 三源核实）；工资到手按 D-076 终局不做 | 就绪 · 已交付 | BMI 口径未回填官方口径台账（KIT-P07） | NOT-VERIFIED |
| F-06 二维码生成 | ✅ 选型已决（D-084，零依赖手写编码器、只生成不解码） | 就绪 · 已交付 | 「可扫」须真机扫一次（KIT-P05） | NOT-VERIFIED |
| F-07 证件照族 | 🤔 二期扩品按 D-075 用户指派方向推进；不做人像抠图 | 就绪 · 已交付 | L3 §5 待真机 | NOT-VERIFIED |
| F-08 拼豆族 | 同 F-07；色卡一手核实（R-16） | 就绪 · 已交付 | L3 §6 待真机 | NOT-VERIFIED |
| F-09 开发者工具族（12 子工具） | 同 F-07 | 就绪 · 已交付 | `wx.getRandomValues` 基础库口径 ⏳（KIT-P04）；L3 §7/§12/§13 待真机 | NOT-VERIFIED |
| F-10 亲戚关系计算器 | 同 F-07；回环链能力缺口登记为后续候选（F10-AC23） | 就绪 · 已交付 | L3 §9 待真机 | NOT-VERIFIED |
| F-11 农历干支 | 同 F-07 | 就绪 · 已交付 | L3 §10 待真机 | NOT-VERIFIED |

> 编号风格说明（不重编号）：F-01 ~ F-05、F-07 ~ F-09 用 `AC-0n` / `F0x-Bn`；F-06 用 `F06-ACn`；F-10 用 `F10-ACn`；F-11 用 `F11-ACn` / `BR11-n`。两套风格并存是历史成因，引用时带 F-ID 前缀即可唯一定位。

## 需求就绪 · 待②实现（2026-11-03-2 起）

> 本模块当前**无直接待②实现项**：D-167（todo 设置页「待办」区块 + 备份 `exportPayload` 补 `todo` 键）与 D-168（todo/weight 权限被拒弹窗补「去设置」）均不涉及 kit；跨模块 ② 工作全量登记见 [`../todo/handoff.md`](../todo/handoff.md) 与 [`../weight/handoff.md`](../weight/handoff.md)「需求就绪 · 待②实现」。D-178 埋点 4 事件定为不做，亦无 ② 工作。

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd v0.11 · 2026-11-03-3 + F-01 ~ F-11 | NOT-VERIFIED | 从未做过正式需求评审；v0.1 → v0.11 均为实现轮自审，范围未经用户逐条确认（prd §7.2 Q-01/Q-02/Q-04）；2026-11-03-2 §6.6 埋点 4 事件定为不做（D-178）与 Q-04 加注（D-181）后**待复核**；2026-11-03-3 为纯称谓统一（TERM-01），不改验收语义 |
| 原型行为 | prototype.html v0.11 | NOT-VERIFIED | 有 L1 断言与对拍（见下「已实际验证」），但无独立走查记录覆盖 v0.11 全量；历次自查明细见 history/prototype-changes.md |
| 原型视觉 | prototype.html v0.11（补绘 2026-11-03-2） | NOT-VERIFIED（部分） | **已补绘**（2026-11-03-2 · D-176：`:root` 9 变量全暖纸值、3 个改名变量零残留，评审官 round-2 grep 复核）；视觉：设计师自评通过、评审官独立目视 3 张（kit round-2 §六：可见区方向符合；右缘裁切截图待重截，横向 R-26）；design-direction.md 状态行归设计师回扫 |
| 平台 | 相册/画布/压缩/随机源/二维码可扫 | NOT-VERIFIED | platform-risks.md KIT-P01 ~ KIT-P08 多数 ⏳ 待核实 |

- 当前视觉方向：沿用项目级暖纸方向（[design-direction.md](prototypes/design-direction.md)，D-022）；模块原型**已补绘**（2026-11-03-2 · D-176，设计师自评通过、评审官独立目视见 round-2 reviews）。
- 总评：**NOT-VERIFIED**（需求已就绪且已全量实现，但从未正式评审；v0.11）。
- 已实际验证（2026-11-02 本次迁移实跑，需求分析师·kit）：`node docs/requirements/kit/tools/kit-assert.js` → 「通过 4162 项，失败 0 项」exit 0；`node docs/requirements/kit/tools/kit-cross-check.js` → 「对拍了 4641 组」+ 农历 73049 天 × 14 字段全一致，exit 0。L2 冒烟 C9 ~ C13 覆盖百宝箱导航与部分子工具（引自 `docs/L3真机验收清单.md` §4，r64 实跑 18/18，本次未复跑）。
- 未验证：**L3 真机**——`docs/L3真机验收清单.md` §5 ~ §13（r42 ~ r51 百宝箱补充项）共 41 行，26 行「待验」、15 行「L2 已覆盖但真机仍待」，**0 行真机通过**（本次 awk 统计第 6 列）；原因：无真机执行记录；下一步：按清单逐条真机走查。
- 平台证据：见 [platform-risks.md](platform-risks.md)（⏳ 项不视为无风险）。
- 非阻塞遗留：
  - ~~埋点（T13）~~ **已收口**（2026-11-03 D-178，KIT-Q05 关闭）：prd §6.6 埋点 4 事件 `kit_open` / `kit_tool_open` / `kit_export` / `kit_fail` **定为不做**——零云函数（D-010）无上报服务端，基础使用数据由微信「we 分析」覆盖；原「需用户决定」登记失效。
  - Q-01 / Q-02 待用户确认；Q-04 待用户实际使用拼图后定（prd §7.2；D-181）。
  - F10-AC23 回环链能力缺口，登记为后续轮次候选。
- 模拟限制：L1 断言与对拍在 Node 下跑纯逻辑，**不覆盖页面渲染、画布时序、真实相册权限与真机扫码**；L2 冒烟在开发者工具模拟器内，**不等于真机**；本次迁移未打开原型、未启动任何服务。

## view-id 对照（2026-11-03 采纳 `mp-kit-<page>`，评审 R-25）

> 锚点为**运行时 JS 注入、页面级**（`prototype.html` 渲染包装内 `data-view="mp-kit-"+S.page`，静态 HTML 无该属性——浏览器/截图走查可用，纯静态解析器不可见）；img 5 工具与 devtool 12 tab 为**页内 mode**，不占 view-id；命名与 `mp-<module>-<page>` 同族（ledger/todo/weight 同款）。

| view-id（原型） | 实现页面（`app.json` 实测 10 条） | 说明 |
|---|---|---|
| `mp-kit-home` | `pages/kit/index` | 工具目录与搜索（AC-07「目录页首屏」判定落点） |
| `mp-kit-img` | `pages/kit/img` | 5 个图片工具为页内 mode |
| `mp-kit-collage` | `pages/kit/collage` | |
| `mp-kit-calc` | `pages/kit/calc` | |
| `mp-kit-photo` | `pages/kit/photo` | |
| `mp-kit-beads` | `pages/kit/beads` | |
| `mp-kit-devtool` | `pages/kit/devtool` | 12 子 tab 为页内 mode |
| `mp-kit-qrcode` | `pages/kit/qrcode` | |
| `mp-kit-kinship` | `pages/kit/kinship` | |
| `mp-kit-lunar` | `pages/kit/lunar` | |

## 当前差异与下一步

- ~~原型视觉与项目当前方向不一致（绿色系 vs 暖纸）~~ **已补绘**（2026-11-03-2 · D-176：暖纸值落地、改名变量无样式丢失，评审官 round-2 目视＋grep 双核）；剩余视觉待办＝右缘裁切重截（横向 R-26）、kit 手机壳画布 375×812→390×844 取值随轮定（round-2 §六）。
- 需求 v0.11 未定稿：下一步由用户评审 Q-01/Q-02（Q-04 待用户实际使用拼图后定，D-181；埋点已定为不做，D-178），评审通过后记 v1.0 基线。
- 需求就绪不等于授权开发或生产验证完成；kit 目前「已实现但未评审、未真机验收」。

## 运行观察与改进（可得才填）

不可得（本文件为迁移新建，非一次完整交付任务）。
