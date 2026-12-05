# 方向 A「暖纸 · 新序」—— CC Helper 全页视觉改版方案

> 日期：2026-12-01 · 作者：视觉设计师·方向 A · 平台：Android（Flutter 3.50 / `material_ui` 1.11.1，`cc_helper_app/pubspec.yaml:47`）
> 范围：14 个页面 / 组件域（chat-home、chat-cards、chat-composer、dc-home、dc-list、dc-category-manager、dc-detail、habit-calendar、dc-form、settings、settings-dialogs、strong-confirm-dialog、home-widgets、launch-splash）
> 配套预览：`docs/design/redesign-2026-11-30/preview-a/index.html`（18 个镜头，`#shot=<id>` 可单独渲染）
> 本文的 57 色 × 浅深两套与预览页的主题变量**逐项比对一致**（§12），对比度全部为脚本实算、不是估算。

---

## 0. 一句话与设计原则

**方向 A「暖纸 · 新序」：保留暖纸底、梅紫主色和「暖管家」的人设，把「一张纸白 + 处处描边」的旧秩序换成一套可计算的分层秩序——底面四档、一屏一处主 CTA、描边只给控件、字阶各司其职——让 14 个页面在不变的信息架构下明显更轻、更清楚、更像 2026 年的 Android 原生应用。**

五条原则（每条都能在令牌表或组件规格里找到落点）：

1. **纸有层次**：页面底 `bg` → 卡面 `surface` → 井面 `surface-2` → 色调面（`tag-bg` / `danger-bg` / `warn-bg` / `ok-bg`），四档亮度用 CIE L\* 实算可分；卡片靠色调分层，不靠描边和投影。
2. **一屏一处主 CTA**：实色 `primary`（深底白字）只出现在三类位置——**主 CTA**（发送钮 / 保存 / 主按钮）、**用户气泡**、**选中 chip**（`design-spec.md:415` 钉死「chips 选中 = `--primary` ＋ 纯白字」，不可改）。除此之外的强调一律降级为「色调面 + `primary-deep` 文字」。数量上：对话页最多 3 处（2 个用户气泡 + 1 个发送钮），列表页最多 1 处（选中 chip），开关开态只占一条 44 轨道、不算「实色块」。
3. **线只给控件**：输入框、次级按钮、危险按钮、开关有关键描边（≥3:1）；卡片、气泡、对话框等容器没有描边。**降级横幅是唯一保留虚线描边的容器**——`design-spec.md:415` 钉死它的「中性底 ＋ hint ＋ 虚线」语义（§7.15）。
4. **字有层级**：衬线只留在品牌字与页标题；正文无衬线；数字等宽；按钮 / 胶囊字重统一。
5. **状态永远有字**：所有状态同时用「色调底 + 文字 + 图标或形状」表达；禁用靠换色不靠透明度。

---

## 1. 现状诊断（用数字说话）

| 指标（浅色 / 深色，脚本实算） | 现行 | 方向 A |
|---|---|---|
| 10 文字色 × 12 底面矩阵最低值 | 4.53（ok 于 tag-bg） / 4.62（danger 于 warn-bg） | **4.64（text-disabled 于 tag-bg） / 4.67（text-disabled 于 warn-bg）**，两套均 0 FAIL |
| 5 受管描边 × 12 底面最低值（≥3） | 3.01（line-danger 于 tag-bg） / 3.67（line-input 于 warn-bg） | **3.51（line-input 于 tag-bg） / 3.94（line-input 于 warn-bg）**，两套均 0 FAIL |
| 白字于 `primary` | 11.51 / 6.25 | 10.36 / 5.04 |
| `surface` 对 `bg`（卡面能否从页面底「浮」出来） | 1.12 / 1.11 | **1.15 / 1.14** |
| `surface-2` 对 `surface`（井面能否和卡面分开） | 1.05 / 1.06 | **1.10 / 1.11** |
| `surface-sunken` 对 `surface`（禁用底能否和卡面分开） | 1.16 / 1.14 | **1.22 / 1.14** |
| `text-sub` 与 `text-disabled` 的 L\* 差 | 0.03 / 5.47 | 0.88 / 6.66（见 §13 取舍） |
| `danger` 于 `danger-bg` / `ok` 于 `ok-bg` | 4.61 / 4.71 | 5.05 / 5.04 |

诊断结论（现行代码里的落点）：

- **底面阶梯被压扁**：浅色 `bg #F5F0E8` / `surface #FFFDFA` / `surface-2 #FAF7F2` / `surface-sunken #F2ECE3` 四档只差 1.05–1.16:1（`cc_helper_app/lib/tokens/app_tokens.dart:56–61`），于是卡片只能靠 1dp 描边和分隔线来「成形」：agent 气泡（`lib/chat/widgets/message_bubble.dart:46–80`）、结果卡与失败卡（`lib/chat/widgets/result_card.dart:69–134`）、设置分组卡（`lib/settings/settings_widgets.dart:26–122`）、对话框（`lib/theme/app_theme.dart:168–176`）、输入坞（`lib/chat/widgets/chat_composer.dart:302–310`）、习惯日历容器（`lib/data_center/habit_calendar.dart:99–130`）全部带边框，整页看起来像「描线稿」。
- **深色里「井」比「卡」还暗**：现行 `surface-2 #211D1B` 比 `surface #262220` 更暗（`app_tokens.dart:135`），简报小块和输入框在深色下像「凹洞」；方向 A 提议改为井面更亮的层级。
- **强调层级单一**：`primary-deep` 同时承担链接、文字按钮、顶栏图标、按钮字；chip 视觉高 35、`r-sm` 12（`lib/data_center/data_center_widgets.dart:363–421`），与胶囊按钮不是同一套形状。
- **禁用靠文字变浅**：`text-sub #6A635A` 与 `text-disabled #6A635B` 的 L\* 几乎相同（差 0.03），禁用态辨识度接近于零；现行禁用钮用 `surface-sunken` 底（`result_card.dart:547–550, 558–629`、`chat_composer.dart:432–478`）但缺少描边与图标变化。
- **圆角与描边的用法不统一**：同一层级的容器混用 `r-md`（对话框）、`r-lg`（强确认）、`r-xl`（卡片）、`r-sm`（横幅、chip）；输入区四种线（底栏线、输入框线、语音钮线、录音条虚线）叠在一起。

---

## 2. 参考依据（外部）与可复核性

本方案把 **Material 3 Expressive（M3E）** 当作「现代」的参照系，但只取它的**方法**（少装饰、容器化、形状成体系、层级靠色阶而不是描线、动效有节奏），不照搬它的「大圆块 / 曲奇形状 / 弹簧过冲」的外形——那是另一条路线，留给方向 B。

以下每条都在 2026-12-01 用 `curl -sSL` 实取（HTTP 200 且正文可读），引号内为原文：

1. **Google 官方博客 · Android 16 发布文**（2025-06-10，Seang Chau，VP and GM of Android Platform）
   `https://blog.google/products/android/android-16/`
   原文：「**Android 16 lays the foundation for our new Material 3 Expressive design**, with features that make Android more accessible and easy to use.」
   → 取用：M3E 是 Android 16 起的**平台级**视觉方向，不是某个应用的风格实验；「更现代」有可指认的坐标，而不是形容词。

2. **Google Design · M3E 研究文《Expressive Design: Google's UX Research》**
   `https://design.google/library/expressive-material-design-google-research`
   原文：「Material 3 Expressive is the most researched update to Google's design system, ever.」副题「Better, Easier, Emotional UX」。
   → 取用：M3E 的目标是「更好、更容易、有情绪」；方向 A 只取其前两项，把「情绪」克制为「一屏一处主 CTA + 一次轻动效」——这是「暖管家」人设允许的表达上限。

3. **9to5Google · Google Messages M3E 改版**（2025-06-02，Abner Li）
   `https://9to5google.com/2025/06/02/google-messages-material-3-expressive-chat/`
   原文要点：消息流被放进**顶部圆角的容器**，让 app bar 成为独立一层；「plus」菜单改为**独立容器 + 胶囊形**选项；「lowered the density」；「removed the colorful icons」；连接式按钮组用**胶囊**标当前页。
   → **取两条**：**容器化 + 胶囊动作**（卡片与输入坞是容器，按钮与 chip 是胶囊）、**图标位收敛**（图标位置固定、形状统一、配色收敛到一组既定身份色，不再随手换色）。
   → **不取**「removed the colorful icons」：本产品的模块身份色是既有产品特征（六模块 ↔ 六个身份色，`data_center_models.dart:23–46`），去掉会丢识别度。方向 A 保留身份色，但把它**关进固定的身份图标位**（28/40 圆角方块 + 对应 accent-bg 底 + accent 前景），身份色**仍不进任何文字通道**（`design-spec.md:32`）。
   → **不取**「lowered the density」：见下面「关于密度的诚实说明」。

4. **9to5Google · Google Phone M3E 改版**（2025-06-19，Abner Li）
   `https://9to5google.com/2025/06/19/google-phone-material-3-expressive/`
   原文要点：列表改为「rectangular cards with rounded corners」并在全应用一致；筛选器「no longer outlines」；数字键盘的背景面板改为圆角。
   → 取用：**圆角容器取代描边**、**筛选 chip 去描边**——正是方向 A「线只给控件」的同类做法。

5. **9to5Google · Claude Android M3E 改版**（2026-11-23，Ben Schoon）
   `https://9to5google.com/2026/11/23/claude-android-material-3-update/`
   原文要点：「It's clearly themed to match Anthropic's aesthetic, and there's no obvious implementation of Material You colors, but it all fits within the general Material 3 guidelines」；同时它新增了**底部栏**（原汉堡菜单退为聊天历史入口）。
   → 取用：**保留自家品牌调性、不强行套 Material You 取色**，只借 M3 的结构与形状——这正是方向 A 的立场。**但它新增的底部栏属于它的信息架构，本产品明令不得引入**（AD-002 / AUX-AC-11：无底部多 tab），方向 A 不采用。

6. **`material_ui` 1.11.1 changelog**（项目锁定版本，`cc_helper_app/pubspec.yaml:47`）
   `https://pub.dev/packages/material_ui/changelog`（逐条核对版本归属）
   - **1.2.0**「Adds the StyleVariant enum defining the Material 3 and Material 3 Expressive style variants.」
   - **1.5.0**「Adds Material 3 Expressive support for IconButton.」
   - **1.11.0**「Adds **Springs**, the Material 3 Expressive spring tokens for the standard and expressive motion schemes.」
   → 取用：Expressive 能力在工程锁定版本里已可用；但方向 A **不使用**弹簧与异形（§8），只沿其 `Durations` / `Easing` 命名对齐节奏。

**关于密度的诚实说明**：Messages 那篇的 “lowered the density” 指的是整体排版变瘦。方向 A **不追求这个**：本产品是「暖管家」的信息型助手——六模块、长说明、多状态，行高与文案密度**保持或上调**（设置行 48→52、详情字段改上下堆叠以保可读、`design-spec.md:403`）。真正下降的是**装饰密度**：每页去掉的 1dp 描边、分隔线与多余图标位（结果卡动作区去分隔线、对话框去描边、chip 去描边、分组卡去描边、底部条改成浮岛）。区别是——装饰密度下降后，同一页里「线」的数量从几十条降到个位数，视觉噪声骤减，**可读信息一条没少**。

**没有读到 / 未能验证的（如实登记，见 §13）**：

- `m3.material.io/blog/building-with-m3-expressive`：页面存在（HTTP 200，标题「M3 Expressive: Engaging UX Design」），但正文由 JavaScript 渲染，静态抓取只有一句「This website requires JavaScript.」——**正文未读**，本文不引用其具体条文。
- `developer.android.com` 的 Android 16 与 Compose M3E 文档：本机连接超时（20s），**未读**；Android 16 的口径改以上面第 1 条官方博客为准。
- 未做更广的二次转述检索：宁可用少量可复核的一手来源，也不用无法回溯的二手说法。

---

## 3. 令牌表（71 基础令牌 + 批 9 的 4 个身份色 = 75 名；不改名、不新增、不删除）

### 3.1 改了什么、没改什么

- **75 个名字全部保留**；**33 个改值、42 个不变**（下表最后一列）。改值只发生在「底面 / 文字 / 主色 / 状态 / 受管描边 / 轨道」这几组色彩上。
- **圆角 6 个、投影 8 个、遮罩 2 个全部不变**——形状体系靠「统一用法」而不是改值（§3.7）。
- **身份色全部冻结不动**：`accent-1..7`、`accent-bg-1..7`、`accent-planned(-bg)`、`band-1..5`（`band` Android 未使用，保留）。
- `bg-grad` / `primary-grad` 只随端点色同步改值；方向 A 的界面**不使用渐变**（现行界面也没用）。
- 深浅两套是**同一张表的两列**，角色翻转见 §3.6。

### 3.2 完整令牌表（浅 / 深 / 用途 / 脚本实算对比度 / 变化）

