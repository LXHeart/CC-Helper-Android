# Android 设计真源 · 方向 B「清透钴蓝」（唯一真源）

| 项目 | 内容 |
| --- | --- |
| 文档 | `docs/android/design/android-design-tokens.md`；Android 工程（`cc_helper_app`）的**唯一设计真源**，方向与令牌合写一处 |
| 版本 / 状态 | **2026-12-05-b-3**；AD-042 授权方向，AD-043 已裁决两项 C9 身份色；其它数值与主题映射仍按真源逐项标注 |
| 授权 | [决定台账](history/decisions.md) AD-042（2026-12-02）：用户原话「选B，你开始改造吧」「App、Android 原型和对应设计真源一起改 你继续创建工作流去做吧」「直接在 main 上分阶段提交」。口径：「选择 B 授权的是方向；提案中的候选色值与交互细节属于工程候选采纳，逐项在真源文档标注」 |
| 设计依据 | 方向 B 提案 `docs/design/redesign-2026-11-30/proposal-b.md`（只读；登记时尚未纳入版本库，由用户处置）。本文件把提案给出的值**全部落成自己的表**，不依赖读提案才能得到值 |
| 工程载体 | `cc_helper_app/lib/tokens/app_tokens.dart`（令牌唯一实现载体）＋ `cc_helper_app/lib/theme/app_theme.dart`（主题映射，契约见 §8） |
| 守卫 | `tool/check_tokens.dart`（77 项逐名逐值对本文件）· `tool/check_contrast.dart`（§5 不变量）· `tool/scan_bare_colors.dart`（裸色值）· `tool/check_android_design_spec.mjs`（`design-spec.md` 只引用、不重复色值） |
| 验证边界 | 本文件的数值由守卫脚本**静态实算**；画面、真机与 Flutter widget 渲染**未验证**（AD-042：本轮不做真机验收、不启动虚拟机） |

## 0. 适用范围、优先级与读法

### 0.1 适用范围与优先级

1. **适用**：Android 工程 `cc_helper_app` 的全部页面、组件主题、桌面小组件投影色与 Android 可点击原型。Flutter 工程内令牌名、令牌值、主题映射**只以本文件为准**。
2. **不再是 Android 取值来源**（历史 / 通用来源，值不改）：
   - [`docs/requirements/project/prototypes/design-tokens.md`](../requirements/project/prototypes/design-tokens.md)（暖纸 / 梅子紫，73 令牌，小程序与展示原型仍用）；
   - [`docs/requirements/project/prototypes/design-direction.md`](../requirements/project/prototypes/design-direction.md)（暖纸调性）。
3. **引用关系**：[`docs/design/design-spec.md`](../design/design-spec.md)（Android 视觉与交互规范）对令牌**只有引用、没有第二份规范性色值**；其来源声明与 §1.5 已改为指向本文件。两份文档冲突时，令牌名 / 值 / 主题映射以本文件为准，交互条款以 `design-spec.md` 为准。
4. **与规范条文的关系**：方向 B 与旧规范有三处直接冲突（衬线范围、V3「暖纸底上不得用纯白卡片面」、V5「阴影基色一律暖棕」），在 Android 范围内以本文件为准；对应改写口径见 §6、§7。旧规范条文的回写不在本文件范围内。

### 0.2 机器可解析口径（守卫按此读值，改表前先读）

- 令牌总数 **77 项 = 59 个颜色令牌（55 基础色 + 4 身份色）+ 18 个非颜色令牌**。不是「77 色」。
- 三张表各在一个二级标题下：§2 基础色（55 行）、§3 身份色（4 行）、§4 非颜色（18 行）。行格式固定为：

  `| \`令牌名\` | \`浅色值\` | \`深色值\` | 语义 | 用途 | 来源 / 标注 |`

  前三格必须用反引号包住；值内不得出现反引号或竖线；同一小节里第一张表即令牌表。
- 「**基础表**」= §2 基础色 ∪ §4 非颜色 = 73 项，对应 `app_tokens.dart` 的 `appTokenLightValues` / `appTokenDarkValues`；「**身份色表**」= §3 = 4 项，对应 `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`。运行时取值表 `AppTokens.light` / `AppTokens.dark` = 两表合并 = 77 名。
- 值形态：颜色 `#RRGGBB`；圆角 `Npx`；遮罩 `rgba(r,g,b,.aa)`；渐变 `linear-gradient(...)`；阴影为整串（`0 4px 16px rgba(...)`），解析见 `lib/tokens/token_value.dart`。
- 来源列代码：**B§3.1 / B§3.2** = 提案该节给出（按 AD-042 口径属工程候选采纳）；**B§3.1＋DS§1.5** = 提案与 `design-spec.md` §1.5 历史登记值一致；**工程候选，待用户裁决** = 提案未给出可直接采用的值或前后不一致，由工程定形，**不是用户确认值**。AD-043 已明确确认两项身份色值，按该条记录标注。
- 改值流程：改本文件 → 同步 `app_tokens.dart` → 依次跑 `check_tokens`（必须全绿）、`check_contrast`、`scan_bare_colors`。禁止只改一侧。

## 1. 设计方向（一句话与五条原则）

**把「暖纸底 + 梅子紫」换成「冷调中性底 + 钴蓝主色」，用色阶层级代替描边、更大的字号与 28dp 圆角卡片；语气不变：温和、条理、有分寸，不催促、不评价。** 品牌字「CC Helper」保留衬线 20/700，是新旧之间唯一的延续点。

| # | 原则 | 可执行规则（工程侧） |
| --- | --- | --- |
| P1 | 层次靠色阶，描边只留给「要注意的地方」 | 卡片 / 气泡 / 底栏无边框、无投影，靠 `surface` 色阶分层（页面↔卡片 ΔE00 ≥ 3）。1dp 描边只允许：失败卡 `line-danger`、输入框 `line-input`、次级按钮 `line-btn`、未选 chip `line-input`、开关关态 `line`、深色角标 `line-danger`、模块身份徽章（身份色描边，图形通道）、回到最新浮钮（`line` 内描边）。投影只给浮层：浮钮 `shadow-float`、对话框 / 菜单 / SnackBar `shadow-e2` |
| P2 | 颜色只说三件事 | ① 品牌：`primary`（实底）/ `primary-deep`（文字 · 图标 · 焦点环）/ `tag-bg`（品牌染底）；② 状态：`danger` / `warn` / `ok` 及其底，永远配文字；③ 身份：`accent-N` 只进图标位底 / 描边 / 图形，**不进文字**（V13 不动）。顶栏图标用中性 `text-2`；主色只出现在「可执行 / 已选中」的元素上，不用于焦点环 |
| P3 | 字够大、够重 | 正文 16/400、次文字 14/400、胶囊 12/500；页面标题 22/700 无衬线；对象标题 18/600；数字一律 tabular（§6） |
| P4 | 形状有层级，不统一（V18） | 卡片 `r-xl` 28 ＞ 对话框 `r-lg` 20 ＞ 气泡 · 输入框 · 候选行 `r-md` 16 ＞ 内部块 `r-sm` 12 ＞ 徽章 `r-xs` 8；胶囊与按钮 `r-pill` |
| P5 | 动效短、稳、可关 | 只有 200ms（小件）与 240ms（容器）两档、ease-out；按压不抬阴影；系统关闭动画时给文字。动效属页面波次，本文件不落值 |

