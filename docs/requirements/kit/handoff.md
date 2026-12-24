# 当前交接状态 · 百宝箱（kit）

跨团接入按 [交接约定](/Users/LXH/.zcode/skills/fused-mp-req-team/references/handoff-contract.md)，沿用项目实际路径，不按默认值制造文件。
本文件 2026-11-02 由文档迁移批 B 新建（迁移方案 #23 / §4.3）；就绪状态按现有记录如实标注，**没有记录的评审一律 NOT-VERIFIED**。

- 项目与恢复入口：project_root=`/Users/LXH/claude/CC Helper` · context_path=[docs/requirements/WORKING-CONTEXT.md](../WORKING-CONTEXT.md) · decision_log_path=[docs/requirements/history/decisions.md](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/requirements/history/decisions.md)（kit 相关 D-075 ~ D-104）
- 需求与本交接：requirements_path=[prd.md](prd.md)（**v0.11 · 未定稿 · 2026-11-03-7**——Q-04 已决〔D-184，2026-11-03〕，Q-01 / Q-02 仍待用户；版本链：**2026-11-03-7（prd §5.1/§6.1 已同步改写，见同文件 :52）**——IA 同步 D-185/D-186/D-187；上一版 2026-11-03-5：Q-04 已决〔D-184〕；更早 -1/-2/-3 见「当前产物」表版本链）+ [requirements/F-01 ~ F-11](requirements/) · requirements_handoff_path=本文件（本文件 2026-11-03-6：新增「CONFIRM-01 第四批」清单〔D-181 分批路径〕，prd 未动；**本文件 2026-11-04-2**〔round-7 修复轮〕：F-01 两处承载面措辞随主文档 KIT-B3 口径改述〔R7-D-22〕、research.md 五处加 D-185 时点注记〔R7-D-08，流水见 history/research-changes.md〕；prd 未动；清单 `../project/history/2026-11-04-round7-doc-sweep.md`）
- 原型与平台依据：prototype_path=仓库根 [prototype/index.html](../../../prototype/index.html)（**D-188 · 2026-11-04-1 并入**，容器 `#pg-kit`；模块 `prototypes/prototype.html` 已退役 git rm，并入前 v0.11 展示型唯一入口；L1 逻辑 `prototypes/core.js` **原位保留**〔minicheck 闸门绑定〕，其全文已内联进整合原型）· design_direction_path=[prototypes/design-direction.md](prototypes/design-direction.md) · design_tokens_path=[prototypes/design-tokens.md](prototypes/design-tokens.md) · platform_risks_path=[platform-risks.md](platform-risks.md)
- 证据源与流水：[research.md](research.md)（K-01 ~ K-05 + R-01 ~ R-22）· [history/requirements-changes.md](history/requirements-changes.md) · [history/prototype-changes.md](history/prototype-changes.md) · [history/research-changes.md](history/research-changes.md)

## 当前产物

| 产物 | 当前入口 | 版本/依据 | 打开方式 |
|---|---|---|---|
| 需求 | [prd.md](prd.md) + 11 份 F 子文档 | v0.11 · 2026-11-03-7（未定稿：范围由问卷自动选中推荐项起草，D-079 ~ D-082，未经用户逐条确认——Q-04 已于 2026-11-03 用户拍板收口〔D-184〕，Q-01 / Q-02 仍开放；2026-11-03-7：IA 同步 D-185/D-186/D-187——prd §5.1/§6.1 KIT-B2/B3/§9.2 注记已同步改写，见同文件 :52 连带注记；2026-11-03-5：Q-04 已决——切图维持等分 = F04-B2 现实现〔D-184〕，prd §7.2 + F-04 结论状态；2026-11-03-3：TERM-01 旧称谓统一——A-03 路径 + platform-risks 11 处 + research 2 处〔D-180〕，规则无变化；2026-11-03-2：§6.6 埋点 4 事件定为**不做**〔D-178〕、Q-04 加注〔D-181〕；2026-11-03-1：R-23 G-1 补 AC-07） | 直接阅读 |
| 原型 | 仓库根 [prototype/index.html](../../../prototype/index.html)（D-188 · 2026-11-04-1 并入，容器 `#pg-kit`；模块文件已退役 git rm，`prototypes/core.js` 原位保留且全文已内联） | 并入前模块原型 v0.11（`<title>` 实测「百宝箱 · 交互原型 v0.11」），对应需求 v0.11 | 浏览器直接打开本地文件；**本次迁移未实际打开验证** |
| 实现 | `miniprogram/utils/kit.js`（`KIT_ITEMS`）+ `miniprogram/pages/kit/` | 2026-11-02 实测：`KIT_ITEMS` **29** 项、`app.json` 中 `pages/kit/` 路由 **10** 条 | 微信开发者工具（L3 真机未验，见下） |