| # | 令牌 | 浅色 | 深色 | 用途 | 对比度实算（WCAG 2.x 相对亮度法） | 变化 |
|---|---|---|---|---|---|---|
| 1 | `bg` | `#F3EBE0` | `#131110` | 页面底（暖纸） | 承 10 文字色：浅 ≥5.08（text-disabled）· 深 ≥7.16（text-disabled） | 值改（旧 #F5F0E8 / #1C1917） |
| 2 | `bg2` | `#EBE2D4` | `#0E0C0B` | 页面底渐变终点 / 最深页面调（方向 A 界面不用渐变） | 承 10 文字色：浅 ≥4.68（text-disabled）· 深 ≥7.42（text-disabled） | 值改（旧 #EFE8DC / #171410） |
| 3 | `bg-grad` | `linear-gradient(180deg,#F3EBE0 0%,#EBE2D4 100%)` | `linear-gradient(180deg,#131110 0%,#0E0C0B 100%)` | 页面渐变（方向 A 界面停用，表内保留） | — | 值改（旧 linear-gradient(180deg,#f5f0e8 0%,#efe8dc 100%) / linear-gradient(180deg,#1C1917 0%,#171410 100%)） |
| 4 | `surface` | `#FFFCF7` | `#221E1B` | 卡面（纸白）：卡片 / 分组卡 / 对话框 / 面板 / agent 气泡 | 承 10 文字色：浅 ≥5.87（text-disabled）· 深 ≥6.29（text-disabled） | 值改（旧 #FFFDFA / #262220） |
| 5 | `surface-2` | `#F7F1E9` | `#2B2624` | 井面：卡内凹陷块 / 输入框底 / 简报小块 | 承 10 文字色：浅 ≥5.35（text-disabled）· 深 ≥5.68（text-disabled） | 值改（旧 #FAF7F2 / #211D1B） |
| 6 | `surface-sunken` | `#ECE5D9` | `#131110` | 凹陷底：禁用控件底 / 开关关态轨道 | 承 10 文字色：浅 ≥4.80（text-disabled）· 深 ≥7.16（text-disabled） | 值改（旧 #F2ECE3 / #191615） |
| 7 | `surface-note` | `#F5E8D3` | `#3A2E22` | 中性提示块底：降级横幅 / 落点高亮 /「已修改」胶囊 | 承 10 文字色：浅 ≥4.97（text-disabled）· 深 ≥5.01（text-disabled） | 值改（旧 #F3E9D8 / #3A2E24） |
| 8 | `primary` | `#56364C` | `#8D627B` | 主色实底：用户气泡 / 发送钮 / 主按钮 / 选中 chip / 开关开态 | 白字于 primary：浅 10.36 · 深 5.04 | 值改（旧 #4D3045 / #7A5570） |
| 9 | `primary-deep` | `#3F2739` | `#D3A5CA` | 强调梅紫（文字 / 图标 / 描边 / 焦点环） | 作文字 12 面最低：浅 10.41（tag-bg）· 深 5.85（warn-bg）；于 tag-bg 浅 10.41 · 深 6.18 | 值改（旧 #3D2537 / #C89BC0） |
| 10 | `primary-grad` | `linear-gradient(135deg,#56364C,#3F2739)` | `linear-gradient(135deg,#8D627B,#6B4760)` | 主色渐变（方向 A 界面停用，表内保留） | — | 值改（旧 linear-gradient(135deg,#4d3045,#3d2537) / linear-gradient(135deg,#7A5570,#5E3F58)） |
| 11 | `tag-bg` | `#EBDFE7` | `#3B2D38` | 品牌色调面：头像 / 选中行底 / 色调按钮 / 通知未确认行 | 承 10 文字色：浅 ≥4.64（text-disabled）· 深 ≥4.93（text-disabled） | 值改（旧 #E8DFE5 / #3A2C36） |
| 12 | `label-bg` | `#ECE6DB` | `#2C2926` | 中性标签底 | 承 10 文字色：浅 ≥4.83（text-disabled）· 深 ≥5.50（text-disabled） | 值改（旧 #EFE9E0 / #2C2A27） |
| 13 | `label-fg` | `#5F574D` | `#C4BAAE` | 中性标签字 | 12 面最低：浅 5.49（tag-bg）· 深 6.42（warn-bg）；于 label-bg 浅 5.72 · 深 7.56 | 值改（旧 #6B6157 / #C6BCAE） |
| 14 | `text` | `#27231E` | `#F2ECE4` | 主文字 | 12 面最低：浅 12.07（tag-bg）· 深 10.47（warn-bg） | 值改（旧 #29251F / #F0EAE1） |
| 15 | `text-2` | `#45403A` | `#DED6CB` | 强调正文 / 右值 | 12 面最低：浅 7.93（tag-bg）· 深 8.53（warn-bg） | 值改（旧 #4A443C / #DED5C8） |
| 16 | `text-sub` | `#66605A` | `#BAB0A4` | 次文字 / 说明 / 标签 | 12 面最低：浅 4.80（tag-bg）· 深 5.75（warn-bg） | 值改（旧 #6A635A / #BCB2A4） |
| 17 | `text-disabled` | `#68625E` | `#A89E94` | 禁用文字与图形（换色不透明） | 12 面最低：浅 4.64（tag-bg）· 深 4.67（warn-bg） | 值改（旧 #6A635B / #ADA399） |
| 18 | `hint` | `#6A5745` | `#CBB79C` | 提示（暖棕） | 12 面最低：浅 5.30（tag-bg）· 深 6.31（warn-bg） | 值改（旧 #6B5A48 / #C9B49A） |
| 19 | `danger` | `#A23F35` | `#E58F85` | 危险文字 / 危险图标 | 12 面最低：浅 4.92（tag-bg）· 深 5.03（warn-bg）；于 danger-bg 浅 5.05 · 深 5.84 | 值改（旧 #A5463D / #E08C82） |
| 20 | `danger-bg` | `#F5E1D9` | `#3D2421` | 危险色调底（错误块 / 失败胶囊 / 未读角标） | 承 10 文字色：浅 ≥4.76（text-disabled）· 深 ≥5.42（text-disabled） | 值改（旧 #F3DFD6 / #3A2320） |
| 21 | `danger-deep` | `#8A372D` | `#F4AEA5` | 错误详情小字 | 12 面最低：浅 6.09（tag-bg）· 深 6.69（warn-bg）；于 danger-bg 浅 6.25 · 深 7.77 | 值改（旧 #8F3D33 / #F2ABA1） |
| 22 | `warn` | `#78572A` | `#E2B57D` | 警告文字（即将到期 / 待确认） | 12 面最低：浅 5.08（tag-bg）· 深 6.51（warn-bg）；于 warn-bg 浅 5.66 · 深 6.51 | 值改（旧 #7E5E34 / #E0B27A） |
| 23 | `warn-bg` | `#F8EDD8` | `#43321A` | 警告色调底 | 承 10 文字色：浅 ≥5.17（text-disabled）· 深 ≥4.67（text-disabled） | 值改（旧 #F7ECDB / #46351A） |
| 24 | `ok` | `#3A6B4F` | `#92C6A3` | 正常文字 / 成功图形 | 12 面最低：浅 4.78（tag-bg）· 深 6.33（warn-bg）；于 ok-bg 浅 5.04 · 深 6.88 | 值改（旧 #436D54 / #8FC3A0） |
| 25 | `ok-bg` | `#E0EBDF` | `#22332A` | 正常色调底 | 承 10 文字色：浅 ≥4.89（text-disabled）· 深 ≥5.07（text-disabled） | 值改（旧 #DFE8DF / #22322A） |
| 26 | `line` | `#E2D9CB` | `#332E2A` | 装饰分隔线（豁免 3:1） | 装饰线（豁免 3:1）：对面 surface 浅 1.37 · 深 1.23 | 值改（旧 #DED5C8 / #332E29） |
| 27 | `line-2` | `#EBE3D6` | `#3C3631` | 控件与行分隔线（豁免 3:1） | 装饰线（豁免 3:1）：对面 surface 浅 1.24 · 深 1.39 | 值改（旧 #E8DFD1 / #3B342E） |
| 28 | `line-input` | `#857364` | `#9C9083` | 受管输入框描边（≥3:1） | 受管描边 12 面最低：浅 3.51（tag-bg）· 深 3.94（warn-bg） | 值改（旧 #917D6D / #9A8E80） |
| 29 | `line-check` | `#857364` | `#9C9083` | 受管勾选框描边 | 受管描边 12 面最低：浅 3.51（tag-bg）· 深 3.94（warn-bg） | 值改（旧 #917D6D / #9A8E80） |
| 30 | `line-btn` | `#857364` | `#9C9083` | 受管次级按钮描边 | 受管描边 12 面最低：浅 3.51（tag-bg）· 深 3.94（warn-bg） | 值改（旧 #917D6D / #9A8E80） |
| 31 | `line-mark` | `#857364` | `#9C9083` | 受管标记描边（方向 A 不用虚线，保留） | 受管描边 12 面最低：浅 3.51（tag-bg）· 深 3.94（warn-bg） | 值改（旧 #917D6D / #9A8E80） |
| 32 | `line-danger` | `#AF5F4F` | `#CB8377` | 危险按钮描边（≥3:1） | 受管描边 12 面最低：浅 3.55（tag-bg）· 深 4.12（warn-bg） | 值改（旧 #B96C5C / #C98074） |
| 33 | `line-warn` | `#DCC9A8` | `#6B5A3E` | 警告描边（豁免） | 装饰线（豁免 3:1）：对面 surface 浅 1.58 · 深 2.49 | 不变 |
| 34 | `line-disabled` | `#CDC2B4` | `#4A423A` | 禁用控件描边（豁免） | 装饰线（豁免 3:1）：对面 surface 浅 1.71 · 深 1.68 | 不变 |
| 35 | `line-mark-warn` | `#C3B8A8` | `#5A4E42` | 提示块虚线描边（方向 A 停用，保留） | 装饰线（豁免 3:1）：对面 surface 浅 1.91 · 深 2.05 | 不变 |
| 36 | `track-bg` | `#EAE2D6` | `#332D2A` | 骨架条 / 进度轨道 / 图表网格 | 承 10 文字色：浅 ≥4.67（text-disabled）· 深 ≥5.15（text-disabled） | 值改（旧 #EEE7DD / #2A2624） |
| 37 | `chart-art` | `#CDC2B4` | `#4A423B` | 空态装饰插画 | 空态插画（装饰，豁免）；于 surface 浅 1.71 · 深 1.68 | 不变 |
| 38 | `chart-text` | `#FFFFFF` | `#FFFFFF` | 深底纯白字 | 纯白；于 primary 浅 10.36 · 深 5.04 | 不变 |
| 39 | `band-1` | `#F2ECE3` | `#2E2823` | BMI 色阶 1（Android 未使用，保留） | 色阶图形（Android 未使用，值不变） | 不变 |
| 40 | `band-2` | `#E5DCCF` | `#3C342C` | BMI 色阶 2（保留） | 色阶图形（Android 未使用，值不变） | 不变 |
| 41 | `band-3` | `#D5C8B6` | `#4E4339` | BMI 色阶 3（保留） | 色阶图形（Android 未使用，值不变） | 不变 |
| 42 | `band-4` | `#C2B19B` | `#635548` | BMI 色阶 4（保留） | 色阶图形（Android 未使用，值不变） | 不变 |
| 43 | `band-5` | `#A8997F` | `#7C6C5C` | BMI 色阶 5（保留） | 色阶图形（Android 未使用，值不变） | 不变 |
| 44 | `accent-1` | `#3F8265` | `#3E9A6A` | 身份色·物品（冻结，只作图形） | 图形于 accent-bg-1：浅 3.99 · 深 4.59（≥3 图形口径） | 不变 |
| 45 | `accent-2` | `#3C7E9A` | `#7FBBD3` | 身份色·小工具（冻结，只作图形） | 图形于 accent-bg-2：浅 3.90 · 深 7.77（≥3 图形口径） | 不变 |
| 46 | `accent-3` | `#2B2B82` | `#6364CF` | 身份色·体重（冻结，只作图形） | 图形于 accent-bg-3：浅 9.82 · 深 3.44（≥3 图形口径） | 不变 |
| 47 | `accent-4` | `#8A6A2F` | `#C9A05E` | 身份色·记账（冻结，只作图形） | 图形于 accent-bg-4：浅 4.34 · 深 6.75（≥3 图形口径） | 不变 |
| 48 | `accent-5` | `#955D98` | `#CE9BCF` | 身份色·待办（冻结，只作图形） | 图形于 accent-bg-5：浅 4.14 · 深 7.36（≥3 图形口径） | 不变 |
| 49 | `accent-bg-1` | `#E8F2EC` | `#1A241E` | 身份色浅底·物品 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 50 | `accent-bg-2` | `#EAEFF1` | `#152128` | 身份色浅底·小工具 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 51 | `accent-bg-3` | `#E9E9F1` | `#1B1B2B` | 身份色浅底·体重 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 52 | `accent-bg-4` | `#F1EEE9` | `#241F18` | 身份色浅底·记账 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 53 | `accent-bg-5` | `#EFEBEF` | `#231B23` | 身份色浅底·待办 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 54 | `accent-planned` | `#C6D2CB` | `#7E9C8A` | 预留占位身份色（冻结） | 预留占位（冻结原值）；于 accent-planned-bg 浅 1.42 · 深 5.17 | 不变 |
| 55 | `accent-planned-bg` | `#F1F5F2` | `#1E2622` | 预留占位身份浅底（冻结） | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 56 | `accent-6` | `#823553` | `#C85F88` | 身份色·笔记（批 9，只作图形） | 图形于 accent-bg-6：浅 6.96 · 深 4.20（≥3 图形口径） | 不变 |
| 57 | `accent-7` | `#597B32` | `#7FBC38` | 身份色·习惯（批 9，只作图形） | 图形于 accent-bg-7：浅 4.24 · 深 7.03（≥3 图形口径） | 不变 |
| 58 | `accent-bg-6` | `#F4EBEF` | `#301A22` | 身份色浅底·笔记 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 59 | `accent-bg-7` | `#ECF1E3` | `#1D2313` | 身份色浅底·习惯 | 身份色浅底（冻结原值；配对见对应 accent） | 不变 |
| 60 | `mask` | `rgba(41,37,31,.35)` | `rgba(8,6,5,.62)` | 按压 / 水波遮罩 | 遮罩层（无文字直接落在遮罩上） | 不变 |
| 61 | `mask-strong` | `rgba(41,37,31,.42)` | `rgba(4,3,2,.78)` | 对话框 / 模态遮罩 | 遮罩层（无文字直接落在遮罩上） | 不变 |
| 62 | `r-xs` | `8px` | `8px` | 微圆角：气泡尾角 / 文字钮涟漪 / 小标签 | — | 不变 |
| 63 | `r-sm` | `12px` | `12px` | 小块圆角：简报小块 / 日历格 / 标签 | — | 不变 |
| 64 | `r-md` | `16px` | `16px` | 控件圆角：列表项 / 输入框 / 气泡 | — | 不变 |
| 65 | `r-lg` | `20px` | `20px` | 大容器圆角：横幅 / 提示块 / 日历容器 | — | 不变 |
| 66 | `r-xl` | `22px` | `22px` | 卡片圆角：卡片 / 分组卡 / 对话框 / 底部面板 | — | 不变 |
| 67 | `r-pill` | `999px` | `999px` | 胶囊：按钮 / chip / 状态胶囊 / 开关 | — | 不变 |
| 68 | `shadow-e1` | `0 1px 2px rgba(63,48,36,.05)` | `0 1px 2px rgba(0,0,0,.45)` | 一级轻投影：输入坞 / 强调卡 | — | 不变 |
| 69 | `shadow-e2` | `0 4px 16px rgba(63,48,36,.08)` | `0 4px 16px rgba(0,0,0,.50)` | 浮起投影 | — | 不变 |
| 70 | `shadow-e3` | `0 10px 22px rgba(63,48,36,.24)` | `0 10px 22px rgba(0,0,0,.60)` | 对话框 / 菜单 / 面板投影 | — | 不变 |
| 71 | `shadow-e4` | `0 16px 40px rgba(63,48,36,.10)` | `0 16px 40px rgba(0,0,0,.55)` | 大面板投影 | — | 不变 |
| 72 | `shadow-seg` | `0 2px 6px rgba(63,48,36,.08)` | `0 2px 6px rgba(0,0,0,.45)` | 分段控件投影（方向 A 不用） | — | 不变 |
| 73 | `shadow-card-legacy` | `0 4px 18px rgba(63,48,36,.06)` | `0 4px 18px rgba(0,0,0,.45)` | 遗留卡面投影（停用，保留） | — | 不变 |
| 74 | `shadow-fab` | `0 8px 20px rgba(63,48,36,.28)` | `0 8px 20px rgba(0,0,0,.65)` | 回到最新浮钮投影 | — | 不变 |
| 75 | `shadow-float` | `0 8px 24px rgba(63,48,36,.22)` | `0 8px 24px rgba(0,0,0,.62)` | Toast / 浮层投影 | — | 不变 |

### 3.3 底面阶梯（CIE L\*，脚本实算）

| 底面 | 浅色值 | L* | 深色值 | L* |
|---|---|---|---|---|
| bg | `#F3EBE0` | 93.39 | `#131110` | 5.21 |
| bg2 | `#EBE2D4` | 90.23 | `#0E0C0B` | 3.44 |
| surface | `#FFFCF7` | 99.06 | `#221E1B` | 11.61 |
| surface-2 | `#F7F1E9` | 95.40 | `#2B2624` | 15.63 |
| surface-sunken | `#ECE5D9` | 91.18 | `#131110` | 5.21 |
| surface-note | `#F5E8D3` | 92.50 | `#3A2E22` | 19.92 |
| label-bg | `#ECE6DB` | 91.48 | `#2C2926` | 16.80 |
| tag-bg | `#EBDFE7` | 89.96 | `#3B2D38` | 20.41 |
| warn-bg | `#F8EDD8` | 94.09 | `#43321A` | 22.12 |
| danger-bg | `#F5E1D9` | 90.90 | `#3D2421` | 17.29 |
| ok-bg | `#E0EBDF` | 91.95 | `#22332A` | 19.54 |
| track-bg | `#EAE2D6` | 90.20 | `#332D2A` | 19.00 |

读法：浅色从 `surface`（L\* 99.06）往下走——卡面 → 井面 95.40 → 页面底 93.39 → 色调面 / 轨道 89.96–90.20；每一档对上一档都 ≥1.10:1，卡片不用描边也能从页面底上「浮」出来。深色反过来：页面底最暗（5.21），卡面 11.61，井面 **15.63（比卡面亮一档）**，色调面 / 轨道 17.29–22.12 最亮，`surface-sunken` 5.21 与页面底同值（禁用控件像在卡面上开的「洞」）。

**约束推导**：要让 10 个文字色（含最浅的 `text-disabled`）在 12 个底面上全部 ≥4.5:1，**最暗的承字底面 L\* 不能低于约 90（浅色）**——这就是为什么 `tag-bg` 从 L\* 89.7 只微调到 89.96、`track-bg` 只到 90.20；再深的色调底就得配更深的文字，而那会破坏文字色之间的层级。

### 3.4 文字 × 底面矩阵（10 × 12，两套主题 0 FAIL）

浅色：

| 文字色 \ 底面 | bg | bg2 | surface | surface-2 | surface-sunken | surface-note | label-bg | tag-bg | warn-bg | danger-bg | ok-bg | track-bg | 最低 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| text | 13.21 | 12.16 | 15.25 | 13.91 | 12.47 | 12.91 | 12.57 | 12.07 | 13.45 | 12.38 | 12.72 | 12.15 | 12.07 |
| text-2 | 8.68 | 7.99 | 10.02 | 9.14 | 8.19 | 8.48 | 8.26 | 7.93 | 8.84 | 8.13 | 8.36 | 7.98 | 7.93 |
| text-sub | 5.25 | 4.83 | 6.06 | 5.53 | 4.95 | 5.13 | 4.99 | 4.80 | 5.34 | 4.92 | 5.06 | 4.83 | 4.80 |
| text-disabled | 5.08 | 4.68 | 5.87 | 5.35 | 4.80 | 4.97 | 4.83 | 4.64 | 5.17 | 4.76 | 4.89 | 4.67 | 4.64 |
| hint | 5.80 | 5.34 | 6.70 | 6.11 | 5.48 | 5.67 | 5.52 | 5.30 | 5.91 | 5.44 | 5.59 | 5.34 | 5.30 |
| danger | 5.39 | 4.96 | 6.22 | 5.67 | 5.09 | 5.26 | 5.13 | 4.92 | 5.49 | 5.05 | 5.19 | 4.96 | 4.92 |
| warn | 5.56 | 5.12 | 6.42 | 5.86 | 5.25 | 5.43 | 5.29 | 5.08 | 5.66 | 5.21 | 5.36 | 5.12 | 5.08 |
| ok | 5.23 | 4.82 | 6.04 | 5.51 | 4.94 | 5.11 | 4.98 | 4.78 | 5.33 | 4.90 | 5.04 | 4.81 | 4.78 |
| label-fg | 6.01 | 5.53 | 6.94 | 6.33 | 5.67 | 5.87 | 5.72 | 5.49 | 6.12 | 5.63 | 5.79 | 5.53 | 5.49 |
| primary-deep | 11.39 | 10.48 | 13.15 | 11.99 | 10.75 | 11.13 | 10.83 | 10.41 | 11.60 | 10.67 | 10.97 | 10.48 | 10.41 |

深色：

| 文字色 \ 底面 | bg | bg2 | surface | surface-2 | surface-sunken | surface-note | label-bg | tag-bg | warn-bg | danger-bg | ok-bg | track-bg | 最低 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| text | 16.04 | 16.63 | 14.09 | 12.73 | 16.04 | 11.23 | 12.32 | 11.06 | 10.47 | 12.15 | 11.36 | 11.55 | 10.47 |
| text-2 | 13.08 | 13.56 | 11.49 | 10.38 | 13.08 | 9.15 | 10.04 | 9.01 | 8.53 | 9.90 | 9.26 | 9.41 | 8.53 |
| text-sub | 8.82 | 9.14 | 7.75 | 7.00 | 8.82 | 6.17 | 6.77 | 6.08 | 5.75 | 6.68 | 6.24 | 6.35 | 5.75 |
| text-disabled | 7.16 | 7.42 | 6.29 | 5.68 | 7.16 | 5.01 | 5.50 | 4.93 | 4.67 | 5.42 | 5.07 | 5.15 | 4.67 |
| hint | 9.68 | 10.03 | 8.50 | 7.68 | 9.68 | 6.77 | 7.43 | 6.67 | 6.31 | 7.33 | 6.85 | 6.97 | 6.31 |
| danger | 7.71 | 7.99 | 6.77 | 6.12 | 7.71 | 5.40 | 5.92 | 5.31 | 5.03 | 5.84 | 5.46 | 5.55 | 5.03 |
| warn | 9.99 | 10.35 | 8.77 | 7.93 | 9.99 | 6.99 | 7.67 | 6.88 | 6.51 | 7.56 | 7.07 | 7.19 | 6.51 |
| ok | 9.71 | 10.06 | 8.53 | 7.70 | 9.71 | 6.79 | 7.46 | 6.69 | 6.33 | 7.35 | 6.88 | 6.99 | 6.33 |
| label-fg | 9.85 | 10.21 | 8.65 | 7.81 | 9.85 | 6.89 | 7.56 | 6.79 | 6.42 | 7.46 | 6.97 | 7.09 | 6.42 |
| primary-deep | 8.97 | 9.30 | 7.88 | 7.12 | 8.97 | 6.28 | 6.89 | 6.18 | 5.85 | 6.79 | 6.35 | 6.46 | 5.85 |

### 3.5 受管描边 × 底面矩阵（5 × 12，≥3:1，两套主题 0 FAIL）

浅色：

| 受管描边 \ 底面 | bg | bg2 | surface | surface-2 | surface-sunken | surface-note | label-bg | tag-bg | warn-bg | danger-bg | ok-bg | track-bg | 最低 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| line-input | 3.84 | 3.53 | 4.43 | 4.04 | 3.62 | 3.75 | 3.65 | 3.51 | 3.91 | 3.59 | 3.69 | 3.53 | 3.51 |
| line-check | 3.84 | 3.53 | 4.43 | 4.04 | 3.62 | 3.75 | 3.65 | 3.51 | 3.91 | 3.59 | 3.69 | 3.53 | 3.51 |
| line-btn | 3.84 | 3.53 | 4.43 | 4.04 | 3.62 | 3.75 | 3.65 | 3.51 | 3.91 | 3.59 | 3.69 | 3.53 | 3.51 |
| line-mark | 3.84 | 3.53 | 4.43 | 4.04 | 3.62 | 3.75 | 3.65 | 3.51 | 3.91 | 3.59 | 3.69 | 3.53 | 3.51 |
| line-danger | 3.89 | 3.58 | 4.49 | 4.09 | 3.67 | 3.80 | 3.70 | 3.55 | 3.96 | 3.64 | 3.74 | 3.58 | 3.55 |

深色：

| 受管描边 \ 底面 | bg | bg2 | surface | surface-2 | surface-sunken | surface-note | label-bg | tag-bg | warn-bg | danger-bg | ok-bg | track-bg | 最低 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| line-input | 6.03 | 6.25 | 5.30 | 4.79 | 6.03 | 4.22 | 4.63 | 4.16 | 3.94 | 4.57 | 4.27 | 4.34 | 3.94 |
| line-check | 6.03 | 6.25 | 5.30 | 4.79 | 6.03 | 4.22 | 4.63 | 4.16 | 3.94 | 4.57 | 4.27 | 4.34 | 3.94 |
| line-btn | 6.03 | 6.25 | 5.30 | 4.79 | 6.03 | 4.22 | 4.63 | 4.16 | 3.94 | 4.57 | 4.27 | 4.34 | 3.94 |
| line-mark | 6.03 | 6.25 | 5.30 | 4.79 | 6.03 | 4.22 | 4.63 | 4.16 | 3.94 | 4.57 | 4.27 | 4.34 | 3.94 |
| line-danger | 6.32 | 6.55 | 5.55 | 5.02 | 6.32 | 4.42 | 4.86 | 4.36 | 4.12 | 4.79 | 4.48 | 4.55 | 4.12 |

说明：受管描边不与 `primary` 实底相邻（实底上的按钮 / 选中 chip 不描边），所以 `primary` 不在描边矩阵里；`line` / `line-2` / `line-warn` / `line-disabled` / `line-mark-warn` 沿用现行「装饰线，豁免 3:1」口径（`design-tokens.md` §3.5）。

### 3.6 状态配对与角色翻转

| 配对（文字于底） | 浅色 现行 → 方向 A | 深色 现行 → 方向 A |
|---|---|---|
| `danger` 于 `danger-bg` | 4.61 → **5.05** | 5.72 → **5.84** |
| `warn` 于 `warn-bg` | 5.08 → **5.66** | 6.06 → **6.51** |
| `ok` 于 `ok-bg` | 4.71 → **5.04** | 6.73 → **6.88** |
| `label-fg` 于 `label-bg` | 5.01 → **5.72** | 7.64 → **7.56** |
| `danger-deep` 于 `danger-bg` | 5.67 → **6.25** | 7.71 → **7.77** |
| `primary-deep` 于 `tag-bg` | 10.62 → **10.41** | 5.59 → **6.18** |
| `hint` 于 `surface-note` | 5.49 → **5.67** | 6.56 → **6.77** |

角色翻转（深色与浅色的语义差异，全部写明）：

| 令牌 | 浅色 | 深色 | 翻转说明 |
|---|---|---|---|
| `primary` | 深梅紫实底 + 纯白字 | 中亮梅紫实底 + 纯白字（5.04） | 两套都是「实底 + 白字」；深色不再用更暗的实底（现行 6.25 降到 5.04，仍过线且更像 M3 深色的 primary） |
| `primary-deep` | 最深梅紫，文字 / 图标 / 描边 / 焦点环 | 浅梅紫，**只作文字 / 图标 / 焦点环，不作实底**（沿用 B.3） | 不变 |
| `surface-2`（井面） | 比卡面**暗**一档（凹） | 比卡面**亮**一档（M3 深色惯例：容器越高越亮） | **翻转**：用途不变（输入框底 / 简报小块 / `surfaceContainerLow/Highest`，`app_theme.dart:100,104,200`、`result_card.dart:263`、`chat_composer.dart:459`） |
| `surface-sunken`（凹陷底） | 比页面底略暗（L\* 91.18） | 与页面底同值（L\* 5.21），比卡面暗一档 | 不翻转，仍是「最暗的承字底」= 禁用底 / 开关关态；深色下禁用控件像卡面上开的「洞」 |
| `danger` 实底 + 白字 | 允许（浅色未读角标） | **不启用**（角标走 `danger-bg` + `danger` + `line-danger`） | 沿用 B.3；方向 A 建议两套统一走色调角标（见 §7.14） |
| 遮罩 | 暖黑 35% / 42% | 不变 | 不变 |

**一处主动降对比度的诚实标注**：深色 `primary` 由 `#7A5570` 改为 `#8D627B`，白字对比度从 **6.25 降到 5.04**——这是全案**唯一**一处把对比度往下调的地方（其余改动全部抬高）。5.04 仍过 WCAG AA 正文线（4.5），且更接近 M3 深色 primary 的观感，但**对话页的用户气泡是全 App 对比度最低的实底**（用户气泡 = `primary` 实底 + 纯白字）。建议：深色档在真机屏上实测一次，**若 5.04 观感发灰就回调到现行 6.25**（改回 `#7A5570` 即可，其余 32 个改值不受影响）。

### 3.7 圆角（两套同值，**不改值**）

| 令牌 | 值 | 方向 A 的唯一用途 |
|---|---|---|
| `r-xs` | 8 | 气泡尾角、微标签、涟漪 |
| `r-sm` | 12 | 图标位、简报小块、日历格、状态色调块 |
| `r-md` | 16 | 输入框、井面块、agent 气泡、对话框 |
| `r-lg` | 20 | 横幅 / 提示块、底部面板、SnackBar |
| `r-xl` | 22 | 卡片、分组卡、输入坞、动作坞 |
| `r-pill` | 999 | 按钮、chip、状态胶囊、开关 |

现行是「同一层级混用」（对话框 `r-md`、强确认 `r-lg`、卡片 `r-xl`、chip `r-sm`、横幅 `r-sm`）；方向 A 把每个层级的圆角**钉死到一个令牌**，满足「卡片 > 内部元素 > 内边距」（V18），不改任何数值——圆角数值是现行规范钉住的（卡片 22 / 列表项 16 / 小元素 12 / chip 999）。

### 3.8 投影（8 个全部不改值，只给浮层）

| 令牌 | 用途 |
|---|---|
| `shadow-e1` | 输入坞 / 动作坞（唯一的「静态」投影；现行代码未使用该令牌，只在 `app_tokens.dart:119` 定义） |
| `shadow-e2` / `e3` / `e4` | 对话框 / 菜单 / 面板 |
| `shadow-fab` / `shadow-float` | 回到最新浮钮 / SnackBar |
| `shadow-seg` / `shadow-card-legacy` | 方向 A 不用（保留） |

静态卡片（结果卡、分组卡、列表行、气泡）**一律无投影、无描边**——低端机上省掉整页的裁剪与绘制，也符合「不靠实时阴影堆效果」。

---

## 4. 字体与字号阶梯

字体栈不变：Android 系统无衬线（`AppFontScale.sansStack`）+ 衬线回退（`serifStack`，只用于品牌与页标题，`lib/settings/settings_widgets.dart:707–708`、`lib/chat/chat_page.dart:370–371`、`lib/data_center/data_center_widgets.dart:493–494` 三处），不内置、不联网、不新增依赖；数字 `tabular`（V2）；`_textStyle` 不设 `fontFamily`（`app_theme.dart:312–318`）。

| 阶（`AppFontScale` 名，**不新增**） | 现行 | 方向 A | 用途 |
|---|---|---|---|
| `display` | 34 / 700 | **28 / 700，行高 1.2** | 空态大数字 / 品牌时刻 |
| `h1` | 25 / 衬线 700 | 不变 | （界面未用） |
| `h2` | 20 / 衬线 700 | **不变**（钉死：品牌字衬线 20/700） | 顶栏品牌「CC Helper」+ 页标题 |
| `h3` | 17 / 700 | **17 / 700 无衬线，行高 1.3** | 卡内标题、空态标题、面板标题 |
| `eyebrow` | 10 / 700，字距 .18em | 不变 | （现行界面未使用，保留） |
| `body` | 15 / 400，行高 1.55 | 15 / 400，**行高 1.5** | 正文、气泡 |
| `bodySmall` | 13 / 400，行高 1.5 | 13 / 400，**行高 1.45** | 次文字、说明 |
| `micro` | 11 / 500 | **11 / 600** | 时间戳、小标签 |
| `num` | 32 / 700 tabular | **28 / 700 tabular** | 卡内大数字 |
| `numLarge` | 44 / 700 tabular | **40 / 700 tabular** | 全屏大数字 |

排版规则：

- 衬线只出现在品牌字与页标题（现行 V1 不变）。
- 按钮字：**结果卡动作行保持 13/600**（钉死：同排、宽随文字、热区 ≥44、间距 ≥12）；其余按钮（输入坞、保存、动作坞、对话框、面板）统一 **14/600**（沿用 `module_detail_page.dart:616` 现值；`app_theme.dart` `buttonStyle` 的 13/600 改 14/600 只影响卡外按钮）。
- 金额 / 天数 / 时间用 `tabular`；数字不省略、不缩写到 2.0× 字号以下。
- **2.0× 字号**：所有文本容器只给 `minHeight` 不给定高；名称、金额、日期、状态和值完全跟随系统 `textScaler`，**禁止 `FittedBox.scaleDown`、局部限制 textScaler、减小字号或省略号凑空间**。字段值用标签在上、值在下，长金额 / 日期自然换行，必要时纵向滚动，不截断、不缩字。行内动作使用 `Wrap`，放不下就按原序逐项换行且热区仍 ≥44dp。顶栏标题允许自然换行或扩展标题区；底部操作区允许随内容增高并滚动，键盘 / 安全区弹出时不固定压住输入。320dp × 2.0× 需要逐页截图验收；本提案没有实际启动 Android 验收。

---

## 5. 形状系统

- **形状语言**：全部是圆角矩形 / 胶囊 / 圆，不用 M3E 的曲奇、苜蓿等异形（`MaterialShapes` 保留不用），贴合「暖管家」的克制人设。
- **容器三件套**：卡（`r-xl` 22，`surface`，无描边无投影）→ 井（`r-md` 16，`surface-2`）→ 色调块（`r-sm` 12 或 `r-lg` 20，状态浅底）。
- **描边规则**：只有控件有描边——输入框 `line-input` 1dp（聚焦 `primary-deep` 2dp）、次级按钮 `line-btn`、危险按钮 `line-danger`、开关关态 `line`；描边 ≥3:1 由 §3.5 矩阵保证。
- **浮层三件套**：对话框（`r-md` 16 + `shadow-e3`）、底部面板（顶部 `r-lg` 20 + `shadow-e3`）、输入坞 / 动作坞（`r-xl` 22 + `shadow-e1`，页面底外边距 12）。
- **热区**：所有可点元素 ≥44×44dp；受管主按钮 56 / 次级 44 / 危险 50（沿用现行口径）。
- **禁用**：换色不透明——底 `surface-sunken` + 1dp `line-disabled` + 字 / 图标 `text-disabled`（浅色 `text-disabled` 于 `surface-sunken` 4.80，深色 7.16）；日期 / 时间选择器另按 §7.12 的指定 `surface` / `well` 进行专项状态映射。

---

## 6. 层级与间距节奏

- 间距只用现有 `AppSpacing.sp1..sp8`（4 / 8 / 12 / 16 / 20 / 24 / 28 / 32，`app_tokens.dart` `AppSpacing`），不新增刻度。
- 节奏：页边距 16 · 卡间距 12 · 卡内边距 16 · 内层块内边距 12 · 行高 ≥52（有描述 ≥60）· 图标位 40 · 胶囊高 28–32 · 次级按钮 44 · 主按钮 56 · 危险按钮 50。
- 强调层级（从重到轻）：
  1. **实色** `primary` + 白字：只有主 CTA（主按钮 / 发送钮 / 保存）、用户气泡、选中 chip 三类；开关开态只占一条 44 轨道。
  2. **色调** `tag-bg` + `primary-deep`：次级动作、选中行底、头像。
  3. **纯文字** `primary-deep`：链接、文字按钮、顶栏图标、焦点环。
  4. **中性** `surface` / `surface-2` / `text-sub`：容器与说明。
- 页面纵向顺序统一：顶栏（56）→ 可选提示块（降级横幅 / 错误块，`r-lg`）→ 内容 → 底部浮岛（输入坞 / 保存栏 / 动作坞）。

---

## 7. 组件规格（16 条，覆盖要求的 13 个）

> 每条给：结构 / 颜色 / 字号 / 尺寸 / 状态 / 与现状的差异。色值一律写令牌名，不写十六进制。

### 7.1 气泡（`message_bubble.dart`）
- 用户：`primary` 实底、白字 `body`、`r-md` 16、尾角 `r-xs` 8、无描边；最大宽度 `min(76%, 300dp)` 不变（`message_bubble.dart:46–80`）。
- 管家：`surface` 卡面、`text`、`r-md` 16、尾角 `r-xs`、**去描边**（靠 `surface` 对 `bg` 1.15 / 1.14 分层）。
- 头像：28 圆 `tag-bg` + 16dp `notifications_none` `primary-deep`（不变）；时间戳 `micro` `text-sub`；气泡内小胶囊 `label-bg` + `label-fg` `r-pill`。
- 失败：16dp `error_outline` `danger` + 原因 `bodySmall` `danger-deep` + 「重试」「放弃」文字钮 44 高（不变，色 + 字双表达）。
- 处理中指示：20 高胶囊 `label-bg` + 三圆点 `text-sub` + 「正在处理…」（`processing_indicator.dart:23–64`，不变）。

### 7.2 结果卡（`result_card.dart`，含通知卡 / 趋势卡）
- 容器：`surface`、`r-xl` 22、内边距 12×16、**无描边无投影**（现行 1dp `line`，失败换 `line-danger`，`result_card.dart:69–134`）。
- 头部：模块图标位 **28dp `r-sm` 12，`accent-bg-N` 实底，无描边**（现行 20dp + 描边，`result_card.dart:137–209`）+ 16dp 图标 `accent-N`；模块名 12/600 `text-2`；状态胶囊见 7.9；「已修改」胶囊 `surface-note` + `hint`。
- 摘要：**16/700 `text`**（现行 15/700）；失败时摘要 16/700 `text`，原因走色调块。
- 字段：**标签上、值下**堆叠（标签 12 `text-sub`，值 14 `text` tabular）。预览 / 实装都以一行一字段为最终降级形态：可用宽度不足时保持标签和值的完整字号并自然换行；日期与金额不截断、不省略、不用 `FittedBox.scaleDown`。宽屏在 1.0× 可按宽度并排，但 320dp / 2.0× 强制一列（逐卡字段纵向滚动）；动作 Wrap 同样原序换行，热区不缩水。默认最多 3 行字段 + 展开 / 收起（44 高）不变（`result_card.dart:329–358`）。
- 失败：**不再给整卡换描边**；改为「失败」胶囊（`danger-bg` + `danger` + `error_outline` 12）+ 原因色调块（`danger-bg`、`r-sm` 12、内边距 10、`bodySmall` `danger-deep`）+ `pageHint` 12 `text-sub`；失败卡默认无动作（`card_helpers.dart:43–59`）。
- 动作区：**去掉 1dp 分隔线**；右对齐 `Wrap` 间距 12，文字钮 **13/600** `primary-deep`（危险 `danger-deep`）44 热区（口径钉死，`design-spec.md:108–119`）；禁用 = `surface-sunken` + `line-disabled` + `text-disabled`，提示行 13 `hint`。
- 简报卡：卡头主文字直接用摘要「今日简报 · 日期」（16/700，省去与摘要重复的模块名行）+「已汇总」ok 胶囊；2×2 井面小块 `surface-2` `r-sm` 12（标签 11/600 `text-sub`，值 11 `text-2`，<280dp 纵排）；卡底尾句 guidance 13 `text-sub`。
- 候选卡：可选行 min 44；选中 `tag-bg` 底 + 20dp `check_circle` `primary-deep`，未选 `radio_button_unchecked` `text-sub`（不变，`result_card.dart:383–469`）。
- 趋势折线卡：折线 `accent-4` 2dp、网格 `track-bg`、点标 `text-sub` tabular、120 高（`trend_line_chart.dart:74–178`）不变。

### 7.3 确认卡（结果卡的 `confirm` 分支）
- 问句 16/700 `text`；范围行 `bodySmall` `text-2`；「此操作不可撤销」`bodySmall` 600 `danger`；确认钮 **50 高 `r-pill` `danger` 字 + `line-danger` 描边**（现行口径不变，`result_card.dart:593–614`）；取消文字钮 `text-2` 44。

### 7.4 输入坞（`chat_composer.dart`）
- 结构不变：[输入框][语音 44][发送 44]；**改为浮岛**：页面底外边距 12 / 12 / 12 / 底部安全区，`surface` 实底、`r-xl` 22、`shadow-e1`（全页唯一的静态投影，呼应 M3E 聊天类应用的「输入坞」）；键盘弹出时底部外边距归 8、安全区归零（CHAT-AC-21 不遮挡）。
- 输入框：`surface-2` 井面、`r-md` 16、**无描边**（现行 `line-2` 描边），聚焦 2dp `primary-deep` 焦点环；高 44–120；hint「和 CC Helper 说点什么」`body` `text-sub`。
- 语音钮 44 圆：可用 `surface-2` 井面 + `primary-deep` 图标（去描边）；**置灰不可点** `surface-sunken` + 1dp `line-disabled` + `text-disabled` 图标（换色不透明，AD-012⑩）；录音中 `primary` + 白。
- 发送钮 44 圆：`primary` + 白箭头（可发送）；禁用 `surface-sunken` + `text-disabled` 箭头。
- 录音条：`warn-bg` 色调块 `r-md` 16 替代「`surface-note` + `line-mark-warn` 虚线描边」（`chat_composer.dart:481–530`），6 条静态波柱 `warn`，文字「松手结束 · 正在听…」`bodySmall` `warn`。
- 计数「超出上限，请精简」`micro` `danger`；语音提示行 `micro` `text-sub`（失败原因 `danger`）置于坞上方 4。

### 7.5 列表项与 chip（`data_center_widgets.dart:21–103, 363–421`）
- 行高 ≥56，左内边距 16；标题 `body` 500 `text`；分类标签 `label-bg` + `label-fg` `micro` 600 `r-xs`；副标 `bodySmall` `text-sub`；**右值改为状态胶囊**：已过期 `danger-bg` + `danger`、即将到期 `warn-bg` + `warn`、其余 `text-2` 纯文字；chevron 16 `text-sub`。
- 列表整体放进一张 `surface` 组卡（`r-xl` 22），行间 `line-2` 内缩 16 分隔；分组标签 `micro` 600 `text-sub`；空态 / 失败态 / 骨架三态分开表达不变（`data_center_widgets.dart:161,244,315`）。
- chip：热区 44dp、胶囊视觉面高 32 `r-pill`；**选中 `primary` 实底 + 白字 600 + 16dp check**（`design-spec.md:415` 钉死，不改）；未选 `surface` 实底无描边 + `text-2` 500；chip 行高 60 → 56，横向滚动不变（`module_list_page.dart:546–564`）。
  ⚠️ 未选态由现行「`surface-2` ＋ `line-2` 描边 ＋ 高 35 ＋ `r-sm`」（`data_center_widgets.dart:396–405`）改为「`surface` ＋ 无描边 + 32dp 视觉面 + `r-pill`」，与 `design-spec.md:415`「未选 = `--surface-2` ＋ `--line-2` ＋ `--text-2`」**相左，属需裁决的规格改动**，已登记在 §13。
- 搜索框 / 笔记查找框：`surface` 卡内井面 `r-md` 16 无描边，前置 `search` 16 `text-sub`。

### 7.6 详情（`module_detail_page.dart:478–692`）
- 页标题 `h2` 衬线；记录标题 **22/700 无衬线 `text`**（现行 h3 17）+ 状态胶囊（`_StatusPill`，`:1580–1607`）。
- 字段卡：`surface` `r-xl` 22；**字段行改「标签上 / 值下」**（标签 12 `text-sub`，值 15 `text` tabular；现行左标签 96dp + 右值，`data_center_widgets.dart:424–467`），长值完整换行；行间 `line-2` 内缩 16。
- 「正文」块 / 待办提醒预览块：`surface-2` 井面 `r-md` 16（需确认时刻时 `warn-bg`，`module_form_page.dart:207–284` 同形）；待办「通知完成未确认」行：`tag-bg` 底 `r-md` 整行可点（不变，`:550–598`）。
- 动作坞：底部浮岛 `surface` `r-xl` + `shadow-e1`，`Wrap` 间距 12 / 行距 8；「完成」= 色调 `tag-bg` + `primary-deep`，「编辑」= 描边钮 `primary-deep` + `line-btn`，「删除」= 描边钮 `danger` + `line-danger`；全部 `r-pill`、高 44、14/600（现行全是描边钮，`:616–661`）。
- 反馈条：`ok-bg` + `ok`（成功）/ `danger-bg` + `danger-deep`（失败），`r-lg` 20，前置 16dp 图标（现行 `tag-bg` / `danger-bg` 裸色块，`:664–689`）；页脚「到对话中修改这条」`bodySmall` `text-sub`。

### 7.7 表单（`module_form_page.dart`）
- 页标题 `h2`；字段卡 `surface` `r-xl` 22，字段间距 20。
- 标签 13/600 `text-2`（现行 13 `text-sub`，`:1215–1290`）；输入框 `surface-2` 井面 `r-md` 16 **无描边**（现行 `surface` + `line-2` 描边）+ 聚焦 2dp `primary-deep`；hint `text-disabled`；helper `micro` `text-sub`；高 ≥44。
- 选项字段 `_choiceField`（`:1293–1372`）：井面选择行 44 高 + 右侧 `expand_more` `text-sub`，仍打开 `showSettingsChoice`；日期 / 时刻行同形。
- **错误态三重表达**：出错字段的井面换 `danger-bg` 底 + 1dp `line-danger` 边 + 下方 `bodySmall` `danger-deep` 文字前置 14dp `error_outline`；表单底部的汇总错误块保留（`danger-bg` `r-sm`，`:1129–1147`）；预校验文案（`_prevalidate`，`:643–720`）逐字不变。
- 保存栏：底部浮岛 + `FilledButton` `primary` / 白 14/600，**高 56** `r-pill`（口径不变，`:1160–1193`）；「正在保存…」= 禁用态换色 + 文案变化。

### 7.8 按钮
| 类型 | 底 / 字 | 描边 | 高度 | 圆角 | 用途 |
|---|---|---|---|---|---|
| 实色 | `primary` / `chart-text` 白 | 无 | 56（受管主按钮）/ 44（对话框内） | `r-pill` | 一屏一处：保存 / 发送 |
| 色调 | `tag-bg` / `primary-deep` | 无 | 44 | `r-pill` | 次级主动作：完成 / 「去设置」/ 选中行 |
| 描边 | 透明 / `primary-deep` | 1dp `line-btn` | 44 | `r-pill` | 编辑 / 次级动作 |
| 危险描边 | `surface` / `danger` | 1dp `line-danger` | 50（强确认最小 120×50） | `r-pill` | 删除 / 清空 / 确认执行（`design-spec.md:414`「保持 `--surface` 底 ＋ `--danger` 字 ＋ 描边，不变红底白字」——本方向沿用，不改红底白字） |
| 文字 | 透明 / `primary-deep` 或 `danger-deep` 或 `text-2` | 无 | 44 热区 | `r-xs` 涟漪 | 结果卡动作行（13/600）、取消、重试 |
| 禁用（任何类型） | `surface-sunken` / `text-disabled` | 1dp `line-disabled` | 同原类型 | 同原类型 | 换色不透明 |

### 7.9 胶囊（状态 / 标签 / chip）
- 高 22–24，内边距 8×4，`r-pill`，`micro` 11/600；颜色按语义：成功 `ok-bg` + `ok`、待确认 / 即将到期 `warn-bg` + `warn`、失败 / 已过期 `danger-bg` + `danger`、中性 `label-bg` + `label-fg`、品牌 `tag-bg` + `primary-deep`、「已修改」`surface-note` + `hint`。
- 状态胶囊前置 6dp 圆点或 12dp 图标（色 + 形双表达，V9）；计数类胶囊不加图标。

### 7.10 开关（`settings_page.dart:1461–1477`）
- 开：轨 `primary`、坨 `chart-text` 白；关：轨 `surface-sunken` + 1dp `line` 描边、坨 `text-2`（配色不变）；热区 48×44；切换 200ms ease-out。

### 7.11 分组卡（`SettingsGroup`，`settings_widgets.dart:26–122`）
- **组标题移到卡外上方**：`bodySmall` 600 `text-sub`，左内边距 16，上 20 下 8（现行卡内 16/600 `text`）。
- 卡：`surface`、`r-xl` 22、**去 1dp `line` 描边**、无投影；行 ≥52（有描述 ≥60，满足「≥48 / 触达 ≥44」）；行标题 `body` 500 `text`、描述 `bodySmall` `text-sub`、右值 14 `text-2`、chevron 16 `text-sub`；行间 `line-2` 内缩 16；组注 `bodySmall` `text-sub` 置卡下 8；就地反馈行（`settings_page.dart:475–514`）成功 `text-sub` / 失败 `danger-deep` 不变。

### 7.12 对话框、日期与时间选择器（`showStrongConfirm` / `showSettingsChoice` / material_ui）
- 基座 `surface`、`r-md` 16、`shadow-e3`、内边距 24、宽 `min(360dp, 屏宽 − 32dp)`。对话框是否去 1dp `line` 描边仍是与 `design-spec.md:414` 相左的提案变更；未裁决前不可按方向 A 落码，用户若不接受该偏离则保留描边。
- 强确认：顶部 40dp `danger-bg` 图标位（`error_outline` `danger`）→ 标题 17/700 → 范围行 13 `text-sub` → 「此操作不可撤销。」13/600 `danger` → 取消文字钮 `text-sub` 44 + 危险描边钮 `danger` / `line-danger` ≥120×50；保留 `design-spec.md:414` 指定的 surface 底 + danger 字 + 描边；`destructive=false` 时执行钮仍为 `primary-deep` 文字钮。
- 输入类弹窗（密钥 / 分类名）：标题 17/700，说明 `bodySmall` `text-2`，输入框井面 + 焦点环，错误行 `danger-deep` 前置图标；「取消」/「保存」44 高同排，「保存」primary 实色，高 44；长内容可滚动，2× 不缩字。
- 单选弹窗：选项行 48 高，选中 `tag-bg` 底 + check `primary-deep`；选中即生效，不新增保存门。

**选择器专用覆盖：不能只设置 ColorScheme**。锁定源 `material_ui-1.11.1/lib/src/generated/date_picker_defaults_m3.g.dart:73–80,119–146` 中 disabled 日 / 年分别使用 `onSurface`、`onSurfaceVariant` 的 `.38` opacity；时间 `time_picker_defaults_m3.g.dart:299–315` 的输入 hint 为 `.36` opacity。针对本方向建议值与对应承字表面逐像素 alpha 合成后实算：disabled date 浅 `#ADAAA5` / `#FFFCF7` = **2.26:1**、深 `#716C67` / `#221E1B` = **3.18:1**；time hint 浅 `#ACA7A0` / `#F7F1E9` = **2.13:1**、深 `#736D69` / `#2B2624` = **2.93:1**，均低于 4.5 且违反禁用态不用透明度的项目口径。方向 A 必须在 `ThemeData.datePickerTheme` / `timePickerTheme` 明确覆盖下列状态。以下是目标色映射；实际可用属性、state resolver 优先级及合成结果仍须按锁定组件 API 核验，不能把名称视为未经确认的可直接编译属性：

| 控件状态 | 方向 A 显式映射（浅 / 深） | 文字或图形底 | 说明 |
|---|---|---|---|
| 日期普通 / 周标题 | `text` | `surface` | 正常日期与星期；自然值按 `body` |
| 日期 disabled（过期界外日期 / 年） | `text-disabled` | `surface` | 不透明禁用字；禁用只通过字色 + 选择形状区分，绝不 opacity |
| 日期 selected | 深色 `chart-text` / 纯白；底 `primary` | `primary` | 选中态纯白字，深色 5.04:1、浅色 10.36:1 |
| 日期 today（未选中） | `text` + `line-btn` 轮廓 | `surface` | 文字不借低对比主色；今天靠 ≥3:1 的轮廓 + 日期位置同时表达 |
| 日期 focus / press | `text`；焦点用 `line-input` 2dp 内外轮廓 | `surface` | 聚焦轮廓按 3:1；不以半透明 overlay 改底色 |
| 年份 selected / disabled | selected 白字于 `primary`；disabled `text-disabled` 于 `surface` | `primary` / `surface` | `yearForegroundColor` 覆盖默认 .38 |
| 时间 dial 普通 / selected | 普通 `text` 于 `surface-2`；selected 白字于 `primary` | `surface-2` / `primary` | dial 数字按钮要同时覆盖前景、背景色，不继承默认 opacity overlay |
| 时间 hour/minute selected / idle | selected 白字 + `primary`；idle `text` + `surface-2` | 各自明确面色 | hour/minute header 不使用低对比的隐式容器组合 |
| 时间 AM/PM selected / idle | selected 白字 + `primary`；idle `text` + `surface-2` | 各自明确面色 | `dayPeriodTextColor` / `dayPeriodColor` 显式映射 |
| 时间输入 hint / focus / error | hint `text-disabled` 于 `surface-2`；focus `line-btn`；error `danger` + `line-danger` | `surface-2` | 输入 hint 不透明；错误仍有文字 + error 状态 |
| header/help / cancel / confirm / entry icon | 分别 `text-2` / `text` / `primary-deep` / primary | `surface` | 所有可读文字 ≥4.5，IconButton 热区 ≥44 |

实现建议仅限主题 API：显式设置 `dayForegroundColor/dayBackgroundColor/dayOverlayColor/todayForegroundColor/todayBackgroundColor/todayBorder/yearForegroundColor/yearBackgroundColor/yearOverlayColor`；时间显式设置 `dialTextColor/dialBackgroundColor/hourMinuteColor/hourMinuteTextColor/dayPeriodTextColor/dayPeriodColor/helpTextStyle/inputDecorationTheme` 等可公开状态项。若公开 API 无法移除某条默认 opacity 状态，不能声称合规；需由主控评估自绘选择器状态层（不能新增依赖）或复审该 API 覆盖路径。本文配色矩阵脚本针对令牌建议组合已实跑，完整组件层 UI 合成 / 焦点读屏尚未跑，落地时必须以目标版本补实测。

### 7.13 底部面板与 SnackBar
- 顶部 `r-lg` 20 + `shadow-e3`，拖杆 32×4 `line`；标题 `h3` 17/700；选项行 ≥52，前置 24dp 图标 `primary-deep`，标题 `body` `text`（导出面板「备份要放到哪儿？」三个选项，`settings_page.dart:1054–1112`）。
- SnackBar：`surface`（深色 `surface-2`）+ `shadow-float`、`r-lg` 20、`body` `text`，动作 `primary-deep` 14/600；清空失败「对话历史没清掉（保存失败）；历史原样保留。」改为 `danger-bg` 底 `danger-deep` 字的同一形态。

### 7.14 回到最新浮钮与未读角标（`scroll_to_latest_fab.dart:41–118`）
- 浮钮视觉 40 / 热区 ≥44（AD-028，钉死），`primary` + 白箭头 + `shadow-float`；停靠位不变（`chat_page.dart:656–675`）。
- 未读角标：**两套统一** `danger-bg` + `danger` + 1dp `line-danger`（现行浅色为 `danger` 实底 + 白字；统一后少一种形态；若希望浅色保留实底角标，`danger` 于白字 6.37 也过线）。

### 7.15 降级横幅（`degradation_banner.dart:46–112`）
- **颜色与语义不改**：沿用现行中性面——`surface-note` 底 + `hint` 字 + 1dp 虚线 `line-mark-warn` + 前置 16dp `info_outline`，与 `design-spec.md:415`「降级横幅继续 `--surface-note`/`--hint`/虚线语义」一致。
- **只改形状**：现行该横幅是**无圆角的直角块**（`degradation_banner.dart:52–57` 的 `BoxDecoration` 只有 color 与 border），方向 A 按 §3.7 的统一体系给它 `r-lg` 20，不动颜色与语义。
- **不改的理由**：三种可用性里 `noKey`（未配密钥）是**用户自己选择的正常预期态**，不是故障；升格成 `warn-bg` ＋ `warn` 会让每个未配密钥的用户一进对话页就顶着一块黄色警告条，与 `overview.md:120` OV-4「中性呈现 / 不催办」相悖。三态仍靠**文案 + 动作钮**区分（「去设置」/「重试」），与现行一致。
- 动作「去设置 / 重试」13/600 `primary-deep` 44 高；`retryAvailable=false` 不出按钮、`normal` 不占位不变。

### 7.16 通知落点高亮（`chat_page.dart:540–553, 558–603`）
- 保持 `primary-deep` 1.5 描边 + `surface-note` 底、2 秒后撤（`test/chat/notify_cold_start_test.dart:170–181` 钉死）；卡片本身去描边后，高亮描边成为唯一可见的描边，反而更醒目。

---

## 8. 动效原则（沿用现行口径：200–240ms ease-out，沿原有阴影层级）

| 场景 | 时长 | 曲线 | 说明 |
|---|---|---|---|
| chip 选中、开关、发送钮可用态、按钮状态 | 200ms（`Durations.short4`） | `Easing.standardDecelerate`（ease-out） | 控件状态 |
| 结果卡展开 / 收起、横幅进出、SnackBar | 200ms | ease-out | 容器 |
| 对话框、底部面板、页面转场、输入坞浮起 | 240ms | ease-out（进）/ ease-in（退） | 浮层与页面 |
| 按压水波 | 平台默认 | —— | 不改 |

原则：动效只表达「状态变了」，不做装饰；不引入 `Springs` 与 `MaterialShapes` 形变（弹簧过冲与异形属于方向 B）；系统「移除动画」开启时全部退化为 0ms + 文字（语音波形本就是静态波柱）。

---

## 9. 逐页改版说明（现状问题 → 改成什么样）

### 9.1 chat-home（对话页主流程）
- **现状问题**：顶栏底 1dp `line`（`chat_page.dart:353–405`）；空态头像 28 圆 `tag-bg` + 通知图标（`:754–813`），「去设置」是裸文字钮；历史头「没有更早的消息了」是裸文字（`:709–749`）；agent 气泡带 `line` 描边（`message_bubble.dart:46–80`）。**降级横幅的虚线框不是问题**——`design-spec.md:415` 钉死其语义，本方向只把它的直角块圆角化为 `r-lg`（§7.15）。
- **改成什么样**：顶栏去底线，品牌字衬线 20/700 不变，动作图标 44 热区 `primary-deep`；溢出菜单（仅「清空对话历史」，`:391–405`）改 `surface` + `shadow-e3` `r-md` 菜单、行高 48；空态头像 **56 圆 `tag-bg` + 24dp 图标**，标题 `h3` 17 无衬线，引导 `body` `text-2`，隐私句 `bodySmall` `text-sub`；「去设置」→ 色调按钮（`tag-bg` + `primary-deep`，`r-pill`，高 44）；历史头三态改居中 `micro` 胶囊（加载中 / 没有更早：`label-bg` + `label-fg`；失败：`danger-bg` + `danger`）；气泡与横幅见 §7.1、§7.15；落点高亮、处理中指示、浮钮不变（§7.16、§7.1、§7.14）。

### 9.2 chat-cards（流内卡族）
- **现状问题**：每张卡都带 1dp 描边（失败换 `line-danger`，`result_card.dart:69–134`），模块徽标 20dp 带描边（`:137–209`），动作区有分隔线（`:521–629`），字段「左标签右值」在 320dp 下挤压（`:297–326`），摘要 15/700 与正文 15/400 区分弱。
- **改成什么样**：见 §7.2–7.3、7.9；简报卡 2×2 小块改井面 `surface-2` `r-sm`（去描边后靠井面分层）；预览镜头 `chat`：简报卡（卡头主文字「今日简报 · 2026-11-28」+「已汇总」胶囊 + 2×2 井面小块；卡底尾句「今天的情况我整理在这儿了，想看哪一块直接说。」在样稿里为迁就 812 高度省略）、两张成功卡（记账「已记一笔支出 · ¥28.00」、待办「已加一条待办 · 买盐」）、一张失败卡（「这件没加上」+「保质期要是 1 到 9999 之间的整数。」）。

### 9.3 chat-composer（输入区与语音）
- **现状问题**：底栏 + 顶 1dp `line`，输入框带 `line-2` 描边，语音钮带描边，录音条虚线描边（`chat_composer.dart:302–530`）——四种线叠在一起。
- **改成什么样**：§7.4 浮岛；预览镜头 `chat` / `chat-home` 的底部（后者带语音置灰钮与提示「未配置密钥，语音不可用；可以先用文字输入。」）。

### 9.4 dc-home（数据中心入口）
- **现状问题**：六行裸列表 + 1dp `line-2` 分隔（`data_center_page.dart:64–170`），图标位 40 带描边，计数 15 `text-2` 与说明同级，整页像设置页的分节，缺少「入口」的分量。
- **改成什么样**：六入口收进**一张 `surface` 组卡**（`r-xl` 22，页边距 16），行 ≥72，图标位 40 `r-sm` 12 `accent-bg-N` **无描边** + 22dp 图标，名 16/700，说明 12 `text-sub`，计数改**色调胶囊**（`label-bg` + `label-fg`，13/600，内容仍是**裸数字**如「26」——不擅自加「件 / 笔」等单位，`data_center_page.dart:152–159` 现文案就是 `'${count.count}'`），单域「读取失败」改 `danger-bg` + `danger` 胶囊，计数 0 仍显「0」，chevron 16 `text-sub`；骨架 / 整体失败卡（`data_center_widgets.dart:244–360`）不变。预览镜头 `data-center`。

### 9.5 dc-list（六模块列表页）
- **现状问题**：chip 视觉 35、`r-sm` 12、未选带 `line-2` 描边（`data_center_widgets.dart:363–421`）；行右值「已过期」只靠 `danger` 色 + 文字；分类标签 `r-xs` 8 与胶囊混用；行与行裸排在页面底上。
- **改成什么样**：§7.5；记账的月份 ◀ ▶ 切换与「全部月份 / 全部 / 支出 / 收入」chips、待办「今天 / 以后 / 已完成」chips、笔记查找框同一套 chip / 井面（`module_list_page.dart:160–564`）；chip 行可横向滚动，chip 视觉高 32dp、命中区 ≥44dp，并用明确尾缘提示显示还有内容，禁止裁掉筛选项或缩小命中区；页脚「上拉加载更多 / 已经到底」`micro` `text-sub`；筛选空态「这个条件下没有记录」+「清除筛选」走 `surface` 卡内 `label-bg` 块。预览镜头 `items`。

### 9.6 dc-category-manager（分类管理对话框）
- **现状问题**：`AlertDialog`「管理分类」宽 320 裸列表（`module_list_page.dart:986–1099`），行内「改名 / 删除」是裸文字，就地错误块 `danger-bg` 无图标；删除确认是另一个裸 `AlertDialog`（`:1160–1201`），与跨页强确认不是同一形态。
- **改成什么样**：对话框改底部面板（§7.13，标题「管理分类」+ 关闭钮）；分类行 ≥52：名 15 `text`，右侧「改名」文字钮 `primary-deep` 13/600、「删除」`danger-deep`，热区 44；「分类读取中…」用骨架条；错误「默认分类不可删除」走 `danger-bg` `r-sm` 块 + `error_outline`；「新增分类」色调按钮、「完成」文字钮；新增 / 改名弹窗 §7.12 输入类（占位「分类名」、「取消」/「保存」、「正在保存…」）；**删除确认并入跨页强确认形态**（§7.12，标题「删除「X」？」与范围行逐字不变，确认钮改危险描边钮 ≥120×50）。

### 9.7 dc-detail（六模块详情页）
- **现状问题**：标题 17 + 胶囊 + 1dp `line-2`，字段「左标签 96dp / 右值」（`data_center_widgets.dart:424–467`）在长值（如待办「没有可用的截止日期，不排提醒……」）下右值列过窄；动作栏贴底带顶线、全是描边钮（`module_detail_page.dart:616–661`）；反馈条是裸色块。
- **改成什么样**：§7.6。**先说清性质**：详情字段由「左标签 96dp / 右值」改成「标签上 / 值下」，这不是风格偏好，而是**补上 `design-spec.md:403` 早已要求、而现行 `data_center_widgets.dart:424–467` 没做的规范缺口**（该文原话：「长内容先换行、详情键值上下排，关键数字日期不截断」）——按现行实现，待办那条长说明会被挤成右值列里的一行小字。这条改动与「更现代」无关，是**修规范欠账**，用户可以单独接受或否决。预览镜头 `todo-detail`（「买盐」全部字段、井面正文块、底部动作坞「完成 / 编辑 / 删除」、页脚「到对话中修改这条」）；「设为系统闹钟」追加项与反馈不变（`:1408–1494`）。

### 9.8 habit-calendar（习惯历史日历）
- **现状问题**：容器 `surface` + 1dp `line-2` 描边 + `r-md`（`habit_calendar.dart:99–130`），打卡格 `ok-bg` + `ok` 对勾、今天 `primary-deep` 描边（`:229–297`）；「历史日历 · 只读」13/600 `text-2` 与说明同级。
- **改成什么样**：日历容器并入字段卡（去描边，`surface` `r-xl`），周标题 `micro` 600 `text-sub`，格 `r-sm` 12 高 40（现行 `habit_calendar.dart:256–262` 是高 40 + `r-xs` 8，方向 A 只把圆角统一到 `r-sm` 12）、**未打卡格底色 = `bg` 令牌**（沿用现行 `habit_calendar.dart:260` 的 `checked ? ok-bg : bg`，不另发明），打卡格 `ok-bg` + 16dp check `ok`（色 + 形），今天 2dp `primary-deep` 描边，创建前「·」/ 未来 `text-disabled`；月份导航「YYYY 年 M 月」tabular `body` 600 `text`，边界禁用图标 `text-disabled`；说明「日历格没有点击动作，不能补记或修改过去 / 未来日期。」`bodySmall` `text-sub`；「查看按日文本」展开行 44 高 `primary-deep` 13/600，逐日文本不变（`:300–360`）。预览镜头 `habit-detail`。

### 9.9 dc-form（六域表单）
- **现状问题**：字段裸排在页面底上，输入框 `surface` + `line-2` 描边（`module_form_page.dart:1215–1290`），错误只在保存条上方放一个 `danger-bg` 块（`:1129–1147`），出错字段本身没有标记；保存条贴底带顶线（`:1160–1193`）。
- **改成什么样**：§7.7；提醒预览块 `_reminderPreview` 改井面 / `warn-bg` `r-sm`；日期 / 时刻选择器标题「目标日期」是写死的（`settings_widgets.dart:533`）——建议随改版改为字段名，属文案修正，需单独确认；预览镜头 `item-form`（物品名留空 → 「物品名不能是空的。」，字段井面变 `danger-bg` + `line-danger` 边 + 图标 + 文字；其余字段正常；底部浮岛「保存」）。

### 9.10 settings（设置页）
- **现状问题**：8 张分组卡全部带 1dp `line` 描边 + 组标题 16/600 在卡内（`settings_widgets.dart:26–122`），卡与卡之间只靠 16 间距；行 48 高在 2.0× 字号下描述被挤；加载态是一行文字「正在读取设置…」（`settings_page.dart:180–193`）。
- **改成什么样**：§7.11；页标题衬线「设置」；加载态改骨架条（`track-bg`，`DataCenterSkeleton` 同形）；八分组顺序与落位不变（AI 能力 / 通知 / 瘦了么 / 保质期 / 显示 / 语言 / 数据 / 隐私与关于，`settings_page.dart:158–177`）；危险行标题 `danger` 不变；预览镜头 `settings`（首屏：AI 能力 + 通知两组）。

### 9.11 settings-dialogs（设置页对话框与底部面板）
- **现状问题**：对话框带 `line` 描边 + `r-md`（`app_theme.dart:168–176`），单选弹窗选项行裸排，导出面板是裸 `ListTile`，反馈就地贴在行下。
- **改成什么样**：§7.12–7.13；导出面板「备份要放到哪儿？」三个选项前置图标（`content_copy` / `share` / `save_alt`），选中即生效的单选弹窗选项行 48 高 + `tag-bg` 选中底；时间 / 日期选择器保留 Material 3 的日历 / 表盘结构，但**覆盖默认状态配色**：明确映射普通、选中、今天、禁用、键盘焦点、输入 hint、错误 / 校验、AM/PM 等状态，浅深各按 §7.12 的专用矩阵复算；不得只套 `ColorScheme` 而继承 `onSurface.withOpacity(0.38/0.36)` 的默认禁用 / hint 字色。

### 9.12 strong-confirm-dialog（跨页强确认）
- **现状问题**：`r-lg` 20 + `line` 描边（`settings_widgets.dart:572–614`），三段纯文字只靠颜色区分不可逆行。
- **改成什么样**：§7.12；预览镜头 `confirm`（物品列表 → 管理分类 → 删除「TestCat」：「删除「TestCat」？」/「将删除分类「TestCat」。」/「分类下的 1 件物品会保留，归类改为「未分类」。」/「此操作不可撤销。」/ 取消 / 删除这个分类）；「要清空对话历史吗？」「要清空全部数据吗？」「要清除模型密钥吗？」同形（文案逐字不变）。

### 9.13 home-widgets（桌面小组件面）
- **现状问题**：小组件是 RemoteViews：底 `surface` 平铺（`CcWidgetProvider.kt:157` `setBackgroundColor`，无圆角 / 描边 / 阴影），标题 15/600、正文 12–14、关键值 24/700、页脚 11（`res/layout/widget_*.xml`，`design-spec.md:374–384`）；色值只有 6 个键（`surface` / `text` / `textSub` / `line` / `danger` / `ok`）随投影下发（`lib/widgets/widget_projection.dart:91–114`、`widget_projection_reader.dart:56–73`）；Kotlin 兜底 6 个浅色值写死在 `CcWidgetProvider.kt:150–155`，不受 `check_tokens` 与裸色守卫约束。
- **改成什么样**：将六个 widget 都作为本方向的待裁决面：保留 RemoteViews 矩形纯色背景，统一内容间距，不提议平台不支持的圆角 / 渐变 / 阴影 / 自定义字体；4×4 待办代表展示 3 条完整事项、日期和剩余条数，4×2 记账与体重代表保留关键值、日期与单位。其余四个 widget（物品 / 笔记 / 习惯及对应数据状态）保留现有业务语义，细节按真实尺寸复核，不因样稿而删减。六键 `surface / text / textSub / line / danger / ok` 与 Android 令牌的映射、Kotlin fallback 均须用户裁决后同步并纳入 native-token 守卫。预览是面积与层级示意，不是已验证 RemoteViews 的真实 4×4 / 4×2 Launcher 快照。

### 9.14 launch-splash（启动页）
- **现状问题**：Flutter 模板默认：`@android:color/white` / `?android:colorBackground`（`res/drawable/launch_background.xml:4`、`drawable-v21/launch_background.xml:4`），`LaunchTheme` 父主题 `Theme.Light.NoTitleBar` / 夜间 `Theme.Black.NoTitleBar`（`values/styles.xml:4–8`、`values-night/styles.xml:4–8`）——启动窗口底色只跟系统深浅、不跟应用内档位；应用内选「深色」而系统为浅色时首帧前窗口仍为白（闪白程度未实机验证）。
- **改成什么样（系统启动面设计纳入方向，实施待裁决）**：不堆插画 / 动画，保留 Android splash 极简窗口表面，提案为 light 使用方向 A `bg`（暖纸）、dark 使用方向 A `bg`（墨暖黑）；应用内显式档位与系统亮度不一致时如何避免首帧色跳，需经原生实现评审验证。首帧仍是唯一首页 ChatPage；启动期间不加「总览」或新入口。
- **同步路径提案，不代表可落码**：已核对 `shared_preferences-2.5.6` 使用键 `cc_helper.theme_mode`、值 `system/light/dark`（`theme_preferences.dart:30–36,71–85` 与 `SettingsPrefKeys`）。如主理人批准原生改动，可评估首帧前读取该键，并以令牌生成 / native-token 守卫核对 Android 浅深背景值；当前 `values/styles.xml` / `values-night/styles.xml` 等为冻结面，必须先完成授权。Flutter 首帧继续由 `bootstrapTheme()` 使用同键；失败 / 缺失时 fallback 策略需在设计 / 客户端评审中确认，不预设所谓“唯一干净解法”或保证 native 首帧一定及时完成。
- **版本门槛与待审风险**：当前 `design-spec.md:412` 禁止随意强写原生 values 目录，启动窗口资源属 `frozenSharedFiles`，因此要先取得对该条的明确裁决并解冻；必须覆盖 Android 冷启动读偏好是否在 window theme 选择前完成、`system/light/dark` 三档与应用主题一致、异常 / 首装 fallback、Android 12+ system splash behavior，并实际确认 320? app only portrait 未测启动切换。若 Android 启动时机无法保证稳定读到档位，则显示系统主题色，不假称消除色跳；不要加一张中性色资源来声称已统一。

---

## 10. 启动页与桌面小组件的对齐方式

| 触点 | 浅色 | 深色 | 同步方式 |
|---|---|---|---|
| Android 启动窗口 | `bg` 暖纸 | `bg` 墨暖黑 | 原生首帧按同一个 `cc_helper.theme_mode` 读 `system/light/dark`；颜色只从生成资源 / native-token 守卫取；读失败回 system |
| 六类小组件投影色 | `surface / text / textSub / line / danger / ok` 浅值 | 同六键深值 | Dart reader 自动投影；Kotlin fallback 与 native-token 守卫逐值同步 |
| 小组件形态 | 4×4：待办 / 物品 / 笔记 / 习惯；4×2：记账 / 体重 | 同布局，各自切换六键 | RemoteViews 保留矩形纯色、不能渐变 / 投影 / 自定义字体；加 8dp 段落留白，标题下分割线改间距，真实 Launcher 上验收 |
| Android 12+ 系统 splash icon | 新方向 mark，单帧静态 | 同 mark + 深色窗口底 | 复用已有 launcher 品牌资产前须用户确认；不放大写 logo 取代对话首页 |
| 通知小图标 | `#FFFFFFFF`（系统单色化） | 同 | 系统单色图标语义不变 |

---

## 11. 落地迁移说明

### 11.1 令牌层（当前仓库消费者核对；裁决前不进入落码）
- **不改名、不新增、不删除**；方向 A 仅提议 33 个既有色值替换，新增选择器状态映射复用现有令牌，不加 alias；`tool/check_tokens.dart` 的 71-token 基线守卫必须保留。
- **当前 HEAD 的实际消费者**（2026-12-01，已执行检查）：`git ls-files 'miniprogram/*' 'prototype/*' | wc -l` 输出 `0`；根级 `prototype/` 与 `miniprogram/` 已不在当前 Git 索引（HEAD `2ece6f63`）。但 Git 仍跟踪 `docs/design/prototypes/` 下 **89 个文件**，其中 `styles.css` 明确引用 `design-tokens.md` §2 变量；另有 Android `app_tokens.dart` 与 `check_tokens.dart`。这些 tracked 原型不是可证明的生产构建消费者，但属于当前受维护文档消费者，是否继续同步应由主理人裁定。
- **权威仍是 `docs/requirements/project/prototypes/design-tokens.md`**；`check_tokens.dart:29–35,79–127,210–242` 当前解析 §2.1 浅色与 B.2 深色，逐名逐值比对 Flutter 71 个基础令牌。不得为了让方向 A 绿灯而删掉或缩小这个基础校验。
- **实施前必须由主理人确定消费者与版本策略并落 AD-xxx**：是否将 `docs/design/prototypes/` 的 89 个文件按现役原型同步、标记历史或另行维护；方向 A 的颜色仅可在被批准的真源策略下进入 Android。若采 Android 专用 override，按下条保留基础守卫并校验 override；若拒绝 override，则不得静默改变 token 真源或现有值。所有与 `design-spec.md:414–415` 不同的形态另需逐项裁决。当前无此授权。
- 若选择 **Android 专用覆盖（本提案建议的技术路径，尚未批准）**：保留 design-tokens 的现行 71 值为基线，再新增有清晰 Android 版本标识的浅 / 深 override 表；把 `check_tokens.dart` 扩为两层检查：先照旧校验源文档基线 71 个浅 / 深值，再从“基线 + override”计算 Android 预期表并与 app_tokens.dart 逐名逐值比较。不能把源锚点直接改成 override 表，否则会丢失基线守卫。对 `docs/design/prototypes/styles.css` 要么同步更新并登记为新方向消费者，要么明确冻结为历史稿；**不能仅凭根级 `prototype/` 已删除就宣称没有另一个 consumer**。执行时由主理人确定是否修改既有规范 / 原型；本轮不改它们。
- 若选择全项目同步，当前 HEAD 下至少包括设计 token 真源、Android token 表、守卫与 `docs/design/prototypes/styles.css`；**不要再计划更新已从 Git 删除的根 `prototype/` 或 `miniprogram/`**，除非另有重新引入决定。若选择维持基线，守卫保持原样，改版不能暗中写入新色值。
- UI 停用但保留名字的令牌（替代写明）：`line-mark-warn` 保留给降级横幅虚线和录音提示状态描边（横幅按 `design-spec.md:415` 不改语义）；`line-mark` 不作常规标记描边；其余 `bg-grad`、`primary-grad`、`bg2`、`shadow-e4`、`shadow-seg`、`shadow-card-legacy`、`line-warn`、`line-check`、`band-1..5` 只有经当前 tracked 页面与原型依赖核查后才可停用其 UI 使用，不删定义。
- 字阶常量不新增（`AppFontScale` 名字不变，只改 §4 列出的字号 / 行高 / 字重）；主题偏好键 `cc_helper.theme_mode` 不改。

### 11.2 主题层（`lib/theme/app_theme.dart`，该文件在冻结清单内，需主控解冻）
| 位置 | 现行 | 方向 A（均待裁决） |
|---|---|---|
| `cardShape` | `r-xl` + 1dp `line` 边 | `r-xl`，无边；容器去描边与现行规范相左，不批准则保留线 |
| `dialogTheme`（`:168–176`） | `surface` `r-md` + `line` 边 | `surface` `r-md` + 投影；拟去边，须批准 AD，不批准则留边 |
| `bottomSheetTheme`（`:283–293`） | 上圆 `r-xl` | 上圆 `r-lg`，去边与形状值需核对冻结规则 |
| `inputBorder` / `inputDecoration.fillColor` | `r-md` + `line-input` 边，填充 `surface-2` | 表单输入改井面无边、焦点环；theme 输入仍保留受管描边，具体分流待实现评审 |
| `buttonStyle` | 13/600，min 44，`primary-deep` | 14/600，min 44，`primary-deep`（结果卡动作行保持 13/600） |
| `chipTheme` | 选中 / 未选状态由现行主题与 `DataCenterChip` 分别定义 | App 筛选 chip 拟选中 `primary` + 白（自绘），未选态差异须 AD；日期 / 时间 picker 的 chip 维持组件语义并独立覆盖，不默认复用数据筛选 chip 映射 |
| `snackBarTheme` | 贴底 | `r-lg` + `shadow-float`，深色底 `surface-2`，需核对宿主安全区 |
| `switchTheme` | 开 `primary` / 白坨 | 不变；关轨 1dp `line` 描边已是现行 |
| `_buildTextTheme` / `_textStyle` | `titleLarge` = h2 衬线，`labelSmall` = micro，不设 `fontFamily` | 同名，字重 / 行高按 §4，仍不设 `fontFamily` |
| `datePickerTheme` | `material_ui` 默认 disabled `onSurface.withOpacity(.38)` / year `.38` | 显式覆盖所有 day/year 状态：disabled `text-disabled`；selected 白字 / `primary`；today `text` + ≥3:1 轮廓；focus / press 不叠 opacity（详见 §7.12）。材料 API 的最终合成待目标版本验证 |
| `timePickerTheme` | 默认 time hint `onSurface.withOpacity(.36)`，其余跟随默认状态 | 显式覆盖 dial / hourMinute / dayPeriod / input hint：正常 `text`，选中白字 / `primary`，hint `text-disabled`，error `danger` + `line-danger`；不得留隐式透明度状态（详见 §7.12），最终 API 合成待验证 |

### 11.3 受影响的测试（只读盘点，未运行）
- `test/chat/chat_deeplink_s01_s05_test.dart:204–211`：钉死 `AppBar.bottom` 非空且 `preferredSize.height == 1`——顶栏去底线后**必须改**；`:176–200` 钉死品牌字 `fontFamily == 'serif'`（仍成立）。
- `test/theme_mode_test.dart:99–100`：钉死卡片 shape 的 `side == line`——去描边后**必须改**；`:87–103,144–207` 其余 ColorScheme 角色映射角色名不变，但 `surfaceContainerLow/Highest` 的值随 `surface-2` 变；`:239`（偏好键 `cc_helper.theme_mode`）与 `:447`（首帧）不受影响。
- `test/chat/chat_widget_test.dart:826–833`（深色角标：`danger-bg` 底 + `danger` 字 + `line-danger` 描边）、`:835` 起「未读角标浅色档：danger 底 + 纯白字保持（V22）」——§7.14 把浅色角标也统一成色调角标后，**这条浅色用例必然要改**（现值 `danger` 实底 + 纯白字），不是「补断言」而是**改断言**；`:862–913`（浮钮视觉 40 / 热区 44 与停靠位）不变。
- `test/chat/result_card_test.dart:362–368`（大字号下动作行按序换行）不受影响；`:444–454` 断言的是简报块**圆角 r-sm**（保留不变）——**该文件内没有任何 border / side 断言**（已逐行核对），因此「去描边」不会打断它。（上一稿误把它列为「钉失败卡描边」，此处订正。）
- `test/settings/settings_batch10_test.dart:360–435`（强确认：范围文案、取消零变更）——文案不变，按钮形态不变，预计不受影响；若给分类删除并入强确认形态，`module_list_page` 相关用例（`Key dc-category-delete-confirm`）需改按钮类型断言。
- `test/widgets/widget_projection_test.dart:1163–1171` 夹具若硬编码 6 个主题键的旧值，需随值更新；启动页偏好读取需补 `system/light/dark` 三档冷启动测试，widget 布局需在真实 Launcher / 4×4 与 4×2 尺寸截图核验。
- `test/` 下 159 个 Dart 文件（其中 141 个 `*_test.dart`）里只有 10 个直接引用 `AppTokens`；`scan_bare_colors.dart` 不受影响（方案不引入任何裸色值）。

### 11.4 原生文件（启动页与 RemoteViews 都是本方向设计面，均需主控解冻）
- **启动页**：提案为同一个 `cc_helper.theme_mode` 的 `system/light/dark` 三态呈现浅深 `bg`，与 Flutter `bootstrapTheme()` 对齐；是否能在窗口主题选择前可靠读取偏好尚未证明，Android 12+ splash icon 与背景适配也需验证。资源映射只能在明确批准后由 token 生成 / native-token 守卫对账；`design-spec.md:412` 与 `frozenSharedFiles` 限制未解除前不改资源。新 `CC` mark 仅为视觉提案，须品牌确认。
- **六类小组件**：保持 Dart→Kotlin 的 6 键投影协议；`CcWidgetProvider.kt:150–155` 六个 fallback（及二级 `Color.*` fallback）按裁决后的主题值核对；建议新增 `check_native_tokens.dart` 或扩展守卫，覆盖 widget fallback 与 splash 背景。守卫范围与资源路径需 owner 审查。
- `res/layout/widget_*.xml` 可提议调整留白、分割线和字号，但不宣称 RemoteViews 支持圆角、阴影、渐变或自定义字体；预览未在真实 Launcher 渲染。
- **本轮只更新方案与 HTML；本次未改任何 Dart / Kotlin / XML / 测试**。

### 11.5 实施顺序建议
0. **批 12 现状核验已做但实施门仍未过**：当前 HEAD `2ece6f63` 的 commit body 为 `e396c5b3`，已包含批 12 对话 / data center / settings / `app_theme.dart` 两片代码与 `WORKING-CONTEXT.md`；但已提交的 `WORKING-CONTEXT.md:63` 仍写「三审与最终裁决尚未完成、两片未提交」（记录与 HEAD 有时间 / 状态矛盾），故必须先由主理人校正工作台记录并完成批 12 最终裁决；本轮不擅自把它判成 PASS，不启动任何改版落码。→ 1. 主理人裁决本方向的令牌来源与 `design-spec` 偏离（§11.1 / §13 / §14）；未裁决则无实施档位 → 2. 获准后解冻 `app_theme.dart` / widgets / 原生文件与对应 owner → 3. 先实现 date/time PickerTheme state overrides 并跑令牌对比度 + picker 状态 / 读屏验收 → 4. tokens / theme → 5. 对话域 → 6. 数据中心域 → 7. 设置域 → 8. splash + widget native surfaces → 9. 320dp / 2.0× / 375×812 截图回归；每步按授权执行 `check_tokens` / native token guard / `scan_bare_colors` / 相关 widget tests。

---

## 12. 无障碍核验记录（全部为脚本实算，可复跑）

- **脚本与命令**（附录 A 全文；本会话实际执行）：
  - `python3 -I /tmp/redesign-a-audit/verify.py` —— 从本文 §3.2 表格解析 57 个色值，复算 10×12 文字矩阵、5×12 描边矩阵、状态配对、底面 L\*、身份色图形比、相邻面比值。
  - `python3 -I /tmp/redesign-a-audit/baseline.py` —— 从 `cc_helper_app/lib/tokens/app_tokens.dart` 解析现行 75 名实值，复算 §1 的「现行」列。
  - `python3 -I` 交叉核对脚本 —— 把本文 §3.2 的 hex 令牌 × 2 主题与 `preview-a/index.html` 的 `.phone.light` / `.phone.dark` 变量逐项比对（应在当前修订后重跑；本轮尚未重跑）。
  - `python3 -I /tmp/redesign-a-audit-picker.py` —— 实算选择器默认 opacity 合成与方向 A 显式状态的前景 / 底色；脚本在本轮根据 today 文字使用 `text` 修订后重跑。
- **实跑输出（原文摘录）**：
  - `浅色 文字×底面（10×12=120）：最低 4.64 @ text-disabled 于 tag-bg；<4.5 的 0 组`
  - `深色 文字×底面（10×12=120）：最低 4.67 @ text-disabled 于 warn-bg；<4.5 的 0 组`
  - `浅色 受管描边×底面（5×12=60）：最低 3.51 @ line-input 于 tag-bg；<3 的 0 组`
  - `深色 受管描边×底面（5×12=60）：最低 3.94 @ line-input 于 warn-bg；<3 的 0 组`
  - `浅色 白字于 primary: 10.36` / `深色 白字于 primary: 5.04`
  - 身份色图形：浅色最低 **3.90**（accent-2 于 accent-bg-2），深色最低 **3.44**（accent-3 于 accent-bg-3），均 ≥3。
  - 状态配对全部 ≥5.04（浅色最低 `ok` 于 `ok-bg` 5.04）。
  - 相邻面：`surface` 对 `bg` 1.15 / 1.14；`surface-2` 对 `surface` 1.10 / 1.11；`surface-sunken` 对 `surface` 1.22 / 1.14。
  - 现行基线复算：`4.53 / 4.62`（文字矩阵最低）、`3.01 / 3.67`（描边矩阵最低）、`11.51 / 6.25`（白字于 primary）、text-sub 与 text-disabled 的 L\* 差 `0.03 / 5.47` —— 与 §1 表逐项一致。
  - picker 单独复算：浅 / 深 date disabled 默认合成 `2.26 / 3.18`；time hint 默认合成 `2.13 / 2.93`（低于 4.5）；改用显式 disabled / hint `text-disabled`：date/surface `5.87 / 6.29`，time/well `5.35 / 5.68`；today / focus 文字 `text` 于 `surface` 浅 / 深 `15.25 / 14.09`，轮廓 `line-btn` 于 surface 为 `4.43 / 5.30`（满足图形 ≥3）；selected 白字 / primary `10.36 / 5.04`。完整 Python 脚本见附录 B。
  - 预览页一致性：`light 不一致: []`、`dark 不一致: []`、`文档有但CSS缺: []`；markup 内十六进制色 `0` 个。
- **预览页结构复检（本轮尚未复跑，以下是需执行检查项，不作为 PASS 记录）**：
  - 复点所有 18 个 `<section class="shot">` 的 id / data-id / `#shot=` 链接，浅深各 9 镜头；新增 4 个 launcher / splash 镜头、移除 `chat-home` 与 `habit-detail` 两对。
  - 确认所有 14 个应用镜头含模拟状态栏，widget / splash 镜头含各自栏；页面说明明确这不是系统截图。
  - 对 HTML 标签闭合、CSS 变量与 §3.2 色值逐项一致、markup 裸 hex 数量、44px 动作热区、chip overflow / 提示及安全区容器执行静态检查；由于本轮未开浏览器，不将静态结构检查等同实际视觉验收。
- 设计规格目标：全部可点元素 ≥44dp；主按钮 56 / 次级 44 / 危险 50；chip 视觉 32 / 热区 44，图标钮视觉 20 / 热区 44。预览中的动作钮规则已改为 44px，chip 使用水平滚动容器；这些是静态 DOM / CSS 规格，不代表触摸或渲染已验收。
- 320dp 与 2.0× 字号：方案约定字段单列、自然换行 / 纵向滚动，无 `FittedBox.scaleDown` / 局部 textScale 限制；**未在 Android / Simulator 实际验证**（本轮按约束不启动模拟器 / 不运行 flutter）。
- 未运行（如实说明）：`flutter test`、`dart run tool/check_tokens.dart`、`dart run tool/scan_bare_colors.dart`（设计工作约束禁止运行 flutter / dart）；预览页**未用浏览器实际渲染**（设计工作约束禁止启动浏览器），不能报告 375×812 或 320dp / 2× 视觉验收通过。

---

## 13. 风险与待拍板

1. **令牌消费者与真源口径（阻塞项，拍板前不得改任何令牌值）**：当前 HEAD `2ece6f63` 下根级 `prototype/` 与 `miniprogram/` 均无 tracked 文件（`git ls-files` 检查为 0）；不能继续将它们写成活跃消费者。但 `docs/design/prototypes/` 仍有 89 个 tracked 文件，`styles.css` 在头注中声明配色引用 `design-tokens.md` §2 的 CSS 变量；Android 的 `app_tokens.dart` 与 `check_tokens.dart` 也在用真源。方向 A 的候选值不能因此直接进入 Android。§11.1 给出保留现行 71-token 基线守卫、另加 Android 版本化 override 并增加派生值对账的建议；文档原型是更新还是标记历史仍需主理人裁定。先确认后续消费者和规范口径，再记录 AD-xxx；不把已删除路径当活跃项目，也不假装现存文档原型不存在。
2. **「71 令牌一个值不改」的现行纪律**（`design-spec.md:17`）：方向 A 改 33 个值，属于推翻现行规范，须用户裁决并落 AD-xxx（AD-005 口径）；本次改版要求本身即用户发起，但 AD 仍需补。
3. **圆角数值未改**：命题里的「统一的大圆角形状体系」与约束里钉死的「卡片 22 / 列表项 16 / 小元素 12 / chip 999」我按「不改值、只统一用法」处理；若用户希望更大的圆角（如卡片 28），需先放开 D-3 / V18 的数值口径，令牌表只改圆角 4 个值。
4. **禁用文字不能「变浅」**：现行口径要求禁用文字也 ≥4.5:1（`design-spec.md:407`，不豁免），所以浅色 `text-disabled` 只能和 `text-sub` 几乎同亮（L\* 差 0.88）；禁用态的辨识改由「凹陷底 + `line-disabled` 描边 + 图标变化 + 文案」承担。若用户希望禁用字更灰，需要放宽口径（WCAG 1.4.3 本身豁免非活动控件）——方向 A 没有放宽。
5. **外部参考的边界**：Google 官方 Android 16 博客与 Google Design 研究文已实取可读（§2 第 1、2 条），但 `m3.material.io` 正文是 JS 渲染、`developer.android.com` 连接超时，二者**未读**。因此本方案能证明「M3E 是 Android 16 起的平台方向」有官方原文支撑，但**没有引用任何官方组件尺寸 / 圆角 / 动效数值**；所有尺寸都来自现行 `design-spec.md` 与本项目令牌，不外推。
6. **冻结文件**：`app_theme.dart`、`lib/widgets`、启动页与小组件原生文件都在 `frozenSharedFiles`，落地需主控解冻；本次未改任何 Dart / 测试 / 原生文件。
7. **启动页主题同步仍需原生授权**：本方向已纳入启动窗口浅 / 深视觉与启动 icon 方向（§9.14、§10），但现行 `design-spec.md:412` 限制原生 values 写入，启动资源又属 `frozenSharedFiles`。若应用内档位 `cc_helper.theme_mode` 与系统 uiMode 不同，首帧仍可能色跳；必须在主理人批准原生资源及首帧读取路径后才实施。`CC` 圆形 mark 是提案样稿，当前 launcher 图标仍是 Flutter 默认图样，品牌标记未获确认；Android 12+ 实际 splash 适配未实测。方案图不得被当成已解冻或实施完成。
8. **测试需要改**：§11.3 列出的钉边 / 钉顶栏线断言会随「去描边」失效，需要同批修改；本次未改任何测试、未运行任何 flutter / dart 命令。
9. **受管描边与实底不相邻**：方案规定实底上不放描边控件；若实施时有人在 `primary` 实底上叠描边钮，对比度只有 1.6–2.3，不达标——需在代码评审中守住。
10. **原生静态色需独立守卫**：`CcWidgetProvider.kt:150–155` 六个值不在 `check_tokens` / `scan_bare_colors` 覆盖范围内；若批准 splash / widget 资源变更，投影缺失时 fallback 可能与 Dart 主题错位。需先获 owner 授权，再加独立 native-token 检查；本轮未加、未运行。
11. **本机资源**：本次只运行了 `curl` / `python3` 做取证与计算，没有启动任何服务、模拟器或浏览器；没有需要释放的资源。
12. **预览页未经目视复核；已知偏差分「已修」与「仍在」两类**：
    - **本轮已修（4 处）**：①**行内冗余占位符挤压文字列**——`.grow{flex:1}` 与 `.col{flex:1}` 争抢同一份自由空间，每行插入的空 `<span class="grow"></span>` 把说明文字列压到约一半宽（评审实测「关闭后不再推送物品…」一行仅 231 device px ≈ 115 CSS px，现行实现 `settings_widgets.dart:238` 的 `Expanded(child: text)` 是 494 device px ≈ 247 CSS px）——已删除全部 40 处行内冗余占位（保留卡头 / 日历头 / 横幅的 16 处真实占位），文字列恢复为「占满剩余宽度 = 343 − 右值宽 − 12 间距 − 16 箭头」；②日历格视觉高 34 → **40**（对齐 §9.8 与现行 `habit_calendar.dart`）；③搜索框底色 `surface` → **井面 `surface-2`**（对齐 §7.5）；④物品行副标题去掉与标题行 tag 重复的分类名（对齐 §9.5「分类只出现一次」）。
    - **仍在（1 处内容取舍）**：简报卡尾句在对话镜头里省略；此项只为代表镜头留出卡片状态空间，落地与完整业务页面仍须保留该文案，不得据预览删功能内容。
    - **本轮已修**：结果卡头图标位改画 28dp；动作钮视觉框改为 44px，兼顾 13sp 字级与 44dp 热区；物品筛选 chip 改为横向可滚动容器，并增加右缘渐隐 /「横向滑动」提示，避免 `overflow:hidden` 静默裁切。
    - **仍未验证**：按约束不启动浏览器，18 个镜头在 375×812 下是否裁切只做静态结构检查，未目视验证。普通 app 镜头用可滚动内容窗 + 固定安全区输入 / 动作坞，状态栏模拟占 24px，底部 home indicator 区域 24px；超出内容应由内容窗滚动而不是被容器静默裁掉。真实系统栏、手势区与 splash / launcher 行为仍须设备验收。
    - 本轮已把预览页的结构、颜色一致性与镜头可达性写成脚本复检（§12）。

13. **与 `design-spec.md:414/415` 钉死项相左的规格改动（需裁决并补 AD-xxx）**——令牌改值之外，这几处也是规范改动：
    - **① 弹框去描边**：现行 `app_theme.dart:174` 确为 `BorderSide(width: 1, color: tokens.color('line'))`，而 `design-spec.md:414` 写死「弹框底 `--surface` ＋ `--line`」。方向 A 去掉这 1dp 描边（靠 `shadow-e3` 投影与 `surface` 色阶立形）。
    - **② chip 未选态**：现行 `data_center_widgets.dart:396–405` 确为 `surface` ＋ `line-2` 描边 ＋ 高 35 ＋ `r-sm`；`design-spec.md:415` 写死「未选 = `--surface-2` ＋ `--line-2` ＋ `--text-2`」。方向 A 改为 `surface` ＋ 无描边 ＋ 高 32 ＋ `r-pill`（选中态仍为 `--primary` ＋ 纯白字，**不改**）。
    - **③ 降级横幅颜色语义不变**：保留 `surface-note/hint/虚线`，只提议统一圆角为 `r-lg`；`noKey` 是用户自选的正常预期态，不得改成错误或催办。若圆角也受冻结规范约束，需在落地前确认是否需要 AD。
    - 另：`design-spec.md:414` 钉死「确认危险钮保持 `--surface` 底 ＋ `--danger` 字 ＋ 描边，不变红底白字」——方向 A 沿用（§7.8）。
    - 落地要求：①②各需一条 AD-xxx（或一条合并 AD）记录与 `design-spec.md` 现行钉死项的偏离及理由，并同步修订规范；未获裁决则沿用现行形态。

---

## 14. 方向方案档位（不是实施授权）

「更现代」这件事在本方向里由两层构成：**色板分层**（令牌值）与**组件形态 + 字阶**（用法）。两层可以分开落地，所以给用户两档，而不是只有「全有 / 全无」：

| 改动项 | 档位 A · 方向 A 色值（待裁决） | 档位 B · 现行令牌值（仍待形态裁决） |
|---|---|---|
| 令牌值 | 提议改 33 个现有颜色值（§3.2），浅深两套；先决定真源及消费者策略 | 不改基础值；仍须核定组件状态颜色是否可直接复用 |
| 令牌真源 / 门禁 | 保留 `check_tokens.dart` 对真源 71 基础值的校验；如批准 Android override，扩展派生值守卫；须确认 `docs/design/prototypes/` 去向并补 AD | 基线校验原样保留；不代表无需裁决（picker 状态色、native splash / widget 与冻结项仍要授权），若新增派生映射也要有守卫 |
| 底面阶梯 | 提案值具更明显层级（L* 89.96–99.06 / 5.21–22.12），允许评估容器无描边 | 现行浅色底面两两仅 1.05–1.16:1，不能仅凭低反差推断可安全去描边；冻结容器描边或在实测后单独裁决 |
| 组件形态 | §7 全量方向：输入坞浮岛、chip 胶囊、卡片化分组、字段上下堆叠、picker 状态覆盖 | 可考虑输入坞浮岛、字段上下堆叠等；凡与 `design-spec.md` 冲突的去描边 / chip / picker 仍逐项裁决，未通过者沿用现行规格 |
| 字阶与大字号 | §4 方案；320dp / 2.0× 关键值不缩小，须设备验收 | 形态可复用，但大字号原则同样适用并须验收 |
| 启动页 / 小组件 | 浅深设计纳入方向；需主理人解冻、偏好首帧策略和 RemoteViews 守卫 | 不能因令牌值不变就宣称已对齐；现有资源 / 六键协议保持，样稿仍是待裁决提案 |
| 视觉收益 | 完整方向意图；视觉收益需实际并排评审，不能量化为「100%」 | 预计少一层色板层级，不承诺「六成」这类未经用户评估的比例 |
| 变更面 | token 真源策略 + Android theme / 页面组件 + picker overrides + 原生 splash/widget + checks，均需逐项授权 | 页面 / 组件与 picker 状态映射；若批准原生面则同样包括 splash/widget 与守卫，不等于只动 Dart |

**选择规则**：A / B 是视觉讨论档，不是实施授权，也不是省略真源裁决的路径。A 先确定当前消费者、token 真源及守卫扩展方式，再按 §13 裁定与 `design-spec` 的偏离；B 保持基础值，但仍需核定 picker 的不透明浅深状态映射、弹框描边 / 未选 chip、启动页原生资源、六键小组件色及其 native fallback。未获批准的差异统一沿用现行已冻结实现。

---

## 附录 A · 实算脚本（本会话实际执行）

脚本**直接解析本文 §3.2 的表格**，因此文档与算式不会各改一半。运行时：

```
python3 -I /tmp/redesign-a-audit/verify.py
```

```python
# -*- coding: utf-8 -*-
"""独立复算 proposal-a.md 的令牌对比度与 L*。不使用任何第三方库。"""
import re, sys

DOC = "docs/design/redesign-2026-11-30/proposal-a.md"

def lin(c):
    c = c / 255.0
    return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4

def rgb(h):
    h = h.lstrip('#')
    return [int(h[i:i+2], 16) for i in (0, 2, 4)]

def lum(h):
    r, g, b = [lin(v) for v in rgb(h)]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b

def ratio(a, b):
    x, y = sorted([lum(a), lum(b)], reverse=True)
    return (x + 0.05) / (y + 0.05)

def lstar(h):
    r, g, b = [lin(v) for v in rgb(h)]
    X = (0.4124*r + 0.3576*g + 0.1805*b) / 0.95047
    Y = 0.2126*r + 0.7152*g + 0.0722*b
    Z = (0.0193*r + 0.1192*g + 0.9505*b) / 1.08883
    f = lambda t: t ** (1/3) if t > 0.008856 else 7.787*t + 16/116
    return 116*f(Y) - 16

src = open(DOC, encoding='utf-8').read()

# 解析 §3.2 令牌表：| # | `name` | `#light` | `#dark` | ...
light, dark = {}, {}
for line in src.splitlines():
    m = re.match(r'^\|\s*\d+\s*\|\s*`([a-z0-9\-]+)`\s*\|\s*`(#[0-9A-Fa-f]{6})`\s*\|\s*`(#[0-9A-Fa-f]{6})`\s*\|', line)
    if m:
        light[m.group(1)] = m.group(2)
        dark[m.group(1)] = m.group(3)

TEXT = ["text","text-2","text-sub","text-disabled","hint","danger","warn","ok","label-fg","primary-deep"]
BASES = ["bg","bg2","surface","surface-2","surface-sunken","surface-note","label-bg","tag-bg","warn-bg","danger-bg","ok-bg","track-bg"]
BORDERS = ["line-input","line-check","line-btn","line-mark","line-danger"]

for theme, pal in (("浅色", light), ("深色", dark)):
    m = {(t, b): ratio(pal[t], pal[b]) for t in TEXT for b in BASES}
    worst = min(m.items(), key=lambda kv: kv[1])
    print(f"{theme} 文字×底面：最低 {worst[1]:.2f} @ {worst[0][0]} 于 {worst[0][1]}；"
          f"<4.5 的 {sum(1 for v in m.values() if v < 4.5)} 组")
    b = {(x, y): ratio(pal[x], pal[y]) for x in BORDERS for y in BASES}
    wb = min(b.items(), key=lambda kv: kv[1])
    print(f"{theme} 受管描边×底面：最低 {wb[1]:.2f} @ {wb[0][0]} 于 {wb[0][1]}；"
          f"<3 的 {sum(1 for v in b.values() if v < 3)} 组")
    print(f"{theme} 白字于 primary: {ratio('#FFFFFF', pal['primary']):.2f}")
    for fg, bg in [("danger","danger-bg"),("warn","warn-bg"),("ok","ok-bg"),
                   ("label-fg","label-bg"),("danger-deep","danger-bg"),
                   ("primary-deep","tag-bg"),("hint","surface-note")]:
        print(f"   {fg} 于 {bg}: {ratio(pal[fg], pal[bg]):.2f}")

for n in BASES:
    print(f"{n:16s} 浅 {light[n]} L*={lstar(light[n]):5.2f}   深 {dark[n]} L*={lstar(dark[n]):5.2f}")

for i in range(1, 8):
    a, bb = f"accent-{i}", f"accent-bg-{i}"
    if a in light:
        print(f"{a} 于 {bb}: 浅 {ratio(light[a], light[bb]):.2f}  深 {ratio(dark[a], dark[bb]):.2f}")
```

**实跑输出（本会话，节选；逐对明细与 L\* 表见 §3 各表）**：

```
解析到令牌（hex 两列齐全）： 57 个
浅色 文字×底面（10×12=120）：最低 4.64 @ text-disabled 于 tag-bg；<4.5 的 0 组
浅色 受管描边×底面（5×12=60）：最低 3.51 @ line-input 于 tag-bg；<3 的 0 组
浅色 白字于 primary: 10.36
深色 文字×底面（10×12=120）：最低 4.67 @ text-disabled 于 warn-bg；<4.5 的 0 组
深色 受管描边×底面（5×12=60）：最低 3.94 @ line-input 于 warn-bg；<3 的 0 组
深色 白字于 primary: 5.04
surface vs bg: 浅 1.15 深 1.14
surface-2 vs surface: 浅 1.10 深 1.11
surface-sunken vs surface: 浅 1.22 深 1.14
FAIL 组: 无
```

矩阵口径与 `design-tokens.md` §3.5 / B.4 相同：10 文字色（`text`、`text-2`、`text-sub`、`text-disabled`、`hint`、`danger`、`warn`、`ok`、`label-fg`、`primary-deep`）× 12 底面（`bg`、`bg2`、`surface`、`surface-2`、`surface-sunken`、`surface-note`、`label-bg`、`tag-bg`、`warn-bg`、`danger-bg`、`ok-bg`、`track-bg`）；5 受管描边（`line-input`、`line-check`、`line-btn`、`line-mark`、`line-danger`）× 12 底面。

**配套脚本**（同目录，同法运行）：`baseline.py` 从 `cc_helper_app/lib/tokens/app_tokens.dart` 解析现行 75 名实值，复算 §1 的「现行」列；交叉核对脚本把 §3.2 的 57 色 × 2 主题与 `preview-a/index.html` 的两个主题变量块逐项比对。三份脚本的输出已摘录在 §12。

---

## 附录 B · 选择器状态对比度实算脚本（本轮实际执行）

脚本使用 Python 标准库，对十六进制 token 做 WCAG 相对亮度对比，并按 sRGB 通道合成 `.38/.36` opacity 默认文本色。下列内嵌命令在本轮执行通过；完整可复跑文件为 `/tmp/redesign-a-audit-picker.py`（工作区外临时脚本）。实跑结果摘录见 §12。脚本参数是本文建议的实际浅 / 深 token 值；最终 picker 的 API 状态合成、焦点 overlay、读屏顺序须在目标 `material_ui` 版本中另行实测。

```python
# -*- coding: utf-8 -*-
"""Picker palette WCAG checks for proposal A. Standard library only."""
def linear(v):
    x = v / 255
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4))

