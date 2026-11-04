# todo（待办）· 设计令牌（最小有据版）

> **定位**（迁移方案 §2.2 #34 / §4.4）：todo 无独立令牌体系。全局 71 令牌（暖纸调性）的唯一权威是 `docs/requirements/project/prototypes/design-tokens.md`（批 C #48 已落位，由 `docs/requirements/optimize/设计系统-暖纸调性.md` §2–§7 合并生成）。本文不复制令牌表，只登记 todo 侧的取色方式、与全局体系的约束关系、原型端事实令牌与差距。

## 实现端（小程序，`miniprogram/pages/todo/`，5 页 wxss）

- **模块自有令牌：无**。5 个 wxss 均无 `page{}` 级变量声明（2026-11-02 实测 grep，`page{` 命中均为注释文字）；颜色一律写 `miniprogram/app.wxss` `page{}` 全局令牌（暖纸调性，71 个变量，本席 awk 实测计数）的**字面量**——项目约定：小程序 WXSS 不写 `var(--x)`（变量展开无官方承诺，A7 令牌化守卫只认字面量），依据 `index.wxss` / `add.wxss` / `capture.wxss` 头部注释。
- todo 实际引用的令牌字面量子集（2026-11-02 实测统计 `cat miniprogram/pages/todo/*.wxss | grep -io hex | sort | uniq -c`，全部可在全局令牌表对号）：主色 `#4d3045`（12 处）、深主色 `#3d2537`（8）、正文 `#29251f`（23）、次正文 `#4a443c`（4）、辅助 `#6a635a`（12）、置灰文字 `#6a635b`（5）、卡面 `#fffdfa`（8）、底 `#f5f0e8`、逾期暖棕 `#7e5e34`（7，= `--warn`）、警告底 `#f7ecdb`（3）、受管描边 `#917d6d`（6）/ `#d5c8b6` / `#cdc2b4` / `#dcc9a8`、分割线 `#ded5c8`（4）/ `#e8dfd1`（2）、标签底 `#e8dfe5`（4）、重复 chips 选中对 `#dfe8df` 底 + `#436d54` 字（`add.wxss:50`）、`#efe9e0` / `#6b6157` / `#6b5a48` / `#faf7f2` / `#f2ece3` 零星、深底白字 `#ffffff`（9，J1/J2 白名单）。上述散值（含 `#436d54` 等）均在全局设计系统文档中有定义（实测 grep 逐值命中 >0），非 todo 自造。**值的权威以 project 令牌文档为准，本表仅为 todo 侧事实登记。**
- **逾期中性色规则（todo 特有语义）**：`.due.overdue{color:#7e5e34}`（`index.wxss:133`）= 全局 `--warn` 值字面量——`../prd.md` §8 无障碍行「逾期提示用**中性色**而非危险红（T-05）」的实现落点。
- 尺度落法：全局圆角 / 间距按 `1px = 2rpx`（375pt 基准）折算为 rpx 字面量；尺度常量不进令牌表（全局约束）。

## 原型端（本目录 `prototype.html`——D-188 · 2026-11-04-1 已退役 git rm，视图并入仓库根 `prototype/index.html` 容器 `#pg-todo`；v1.1 · 2026-11-03-2 补绘版，下表为补绘前 r62 旧值）

**✅ 状态：已补绘到 r65 暖纸（2026-11-03-2，D-176 执行，原型师；round-2 注记回扫 2026-11-03-4 更新本行）。** `:root` 27 变量按映射逐项换值、`.num` 删 Outfit 外链改系统无衬线栈 + tabular-nums、`:root` 外冷绿字面量逐处换、`data-view` 锚点 9 处（执行记录见 [`../history/prototype-changes.md`](../history/prototype-changes.md)）；暖纸四值（`#4d3045` / `#f5f0e8` / `#fffdfa` / `#29251f`）已落码，`#3F8265` 主题残留 0。**目视：设计师自评（2026-11-03-2）与 round-2 评审均通过（todo round-2 视觉 PASS）；三张截图右缘裁切为横向 R-26（归重截），非页内缺陷判定。** 下表 27 个为补绘前 r62 旧值，仅作历史登记备查；**现行有效值 = project design-tokens §2.1 暖纸（逐项映射见 [design-direction.md](design-direction.md)「补绘映射 · 2026-11-03」）**。

原型 `:root` 事实令牌（27 个变量，补绘前 `prototype.html:9-23`〔并入前行锚〕时点值，登记备查；**是 r62 时点旧值、已由 2026-11-03-2 补绘取代，不是当前方向的有效令牌**）：

| 组 | 变量与值 |
|---|---|
| 底 / 卡 | `--bg:#F4F8F5`、`--bg2:#EDF3EF`、`--surface:#FFFFFF` |
| 主色（旧绿系） | `--primary:#3F8265`、`--primary-deep:#2F7350`、`--primary-grad`（135° 两色渐变）——`#3F8265` r65 后为全局身份色 `--accent-1` 值（设计系统 :152 实测），只许出现在 background / border / stroke |
| 标签 | `--tag-bg:#E8F2EC`、`--label-bg:#EFF3F0`、`--label-fg:#4E5F57` |
| 文字 | `--text:#1F2D26`、`--text-2:#3E5148`、`--text-sub:#5E6E65`、`--hint:#4C7561` |
| 语义 | `--danger:#C0392B` / `--danger-bg:#FDEBE8`、`--warn:#96601C` / `--warn-bg:#FDF2E2`、`--ok:#2E6B4E` / `--ok-bg:#E8F3EC` |
| 线 | `--line:#EEF2EF`、`--line-2:#E6ECE8`、`--line-input:#789686` |
| 尺度 / 影 | `--r-card:20px`、`--r-chip:12px`、`--r-pill:999px`、`--shadow`、`--shadow-lg`（绿基调投影） |

- 另有画布区散值（`#EDE9E2` 外底、`.stage-info` 系 `#7a6f60` / `#6b6255` / `#3a342b` / `#9a9184` / `#EFE9DF` / `#E3DED3` / `#4a4238`——属原型舞台的暖棕中性事实，补绘维持）——~~`.legend button.on` 用 `#3F8265`~~ → **补绘后已换 `#4d3045`**（`prototype.html:46`〔并入前行锚〕，2026-11-03-4 本席实读复核，与评审选中钮同款）。完整清单以 `<style>` 段为准。
- 字体：正文 `PingFang SC` 等系统无衬线栈；~~`.num` 数字用 Google Fonts `Outfit`（`:7` 外链，tabular-nums）~~ → **处置已决且已执行（D-176，2026-11-03-2）**：外链已删、`.num` 已改系统无衬线栈 + tabular-nums（零外部字体，离线安全；栈与落点见 [design-direction.md](design-direction.md)「补绘映射」§2）。

## 继承的全局约束（todo 相关，权威在 project 令牌文档）

- 身份色 12 个值冻结（含 `#3F8265` = `--accent-1`），不进 `color:` 通道；
- 深底文字只能写 `#FFFFFF` 字面量（J1/J2 白名单）；
- 图表 / 内容色 ≠ 状态色；
- 令牌个数 71 不增不减，模块不新建别名令牌。