## 按功能就绪情况

| F-ID | 用户确认/假设状态 | 需求就绪/受阻 | 依赖/解除条件 | 当前评审依据 |
|---|---|---|---|---|
| F-01 工具目录与搜索 | 🤔 方向为问卷自动选中（D-079/D-080）；KIT-B1~B3 有 D-085/D-086/D-087/D-088 | 就绪 · 已交付 | Q-01（目录收录口径）、Q-02（名字「百宝箱」，D-082 待用户）待确认，不阻塞交付 | NOT-VERIFIED（从未正式评审）；2026-11-03-1 新增 AC-07（G-1 验收落点，R-23）后**待复核**；kit-assert / 对拍绿 |
| F-02 图片处理内核 | 🤔 同上；不出网 D-089、诚实报压不到 D-090、内核先抽 D-091 | 就绪 · 已交付 | 压缩参数语义 ⏳（platform-risks KIT-P01）、canvas 4096 假设 ⏳（KIT-P03） | NOT-VERIFIED |
| F-03 图片工具集 | 🤔 同上 | 就绪 · 已交付 | 同 F-02；相册写入拒绝路径 ⏳（KIT-P02） | NOT-VERIFIED |
| F-04 拼图工具集 | 🤔 同上；✅ Q-04 切图等分已拍板（用户 2026-11-03，D-184）= F04-B2 现实现 | 就绪 · 已交付 | Q-04 已决：维持等分（D-184），无遗留待办 | NOT-VERIFIED；2026-11-03-5 Q-04 收口后**待复核** |
| F-05 计算工具集 | 🤔 同上；BMI 口径 ✅（K-04 三源核实）；工资到手按 D-076 终局不做 | 就绪 · 已交付 | BMI 口径未回填官方口径台账（KIT-P07） | NOT-VERIFIED |
| F-06 二维码生成 | ✅ 选型已决（D-084，零依赖手写编码器、只生成不解码） | 就绪 · 已交付 | 「可扫」须真机扫一次（KIT-P05） | NOT-VERIFIED |
| F-07 证件照族 | 🤔 二期扩品按 D-075 用户指派方向推进；不做人像抠图 | 就绪 · 已交付 | L3 §5 待真机 | NOT-VERIFIED |
| F-08 拼豆族 | 同 F-07；色卡一手核实（R-16） | 就绪 · 已交付 | L3 §6 待真机 | NOT-VERIFIED |
| F-09 开发者工具族（12 子工具） | 同 F-07 | 就绪 · 已交付 | `wx.getRandomValues` 基础库口径 ⏳（KIT-P04）；L3 §7/§12/§13 待真机 | NOT-VERIFIED |
| F-10 亲戚关系计算器 | 同 F-07；回环链能力缺口登记为后续候选（F10-AC23） | 就绪 · 已交付 | L3 §9 待真机 | NOT-VERIFIED |
| F-11 农历干支 | 同 F-07 | 就绪 · 已交付 | L3 §10 待真机 | NOT-VERIFIED |

> 编号风格说明（不重编号）：F-01 ~ F-05、F-07 ~ F-09 用 `AC-0n` / `F0x-Bn`；F-06 用 `F06-ACn`；F-10 用 `F10-ACn`；F-11 用 `F11-ACn` / `BR11-n`。两套风格并存是历史成因，引用时带 F-ID 前缀即可唯一定位。

## 需求就绪 · 待②实现（2026-11-03-2 起）