**深色不是把浅色调暗**（角色翻转）：`primary` 仍是实底（稍亮）＋纯白字；`primary-deep` 深色只作文字 / 图标 / 焦点环、不作实底；`danger` / `warn` / `ok` 深色是亮字、不作实底；容器阶梯 `bg → surface → surface-2` 方向翻转（浅色逐级变深、深色逐级变亮）；**`surface-sunken` 在两套主题里都比 `surface` 暗**（语义不翻转，§5 R7）；`chart-text` 两主题恒为纯白。

## 2. 颜色令牌 · 基础色（55）

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#FBFCFE` | `#12141A` | 页面底 L0（浅色最亮 / 深色最暗） | Scaffold、顶栏、对话底条等页面级底色 | B§3.1 |
| `bg2` | `#F3F5FA` | `#0E1015` | 页面底次档 | 背景渐变终点（渐变已停用；比 `bg` 再深一档） | B§3.1 |
| `surface` | `#ECF1FA` | `#1C2029` | 容器面 L1 | 卡片 / 气泡 / 对话框 / 底部面板 / 菜单等容器与浮层面 | B§3.1 |
| `surface-2` | `#DFE6F3` | `#262B36` | 容器内次级面 L2 | 简报块 / 日历容器 / 次级填充 / 时间选择器表盘 | B§3.1 |
| `surface-sunken` | `#D0D9E8` | `#171A21` | 凹陷 / 置灰面 L3（两套主题都比 `surface` 暗） | 禁用控件底 / 置灰填充 | B§3.1 |
| `surface-note` | `#F5F0E6` | `#2C2621` | 中性提示块底（暖沙） | 降级横幅 / 录音条 / 通知落点高亮 | B§3.1 |
| `primary` | `#2563EB` | `#3D6DED` | 主色实底 | 用户气泡 / 发送钮 / 选中 chip / 开关轨 / 主按钮 | B§3.1 |
| `voice-glow-blue` | `#236EE8` | `#236EE8` | 录音浮层中心蓝 | 录音提示白字的实色承载区 | 2026-12-05 用户参考图方向；工程取值，白字对比度约 4.70 |
| `voice-glow-cyan` | `#4DC3F4` | `#4DC3F4` | 录音浮层外缘青 | 仅作无文字的光晕边缘及下部装饰 | 2026-12-05 用户参考图方向；工程取值 |
| `primary-deep` | `#1E40AF` | `#9FBCFF` | 强调色（深色不作实底） | 动作文字 / 图标 / 键盘焦点环 / 输入框聚焦描边 | B§3.1 |
| `tag-bg` | `#DCE6FB` | `#1E2B4C` | 品牌染底 | 头像 / 选中行 / 空态图标位 / 色调品牌钮 / 提示条 | B§3.1 |
| `label-bg` | `#D9DEE8` | `#2C323E` | 中性标签底 | 分类标签 / 中性胶囊底 | B§3.1 |
| `label-fg` | `#454D5C` | `#C6CCD8` | 中性标签字 | 分类标签字 / 中性胶囊字 | B§3.1 |
| `text` | `#151922` | `#EEF1F6` | 主文字 | 标题与正文 | B§3.1 |
| `text-2` | `#343B48` | `#D4D9E2` | 强调正文 / 行值 / 图标 | 列表行值、顶栏动作图标、图标钮 | B§3.1 |
| `text-sub` | `#4A5262` | `#AFB6C3` | 次文字 | 说明 / 标签 / 输入框占位文字 | B§3.1 |
| `text-disabled` | `#545C6C` | `#9EA6B6` | 置灰文字 / 图标（换色不换透明度） | 禁用态文字与图标；日期选择器禁用前景 | B§3.1 |
| `hint` | `#6B5B47` | `#D2C0A4` | 提示（暖沙墨） | 横幅 / 已修改 / 披露行 | B§3.1 |
| `danger` | `#B3261E` | `#FFB4AB` | 危险字（浅色兼未读角标实底；深色为亮字不作实底） | 危险文字、浅色未读角标 | B§3.1 |
| `danger-bg` | `#F9E3E0` | `#55201B` | 危险底 | 胶囊 / 失败块 / 危险执行钮 | B§3.1 |
| `danger-deep` | `#8A1C16` | `#FFDAD5` | 错误详情字（深色更亮） | 输入框错误说明、错误态文案 | B§3.1 |
| `warn` | `#855000` | `#FFC96B` | 警告字（不作实底） | 即将到期 | B§3.1 |
| `warn-bg` | `#FBEDCF` | `#463712` | 警告底 | 警告胶囊 / 警告块 | B§3.1 |
| `ok` | `#176A41` | `#7FDBA1` | 正常字 | 正常 / 成功 / 已打卡 | B§3.1 |
| `ok-bg` | `#DCF0E3` | `#1C3A2A` | 正常底 | 正常胶囊 / 已打卡格 | B§3.1 |
| `line` | `#C5CCDA` | `#353B48` | 主分隔线（装饰） | 卡片动作行之上 / 容器内 / 顶栏下缘 / 开关关态描边 / 浮钮内描边 | B§3.1 |
| `line-2` | `#CFD6E2` | `#2E3440` | 行间分隔线（装饰；不承担控件边界） | 列表行间 | B§3.1 |
| `line-input` | `#667085` | `#98A1B3` | 受管描边 | 输入框静息描边 / 未选 chip 描边 / 底部面板拖动柄 | B§3.1 |
| `line-check` | `#667085` | `#98A1B3` | 受管勾选框描边（与 `line-input` 同值） | 勾选框 | B§3.1 |
| `line-btn` | `#667085` | `#98A1B3` | 受管次级按钮描边（与 `line-input` 同值） | 次级按钮 | B§3.1 |
| `line-mark` | `#667085` | `#98A1B3` | 受管标记虚线描边（与 `line-input` 同值） | 标记虚线 | B§3.1 |
| `line-danger` | `#A85A52` | `#F08C82` | 危险描边（受管） | 失败卡 / 危险执行钮 / 深色未读角标 | B§3.1 |
| `line-warn` | `#E7C78E` | `#6E5A36` | 警告描边（装饰） | 警告块 | B§3.1 |
| `line-disabled` | `#BFC5D0` | `#4A5160` | 禁用控件描边（装饰） | 禁用态控件 | B§3.1 |
| `line-mark-warn` | `#D9CDB6` | `#5A4E42` | 中性提示块虚线描边（装饰） | 提示块虚线 | B§3.1 |
| `track-bg` | `#DCE1EA` | `#272D38` | 骨架条 / 图表网格轨 | 骨架屏、图表底轨 | B§3.1 |
| `chart-art` | `#C5CBD7` | `#3E4552` | 空态装饰图形（不作文字 / 图形） | 空态插画 | B§3.1 |
| `chart-text` | `#FFFFFF` | `#FFFFFF` | 深底纯白字（实底之上的唯一文字色） | `primary` / 浅色 `danger` 实底上的文字与勾 | B§3.1 |
| `band-1` | `#E4E8F0` | `#1A1E27` | BMI 中性色阶 1（最浅 / 深色最暗；不作文字 / 图形） | 体重色阶 | B§3.1 |
| `band-2` | `#D4DAE6` | `#2A303C` | BMI 中性色阶 2（不作文字 / 图形） | 体重色阶 | B§3.1 |
| `band-3` | `#C0C8D7` | `#3C4452` | BMI 中性色阶 3（不作文字 / 图形） | 体重色阶 | B§3.1 |
| `band-4` | `#A8B2C3` | `#525C6C` | BMI 中性色阶 4（不作文字 / 图形） | 体重色阶 | B§3.1 |
| `band-5` | `#8A96AA` | `#6E7A8C` | BMI 中性色阶 5（最深 / 深色最亮；不作文字 / 图形） | 体重色阶 | B§3.1 |
| `accent-1` | `#3F8265` | `#3E9A6A` | 身份色·物品（冻结） | 模块徽章描边 / 图标位图形 | B§3.1（值未改） |
| `accent-2` | `#3C7E9A` | `#7FBBD3` | 身份色·小工具（冻结） | 同上 | B§3.1（值未改） |
| `accent-3` | `#2B2B82` | `#9E7DCC` | 身份色·体重 | 同上；深色由 AD-043 选择候选 B，拉开与 `primary` 的区分 | 浅色 B§3.1；深色 AD-043 候选 B |
| `accent-4` | `#66658E` | `#C9A05E` | 身份色·记账 | 同上；浅色由 AD-043 选择候选 B，拉开与 `warn` 的区分 | 浅色 AD-043 候选 B；深色 B§3.1 |
| `accent-5` | `#955D98` | `#CE9BCF` | 身份色·待办（冻结） | 同上 | B§3.1（值未改） |
| `accent-bg-1` | `#E8F2EC` | `#1A241E` | 身份色底·物品（冻结） | 图标位底 | B§3.1（值未改） |
| `accent-bg-2` | `#EAEFF1` | `#152128` | 身份色底·小工具（冻结） | 图标位底 | B§3.1（值未改） |
| `accent-bg-3` | `#E9E9F1` | `#1B1B2B` | 身份色底·体重（冻结） | 图标位底 | B§3.1（值未改） |
| `accent-bg-4` | `#F1EEE9` | `#241F18` | 身份色底·记账（冻结） | 图标位底 | B§3.1（值未改） |
| `accent-bg-5` | `#EFEBEF` | `#231B23` | 身份色底·待办（冻结） | 图标位底 | B§3.1（值未改） |
| `accent-planned` | `#C6D2CB` | `#7E9C8A` | 预留占位中性色（冻结；B 不使用） | 预留占位；浅色 on 自身底 1.42:1 是既有缺陷（§5 X1） | B§3.1（值未改） |
| `accent-planned-bg` | `#F1F5F2` | `#1E2622` | 预留占位浅底（冻结） | 预留占位底 | B§3.1（值未改） |

