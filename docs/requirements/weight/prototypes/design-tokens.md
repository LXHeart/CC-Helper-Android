# weight（瘦了么）· 设计令牌（最小有据版）

> **定位**（迁移方案 §2.2 #40 / §4.4）：weight 无独立令牌体系。全局 71 令牌（暖纸调性）的唯一权威是 `docs/requirements/project/prototypes/design-tokens.md`（批 C #48 已落位，由 `docs/requirements/optimize/设计系统-暖纸调性.md` §2–§7 合并生成）。本文不复制令牌表，只登记 weight 侧的取色方式、与全局体系的约束关系、原型端事实令牌（含 `--wt-*` 模块令牌）与差距。

## 实现端（小程序，`miniprogram/pages/weight/`，7 页 wxss）

- **模块自有令牌：无**。7 个 wxss 均无 `page{}` 级变量声明（2026-11-02 实测 grep，`page{` 命中均为注释文字或 `.add-page` 类名）；颜色一律写 `miniprogram/app.wxss` `page{}` 全局令牌（暖纸调性，**71 个**变量，本席 awk 实测计数）的**字面量**——项目约定：小程序 WXSS 不写 `var(--x)`（变量展开无官方承诺，A7 令牌化守卫只认字面量），依据 `add.wxss:127` / `voice.wxss:133` / `settings.wxss:58` 头部注释。
- weight 实际引用的令牌字面量子集（2026-11-02 实测统计 `grep -oh '#[0-9A-Fa-f]{6}' miniprogram/pages/weight/*.wxss | sort | uniq -c`，22 个唯一值，逐值在全局设计系统两文档（原 `设计系统-暖纸调性.md` + 原 `03-视觉定稿规范.md`，均为批 C 迁移源，合并前原文现存 `../../project/history/snapshots/`，当前权威为 `../../project/prototypes/design-tokens.md`）grep 命中 >0，**无 weight 自造值**）：主色 `#4d3045`（13 处）、深主色 `#3d2537`（12）、正文 `#29251f`（35）、次正文 `#4a443c`（12）、辅助 `#6a635a`（37）、置灰文字 `#6a635b`（3）、卡面 `#fffdfa`（12）、纯白 `#ffffff`（4，深底白字 J1/J2 白名单）、分割线 `#ded5c8`（8）/ `#e8dfd1`（5）、受管描边 `#917d6d`（6）、标签底 `#efe9e0`（3）/ `#e8dfe5`（3）、置底 `#6b6157`（2）、浅底 `#faf7f2`（2）、图表底纹 `#cdc2b4`（3）、警告暖棕 `#7e5e34`（2，= `--warn`）、**BMI 五档 `#f2ece3`（2）/ `#e5dccf`（1）/ `#d5c8b6`（1）/ `#c2b19b`（1）/ `#a8997f`（1）= 全局 `--band-1..5` 序列**。暖纸主值（主色 / 正文 / 卡面三值合计）按页分布：voice 15 / add 13 / index 10 / settings 8 / stats 6 / detail 3 / list 2——7 页全命中。**值的权威以 project 令牌文档为准，本表仅为 weight 侧事实登记。**
- **BMI 中性色阶（weight 特有语义的令牌落点）**：`stats.wxss:47-62` 注释明言「只给色阶序号 + 数值区间，不给评价标签」「5 档全部换成 `--band-1`~`--band-5`（视觉定稿 §1.6.1）」（注释内「视觉定稿 §1.6.1」现为 `../../project/prototypes/design-tokens.md` §2.4；类名 `.band-0..4`，值即 `--band-1..5` 序列，:58-62）——对应 `../prd.md` §6.5 B5.7 与 F-04 `F04-B8`「禁止评价性标签」的规则，色阶条与刻度针数值一致。
- 语音大圆钮：`voice.wxss:36-45` `#4d3045`（全局主色字面量）+ `micPulse` 呼吸动画；录音等待态加长动画周期区分状态，不只靠颜色。
- 数字排版：全局 `.num{ font-variant-numeric: tabular-nums; }`（`app.wxss:104`，注释「数字不用衬线（V2）」:98）——体重 / Δ / 统计数字统一等宽数字，跳动不左右抖。
- 尺度落法：全局圆角 / 间距按 `1px = 2rpx`（375pt 基准）折算为 rpx 字面量；尺度常量不进令牌表（全局约束）。

## 原型端（本目录 `prototype.html`——D-188 · 2026-11-04-1 已退役 git rm，视图并入仓库根 `prototype/index.html` 容器 `#pg-weight`；v0.1 · 2026-11-03-2 补绘版，下表为补绘前 r52 旧值）

**✅ 状态：已补绘到 r65 暖纸（2026-11-03-2，D-176 执行，原型师；round-2 注记回扫 2026-11-03-4 更新本行）。** `:root` 27 变量按映射换值、`--wt-*` 3 模块令牌**废除**（声明与用法逐处并入项目令牌，`wt-` grep 0）、BMI 条换 `--band-1..5` 五停 + 墨针 `#29251f`、`:root` 外冷灰调字面量逐处换（执行记录见 [`../history/prototype-changes.md`](../history/prototype-changes.md)）；`#3F8265` / `wt-` / Outfit 残留均 0。**目视：设计师自评（2026-11-03-2）与 weight round-2 评审（可见区）均通过（BMI 五停条形态经评审独立确认合格）；三张截图右缘裁切为横向 R-26（归重截）。** 下表 30 个为补绘前 r52 旧值，仅作历史登记备查；**现行有效值 = project design-tokens §2.1 暖纸（逐项映射见 [design-direction.md](design-direction.md)「补绘映射 · 2026-11-03」）**。