> **② 已完成（DEV-project-20261113-01 · 2026-11-14/15）**：『kit.TOOL defaultable 标记清理』已由 T-project-001 落地（D-187 连带，全仓 grep 零命中，minicheck 守 `kit.TOOL.defaultable === undefined`）；T-kit-001 复核 kit 页对新 IA 零功能改动、十页回归 10/10、旧称谓注释清理（含 `docs/requirements/kit/prototypes/core.js:15/:243` 与 `prototype/index.html:5274/:5502`，授权内）。D-167（todo 设置页「待办」区块 + 备份 `exportPayload` 补 `todo` 键）与 D-168（todo/weight 权限被拒弹窗补「去设置」）均不涉及 kit；跨模块 ② 工作全量登记见 [`../todo/handoff.md`](../todo/handoff.md) 与 [`../weight/handoff.md`](../weight/handoff.md)「需求就绪 · 待②实现」。D-178 埋点 4 事件定为不做，除此之外无其他 ② 工作。

## CONFIRM-01 第四批 · 待用户逐条确认（2026-11-03）

> **这是什么**：kit 模块「按问卷自动选中项 / 授权代理决定实现、未经用户逐条确认」条目的事后分批确认（CONFIRM-01 第四批；D-181 分批路径，weight 第一批已由用户全认可收口 D-182）。**Q-01（目录收录）与 Q-02（命名）正是本 PRD 仍标「未定稿」的两项原因，为本批核心。只登记待确认项，不代用户确认。**
> **怎么答**：逐条回「认可」或「要改 + 怎么改」。全认可 → Q-01 / Q-02 关闭、「未定稿」原因消除，prd 可记 **v1.0 定稿基线**（沿用 weight D-182 先例；L3 真机清单与平台 ⏳ 项不随确认关闭）；任一条要改 → 记新决定（D-ID）并按影响面同步——Q-01 要改时按 `KIT_ITEMS` 逐项定向展开（29 项清单不在本表预展开）。
> **不在本表（已决 / 已收口）**：Q-03 二维码选型（已决并交付 r46，D-084）；Q-04 切图维持等分（2026-11-03 用户拍板，D-184）；Q-05 埋点 4 事件定为不做（D-178）；D-076 终局不做 13 项与「本模块停止扩展」（r53 收口，重开须用户重新点名）；D-075 扩品指派本身（用户原话）。