**通道纪律**：身份色（`accent-1..7`、`accent-planned`）只走描边 / 图形通道，**不进任何文字通道**；`chart-text` 只用在 `primary`、浅色 `danger` 实底之上；`band-1..5`、`chart-art`、装饰线不作文字或图形。深色 `danger` / `warn` / `ok` / `primary-deep` 不作实底。

## 3. 颜色令牌 · 身份色（4）

批 9 交付的笔记 / 习惯域专属强调色；纪律同 §2 的身份色：只作图标底 / 描边 / 图形，不进文字。

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `accent-6` | `#823553` | `#C85F88` | 身份色·笔记（冻结） | 笔记模块徽章描边 / 图标位图形 | B§3.1＋DS§1.5 |
| `accent-bg-6` | `#F4EBEF` | `#301A22` | 身份色底·笔记（冻结） | 笔记图标位底 | B§3.1＋DS§1.5 |
| `accent-7` | `#597B32` | `#7FBC38` | 身份色·习惯（冻结） | 习惯模块徽章描边 / 图标位图形 | B§3.1＋DS§1.5 |
| `accent-bg-7` | `#ECF1E3` | `#1D2313` | 身份色底·习惯（冻结） | 习惯图标位底 | B§3.1＋DS§1.5 |

## 4. 非颜色令牌（18）