def lum(h):
    r, g, b = map(linear, rgb(h))
    return .2126*r + .7152*g + .0722*b

def contrast(a, b):
    x, y = sorted((lum(a), lum(b)), reverse=True)
    return (x + .05) / (y + .05)

def blend(fg, bg, alpha):
    f, b = rgb(fg), rgb(bg)
    return '#' + ''.join(f'{int(f[i]*alpha + b[i]*(1-alpha) + .5):02X}' for i in range(3))

palettes = {
 'light': {'surface':'#FFFCF7','well':'#F7F1E9','primary':'#56364C','accentText':'#3F2739','text':'#27231E','muted':'#68625E','tag':'#EBDFE7','white':'#FFFFFF','danger':'#A23F35','dangerBorder':'#AF5F4F','outline':'#857364'},
 'dark':  {'surface':'#221E1B','well':'#2B2624','primary':'#8D627B','accentText':'#D3A5CA','text':'#F2ECE4','muted':'#A89E94','tag':'#3B2D38','white':'#FFFFFF','danger':'#E58F85','dangerBorder':'#CB8377','outline':'#9C9083'},
}
checks = [
 ('date default text','text','surface'), ('date disabled explicit','muted','surface'),
 ('date today text','text','surface'), ('date today/focus outline','outline','surface'),
 ('date selected','white','primary'), ('date year disabled','muted','surface'),
 ('time default text','text','well'), ('time selected text','accentText','tag'),
 ('time selected dial','white','primary'), ('time hint explicit','muted','well'),
 ('time error','danger','well'), ('danger outline','dangerBorder','surface'),
]
for theme, p in palettes.items():
    print('THEME', theme)
    for label, fg, bg in checks:
        print(f'{label}: {contrast(p[fg], p[bg]):.2f}:1')
    for label, alpha, bg in [('date disabled default', .38, 'surface'), ('time hint default', .36, 'well')]:
        composite = blend(p['text'], p[bg], alpha)
        print(f'{label} composite {composite} on {p[bg]}: {contrast(composite, p[bg]):.2f}:1')