| # | 条目（当时推荐项 / 代理决定） | 已实现现状（一句） | 出处 |
|---|---|---|---|
| 1 | **模块方向：先做「小工具箱目录 + 图片处理内核」** | kit 已 live：目录页 + 图片内核先行，其后按 D-075 指派分十批扩品（r41~r51） | prd §9.1；决定 D-079（同卷自动选中 D-080「记账保持纯本地」已并入 ledger 第二批第 1 条出处） |
| 2 | **Q-01 目录收录 29 项**（当时推荐 10 项，扩品至 29 按用户指派方向推进、具体清单未经逐条确认）——概括：图片类（压缩 / 尺寸格式 / 水印）、拼图（九宫格切图 / 长图拼接）、计算（单位换算 / 日期间隔 / 选择困难 / BMI / 房贷 / 复利定投）、二维码、证件照（换底色 / 相纸排版）、拼豆图纸、开发者 12 项、亲戚关系、农历干支节气星座 | `KIT_ITEMS` 实测 **29 项**、kit 页面 10 条路由全部 live；原 10 项建议见 prd §7.2 原表，29 项以 `miniprogram/utils/kit.js` 实测为准 | prd §7.2 Q-01；决定 D-081（扩品依据 D-075） |
| 3 | **Q-02 工具名「百宝箱」**（id `kit`，避开项目级「工具箱」撞词） | 注册 id `kit`，全 App 文案用「百宝箱」；根 GLOSSARY 已采用（用户确认仍缺） | prd §7.2 Q-02；决定 D-082 |
| 4 | **架构形态：一个工具 + 一张目录**——目录项不进 `core.TOOLS`、工具箱页合并渲染一张卡、百宝箱不可设默认、kit 内走 `navigateTo` ⚠️ **2026-11-03 D-186/D-187 部分失效注记**：「工具箱页合并渲染一张卡」承载面随 D-186 改为今日总览「模块入口」区一行合并入口卡（P7 退役）；「百宝箱不可设默认」随 D-187 设默认功能全量移除而失效（`defaultable:false` 标记清理交 ②）；「目录项不进 `core.TOOLS`」与「kit 内走 `navigateTo`」**不变**——本条以新 IA 为准，待用户确认时按新结构理解（prd §5.1/§6.1 已同步改写，2026-11-03-7） | 已按此实现（KIT-B1~B3、`kit.TOOL` 合并卡；~~`defaultable:false`~~ 标记清理交 ②） | prd §6.1 KIT-B1~B3 / §5.1；决定 D-085 / D-086 / D-087 / D-088（D-186/D-187 注记见 prd 同节） |
| 5 | **图片链路硬边界：全程本地不出网**（不引识别通道）；**压不到目标 KB 如实报实测值 + 建议**、达标也报实测 | F-02 / F-03 已实现：处理链路零 `wx.request`；压不到时提示「无法压到 X KB，最接近 Y KB」并给建议 | prd §6.2 KIT-B4 / §6.3 KIT-B9~B11；决定 D-089 / D-090 |
| 6 | **证件照只做纯色背景替换、不做人像抠图**；导出相纸 150dpi / 单张 300dpi、尺寸只存 mm | F-07 已交付（换底色 + 相纸排版，无人像抠图） | prd §2.1 F-07 ⚠️；F07-B14；决定 D-095 / D-096 |
| 7 | **拼豆：Mard 221 色卡，不做分板拼接 / 抖动 / Perler-Hama 映射，不报物理尺寸** | F-08 已交付（图纸 + Mard 色号 + 用料清单） | prd §2.1 F-08 ⚠️；决定 D-097 |
| 8 | **开发者工具族不做正则测试**（回溯卡死主线程）；Cron 只支持 5 段、不做秒级 | F-09 已交付 12 子工具；无正则测试项 | prd §2.1 F-09 ⚠️ / §2.2；F09-B11；决定 D-094 / D-098 |
| 9 | **亲戚计算器：通称优先、曾祖辈反向不做、回环链不做（登记后续候选）、非标准家庭不做、算不了如实说** | F-10 已交付；回环链缺口登记为 F10-AC23 后续候选 | prd §2.1 F-10 ⚠️；决定 D-100 |
| 10 | **农历：查表 1900~2100 不外推、年界正月初一、干支月按节气、不做宜忌 / 八字 / 择日** | F-11 已交付（r48 三方对拍全绿） | prd §2.1 F-11 ⚠️；决定 D-101 |
| 11 | **计算类边界：基础代谢 BMR 一期不做（口径未核）；选择困难保留「可复现」口径并在界面写明** | F-05 已按此实现（无 BMR；选择困难同输入同种子 → 同结果） | prd §6.5 KIT-B17 / KIT-B18；决定 D-093 / D-102 |
| 12 | **模块非目标：不做联网数据类（汇率 / 天气 / 快递 / 公交 / 比价）、在线解析类、AI 类小工具、插件市场 / 用户自建** | 目录 29 项无任何联网 / AI / 解析类项，无自建入口 | prd §1.4 / §2.2；决定 D-104 |

## 当前评审与走查

| 维度 | 适用范围/当前版本 | PASS / REVISE / NOT-VERIFIED / N/A | 证据及实际核验人 |
|---|---|---|---|
| 需求 | prd v0.11 · 2026-11-03-7 + F-01 ~ F-11 | NOT-VERIFIED | 从未做过正式需求评审；v0.1 → v0.11 均为实现轮自审，范围未经用户逐条确认（prd §7.2 Q-01/Q-02；Q-04 已决 D-184）；2026-11-03-5 Q-04 收口（维持等分）后**待复核**；2026-11-03-7 为 IA 同步（D-185/D-186/D-187，§5.1/§6.1 改写），不改验收语义，评审状态不变；2026-11-03-2 埋点 4 事件定为不做（D-178）；2026-11-03-3 为纯称谓统一（TERM-01），不改验收语义 |
| 原型行为 | prototype.html v0.11 | NOT-VERIFIED | 有 L1 断言与对拍（见下「已实际验证」），但无独立走查记录覆盖 v0.11 全量；历次自查明细见 history/prototype-changes.md |
| 原型视觉 | prototype.html v0.11（补绘 2026-11-03-2） | NOT-VERIFIED（部分） | **已补绘**（2026-11-03-2 · D-176：`:root` 9 变量全暖纸值、3 个改名变量零残留，评审官 round-2 grep 复核）；视觉：设计师自评通过、评审官独立目视 3 张（kit round-2 §六：可见区方向符合；右缘裁切截图待重截，横向 R-26）；design-direction.md 状态行归设计师回扫 |
| 平台 | 相册/画布/压缩/随机源/二维码可扫 | NOT-VERIFIED | platform-risks.md KIT-P01 ~ KIT-P08 多数 ⏳ 待核实 |