圆角：六档只改一档（`r-xl` 22 → **28**，唯一改值的圆角）。阴影：浅色色基由暖褐 `rgba(63,48,36,α)` 换成冷墨 `rgba(24,39,77,α)`，α 逐值不变；深色沿用现行黑色基。遮罩：浅色只换色基，深色不变。渐变：工程内零引用，停用为两端同色的平涂。

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `r-xs` | `8px` | `8px` | 圆角·最小 | 徽章、骨架条、日历格 | B§3.2 |
| `r-sm` | `12px` | `12px` | 圆角·内部块 | 简报块 / 错误块 / 提醒预览 / 候选行 / 时间选择器时分块 | B§3.2 |
| `r-md` | `16px` | `16px` | 圆角·气泡与输入框 | 用户 / 助手气泡、输入框、对话框内选项行 | B§3.2 |
| `r-lg` | `20px` | `20px` | 圆角·对话框 | 所有 AlertDialog（含强确认）、空态图标位、日期 / 时间选择器与菜单 | B§3.2 |
| `r-xl` | `28px` | `28px` | 圆角·卡片 | 结果卡、分组卡、详情字段卡、底部面板顶角（**22 → 28，唯一改值**） | B§3.2 |
| `r-pill` | `999px` | `999px` | 圆角·胶囊 | chip、所有按钮、胶囊、开关、圆形图标钮 | B§3.2 |
| `shadow-e1` | `0 1px 2px rgba(24,39,77,.05)` | `0 1px 2px rgba(0,0,0,.45)` | 阴影·最小层级 | 保留层级 | B§3.2（深色「不变」= 现行值） |
| `shadow-e2` | `0 4px 16px rgba(24,39,77,.08)` | `0 4px 16px rgba(0,0,0,.50)` | 阴影·浮层 | 对话框 / 菜单 / SnackBar；主题层 `shadowColor` 取其色基与 α（§8） | B§3.2（深色「不变」= 现行值） |
| `shadow-e3` | `0 10px 22px rgba(24,39,77,.24)` | `0 10px 22px rgba(0,0,0,.60)` | 阴影·保留层级 | 保留 | B§3.2（深色「不变」= 现行值） |
| `shadow-e4` | `0 16px 40px rgba(24,39,77,.10)` | `0 16px 40px rgba(0,0,0,.55)` | 阴影·保留层级 | 保留 | B§3.2（深色「不变」= 现行值） |
| `shadow-seg` | `0 2px 6px rgba(24,39,77,.08)` | `0 2px 6px rgba(0,0,0,.45)` | 阴影·分段控件 | 保留 | B§3.2（深色「不变」= 现行值） |
| `shadow-card-legacy` | `0 4px 18px rgba(24,39,77,.06)` | `0 4px 18px rgba(0,0,0,.45)` | 阴影·旧卡片（名称保留） | 历史兼容；B 的卡片不用投影 | B§3.2（深色「不变」= 现行值） |
| `shadow-fab` | `0 8px 20px rgba(24,39,77,.28)` | `0 8px 20px rgba(0,0,0,.65)` | 阴影·悬浮动作钮 | 保留层级 | B§3.2（深色「不变」= 现行值） |
| `shadow-float` | `0 8px 24px rgba(24,39,77,.22)` | `0 8px 24px rgba(0,0,0,.62)` | 阴影·浮钮 | 「回到最新」浮钮（唯一在用的卡片外投影） | B§3.2（深色「不变」= 现行值） |
| `bg-grad` | `linear-gradient(180deg,#FBFCFE 0%,#FBFCFE 100%)` | `linear-gradient(180deg,#12141A 0%,#12141A 100%)` | 页面渐变（**停用**，两端同色平涂） | 工程内零引用；名称保留 | 工程候选，待用户裁决：提案 §3.2 只给「180deg #FBFCFE → #FBFCFE」的色停写法，可解析的 CSS 串形态由工程定形 |
| `primary-grad` | `linear-gradient(135deg,#2563EB,#2563EB)` | `linear-gradient(135deg,#3D6DED,#3D6DED)` | 主色渐变（**停用**，两端同色平涂） | 工程内零引用；名称保留 | 工程候选，待用户裁决：同上（提案写法「135deg #2563EB → #2563EB」） |
| `mask` | `rgba(16,24,40,.35)` | `rgba(8,6,5,.62)` | 遮罩·底部面板 | `showModalBottomSheet` 遮罩（主题 `modalBarrierColor`） | B§3.2（深色「不变」= 现行值） |
| `mask-strong` | `rgba(16,24,40,.42)` | `rgba(4,3,2,.78)` | 遮罩·对话框 / 模态 | `showDialog` 遮罩（主题 `dialogTheme.barrierColor`） | B§3.2（深色「不变」= 现行值） |

## 5. 语义不变量、组件例外与计算样本

守卫 `tool/check_contrast.dart` 只从 §2 / §3 读值，按下表逐项判定；任一**判定项**不达标即退出码 1。口径：WCAG 2.x 相对亮度与对比度；色差 CIEDE2000（Sharma 2005）与 OKLab 欧氏距离（标准矩阵，不乘 100；与旧真源附录 A 的参考实现同口径）。

**待裁决项的守卫纪律**：只有经用户裁决并登记 AD 后，才可调整真源值或将指定组合改列例外；未授权的距离不足不得算作 PASS。AD-043 已裁决 C9 两项改值；当前实跑守卫显示无 PENDING、无失败。未来如有新的待裁决项，须先列明用户决定并由守卫单列阻断。

### 5.1 判定项（两套主题各跑一遍）

| 编号 | 规则 | 组合 | 阈值 |
| --- | --- | --- | --- |
| R1 | 文字 × 底色 | 11 文字色 `text` / `text-2` / `text-sub` / `text-disabled` / `hint` / `label-fg` / `primary-deep` / `danger` / `danger-deep` / `warn` / `ok` × 11 底色 `bg` / `surface` / `surface-2` / `surface-sunken` / `surface-note` / `tag-bg` / `label-bg` / `warn-bg` / `ok-bg` / `danger-bg` / `track-bg`，全部 121 组（禁用文字不豁免） | 对比度 ≥ 4.5 |
| R2 | 受管描边 | `line-input` / `line-check` / `line-btn` / `line-mark` / `line-danger` × 11 底色 | 对比度 ≥ 3 |
| R3 | 实底 + 纯白 | `chart-text` on `primary`（两主题）；浅色 `chart-text` on `danger`（未读角标）、on `warn`（仅核算，B 规定不作实底） | 对比度 ≥ 4.5 |
| R4 | chip 选中态 | `chart-text` 必须恰为 `#FFFFFF`，且 on `primary` | 纯白 ＋ 对比度 ≥ 4.5 |
| R5 | 状态底与字 | `danger` on `danger-bg`、`warn` on `warn-bg`、`ok` on `ok-bg`、`hint` on `surface-note`、`label-fg` on `label-bg`、`text-disabled` on `surface-sunken` | 对比度 ≥ 4.5 |
| R6 | 身份图形 | `accent-1..7` on 自身 `accent-bg-N`、on `surface` | 对比度 ≥ 3 |
| R7 | 凹陷面 | `surface-sunken` 相对亮度 < `surface`（严格小于），且两者色差 | 亮度差 > 0 ＋ ΔE00 ≥ 2 |
| R8 | 次文字 vs 置灰文字 | `text-sub` 与 `text-disabled` | ΔE00 ≥ 2 |
| R9 | 色差阶梯（B 自定） | ΔE00：`bg`↔`surface` ≥ 3、`surface`↔`surface-2` ≥ 2.5、`tag-bg`↔`label-bg` ≥ 3、`tag-bg`↔`surface` ≥ 3、`primary`↔`primary-deep` ≥ 3、`danger-bg`↔`ok-bg` ≥ 3、`label-bg`↔`surface` ≥ 3、`track-bg`↔`surface` ≥ 3、`surface-note`↔`surface` ≥ 3、`danger-bg`↔`surface` ≥ 3、`ok-bg`↔`surface` ≥ 3、`text-2`↔`text-sub` ≥ 3。OKLab：`surface-note` / `label-bg` / `warn-bg` 两两 ≥ 0.028（V11）；`accent-1..7` 对 `primary` / `danger` / `warn` / `ok` ≥ 0.085（C9 已按 AD-043 改值并守卫实跑 PASS；最小 0.0889）；身份色两两 ≥ 0.048（守卫实跑最小 0.0616）；`band-1..5` 对 `danger` / `ok` / `primary` ≥ 0.048 | 见左 |
| R10 | 图形与图标 | `text-2` on `bg` / `surface`；`primary-deep` on `bg` / `surface` / `tag-bg`（含键盘焦点环）；`text-disabled` on `surface-sunken`；`text-sub` on `surface`；`hint` on `surface-note`；`danger` on `surface` | 对比度 ≥ 3 |
| R11 | 日期选择器禁用前景 | 不透明 `text-disabled` on `surface`（day / year / today 的 disabled 统一映射） | 对比度 ≥ 4.5 |