原型 `:root` 事实令牌（**30 个**变量，补绘前时点值，本席 awk 实测计数；登记备查；**是 r52 时点旧值、已由 2026-11-03-2 补绘取代（`--wt-*` 三个已废除），不是当前方向的有效令牌**）：

| 组 | 变量与值 |
|---|---|
| 底 / 卡（冷灰蓝） | `--bg:#F3F6FA`、`--bg2:#E9EFF6`、`--surface:#FFFFFF` |
| 旧主色（绿系） | `--primary:#3F8265`、`--primary-deep:#2F7350`、`--primary-grad`（135° 两色渐变）——`#3F8265` r65 后为全局身份色 `--accent-1` 值（原 03-视觉定稿 :152 实测；现 `../../project/prototypes/design-tokens.md` §10 身份色表），只许出现在 background / border / stroke |
| 标签 | `--tag-bg:#E8F2EC`、`--label-bg:#EFF3F0`、`--label-fg:#4E5F57` |
| 文字 | `--text:#1F2D26`、`--text-2:#3E5148`、`--text-sub:#5E6E65`、`--hint:#4C7561` |
| 语义 | `--danger:#C0392B` / `--danger-bg:#FDEBE8`、`--warn:#96601C` / `--warn-bg:#FDF2E2`、`--ok:#2E6B4E` / `--ok-bg:#E8F3EC` |
| 线 | `--line:#EEF2EF`、`--line-2:#E6ECE8`、`--line-input:#789686` |
| 尺度 / 影 | `--r-card:20px`、`--r-chip:12px`、`--r-pill:999px`、`--shadow`、`--shadow-lg`（绿基调投影） |
| **模块令牌 `--wt-*`（3 个，:43）** | `--wt-accent:#2F7D74`（青绿强调 **16 处**）、`--wt-accent-bg:#E4F1EF`（浅青底 **5 处**）、`--wt-accent-deep:#245F58`（深青 **7 处**）——使用计数为本席 grep 实测；**处置已决且已执行（D-176，2026-11-03-2 落码）：废除、逐用法并入项目令牌**（映射表见 design-direction「补绘映射」§2；实现端本就无 `--wt-*`） |

- **`--wt-*` 的性质与约束**（原型 :39-43 自带注释 + 本席核对）：原型注释声明「这 3 个不是 App 级令牌……只属于瘦了么工具，小程序端落地时需在模块作用域落，且不得直接加进 `page{}`」。该注释写于 r52 时点，其中「App 级仍是 27 个」的口径**已过时**——r65 后全局令牌为 **71 个**（`app.wxss` `page{}` 本席实测），且令牌个数断言已改为两端动态对账、不再写死 27（原 03-视觉定稿 §0.2 账①，r32 已改；该节未并入当前稿，原文见 `../../project/history/snapshots/2026-10-29-视觉定稿规范-合并前原文.md`）。「模块令牌不进全局 `page{}`」的**现行**依据是全局约束「令牌个数 71 不增不减、模块不新建别名令牌」，而非旧注释的「27 个断言会红」。落地事实：实现端 7 页**未落任何模块作用域变量**，青绿强调色未进入小程序端——模块内强调一律用全局主色 `#4d3045` 字面量（见上表 13 处）。**D-176 裁定废除后，原型端已不再保留 `--wt-*` 变量名（2026-11-03-2 执行，grep 0）。**
- BMI 色阶条（原型 `.bmibar`）：~~`linear-gradient(90deg,#DCE6F2,#E8F1E9,#F2EBDC)` 冷调三色 + 刻度针 `--wt-accent-deep`~~ → **处置已决且已执行（D-176，2026-11-03-2 落码）**：渐变已换 `--band-1..5` 五停（`#f2ece3→#a8997f`，值同生产 `stats.wxss:58-62`）、针改 `#29251f`；连续条 + 针形态保留、只换色，与生产的「色块 + 数值」形态是否对齐仍留走查轮（映射 §3）。
- 字体：正文 `PingFang SC` 等系统无衬线栈；`.num` 数字用系统等宽栈（`SF Mono` / `ui-monospace` / `Menlo`，:53，tabular-nums）——无外部字体链接（本席 grep Google Fonts / `@import` 零命中），断网无回落风险。**R-24（weight round-2 评审登记，开放 · 非阻塞）**：本等宽栈与 todo 补绘后的「系统无衬线栈 + tabular」（project §4.1 口径「Num = 无衬线 + tabular」）两套并存——系本席补绘映射「不改」清单**显式保留**，非漏改；统一两端数字栈（改型或修 §4.1 口径二选一）留**下一视觉轮裁定**。

## 继承的全局约束（weight 相关，权威在 project 令牌文档）

- 身份色 12 个值冻结（瘦了么 = `--accent-3` / `--accent-bg-3`，`app.wxss:63-64`），只用于工具箱入口卡识别（`tools/index.wxss:153`、`tools/index.js:83`），不进模块内部页面、不进任何 `color:` 通道；
- 深底文字只能写 `#FFFFFF` 字面量（J1/J2 白名单）；
- 图表 / 内容色 ≠ 状态色——BMI 五档用 `--band-*` 序列，不用 ok/warn/danger；
- 令牌个数 71 不增不减，模块不新建别名令牌（`--wt-*` 原型端已废除，2026-11-03-2 起不存在）。