- 当前视觉方向：沿用项目级暖纸方向（[design-direction.md](prototypes/design-direction.md)，D-022）；模块原型**已补绘**（2026-11-03-2 · D-176，设计师自评通过、评审官独立目视见 round-2 reviews）。
- 总评：**NOT-VERIFIED**（需求已就绪且已全量实现，但从未正式评审；v0.11）。
- 已实际验证（2026-11-02 本次迁移实跑，需求分析师·kit）：`node docs/requirements/kit/tools/kit-assert.js` → 「通过 4162 项，失败 0 项」exit 0；`node docs/requirements/kit/tools/kit-cross-check.js` → 「对拍了 4641 组」+ 农历 73049 天 × 14 字段全一致，exit 0。
  - ⚠️ **登记（2026-11-04 · D-188 断头工具排查 · 只登记不修）**：`docs/requirements/kit/tools/kit-cross-check.js`（65,735 字节）被 `file` 判为 **binary data**、被 `grep` 当二进制 → 文本核验困难。实测：**UTF-8 解码正常**（56,005 字符），文件内含 **3 个控制字节**（`\x00` `\x01` `\x02`，位于 offset 37047–37049）——它们是**刻意的测试数据**（紧邻「中文测试 · emoji 😀 · 换行」与 `"x".repeat(55)` 的同一组用例里），**不是编码损坏**；且该脚本**不读**已退役的模块原型（`prototypes/prototype.html` 命中 0）→ **不是断头工具**，本轮**未作任何修改**。L2 冒烟 C9 ~ C13 覆盖百宝箱导航与部分子工具（引自 `docs/L3真机验收清单.md` §4，r64 实跑 18/18，本次未复跑）。
- 未验证：**L3 真机**——`docs/L3真机验收清单.md` §5 ~ §13（r42 ~ r51 百宝箱补充项）共 41 行，26 行「待验」、15 行「L2 已覆盖但真机仍待」，**0 行真机通过**（本次 awk 统计第 6 列）；原因：无真机执行记录；下一步：按清单逐条真机走查。
- 平台证据：见 [platform-risks.md](platform-risks.md)（⏳ 项不视为无风险）。
- 非阻塞遗留：
  - ~~埋点（T13）~~ **已收口**（2026-11-03 D-178，KIT-Q05 关闭）：prd §6.6 埋点 4 事件 `kit_open` / `kit_tool_open` / `kit_export` / `kit_fail` **定为不做**——零云函数（D-010）无上报服务端，基础使用数据由微信「we 分析」覆盖；原「需用户决定」登记失效。
  - Q-01 / Q-02 待用户确认；~~Q-04 待用户实际使用拼图后定（D-181）~~ **Q-04 已决**（2026-11-03 用户拍板维持等分，D-184；prd §7.2）。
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
- 需求 v0.11 未定稿：下一步由用户评审 Q-01/Q-02（Q-04 已决——维持等分，D-184；埋点已定为不做，D-178），评审通过后记 v1.0 基线；逐条确认清单已出：本文件「CONFIRM-01 第四批」（2026-11-03-6，D-181 分批路径）。
- 需求就绪不等于授权开发或生产验证完成；kit 目前「已实现但未评审、未真机验收」。

## 运行观察与改进（可得才填）

不可得（本文件为迁移新建，非一次完整交付任务）。