### 5.2 组件例外（只列样本，不判定）

| 编号 | 组合 | 为什么不判定 |
| --- | --- | --- |
| X1 | `accent-planned` on `accent-planned-bg` | 浅色 1.42:1 是既有缺陷（简报卡图标位）；冻结资产，B 改用品牌徽章后不再使用 |
| X2 | `primary-deep` on `primary` | 被否决的候选：选中 chip 的勾若用 `primary-deep`，压在 `primary` 上几乎不可见（R4 的由来） |
| X3 | `line` / `line-2` / `line-warn` / `line-disabled` / `line-mark-warn` on `surface` | 装饰线，不作文字 / 图形 / 控件边界 |
| X4 | `text-2` on `surface-sunken` | 图标钮压在置灰面上只报告，不判定 |
| X5 | `primary` on `bg` / `surface` | 参考值：深色 `primary` on `surface` 仅 3.58，故焦点环固定用 `primary-deep` |
| X6 | `chart-art`、`band-1..5` on `surface` | 装饰图形 / 中性色阶，不作文字或图形 |
| X7 | 深色 `chart-text` on `danger` / `warn` | 深色是亮字，B 规定不作实底 |
| X8 | Material 3 日期选择器默认禁用前景（`text` / `text-sub` / `primary` 的 38% 叠在 `surface` 上） | 框架默认透明映射，预期不达 4.5；B 用 R11 的不透明映射覆盖，样本只用于说明为什么必须覆盖 |

### 5.3 计算样本（`tool/check_contrast.dart` 实算，守卫每次运行都会重算）

下表是 2026-12-02-b-2 真源的实算值（浅 / 深），只作阅读锚点；**判定以守卫运行结果为准**。AD-043 后对比度守卫：判定项 582、失败 0、待裁决 0、不判定 44；CLI exit 0。2026-12-02 完整 `npm run check` exit 0：Flutter analyze 无问题、串行 Flutter tests 1548/1548、令牌逐名逐值一致、裸色 0 违规、design-spec 引用守卫通过。画面与真机仍未验证。

| 规则 | 样本 | 浅色 | 深色 | 阈值 |
| --- | --- | --- | --- | --- |
| R1 | 全部 121 组的最差：浅 `hint` on `surface-sunken`；深 `text-disabled` on `warn-bg` | 4.60 | 4.73 | ≥ 4.5 |
| R2 | 全部 55 组的最差：浅 `line-danger` on `surface-sunken`；深 `line-input` on `warn-bg` | 3.48 | 4.45 | ≥ 3 |
| R3 / R4 | `chart-text` on `primary` | 5.17 | 4.56 | ≥ 4.5 |
| R3 | `chart-text` on `danger`（浅色未读角标） | 6.54 | —（深色为亮字，X7） | ≥ 4.5 |
| R3 | `chart-text` on `warn`（仅核算，不作实底） | 6.68 | —（同上） | ≥ 4.5 |
| R5 | `danger` on `danger-bg` | 5.32 | 7.69 | ≥ 4.5 |
| R5 | `warn` on `warn-bg` | 5.76 | 7.61 | ≥ 4.5 |
| R5 | `ok` on `ok-bg` | 5.55 | 7.43 | ≥ 4.5 |
| R5 | `hint` on `surface-note` | 5.76 | 8.40 | ≥ 4.5 |
| R5 | `label-fg` on `label-bg` | 6.30 | 7.98 | ≥ 4.5 |
| R5 | `text-disabled` on `surface-sunken` | 4.73 | 7.12 | ≥ 4.5 |
| R6 | 全部 14 组的最差：浅 `accent-2` on `accent-bg-2`；深 `accent-6` on `accent-bg-6` | 3.90 | 4.20 | ≥ 3 |
| R7 | `surface` 相对亮度 − `surface-sunken` 相对亮度 | 0.1878 | 0.0041 | > 0 |
| R7 | `surface-sunken` ↔ `surface` | 5.98 ΔE00 | 2.16 ΔE00 | ≥ 2 |
| R8 | `text-sub` ↔ `text-disabled` | 3.55 ΔE00 | 4.72 ΔE00 | ≥ 2 |
| R9 | `bg` ↔ `surface` | 4.09 ΔE00 | 4.08 ΔE00 | ≥ 3 |
| R9 | `surface` ↔ `surface-2` | 2.94 ΔE00 | 3.59 ΔE00 | ≥ 2.5 |
| R9 | `tag-bg` ↔ `label-bg` / `tag-bg` ↔ `surface` | 4.61 / 5.31 ΔE00 | 9.04 / 10.72 ΔE00 | ≥ 3 |
| R9 | `primary` ↔ `primary-deep` | 13.19 ΔE00 | 23.73 ΔE00 | ≥ 3 |
| R9 | `danger-bg` ↔ `ok-bg` | 21.14 ΔE00 | 37.85 ΔE00 | ≥ 3 |
| R9 | `label-bg` ↔ `surface` / `track-bg` ↔ `surface` | 4.13 / 3.45 ΔE00 | 5.81 / 4.17 ΔE00 | ≥ 3 |
| R9 | `surface-note` ↔ `surface` / `danger-bg` ↔ `surface` / `ok-bg` ↔ `surface` | 9.59 / 11.93 / 12.88 ΔE00 | 10.06 / 23.72 / 20.11 ΔE00 | ≥ 3 |
| R9 | `text-2` ↔ `text-sub` | 7.80 ΔE00 | 8.96 ΔE00 | ≥ 3 |
| R9 | V11 最小：浅 `surface-note` ↔ `warn-bg`；深 `surface-note` ↔ `label-bg` | **0.0286 ΔEok**（余量很薄） | 0.0556 ΔEok | ≥ 0.028 |
| R9 | 身份色 vs 主色 / 状态色，不含待裁决项的最小：浅 `accent-7` ↔ `ok`；深 `accent-2` ↔ `ok` | 0.0889 ΔEok | 0.1316 ΔEok | ≥ 0.085 |
| R9 | AD-043 已改值的两项（候选 B）：浅记账身份色 `accent-4` ↔ `warn`；深体重身份色 `accent-3` ↔ `primary` | **0.1673 ΔEok** | **0.1493 ΔEok** | ≥ 0.085（两项均 PASS） |
| R9 | 身份色两两最小：两主题均 `accent-1` ↔ `accent-7` | 0.0616 ΔEok | 0.1400 ΔEok | ≥ 0.048 |
| R9 | `band-1..5` vs 状态色最小：`band-5` ↔ `primary` | 0.2207 ΔEok | 0.1693 ΔEok | ≥ 0.048 |
| R10 | 全部 9 组的最差：`text-disabled` on `surface-sunken` | 4.73 | 7.12 | ≥ 3 |
| R11 | 不透明 `text-disabled` on `surface` | 5.93 | 6.66 | ≥ 4.5 |
| X8 | 框架默认禁用 day（`text` 38%）on `surface` | 2.35（不达标） | 3.24（不达标） | 仅样本 |
| X8 | 框架默认禁用 year（`text-sub` 38%）on `surface` | **1.82**（不达标） | **2.32**（不达标） | 仅样本 |
| X8 | 框架默认禁用 today（`primary` 38%）on `surface` | 1.70（不达标） | 1.56（不达标） | 仅样本 |
| X1 / X2 | `accent-planned` on `accent-planned-bg`；`primary-deep` on `primary` | 1.42 / 1.69 | 5.17 / 2.41 | 不判定 |
| X5 | `primary` on `bg` / `surface` | 5.03 / 4.56 | 4.04 / **3.58** | 不判定 |