```

---

## 评审回应（本轮独立评审 → 本轮修订）

**R1 · 当前令牌消费者与迁移前置** —— **接受，已按 HEAD 证据重写**。`git ls-files` 显示根路径 `prototype/`、`miniprogram/` 均为 0；当前仍跟踪的 `docs/design/prototypes/` 有 89 个文件，`styles.css` 引用 `design-tokens.md` §2，此外 Android `app_tokens.dart` 与 `check_tokens.dart` 仍是消费者。§11.1 保留 71 基础值守卫，建议仅在批准后增加 Android 版本化 override，并扩展派生值核对；不切换解析锚点。文档原型是否跟随更新 / 标记历史由主理人裁定，未当成已有结论。

**R2 · 日期 / 时间选择器默认 opacity** —— **接受，已补状态矩阵和实算**。§7.12 覆盖日、年、今天、焦点、dial、hour/minute、AM/PM、hint 与 error；默认 `.38/.36` 合成对比度不达 4.5。新增附录 B 为实际可复跑 Python 实算脚本，覆盖浅深显式映射与 alpha 合成默认值。脚本值仅验证令牌组合和像素合成，不代表 Flutter Theme API 已消除所有 overlay；目标版本组件合成仍须实施后实测。

**R3 · 禁止缩小关键字** —— **接受，全文已统一**。§4 与 §7.2 规定 320dp / 2.0× 完整金额、日期自然换行或纵向滚动；不使用 `FittedBox.scaleDown`、局部 textScale 限制、缩字或省略值。

**R4 · 启动页 / 小组件与预览** —— **接受，补充 4 个浅深镜头**。总镜头仍为 18：保留七种应用关键页面的浅深配对（14 镜头），去掉可选 `chat-home` 与 `habit-detail` 对，新增浅深 widget 与 splash 镜头。每个 app 镜头增加 24px 模拟状态栏，底部手势区画为静态示意；Items chip 使用横向滚动和尾缘提示，结果卡动作按钮视觉尺寸提升到 44px。明确预览的系统栏和 RemoteViews / splash 都是样稿而非真实设备截图；新 CC mark 需品牌确认。浏览器渲染未运行，不宣称视觉验收完成。

**R5 · 批 12 实施门** —— **不代替主理人裁决**。HEAD `2ece6f63` 已包含批 12 代码提交，但 `WORKING-CONTEXT.md:63` 记录与其状态不一致；§11.5 要求先校正工作记录并完成批 12 最终裁决，不能由本设计方案把它推定为 PASS 或解除冻结。

**B1 · 预览页设置说明列被压到现状的 1/2.4** —— **接受，已修**。此前删除 40 个行内冗余占位、保留 16 个真实占位，并修正日历格、搜索底色、物品副标题重复分类等问题；复检数值基于此前版本，本轮没有重新验证所有行宽的浏览器布局。当前仍需依赖设备 / 浏览器视觉验收确认响应式布局。

**B2 · 三处现行组件规格被静默改动** —— **接受并保持可裁决状态**。① 弹框去描边、② chip 未选态与 `design-spec.md:414/415` 相左，风险与现行实现证据见 §13；未批准前继续沿用冻结规格。危险按钮仍按 `:414` 的「surface 底 ＋ danger 字 ＋ 描边、不变红底白字」。③ 降级横幅保持 `surface-note` ＋ `hint` ＋ 虚线 `line-mark-warn`：`noKey` 是用户选择的正常预期态，升格警告违反 `overview.md:120` OV-4「中性呈现 / 不催办」。

**B3 · 结果卡字段「2–4 列固定网格」** —— **接受，已改**。原写法在 2.0× 字号下会把「2026-11-28」挤到溢出，与 `design-spec.md:403` 冲突。现改为标签上、值下并按宽度堆叠；320dp / 2.0× 强制单列，长金额 / 日期自然换行或在内容区纵向滚动，全部跟随系统 textScaler；明确禁止 `FittedBox.scaleDown`、局部限制 textScaler、减小字体和省略值。§4、§7.2 已同步。

**B4 · 令牌真源与当前消费者** —— **接受，已按当前 HEAD 改写**。实际索引检查确认根级 `prototype/`、`miniprogram/` 为 0；但 `docs/design/prototypes/` 仍有 89 个 tracked 文件且 CSS 引用 token §2。§11.1 不再把已删除路径说成活跃消费者，也不忽略剩余文档原型；保留 `check_tokens.dart` 的真源基线 71-token 守卫，Android override 只作为待裁决建议，不改解析锚点。仍须主理人决定文档原型同步 / 历史化与 override 方式，不提供“全量改 / 深色先行 / 三方断言”的无证据三选一。

**B5 · §2 的「去彩色图标」被自己的 §7.2/§7.6 违反** —— **接受，改为保留身份色图标位**。身份色是既有产品特征（`data_center_models.dart:23–46`），`design-spec.md:32` 只禁止身份色进文字通道，未禁止图标前景使用。§2 第 3 条说明将身份色收敛在固定的身份图标位（28/40 圆角方块 + accent-bg 底 + accent 前景），并补入关于密度的说明。

**建议 1（三处做对的）** —— 保住：§3.2–§3.6 的实算与「现行」基线未动；§3.6 的角色翻转未动；§7.14 的角标统一未动（深色红底白字失败已在原评审核实）。

**建议 2（「一屏一处实色」口径）** —— 接受：§0 总述与原则 2、§2、§6 统一改为「**一屏一处主 CTA**」，并写明实色主 CTA 与用户气泡等既有高强调区域；选中 chip 颜色遵循 `design-spec.md:415`。

**建议 3（密度）** —— 接受：§2 说明本方向降低的是装饰密度，不减少信息密度；设置行和详情字段优先保证长文案可读，不照搬 Messages 的整体变瘦。

**建议 4（预览与规格数值）** —— 接受：日历格高 40、搜索框井面、普通格底色 `bg` 与统一 `r-sm` 见 §9.8；本轮还将结果卡动作热区设为 ≥44px、筛选行改可横向滚动，并在镜头框加入模拟状态栏 / 手势区。静态设计规则尚未通过触摸或浏览器验证。

**建议 5（§11.3 测试清单）** —— 接受，已订正：`result_card_test.dart:444–454` 断言简报块圆角，不是描边；描边相关断言在 `theme_mode_test.dart` 与 `chat_deeplink_s01_s05_test.dart`。浅色角标 `chat_widget_test.dart:835` 预期若统一改色调角标则须改断言，不是只补断言。

**建议 6（原生令牌副本守卫）** —— 接受：§11.4 增补建议新增 `tool/check_native_tokens.dart`，比对 `CcWidgetProvider.kt:150–155` 的六个兜底色和 splash `values` 资源与 `app_tokens.dart` / 令牌生成产物（`scan_bare_colors.dart` 扫描范围只有 `lib/`）；该建议需主理人批准后实施，本轮只记方案。

**建议 7（启动页）** —— **接受并补齐设计与预览**：§9.14 / §10 与新增的浅深 `launch-splash` 镜头展示启动窗底色和新 mark 提案；同时明确 Android 资源路径仍被 `design-spec.md:412` 与冻结清单约束，冷启动偏好读取、Android 12+ splash icon 和 mark 均须授权 / 品牌确认及真机验证，未声称已实施或已解决首帧色跳。

**建议 8（给用户的取舍）** —— 接受：§14 保留两个讨论档，但移除「零改动 / 零令牌争议」「100% / 六成收益」等无裁决或未经评估的承诺；明确档位 B 也需 picker、组件形态、启动页与小组件 native 面逐项授权。

**建议 9（两处有保留的认可）** —— 保留：§9.7 将详情字段上下排标为补 `design-spec.md:403` 的规范欠账；§3.6 诚实注明深色 `primary` 白字 6.25 → 5.04，须设备上实测观感，再决定是否回调。

---

**本轮修订未做的事（如实登记）**：没有改任何 Dart 代码、测试或既有文档；未运行 flutter / dart 命令；未启动模拟器或浏览器，因此预览镜头 375×812 的真实裁切与视觉层级未目视复核，见 §13 风险 12；未重新联网核对外部资料。脚本实算只覆盖本轮运行的 token 对比度、picker alpha 合成和现行基线命令。