**提案内部不一致与裁决记录**（以本节实算为准）：

1. 提案 §3.3 写日期选择器默认禁用年份对比度为「2.01 / 2.83」，其附录 A 与本守卫实算均为**浅 1.82 / 深 2.32**（混色 `#AEB5C0` / `#545964`）。本文件按实算值登记。
2. 提案实算脚本 `preview-b/contrast-b.mjs` 的 `dEok()` 第一步用了「OKLab → 线性 LMS」的反向矩阵（那不是 OKLab），距离系统性偏大，故其 OKLab 样本（如 V11 最小 0.0501、身份色 vs 状态色最小 0.0963）与「全部达标」的结论都建立在非标准口径上。本守卫按旧真源附录 A 的标准矩阵实算；原提案的两组近邻已按 AD-043 由用户选定候选 B 改值，当前浅色记账身份色 ↔ `warn`=0.1673、深色体重身份色 ↔ `primary`=0.1493，均超过 0.085。

## 6. 字阶与排版

字阶不计入 77 项令牌；工程载体是 `AppFontScale`（`app_tokens.dart`）。间距 `AppSpacing` sp1–sp8 = 4 / 8 / 12 / 16 / 20 / 24 / 28 / 32 不变。

| 级 | 字号 / 字重 / 行高 / 字距 | 衬线 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- |
| `display` | 34 / 700 / 1.2 / .01em | 否 | 值不变（工程内零引用） | B§4 数值不变；方向范围按 AD-042「衬线只留品牌字 CC Helper」执行 |
| `h1` | 22 / 700 / 1.30 / 0 | 否 | 页面标题（AppBar 标题） | B§4；方向范围按 AD-042「衬线只留品牌字 CC Helper」执行 |
| `h2` | 20 / 700 / 1.35 / .01em | 是 | **仅**品牌字「CC Helper」 | B§4（不变） |
| `h3` | 18 / 600 / 1.35 / 0 | 否 | 对象标题（详情头）、空态问候 | B§4；字距取 0 为工程定形；方向范围按 AD-042「衬线只留品牌字 CC Helper」执行 |
| `eyebrow` | 10 / 700 / 1.2 / .18em | 否 | 值不变 | B§4（不变） |
| `body` | 16 / 400 / 1.60 / 0 | 否 | 正文、气泡、字段值、设置行标题、列表行标题（行标题 500） | B§4 |
| `bodySmall` | 14 / 400 / 1.50 / 0 | 否 | 说明、字段标签、次文字、对话框范围行 | B§4 |
| `micro` | 12 / 500 / 1.40 / 0 | 否 | 时间戳、胶囊、页脚、分组标题（分组标题 600） | B§4 |
| `action`（新增） | 13 / 600 / 1.2 / 0 | 否 | 结果卡 / 候选卡动作钮；不随 `bodySmall` 变大 | B§4 |
| `num` | 32 / 700 / 1.1 / 0 | 否 | 值不变 | B§4（不变） |
| `numLarge` | 44 / 700 / 1.0 / 0 | 否 | 值不变 | B§4（不变） |

排版规则：衬线只剩品牌字「CC Helper」一处（AD-042 已明确授权按 B 字体范围实施；无回退为页标题启用衬线的开关）；数字一律 tabular；字重只做对比（700 标题与结果卡摘要、600 对象标题 / 分组标题 / 动作钮 / 选中 chip、500 micro 与行标题、400 正文）；中英文混排沿系统字体（`sansStack`，Android 落到 Noto Sans CJK），不内置、不下载字体。

## 7. 形状、描边与阴影

- 描边宽只有 1dp 与 2dp（焦点环 / 聚焦错误）；唯一例外是既有通知落点高亮 1.5dp。受管描边统一 `line-input` / `line-btn` / `line-check` / `line-mark` 同值；未选 chip 走 `line-input`，不用 `line-2` 当控件边界。
- 结果卡模块徽章保留 1dp 身份色描边（`accent-N` on `accent-bg-N`，R6 ≥ 3）；回到最新浮钮加 1dp `line` 内描边。
- 卡片体系零投影；投影只给浮层（`shadow-float`、`shadow-e2`）。**V5 在 Android 范围内改写为**：阴影基色一律冷墨 `(24,39,77)`，深色黑基。**V3 在 Android 范围内改写为**：浅色卡片不得亮于页面底——卡片 = `surface` 色阶面，与页面 ΔE00 ≥ 3（R9）。
- 留白：页面左右 16、页顶 8、页底 32；卡片内边距纵 12 × 横 16；页面留白永远是 4 的倍数；同一屏最多三层色阶，第四层只用描边或文字；置灰 / 凹陷是唯一的第四层，且永远比容器更暗（两套主题一致）。

## 8. 主题层映射契约（`lib/theme/app_theme.dart`）

工程实际用到的 Material 组件主题按下表取值；表中**不出现任何色值**，全部经 `AppTokenSet` 按令牌名取。页面源码不得绕过主题写裸色值（`tool/scan_bare_colors.dart`）。

| 主题字段 | 取值（令牌名 / 规则） |
| --- | --- |
| `colorScheme` 主色族 | `primary` / `chart-text` / `tag-bg` / `primary-deep`（primary / onPrimary / primaryContainer / onPrimaryContainer） |
| `colorScheme` 次级族与第三族 | 与主色族同值，不引入 seed 派生色；`secondaryContainer` = `label-bg`、`onSecondaryContainer` = `label-fg` |
| `colorScheme` 错误族 | `danger` / `chart-text` / `danger-bg` / `danger-deep` |
| `colorScheme` 面族 | `surface`；`onSurface` = `text`；`onSurfaceVariant` = `text-sub`；`surfaceDim` = `surface-sunken`；`surfaceBright` = `surface`；`surfaceContainerLowest` = `bg`；`surfaceContainerLow` = `surface-2`；`surfaceContainer` = `surface`；`surfaceContainerHigh` = `surface`；`surfaceContainerHighest` = `surface-2` |
| `colorScheme` 其它 | `outline` = `line-input`；`outlineVariant` = `line`；`inverseSurface` = `text`、`onInverseSurface` = `bg`、`inversePrimary` = `primary-deep` |
| `ThemeData` 基色 | `scaffoldBackgroundColor` / `canvasColor` = `bg`；`cardColor` = `surface`；`dividerColor` = `line`；`disabledColor` = `text-disabled`；`hintColor` = `text-sub`；`splashColor` / `highlightColor` = `mask`；`shadowColor` = `shadow-e2` 的色基与 α；`focusColor` = `primary-deep` 12%；`hoverColor` = `primary-deep` 8% |
| `textSelectionTheme` | 光标与选择柄 = `primary-deep`；选区 = `primary` 40% |
| `textTheme` | `bodyLarge` = `body`(`text`)；`bodyMedium` = `bodySmall`(`text-sub`)；`titleLarge` = `h1`(`text`)；`titleMedium` = `h3`(`text`)；`labelLarge` = `action`(`primary-deep`)；`labelSmall` = `micro`(`label-fg`) |
| `appBarTheme` | 底 `bg`；前景（动作图标）`text-2`；`titleTextStyle` = `h1`(`text`)；elevation 与 scrolledUnderElevation 均 0；`titleSpacing` 16；`toolbarHeight` 56 |
| `cardTheme` | 底 `surface`；圆角 `r-xl`；**无边框**；elevation 0 |
| `dialogTheme` | 底 `surface`；圆角 `r-lg`；**无边框**；elevation 6 ＋ `shadowColor` 取 `shadow-e2`；`titleTextStyle` 18/700 `text`；`contentTextStyle` = `bodySmall`(`text-sub`)；`barrierColor` = `mask-strong`；宽 min(360dp, 屏宽 − 32dp) |
| `bottomSheetTheme` | 底 `surface`；`modalBarrierColor` = `mask`；顶角 `r-xl`；**无边框**；elevation 0；拖动柄色 `line-input`、尺寸 32 × 4（是否显示由调用处决定） |
| `inputDecorationTheme` | 填充 `surface`（禁用 `surface-sunken`）；hint 与标签 `text-sub`（禁用 `text-disabled`；聚焦 `primary-deep`；错误 `danger`）；静息描边 `line-input` 1dp、聚焦 `primary-deep` 2dp、错误 `line-danger` 1dp、聚焦错误 `danger` 2dp、禁用 `line-disabled` 1dp；圆角 `r-md` |
| 按钮主题（Text / Filled / Elevated / Outlined / Icon） | 形状 `r-pill`；最小 44 × 44；elevation 恒 0；文字 `bodySmall` 600。文字钮 / 图标钮前景 `primary-deep` / `text-2`（图标钮）；主按钮底 `primary` ＋ 前景 `chart-text`；次级钮底 `surface` ＋ 前景 `text` ＋ 1dp `line-btn`；禁用：底 `surface-sunken`、前景 `text-disabled`、描边 `line-disabled`；键盘焦点 = 2dp `primary-deep` 描边 |
| `chipTheme` | 选中：底 `primary` ＋ `chart-text` 600 字 ＋ 勾 `chart-text` ＋ 无描边；未选：底 `surface` ＋ `text-2` ＋ 1dp `line-input`；禁用：底 `surface-sunken` ＋ `text-disabled` ＋ 1dp `line-disabled`；形状 `r-pill` |
| `switchTheme` | 开：轨 `primary`、滑块 `chart-text`；关：轨 `surface-sunken`、1dp `line` 描边、滑块 `text-2`；禁用：轨 `surface-sunken`、描边 `line-disabled`、滑块 `text-disabled` |
| `datePickerTheme` | 面 `surface`、圆角 `r-lg`、elevation 6 ＋ `shadow-e2` 色；day / year / today 前景：`selected` → `chart-text`（`selected` 与 `disabled` 并存时仍优先 `selected`）、未选中的 `disabled` → **不透明** `text-disabled`、其余 → `text` / `text-sub`（年份）/ `primary-deep`（当前日）；选中底 `primary`；当前日 2dp `primary-deep` 描边；月份切换 / 取消 / 确认用 `primary-deep` |
| `timePickerTheme` | 面 `surface`、圆角 `r-lg`、elevation 6 ＋ `shadow-e2` 色；时 / 分选中 `tag-bg` ＋ `primary-deep`、未选 `surface-2` ＋ `text`；AM / PM 选中 `tag-bg` ＋ `primary-deep`、未选透明 ＋ `text-sub`、描边 `line-input`；表盘 `surface-2` 底、`primary` 指针、选中数字 `chart-text`；输入框 hint 不透明 `text-sub`。**不设 disabled 分支**（锁定依赖默认源码无此状态，不虚构） |
| `popupMenuTheme` | 底 `surface`；圆角 `r-lg`；elevation 6 ＋ `shadow-e2` 色；文字 `body`(`text`) |
| `snackBarTheme` | 底 `text`；文字 `bodySmall`(`bg`)；动作字 `bg`；elevation 6 ＋ `shadow-e2` 色。错误变体（`danger-bg` ＋ `danger-deep`）由调用处覆盖 |
| `listTileTheme` | 标题 `body`(`text`)；副标题 `bodySmall`(`text-sub`)；图标 `text-2`；最小高 56 |
| `expansionTileTheme` | 图标 `text-2`；文字 `text` |

## 9. 工程候选清单（待用户裁决）

以下条目中未明确标为已裁决的候选**不是用户确认值**。方向已由 AD-042 授权；C1 字体范围与 AD-043 已裁决的 C9 两项除外，其余是提案未给出或前后不一致的点，由工程按最贴近提案的方向定形并列出供裁决。

| 编号 | 候选内容 | 为什么是候选 | 回退 / 备选 |
| --- | --- | --- | --- |
| C1 | **已由 AD-042 明确授权**衬线只留品牌字「CC Helper」：`display`、`h1`、`h3` 用无衬线（§6，已实施；`display` 字号等规格值不变） | 提案 §4 / §12.0 / §13-13 将其列为产品级后果、要求产品裁决；AD-042 原文明确包含 B 字体范围「衬线只留品牌字 CC Helper」，本项由此消除授权前置候选 | 不提供回退；再次改衬线范围需新的明确授权 |
| C2 | `bg-grad` / `primary-grad` 的 CSS 串形态（§4） | 提案只给色停写法；「停用为平涂」本身是提案给的 | 若重新启用渐变，改两行值并重跑守卫 |
| C3 | `h3` 字距取 0 | 提案只写「18/600 无衬线 1.35」，未写字距；按 `h1`「字距 0」同向定形 | 改 `AppFontScale.h3.letterSpacing` |
| C4 | 对话框 elevation = 6，`shadowColor` 取 `shadow-e2` 的色基与 α（§8） | Material 的 elevation 投影只能整体换色，无法逐值复现 `0 4px 16px`；6 是锁定依赖的 M3 对话框默认值 | 调 `app_theme.dart` 的 `_overlayElevation` |
| C5 | 日期选择器当前日 = 2dp `primary-deep` 描边 ＋ `primary-deep` 文字；时间选择器时 / 分与 AM / PM 选中态 = `tag-bg` ＋ `primary-deep`（§8） | 提案只规定日期选择器的禁用前景映射，未规定当前日样式与时间选择器配色 | 改 `app_theme.dart` 对应字段 |
| C6 | 图标钮主题前景改 `text-2`、次级钮（OutlinedButton）改 `surface` ＋ `text` ＋ `line-btn`（§8） | 提案 §7.8 给出；现行主题是 `primary-deep`。页面内显式写了颜色的图标钮不受影响 | — |
| C7 | 对话框宽 min(360dp, 屏宽 − 32dp) 进主题层（§8） | 提案 §7.12 给出尺寸，但没说放主题还是调用处；放进主题层 8 处 `showDialog` 一次生效 | 从 `dialogTheme` 移除 `constraints` / `insetPadding` |
| C8 | 开关禁用态、SnackBar 动作字、菜单与列表磁贴的字号映射（§8） | 提案未覆盖这些状态的取值 | 改 `app_theme.dart` 对应字段 |
| C9 | **已裁决并关闭（AD-043）**。浅记账身份色 `accent-4`=`#66658E` ↔ `warn`，标准 OKLab=**0.1673**；深体重身份色 `accent-3`=`#9E7DCC` ↔ `primary`，标准 OKLab=**0.1493**；均 ≥ 0.085 | 用户明确选择两个候选 B；只解冻上述两个主题槽位，其他身份色与令牌不变。对比度守卫实跑，两组均 PASS，无 PENDING | 已验证；R9 阈值未改

## 10. 原生兜底色对照（不受守卫覆盖）

Android 原生层（Kotlin / 资源 XML）里手工写死的色值**不在** `check_tokens` 与裸色守卫的覆盖范围内，改令牌后必须手工同步。按 AD-042 ⑧，原生文件本轮冻结、未改；下表登记应同步成的值与现状。

| 位置 | 键 | 应同步为（浅 / 深） | 现状（2026-12-02 核对） |
| --- | --- | --- | --- |
| `cc_helper_app/android/.../CcWidgetProvider.kt`（小组件兜底色 6 个） | `surface` | `surface`：`#ECF1FA` / `#1C2029` | 仍是方向 B 之前的旧值，未同步 |
| 同上 | `text` | `text`：`#151922` / `#EEF1F6` | 同上 |
| 同上 | `textSub` | `text-sub`：`#4A5262` / `#AFB6C3` | 同上 |
| 同上 | `line` | `line`：`#C5CCDA` / `#353B48` | 同上 |
| 同上 | `danger` | `danger`：`#B3261E` / `#FFB4AB` | 同上 |
| 同上 | `ok` | `ok`：`#176A41` / `#7FDBA1` | 同上 |
| 启动页 `launch_background.xml`、`styles.xml` | 窗口背景等 | 应取 `bg`：`#FBFCFE` / `#12141A` | 冻结，未改。2026-12-02 核对源码：`drawable/launch_background.xml` 取 `@android:color/white`，`values-night/` 下只有 `styles.xml`、没有 `drawable-night` 覆盖，所以启动窗口背景在浅、深两主题都是纯白（深色与 `bg` 明显不一致）；`NormalTheme` 取 `?android:colorBackground` 跟随系统。需另行授权解冻 |

小组件运行时的 6 个色键由 Flutter 侧按令牌下发（`tokens.raw(...)`），会随令牌自动变；兜底色只在投影不可用时露出。6 个兜底色现状（`CcWidgetProvider.kt:150–155`）：`#fffdfa` / `#29251f` / `#6a635a` / `#ded5c8` / `#a5463d` / `#436d54`，仍是方向 B 之前的暖纸值。`res/` 下其余手写色值只有 `ic_notification.xml` 的 `#FFFFFFFF`（纯白，与两主题恒白令牌一致，无需改）。

## 11. 变更记录

| 版本 | 日期 | 变更 | 依据 / 验证边界 |
| --- | --- | --- | --- |
| 2026-12-02-b-2 | 2026-12-02 | AD-043 采纳浅色记账候选 B `#66658E` 与深色体重候选 B `#9E7DCC`；无 PENDING，R9 阈值 0.085 不变 | 用户明确选择候选 B。验证：令牌 77 项逐名逐值 PASS；对比度 582 判定项、0 FAIL、0 PENDING，CLI exit 0；裸色守卫 0 违规；design-spec 引用守卫 PASS；完整 `npm run check` exit 0，analyze 无问题、串行 Flutter tests 1548/1548。真机 / widget 渲染未验证 |
| 2026-12-02-b-1 | 2026-12-02 | 首版：按方向 B 建立 Android 唯一设计真源——59 个颜色令牌（55 基础色 + 4 身份色）＋ 18 个非颜色令牌 = 77 项，令牌名一个不改、不新增、不删除。相对旧真源（原型 `design-tokens.md`）改值：颜色浅色 40 个、深色 39 个（身份色 16 个与 `chart-text` 两主题不变，深色 `line-mark-warn` 亦不变）；非颜色浅色 13 个、深色 3 个（`r-xl` 22 → 28；两条渐变停用为平涂；浅色 8 条阴影与 2 条遮罩换冷墨色基）。字阶按 B §4（新增 `action`；`display` 衬线标记按 AD-042 原文「衬线只留品牌字 CC Helper」执行，数值规格不变）。登记 §5 不变量与实算样本、§8 主题映射契约、§9 工程候选（C1 已确认；C9 当时待裁决，后由 AD-043 关闭） | AD-042；值来源 B 提案 §3 / §4。该版守卫结果属历史；画面 / 真机 / widget 渲染未验证 |

## 9. 录音浮层增量（2026-12-05）

用户明确要求按住说话时展示蓝青渐变光晕、白色短柱波形及“松手发送，上移取消”。仅为该录音态增加两项基础色，不改现有页面色板。顶部透明融入当前背景；文字必须落在不透明的 voice-glow-blue 区域，chart-text 与其对比度不低于 4.5，亮青只用于装饰。波形为录音节奏动画，不代表测得音量；系统减少动态效果时静止。录音浮层不改变原输入手势区域，松手或取消立即收起。
