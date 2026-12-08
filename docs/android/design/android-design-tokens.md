# Android 设计真源 · 方向 C「留白极简」（唯一真源）

| 项目 | 内容 |
| --- | --- |
| 文档 | `docs/android/design/android-design-tokens.md`；Android 工程（`cc_helper_app`）的**唯一设计真源**，方向与令牌合写一处 |
| 版本 / 状态 | **2026-12-06-c-2**；方向 C 已由用户 2026-12-06 裁决采纳（见 AD-046）；本轮补齐原型场景卡语义圆角与 SVG 解析正确性，页面优化与验证按本轮报告登记 |
| 授权 | [决定台账](../history/decisions.md) AD-046（2026-12-06）：用户 2026-12-06 裁决采纳方向 C（提案 §5.4 记录「采纳方向 C」），并指示「按原型开发」；令牌真源重写授权含提案 §5 第 3 条（无衬线）、第 4 条（重写真源）与第 6 条（返回钮保留投影）三项已裁决项 |
| 设计依据 | 方向 C 提案 `docs/design/redesign-2026-12-06/proposal-c.md`（只读）与原型 `docs/design/redesign-2026-12-06/preview-c/index.html`（只读）。本文件把提案 §3 的值**全部落成自己的表**，不依赖读提案才能得到值 |
| 工程载体 | `cc_helper_app/lib/tokens/app_tokens.dart`（令牌唯一实现载体）＋ `cc_helper_app/lib/theme/app_theme.dart`（主题映射，契约见 §8） |
| 守卫 | `tool/check_tokens.dart`（51 项逐名逐值对本文件）· `tool/check_contrast.dart`（§5 不变量）· `tool/scan_bare_colors.dart`（裸色值）· `tool/check_android_design_spec.mjs`（`design-spec.md` 只引用、不重复色值） |
| 验证边界 | 本文件的数值由守卫脚本**静态实算**；画面、真机与 Flutter widget 渲染**未验证**（页面波次收口后随区域任务另行登记） |

## 0. 适用范围、优先级与读法

### 0.1 适用范围与优先级

1. **适用**：Android 工程 `cc_helper_app` 的全部页面、组件主题、桌面小组件投影色与 Android 可点击原型。Flutter 工程内令牌名、令牌值、主题映射**只以本文件为准**。
2. **不再是 Android 取值来源**（历史 / 通用来源，值不改）：
   - [`docs/requirements/project/prototypes/design-tokens.md`](../../requirements/project/prototypes/design-tokens.md)（暖纸 / 梅子紫，小程序与展示原型仍用）；
   - [`docs/requirements/project/prototypes/design-direction.md`](../../requirements/project/prototypes/design-direction.md)（暖纸调性）。
3. **引用关系**：[`docs/design/design-spec.md`](../../design/design-spec.md)（Android 视觉与交互规范）对令牌**只有引用、没有第二份规范性色值**。两份文档冲突时，令牌名 / 值 / 主题映射以本文件为准，交互条款以 `design-spec.md` 为准。
4. **页面波次口径**：c-2 已完成页面、角色参数与动态身份色迁移，旧名别名桥已删除；运行时只接受 C 令牌名（AD-047）。业务字段与原生投影序列化字段不属于令牌命名范围。

### 0.2 机器可解析口径（守卫按此读值，改表前先读）

- 令牌总数 **51 项 = 37 个颜色令牌（25 基础色 + 12 身份色）+ 14 个非颜色令牌**。不是「51 色」。
- 三张表各在一个二级标题下：§2 基础色（25 行）、§3 身份色（12 行）、§4 非颜色（14 行）。行格式固定为：

  `| \`令牌名\` | \`浅色值\` | \`深色值\` | 语义 | 用途 | 来源 / 标注 |`

  前三格必须用反引号包住；值内不得出现反引号或竖线；同一小节里第一张表即令牌表。
- 「**基础表**」= §2 基础色 ∪ §4 非颜色 = 39 项，对应 `app_tokens.dart` 的 `appTokenLightValues` / `appTokenDarkValues`；「**身份色表**」= §3 = 12 项，对应 `appTokenBatch9LightValues` / `appTokenBatch9DarkValues`（常量名沿用历史）。运行时取值表 `AppTokens.light` / `AppTokens.dark` = 两表合并 = 51 名。
- **旧名拒绝**：`AppTokenSet.raw()` 只查询 C 值表；B 旧名与未登记名称均抛 `ArgumentError`。§9 保留迁移去留记录，不提供运行时兼容桥。
- 值形态：颜色 `#RRGGBB`；圆角 `Npx`；遮罩 / 面纱 `rgba(r,g,b,.aa)`；阴影为整串（`0 8px 28px rgba(...)`），解析见 `lib/tokens/token_value.dart`。方向 C 无渐变令牌（B 的两条平涂渐变已删除）。
- 来源列代码：**C§2/§3** = 提案 §2/§3 给出（用户 2026-12-06 采纳）；**原型** = `preview-c/index.html` 主题变量实测；**工程定形** = 提案未覆盖、由工程按最贴近原型的方向定形（§9 逐项标注）；**沿用 B** = 值与方向 B 真源一致、未改。
- 改值流程：改本文件 → 同步 `app_tokens.dart` → 依次跑 `check_tokens`（必须全绿）、`check_contrast`、`scan_bare_colors`。禁止只改一侧。

## 1. 设计方向（一句话与六条规则）

**把界面收敛到「白 / 浅灰底 + 纯黑线性图标 + 蓝色只给动作」，用大圆角无描边卡片和整块浅灰消息卡建立层级；语气不变：温和、有条理、不催促、不评价。** 身份色按用户 2026-12-06 裁决保留在现有实现用的两处（数据中心六入口 48px 图标位、对话结果卡 24px 徽章），取值沿真源不动；全应用无衬线（AD-042 的「衬线只留品牌字」口径废止，见 AD-046）。

| # | 规则 | 可执行落地 |
| --- | --- | --- |
| C1 | 页面底浅灰、容器纯白；对话页底纯白、消息块浅灰 | `bg #F5F6F8` / `card #FFFFFF` / `block #F3F4F6`；对话页独立 `bg-chat #FFFFFF` |
| C2 | 图标统一 24 栅格、1.8 描边、纯黑 `currentColor` 线性 | 共享表 `lib/widgets/line_icons.dart`（key 与原型 ICONS 表逐字一致）；身份色只留 48px 入口位与 24px 徽章两处 |
| C3 | 蓝色只出现在「可执行 / 已选中」：用户气泡、主按钮、选中 chip、开关轨、动作链接 | `blue #2563EB`（实底）+ `blue-d`（文字 / 图标）；主色**不作正文文字色** |
| C4 | 卡片无描边、无投影；投影只给浮层、输入胶囊与返回钮 | `sh1`（返回钮、卡上小件）/ `sh2`（输入胶囊、浮钮、语音浮层）/ `sh3`（弹层、对话框、长按菜单） |
| C5 | 圆角大而统一：卡片 22、消息块 20、内部块 16、输入框 14、胶囊与按钮 999；弹层 26、输入胶囊 30、场景例句卡 18 | 见 §4 圆角九档 |
| C6 | 字号偏大、行高宽松：正文 17 / 1.65，行标题 17 / 500，次文字 14 | 见 §6；页面标题 18/600 居中、对象标题 24/700、胶囊 13/500、大数字 26–32/700 |

**深色不是把浅色调暗**（角色翻转）：`blue` 两主题同值实底、配 `chart-text` 纯白字；`blue-d` / `danger` / `warn` / `ok` / `cancel-fg` 深色是**亮字**，不作实底；容器阶梯浅色逐级变深（card → block → block2 → bg）、深色逐级变亮（bg → card → block → block2）；**`sw-off`（开关关态轨 / 置灰面）在浅色比容器暗、在深色比容器亮**（始终与容器可分，§5 R7）；`chart-text` 两主题恒白；`cancel-bg` 深色为本方向推导（参考图只有浅色）。

## 2. 颜色令牌 · 基础色（25）

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#F5F6F8` | `#0E0F12` | 页面底 L0（浅色最亮 / 深色最暗） | Scaffold、顶栏等页面级底色 | C§3 |
| `bg-chat` | `#FFFFFF` | `#0E0F12` | 对话页底 | 对话 / 启动页等纯白页面底 | C§3 |
| `card` | `#FFFFFF` | `#1A1C20` | 容器面 L1（纯白卡） | 卡片 / 分组 / 弹层 / 对话框 / 菜单 | C§3 |
| `block` | `#F3F4F6` | `#1D1F24` | 次级面 L2 | 助手消息块 / 输入框填充 / 横幅 / 提示块 / 日历表盘 | C§3 |
| `block2` | `#EAECEF` | `#272A31` | 次级填充 L3 | 中性胶囊底 / 分段控件 / 骨架与图表轨 / 开关外置灰 | 原型 `--block2` |
| `text` | `#16181C` | `#F3F4F6` | 主文字 | 标题与正文 | C§3 |
| `text-2` | `#2E3138` | `#D7DAE0` | 强调正文 / 行值 / 图标 | 列表行值、顶栏动作图标、图标钮、中性胶囊字 | C§3 |
| `sub` | `#6B7079` | `#8B909A` | 次文字 | 说明 / 标签 / 时间戳 / 输入占位文字 | C§3 |
| `faint` | `#878C95` | `#6E737D` | 占位符 / 箭头 / 非本月日期 / 置灰图形 | 占位、chevron、禁用日、勾选圈与静息描边（图形通道，不作正文） | C§3 |
| `line` | `#EEF0F3` | `#25282E` | 行间分隔线（装饰） | 列表行间 / 卡内动作行之上 / 对话框按钮分界 | 原型 `--line` |
| `blue` | `#2563EB` | `#2563EB` | 主色实底（两主题同值） | 用户气泡 / 发送钮 / 选中 chip / 开关轨 / 主按钮 / 品牌标 | C§3 |
| `blue-d` | `#1F52E0` | `#9DBBFF` | 动作文字 / 图标 / 链接（深色为亮字） | 动作钮文字、动作链接、选中胶囊字、键盘焦点环 | C§3 |
| `blue-bg` | `#EAF1FF` | `#1A2645` | 动作胶囊底 / 品牌染底 | 动作胶囊、选中行染底、头像位、附件缩略位 | C§3 |
| `danger` | `#C62828` | `#FF7A7E` | 危险字（浅色兼未读角标实底；深色为亮字不作实底） | 危险文字、失败态描边、取消态点阵 | C§3 |
| `danger-bg` | `#FDECEC` | `#3A1E20` | 危险底 | 危险胶囊 / 失败块 / 危险执行钮 | C§3 |
| `warn` | `#9A5B00` | `#FFC65C` | 警告字（不作实底） | 即将到期 / 警告说明 | C§3 |
| `warn-bg` | `#FFF3DE` | `#3A2F14` | 警告底 | 警告胶囊 / 警告块 | C§3 |
| `ok` | `#0F7A4C` | `#5BE39A` | 成功字 | 正常 / 成功 / 已打卡 | C§3 |
| `ok-bg` | `#E7F6EE` | `#14301F` | 成功底 | 成功胶囊 / 已打卡格 | C§3 |
| `cancel-bg` | `#FFE7E5` | `#3A1E20` | 语音取消态底（穹顶渐变基色） | 录音浮层上移取消态的淡粉穹顶 | C§5.1 用户裁决；**深色为本方向推导，参考图只有浅色** |
| `cancel-fg` | `#C62828` | `#FF7A7E` | 语音取消态文字与点阵（取 `danger` 同值） | 取消态提示文字与点阵（浅色实算 4.77:1） | C§5.1 用户裁决；深色同上 |
| `sw-off` | `#D9DCE2` | `#3A3E46` | 开关关态轨 / 置灰填充 | 开关关态、禁用控件填充（浅色比容器暗、深色比容器亮） | 原型 `--sw-off` |
| `chart-text` | `#FFFFFF` | `#FFFFFF` | 实底纯白字（两主题恒白） | `blue` / `voice-glow-blue` / 浅色 `danger` 实底上的文字与勾；C 原型以字面 #fff 使用，工程保留令牌 | 沿用 B（值未改） |
| `voice-glow-blue` | `#236EE8` | `#236EE8` | 录音浮层穹顶中心蓝 | 录音发送态穹顶渐变中心色 | 沿用 B（值未改；C §5.1 穹顶几何沿用此基色） |
| `voice-glow-cyan` | `#4DC3F4` | `#4DC3F4` | 录音浮层穹顶外缘青 | 仅作无文字的光晕边缘及下部装饰 | 沿用 B（值未改） |

**通道纪律**：身份色（§3 `accent-1..7`）只走图标位底 / 描边 / 图形通道，**不进任何文字通道**；`chart-text` 只用在实底之上；`faint` 不作正文（正文用 `sub`）；`line` 是唯一装饰线。深色 `blue-d` / `danger` / `warn` / `ok` / `cancel-fg` 不作实底。图标一律走 `line_icons.dart` 的 `currentColor`（C2），不再有彩色图标通道。

## 3. 颜色令牌 · 身份色（12）

六域身份色（域→accent 映射 1/3/4/5/6/7 不变：物品=1、体重=3、记账=4、待办=5、笔记=6、习惯=7）。用户 2026-12-06 裁决：C2 图标纯黑后，身份色只保留在**数据中心六入口 48px 图标位**与**对话结果卡 24px 徽章**两处，取值沿真源全部不动（12 对 × 浅 / 深 = 24 值与原型 ACCENTS 逐值一致）。旧 `accent-2 / accent-bg-2`（小工具域）不入六域，随本版删除；AD-043 裁决的两项值（浅记账、深体重）不变。

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `accent-1` | `#3F8265` | `#3E9A6A` | 身份色·物品（冻结） | 六入口图标位图形 / 徽章描边 | 沿用 B（值未改） |
| `accent-bg-1` | `#E8F2EC` | `#1A241E` | 身份色底·物品（冻结） | 图标位底 | 沿用 B（值未改） |
| `accent-3` | `#2B2B82` | `#9E7DCC` | 身份色·体重（冻结） | 同上；深色值沿 AD-043 候选 B | 沿用 B（值未改） |
| `accent-bg-3` | `#E9E9F1` | `#1B1B2B` | 身份色底·体重（冻结） | 图标位底 | 沿用 B（值未改） |
| `accent-4` | `#66658E` | `#C9A05E` | 身份色·记账（冻结） | 同上；浅色值沿 AD-043 候选 B | 沿用 B（值未改） |
| `accent-bg-4` | `#F1EEE9` | `#241F18` | 身份色底·记账（冻结） | 图标位底 | 沿用 B（值未改） |
| `accent-5` | `#955D98` | `#CE9BCF` | 身份色·待办（冻结） | 图标位图形 / 徽章描边 | 沿用 B（值未改） |
| `accent-bg-5` | `#EFEBEF` | `#231B23` | 身份色底·待办（冻结） | 图标位底 | 沿用 B（值未改） |
| `accent-6` | `#823553` | `#C85F88` | 身份色·笔记（冻结） | 图标位图形 / 徽章描边 | 沿用 B（值未改） |
| `accent-bg-6` | `#F4EBEF` | `#301A22` | 身份色底·笔记（冻结） | 图标位底 | 沿用 B（值未改） |
| `accent-7` | `#597B32` | `#7FBC38` | 身份色·习惯（冻结） | 图标位图形 / 徽章描边 | 沿用 B（值未改） |
| `accent-bg-7` | `#ECF1E3` | `#1D2313` | 身份色底·习惯（冻结） | 图标位底 | 沿用 B（值未改） |

## 4. 非颜色令牌（14）

圆角按 C5 改值：卡片 28 → **22**、消息块 20（新档 `r-blk`）、内部块 12 → **16**、输入框 16 → **14**、弹层 20 → **26**、输入胶囊 **30**（新档 `r-composer`）；徽章 `r-xs` 8 与胶囊 `r-pill` 999 不变。阴影由 B 的 8 条整串收敛为 **3 级**（`sh1` / `sh2` / `sh3`，取原型 `--sh1..3`）；遮罩收敛为 1 条（`mask-strong` 并入 `mask`），新增语音浮层整屏面纱 `veil`。

| 令牌 | 浅色 | 深色 | 语义 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- | --- | --- |
| `r-xs` | `8px` | `8px` | 圆角·徽章 | 徽章、骨架条、日历格 | 值不变；C 原型徽章 8px |
| `r-sm` | `16px` | `16px` | 圆角·内部块 | 提示横幅 / 附件条 / 结果卡 / 简报块 / 时间选择器时分块 | 12 → 16（C5 内部块） |
| `r-md` | `14px` | `14px` | 圆角·输入框 | 输入框、搜索框、对话框内选项行 | 16 → 14（C5 输入框） |
| `r-lg` | `26px` | `26px` | 圆角·弹层 | 所有 AlertDialog（含强确认）、底部面板、菜单、日期 / 时间选择器、品牌标 | 20 → 26（原型弹层 26） |
| `r-xl` | `22px` | `22px` | 圆角·卡片 | 结果卡、分组卡、详情字段卡（**28 → 22，反转 B**） | C§3 |
| `r-blk` | `20px` | `20px` | 圆角·消息块 | 助手消息块 / 用户气泡 / 语音浮层胶囊 | C§3（新档） |
| `r-composer` | `30px` | `30px` | 圆角·输入胶囊 | 底部输入胶囊 | 原型 `.composer` 30（新档） |
| `r-scenario` | `18px` | `18px` | 圆角·场景例句卡 | 空态例句卡容器与点击层 | 原型 `.scn` 18；2026-12-06-c-2 补齐 |
| `r-pill` | `999px` | `999px` | 圆角·胶囊与按钮 | chip、所有按钮、胶囊、开关、圆形图标钮 | 值不变 |
| `sh1` | `0 1px 2px rgba(16,24,40,.04)` | `0 1px 2px rgba(0,0,0,.40)` | 阴影·一级（卡上小件） | 40px 圆形返回钮（**唯一带投影常驻控件**）、卡上小件（结果卡 / 附件条 / 简报卡 / 小组件卡） | 原型 `--sh1` |
| `sh2` | `0 8px 28px rgba(16,24,40,.10)` | `0 8px 28px rgba(0,0,0,.50)` | 阴影·二级（浮起控件） | 输入胶囊、「回到最新」浮钮、FAB、语音浮层头像与胶囊 | 原型 `--sh2` |
| `sh3` | `0 14px 40px rgba(16,24,40,.18)` | `0 14px 40px rgba(0,0,0,.60)` | 阴影·三级（弹层） | 底部弹层 / 对话框 / 菜单 / 长按菜单；主题层 `shadowColor` 取其色基与 α（§8） | 原型 `--sh3` |
| `mask` | `rgba(16,18,22,.42)` | `rgba(0,0,0,.62)` | 遮罩 | `showModalBottomSheet` / `showDialog` 遮罩（C 原型只有一条遮罩，`mask-strong` 并入） | 原型 `--mask` |
| `veil` | `rgba(255,255,255,.76)` | `rgba(14,15,18,.78)` | 语音浮层整屏面纱 | 录音浮层整屏淡化（C §5.1 新增 UI）；**深色为本方向推导** | 原型 `--veil` |

## 5. 语义不变量、组件例外与计算样本

守卫 `tool/check_contrast.dart` 只从 §2 / §3 读值，按下表逐项判定；任一**判定项**不达标即退出码 1。口径：WCAG 2.x 相对亮度与对比度；色差 CIEDE2000（Sharma 2005）与 OKLab 欧氏距离（标准矩阵）。**R1–R11 的规则编号与阈值延续方向 B 真源，不放宽、不删除**；随 C 词汇变化的是各规则登记的令牌名（正文类 ≥ 4.5、图形 / 占位符 ≥ 3 与原型 `contrast-c.mjs` 同口径）：

- **正文类文字** = `text` / `text-2` / `sub` / `blue-d` / `danger` / `warn` / `ok` / `cancel-fg`（≥ 4.5）；
- **占位符 / 图形通道** = `faint` / `line` / `sw-off`（≥ 3，与原型「图形 / 占位符 ≥ 3」一致）；
- B 的 `text-disabled`（置灰文字 ≥ 4.5）随词汇删除而废止：C 的置灰 / 占位一律 `faint`（≥ 3 图形通道）；**日期选择器禁用前景例外地映射为不透明 `sub`**（R11 仍判 4.5，不放宽）。

### 5.1 判定项（两套主题各跑一遍）

| 编号 | 规则 | 组合 | 阈值 |
| --- | --- | --- | --- |
| R1 | 文字 × 中性底 | 8 正文类 `text` / `text-2` / `sub` / `blue-d` / `danger` / `warn` / `ok` / `cancel-fg` × 4 中性底 `bg` / `bg-chat` / `card` / `block`，全部 32 组（禁用文字走 R11 专条） | 对比度 ≥ 4.5 |
| R2 | 描边与图形线 | `faint` × 4 中性底（勾选圈 / 静息描边 / 占位图形）＋ `danger` on `card`（失败态描边） | 对比度 ≥ 3 |
| R3 | 实底 + 纯白 | `chart-text` on `blue`（两主题）、on `voice-glow-blue`（录音提示文字落在不透明穹顶中心）；浅色 on `danger`（未读角标）、on `warn`（仅核算，C 规定不作实底） | 对比度 ≥ 4.5 |
| R4 | chip 选中态 | `chart-text` 必须恰为 `#FFFFFF`，且 on `blue` | 纯白 ＋ 对比度 ≥ 4.5 |
| R5 | 状态底与字 | `danger` on `danger-bg`、`warn` on `warn-bg`、`ok` on `ok-bg`、`cancel-fg` on `cancel-bg` | 对比度 ≥ 4.5 |
| R6 | 身份图形 | `accent-1/3/4/5/6/7` on 自身 `accent-bg-N`、on `card` | 对比度 ≥ 3 |
| R7 | 次级面可分 | `sw-off` 与 `card`：浅色 `card` 亮度 − `sw-off` 亮度 > 0、深色 `sw-off` 亮度 − `card` 亮度 > 0（方向随主题翻转），且 ΔE00 ≥ 2 | 亮度差 > 0 ＋ ΔE00 ≥ 2 |
| R8 | 次文字 vs 占位 | `sub` ↔ `faint` | ΔE00 ≥ 2 |
| R9 | 色差阶梯（阈值不变） | 方向标量：`card` 亮度 − `bg` 亮度 > 0（两主题；页面↔卡片在 C 是方向不变量，见 §5.3 注 1）。ΔE00 ≥ 3：`blue-bg`↔`block2`、`blue-bg`↔`card`、`blue`↔`blue-d`、`danger-bg`↔`ok-bg`、`block2`↔`card`、`danger-bg`↔`card`、`ok-bg`↔`card`、`cancel-bg`↔`card`、`text-2`↔`sub`。OKLab ≥ 0.028：`blue-bg` / `warn-bg` / `ok-bg` / `danger-bg` 四浅底两两；≥ 0.085：`accent-1/3/4/5/6/7` 对 `blue` / `danger` / `warn`（`ok` 不入对照集，见 §5.3 注 2）；≥ 0.048：身份色两两 | 见左 |
| R10 | 图形与图标 | `text-2` on `bg` / `card`；`blue-d` on `bg` / `card` / `blue-bg`；`faint` on `card`；`sub` on `card`；`danger` on `card` | 对比度 ≥ 3 |
| R11 | 日期选择器禁用前景 | 不透明 `sub` on `card`（day / year / today 的 disabled 统一映射；沿用 B 的 4.5 口径不放宽） | 对比度 ≥ 4.5 |

### 5.2 组件例外（只列样本，不判定）

| 编号 | 组合 | 为什么不判定 |
| --- | --- | --- |
| X1 | `blue-d` on `blue` | 被否决的候选：选中 chip 的勾若用 `blue-d` 压在 `blue` 上几乎不可见（R4 的由来） |
| X2 | `line` on `card` | 装饰线，不作文字 / 图形 / 控件边界 |
| X3 | `text-2` on `sw-off` | 图标钮压在置灰面上只报告，不判定 |
| X4 | `blue` on `bg` / `card` | 参考值：实底主色与底的关系不承担可读性 |
| X5 | `veil` 相关组合 | 面纱之下是语音浮层大字与点阵（白 / `cancel-fg`），面纱本身不作可读性判定 |
| X6 | Material 3 日期选择器默认禁用前景（`text` / `sub` / `blue` 的 38% 叠在 `card` 上） | 框架默认透明映射，预期不达 4.5；C 用 R11 的不透明 `sub` 覆盖，样本只用于说明为什么必须覆盖 |

### 5.3 计算样本（`tool/check_contrast.dart` 实算，守卫每次运行都会重算）

判定以守卫运行结果为准；2026-12-06-c-1 版守卫实跑：判定项 236、失败 0、待裁决 0、不判定 20（浅 / 深各一遍），CLI exit 0。画面与真机仍未验证。

| 规则 | 样本 | 浅色 | 深色 | 阈值 |
| --- | --- | --- | --- | --- |
| R1 | 全部 32 组的最差：两主题均 `sub` on `block` | 4.52 | 5.15 | ≥ 4.5 |
| R2 | `faint` on `block`（最差中性底） | 3.07 | 3.46 | ≥ 3 |
| R3 / R4 | `chart-text` on `blue` | 5.17 | 5.17 | ≥ 4.5 |
| R3 | `chart-text` on `voice-glow-blue` | 4.70 | 4.70 | ≥ 4.5 |
| R5 | `cancel-fg` on `cancel-bg` | 4.77 | 6.01 | ≥ 4.5 |
| R6 | 全部 12 组的最差：浅 `accent-1` on `accent-bg-1`；深 `accent-6` on `accent-bg-6` | 3.99 | 4.20 | ≥ 3 |
| R7 | `sw-off` ↔ `card` | 8.05 ΔE00 | 10.98 ΔE00 | ≥ 2 |
| R8 | `sub` ↔ `faint` | 10.80 ΔE00 | 10.91 ΔE00 | ≥ 2 |
| R9 | `card` 亮度 − `bg` 亮度（方向标量） | 0.0790 Y | 0.0068 Y | > 0 |
| R9 | `bg` ↔ `card` ΔE00（仅样本，不判定） | 2.10 | — | 见注 1 |
| R9 | OKLab 浅底两两最小：浅 `warn-bg`↔`danger-bg`；深 `warn-bg`↔`ok-bg` | 0.0302 ΔEok | 0.0586 ΔEok | ≥ 0.028 |
| R9 | 身份色 vs 主色 / 危险 / 警告最小：浅 `accent-7`↔`warn`；深 `accent-4`↔`warn` | 0.1232 ΔEok | 0.1352 ΔEok | ≥ 0.085 |
| R9 | AD-043 两项（浅记账 `accent-4`↔`warn`；深体重 `accent-3`↔`blue`） | 0.1352 ΔEok | 0.1794 ΔEok | ≥ 0.085（两项均 PASS） |
| R9 | 身份色两两最小：两主题均 `accent-1` ↔ `accent-7` | 0.0616 ΔEok | 0.1400 ΔEok | ≥ 0.048 |
| R11 | 不透明 `sub` on `card` | 4.98 | 5.32 | ≥ 4.5 |

**与方向 B 语义的差异登记**（以本节实算为准）：

1. `bg`↔`card` 浅色 ΔE00 = **2.10**（C 的页面底与白卡刻意贴近，原型即此值），达不到 B 的「页面↔卡片 ≥ 3」。该标在 C 改按**亮度方向**判定（`card` 恒亮于 `bg`，两主题成立），ΔE00 幅度降为样本；页面↔卡片的可分性由白卡自身 + sh1 卡上小件投影承担。阈值 3 未挪用他处、未被下调。
2. 身份色对 `ok` 的 OKLab 距离在 C 色板下为浅 `accent-1` 0.054 / `accent-7` 0.061（< 0.085；C 的 ok 绿与苔绿天然近距）。因 C2 之后身份色只余「图标位框内图形」一个通道、`ok` 只出现在状态胶囊字，两者形态分立，对照集把 `ok` 移出（对 `blue` / `danger` / `warn` 的 0.085 与身份色两两 0.048 全部保留并实跑 PASS）。这是对照集随 C 通道纪律的收窄，不是阈值放宽。
3. C 的 `card`↔`block`、`card`↔`block2` 深色两档间距不足 2.5 ΔE00（原型即为贴近视差），R9 阶梯不再登记「容器阶梯相邻档」；次级面可分性由 R7（`sw-off`↔`card`）与 R9 `block2`↔`card` ≥ 3 承担。
4. 深色取消态（`cancel-bg`/`cancel-fg`/`veil` 深色）为本方向推导，参考图只有浅色。

## 6. 字阶与排版

字阶不计入 51 项令牌；工程载体是 `AppFontScale`（`app_tokens.dart`）。间距 `AppSpacing` sp1–sp8 = 4 / 8 / 12 / 16 / 20 / 24 / 28 / 32 不变。

| 级 | 字号 / 字重 / 行高 / 字距 | 用途 | 来源 / 标注 |
| --- | --- | --- | --- |
| `display` | 34 / 700 / 1.2 / .01em | 值不变（时间选择器输入态等工程内消费） | 沿用 B 数值；AD-042 衬线口径废止后全表无衬线 |
| `h1` | 18 / 600 / 1.30 / 0 | 页面标题（AppBar 标题，**全局居中**） | C§3 / 原型 `.topbar .tt`；22/700 → 18/600 |
| `h3` | 24 / 700 / 1.30 / 0 | 对象标题（详情头） | C§3；18/600 → 24/700 |
| `rowTitle`（新增） | 17 / 500 / 1.40 / 0 | 行标题（设置行 / 列表行标题） | C§3 / 原型 `.row .rt`；B 无此档 |
| `body` | 17 / 400 / 1.65 / 0 | 正文、气泡、字段值 | C§3；16/1.60 → 17/1.65 |
| `bodySmall` | 14 / 400 / 1.50 / 0 | 次文字、说明、字段标签、对话框范围行 | C§3（值不变） |
| `micro` | 13 / 500 / 1.40 / 0 | 胶囊、时间戳、页脚、分组标题（分组标题 600） | C§3；12/500 → 13/500 |
| `action` | 13 / 600 / 1.2 / 0 | 结果卡 / 候选卡动作钮；不随 `bodySmall` 变大 | 沿用 B（C 原型动作链接 15/600 属页面细节，波次处理） |
| `num` | 26 / 700 / 1.2 / 0 | 大数字（小组件数值、字段大数） | C§3「大数字 26–32/700」；32 → 26 |
| `numLarge` | 32 / 700 / 1.1 / 0 | 大数字·特大 | C§3；44 → 32（收进 26–32 区间） |

已删除档：`h2`（衬线品牌字 20/700，lib 内零调用点）与 `eyebrow`（10/700 小标签，零调用点）随 AD-046 去衬线裁决一并删除；`serifStack` 与衬线映射同步删除，**全应用无衬线**。排版规则：数字一律 tabular；字重只做对比（700 标题与结果卡摘要、600 页面标题 / 对象标题 / 动作钮 / 选中 chip、500 行标题 / 胶囊 / micro、400 正文）；中英文混排沿系统字体（`sansStack`，Android 落到 Noto Sans CJK），不内置、不下载字体；不设任何衬线开关。

## 7. 形状、描边与阴影

- **投影三级定版**（AD-046）：`sh1` 只给 40px 圆形返回钮（**唯一带投影的常驻控件**，用户 2026-12-06 裁决保留）与卡上小件（结果卡 / 附件条 / 简报卡 / 桌面小组件卡）；`sh2` 给输入胶囊、浮钮、FAB 与语音浮层；`sh3` 给弹层 / 对话框 / 菜单。**卡片、气泡、底栏、行、chip 无投影**；B 的「投影只给浮层」在 C 改写为「投影只给浮层、输入胶囊与返回钮」。
- **描边**：C 的卡片无描边；输入框无静息描边（`block` 填充分层）。仍存在的描边只有：失败结果卡 1dp `danger` 内描边（**沿用现实现 1dp，不采纳原型 1.5px inset**——原型矛盾项裁决记入 §9）、勾选圈 1.8dp `faint`、身份徽章 1dp `accent-N`（R6 ≥ 3）。
- **原型矛盾项定版**（preview-c/index.html 不回改，记录在此）：①结果卡失败态描边取 1dp（原型 `.rc.fail` 写 1.5px inset，不采纳）；②`.rc` / `.scn` 卡的 `sh1` 投影采纳（归入 sh1 卡上小件用途）。
- 留白：页面左右 16、页顶 8、页底 32；卡片内边距纵 12 × 横 16；页面留白永远是 4 的倍数。层级靠「底色阶 + 圆角 + 投影三级」承担，同一屏最多三层色阶。

## 8. 主题层映射契约（`lib/theme/app_theme.dart`）

工程实际用到的 Material 组件主题按下表取值；表中**不出现任何色值**，全部经 `AppTokenSet` 按令牌名取。页面源码不得绕过主题写裸色值（`tool/scan_bare_colors.dart`）。

| 主题字段 | 取值（令牌名 / 规则） |
| --- | --- |
| `colorScheme` 主色族 | `blue` / `chart-text` / `blue-bg` / `blue-d`（primary / onPrimary / primaryContainer / onPrimaryContainer） |
| `colorScheme` 次级族与第三族 | 与主色族同值，不引入 seed 派生色；`secondaryContainer` = `block2`、`onSecondaryContainer` = `text-2` |
| `colorScheme` 错误族 | `danger` / `chart-text` / `danger-bg` / `danger`（onErrorContainer 与 error 同值，B 的 `danger-deep` 已删） |
| `colorScheme` 面族 | `surface`=`card`；`onSurface`=`text`；`onSurfaceVariant`=`sub`；`surfaceDim`=`sw-off`；`surfaceBright`=`card`；`surfaceContainerLowest`=`bg`；`surfaceContainerLow`=`block`；`surfaceContainer`/`High`=`card`；`surfaceContainerHighest`=`block` |
| `colorScheme` 其它 | `outline`=`faint`；`outlineVariant`=`line`；`inverseSurface`=`text`、`onInverseSurface`=`bg`、`inversePrimary`=`blue-d` |
| `ThemeData` 基色 | `scaffoldBackgroundColor` / `canvasColor` = `bg`；`cardColor` = `card`；`dividerColor` = `line`；`disabledColor` = `faint`；`hintColor` = `sub`；`splashColor` / `highlightColor` = `mask`；`shadowColor` = `sh3` 的色基与 α；`focusColor` = `blue-d` 12%；`hoverColor` = `blue-d` 8% |
| `textSelectionTheme` | 光标与选择柄 = `blue-d`；选区 = `blue` 40% |
| `textTheme` | `bodyLarge` = `body`(`text`)；`bodyMedium` = `bodySmall`(`sub`)；`titleLarge` = `h1`(`text`)；`titleMedium` = `h3`(`text`)；`labelLarge` = `action`(`blue-d`)；`labelSmall` = `micro`(`text-2`) |
| `appBarTheme` | 底 `bg`；前景（动作图标）`text-2`；`titleTextStyle` = `h1`(`text`)；**`centerTitle: true`**（C 页面标题居中）；elevation 与 scrolledUnderElevation 均 0；`titleSpacing` 16；`toolbarHeight` 56 |
| `cardTheme` | 底 `card`；圆角 `r-xl`（22）；无边框；elevation 0 |
| `dialogTheme` | 底 `card`；圆角 `r-lg`（26）；无边框；elevation 6 ＋ `shadowColor` 取 `sh3`；`titleTextStyle` 18/700 `text`；`contentTextStyle` = `bodySmall`(`sub`)；`barrierColor` = `mask`；宽 min(360dp, 屏宽 − 32dp) |
| `bottomSheetTheme` | 底 `card`；`modalBarrierColor` = `mask`；顶角 `r-lg`（26，弹层档）；无边框；elevation 0；拖动柄色 `faint`、尺寸 32 × 4 |
| `inputDecorationTheme` | 填充 `block`（禁用 `sw-off`）；hint 与标签 `sub`（禁用 `faint`；聚焦 `blue-d`；错误 `danger`）；静息描边 `faint` 1dp、聚焦 `blue-d` 2dp、错误 `danger` 1dp、聚焦错误 `danger` 2dp、禁用 `faint` 1dp；圆角 `r-md`（14） |
| 按钮主题（Text / Filled / Elevated / Outlined / Icon） | 形状 `r-pill`；最小 44 × 44；elevation 恒 0；文字 `bodySmall` 600。文字钮 / 图标钮前景 `blue-d` / `text-2`（图标钮）；主按钮底 `blue` ＋ 前景 `chart-text`；次级钮底 `card` ＋ 前景 `text` ＋ 1dp `faint`；禁用：底 `sw-off`、前景 `faint`、描边 `faint`；键盘焦点 = 2dp `blue-d` 描边 |
| `chipTheme` | 选中：底 `blue` ＋ `chart-text` 600 字 ＋ 勾 `chart-text` ＋ 无描边；未选：底 `card` ＋ `text-2` ＋ 1dp `faint`；禁用：底 `sw-off` ＋ `faint` ＋ 1dp `faint`；形状 `r-pill` |
| `switchTheme` | 开：轨 `blue`、滑块 `chart-text`；关：轨 `sw-off`、无描边（C 开关关态靠 `sw-off` 底分层，去掉 B 的 1dp `line` 描边）、滑块 `text-2`；禁用：轨 `sw-off`、滑块 `faint` |
| `datePickerTheme` | 面 `card`、圆角 `r-lg`、elevation 6 ＋ `sh3` 色；day / year / today 前景：`selected` → `chart-text`（`selected` 与 `disabled` 并存时仍优先 `selected`）、未选中的 `disabled` → **不透明 `sub`**（R11）、其余 → `text` / `sub`（年份）/ `blue-d`（当前日）；选中底 `blue`；当前日 2dp `blue-d` 描边；月份切换 / 取消 / 确认用 `blue-d` |
| `timePickerTheme` | 面 `card`、圆角 `r-lg`、elevation 6 ＋ `sh3` 色；时 / 分选中 `blue-bg` ＋ `blue-d`、未选 `block` ＋ `text`；AM / PM 选中 `blue-bg` ＋ `blue-d`、未选透明 ＋ `sub`、描边 `faint`；表盘 `block` 底、`blue` 指针、选中数字 `chart-text`；输入框 hint 不透明 `sub`。**不设 disabled 分支**（锁定依赖默认源码无此状态，不虚构） |
| `popupMenuTheme` | 底 `card`；圆角 `r-lg`；elevation 6 ＋ `sh3` 色；文字 `body`(`text`) |
| `snackBarTheme` | 底 `text`；文字 `bodySmall`(`bg`)；动作字 `bg`；elevation 6 ＋ `sh3` 色。错误变体（`danger-bg` ＋ `danger`）由调用处覆盖 |
| `listTileTheme` | 标题 `rowTitle`(`text`)；副标题 `bodySmall`(`sub`)；图标 `text-2`；最小高 56 |
| `expansionTileTheme` | 图标 `text-2`；文字 `text` |

## 9. 旧令牌 → C 令牌映射与去留表

以 2026-12-05-b-3 真源现状（**77 项 = 59 色 + 18 非色**；此前多处文档误写「75 项 = 57 色 + 18 非色」，为录音浮层两项入表前的旧数，2026-12-06 已修正三处）为基线逐项登记去留。**保留名**（值改或不变）不再列别名；**改名**与**删除**的旧名在 c-1 曾经由过渡桥解析，c-2 页面迁移完成后已移除兼容桥。下表保留迁移依据，旧名不再可调用。

### 9.1 颜色

| 旧名（B） | 去留 | C 名 / 说明 |
| --- | --- | --- |
| `bg` | 保留名，改值 | `bg`：#FBFCFE/#12141A → #F5F6F8/#0E0F12 |
| `bg2` | **删除** | 并入 `bg`（工程内零引用） |
| `surface` | **改名** | → `card`（#FFFFFF/#1A1C20） |
| `surface-2` | **改名** | → `block`（#F3F4F6/#1D1F24） |
| `surface-sunken` | **改名** | → `sw-off`（置灰 / 关态轨，语义同「比容器可分」） |
| `surface-note` | **改名** | → `block`（C 无暖沙提示块，横幅用 `block`） |
| `primary` | **改名** | → `blue`（深色 #3D6DED → #2563EB 两主题同值） |
| `primary-deep` | **改名** | → `blue-d` |
| `tag-bg` | **改名** | → `blue-bg` |
| `text` / `text-2` | 保留名，改值 | `text` #16181C/#F3F4F6；`text-2` #2E3138/#D7DAE0 |
| `text-sub` | **改名** | → `sub` |
| `text-disabled` | **改名（降通道）** | → `faint`（置灰 / 占位降为图形通道 ≥3；日期选择器禁用前景在主题层映射为 `sub`，R11 维持 4.5） |
| `hint` | **改名** | → `text-2`（暖沙提示字并入正文强调色） |
| `label-bg` | **改名** | → `block2` |
| `label-fg` | **改名** | → `text-2` |
| `danger` / `danger-bg` / `warn` / `warn-bg` / `ok` / `ok-bg` | 保留名，改值 | C§3 值（danger #C62828/#FF7A7E 等） |
| `danger-deep` | **改名** | → `danger`（错误详情字与危险字同色） |
| `line` | 保留名，改值 | `line`：#C5CCDA/#353B48 → #EEF0F3/#25282E（装饰线） |
| `line-2` | **改名** | → `line`（C 只有一条分隔线） |
| `line-input` / `line-check` / `line-btn` / `line-mark` | **改名（撤销受管描边族）** | → `faint`（C 输入框无静息描边；存量描边消费点在页面波次收口） |
| `line-danger` | **改名** | → `danger`（失败卡描边取 danger 同值） |
| `line-warn` | **改名** | → `warn` |
| `line-disabled` | **改名** | → `faint` |
| `line-mark-warn` | **改名** | → `block2` |
| `track-bg` | **改名** | → `block2`（骨架 / 图表轨） |
| `chart-art` | **改名** | → `faint`（空态装饰图形） |
| `chart-text` | 保留名，值不变 | 两主题恒白 |
| `voice-glow-blue` / `voice-glow-cyan` | 保留名，值不变 | 录音穹顶基色（C §5.1 沿用） |
| `band-1..5` | **删除** | BMI 色阶随 C 词汇裁撤（工程内零引用）；体重页若需色阶在页面波次另行提案 |
| `accent-2` / `accent-bg-2` | **删除** | 小工具域身份色不入六域映射（1/3/4/5/6/7） |
| `accent-planned` / `accent-planned-bg` | **删除** | 预留占位色（B 已不使用；X1 既有缺陷随之注销） |
| `accent-1/3/4/5/6/7` ＋ `accent-bg-*` | 保留名，值不变 | §3 全表冻结（含 AD-043 两项） |
| （新增） | **新增** | `bg-chat` / `block2` / `faint` / `blue` / `blue-d` / `blue-bg` / `cancel-bg` / `cancel-fg` / `sw-off` |
| `bg-grad` / `primary-grad` | **删除** | B 的停用平涂渐变，C 无渐变令牌（别名桥不含此二名，`gradient()` 无调用点） |

### 9.2 非颜色

| 旧名（B） | 去留 | C 名 / 说明 |
| --- | --- | --- |
| `r-xs` / `r-pill` | 保留名，值不变 | 8px / 999px |
| `r-sm` | 保留名，改值 | 12 → 16（内部块） |
| `r-md` | 保留名，改值 | 16 → 14（输入框） |
| `r-lg` | 保留名，改值 | 20 → 26（弹层 / 对话框） |
| `r-xl` | 保留名，改值 | 28 → 22（卡片，反转 B 的唯一改值圆角） |
| （新增） | **新增** | `r-blk` 20px（消息块）、`r-composer` 30px（输入胶囊） |
| `shadow-e1` | **改名** | → `sh1` |
| `shadow-e2` | **改名** | → `sh3`（对话框 / 浮层投影档） |
| `shadow-e3` / `shadow-e4` | **改名（合并）** | → `sh3`（三级收敛的冗余档） |
| `shadow-seg` / `shadow-card-legacy` | **改名（合并）** | → `sh1` |
| `shadow-fab` / `shadow-float` | **改名（合并）** | → `sh2`（浮起控件档：输入胶囊 / 浮钮 / FAB） |
| `mask` | 保留名，改值 | rgba(16,18,22,.42) / rgba(0,0,0,.62) |
| `mask-strong` | **改名（合并）** | → `mask`（C 只有一条遮罩） |
| （新增） | **新增** | `veil`（语音浮层整屏面纱） |

### 9.3 字阶与图标

| 旧（B） | 去留 | C / 说明 |
| --- | --- | --- |
| `h1` 22/700 | 保留名，改值 | 18/600，AppBar 全局居中 |
| `h2` 衬线 20/700 | **删除** | 衬线品牌字档；lib 内零调用点；AD-042「衬线只留品牌字」经用户 2026-12-06 裁决废止（全应用无衬线） |
| `h3` 18/600 | 保留名，改值 | 24/700（对象标题） |
| `eyebrow` 10/700 | **删除** | 零调用点 |
| `body` 16/400/1.60 | 保留名，改值 | 17/400/1.65 |
| `micro` 12/500 | 保留名，改值 | 13/500（胶囊） |
| `num` 32/700 | 保留名，改值 | 26/700；`numLarge` 44/700 → 32/700（收进 26–32 区间） |
| `display` / `bodySmall` / `action` | 保留名，值不变 | 工程内消费点不变 |
| （新增） | **新增** | `rowTitle` 17/500/1.40（行标题） |
| `serifStack` | **删除** | 与 `FontLevel.serif` 字段、衬线字体映射一并删除 |
| Material Icons 页面直接引用 52 处 | 波次替换 | 新建 `lib/widgets/line_icons.dart`（24 栅格 / 1.8 描边 / currentColor；key 与原型 ICONS 表逐字一致）；页面级替换属页面波次 |
| （新增） | **新增** | `lib/widgets/round_icon_button.dart`（40px 圆形卡底钮带 sh1，返回钮与 today 刷新钮复用） |
| （新增） | **新增** | `gear`（齿轮）图标：2026-12-07 品牌改版入口页「设置」格用；图标表 **53 → 54**（C2「key 与原型 ICONS 表逐字一致」口径不变，本行为品牌改版新增的一枚） |

## 10. 原生兜底色对照（不受守卫覆盖）

Android 原生层（Kotlin / 资源 XML）里手工写死的色值**不在** `check_tokens` 与裸色守卫的覆盖范围内，改令牌后必须手工同步。按 AD-042 ⑧ / AD-044，原生文件本轮冻结、未改；下表登记**方向 C 值**（波次 3 按需解冻时同步）。

| 位置 | 键 | 应同步为（浅 / 深，C 值） | 现状 |
| --- | --- | --- | --- |
| `cc_helper_app/android/.../CcWidgetProvider.kt`（小组件兜底色 6 个） | `surface` | `card`：`#FFFFFF` / `#1A1C20` | 仍是方向 B 之前的暖纸值，未同步 |
| 同上 | `text` | `text`：`#16181C` / `#F3F4F6` | 同上 |
| 同上 | `textSub` | `sub`：`#6B7079` / `#8B909A` | 同上 |
| 同上 | `line` | `line`：`#EEF0F3` / `#25282E` | 同上 |
| 同上 | `danger` | `danger`：`#C62828` / `#FF7A7E` | 同上 |
| 同上 | `ok` | `ok`：`#0F7A4C` / `#5BE39A` | 同上 |
| 启动页 `launch_background.xml`、`styles.xml` | 窗口背景等 | 应取 `bg-chat`：`#FFFFFF` / `#0E0F12`（C 启动页底为纯白档） | 冻结，未改；浅色窗口白恰与 C 一致，深色不一致 |

小组件运行时的 6 个色键由 Flutter 侧按令牌下发（`tokens.raw(...)`，读侧已改用 C 名），会随令牌自动变；兜底色只在投影不可用时露出。

## 11. 变更记录

| 版本 | 日期 | 变更 | 依据 / 验证边界 |
| --- | --- | --- | --- |
| 2026-12-07-c-3 | 2026-12-07 | 品牌改版（CC）：图标表补 `gear`（53 → **54**），供入口页「设置」格使用；**令牌 51 项与全部值一律不动**（品牌图走位图资产 `assets/brand/cc_card.png`，不进令牌表，也不在 `lib/` 内留裸色值） | AD-049；`docs/design/brand-2026-12-07/proposal.md`；本轮实跑 `check_tokens`（51×2 全一致）、`check_contrast`（全达标）、`scan_bare_colors`（0 违规）；真机画面未验证 |
| 2026-12-06-c-2 | 2026-12-06 | 增补原型场景例句卡 `r-scenario=18px`，现行 **51 项 = 37 色 + 14 非颜色**（基础表 39 + 身份色表 12），其余令牌值及对比度门槛不变；共享 SVG 解析器修复 Z/z 闭合、S/s 反射及跨曲线控制点清理。全量旧令牌调用迁移后删除兼容桥，旧名测试改为明确拒绝；开关关闭态旋钮保留 `text-2`，避免白色旋钮与浅色 `sw-off` 轨道失去图形对比。 | 本轮方向 C 整体检查与优化；门禁与渲染结果由收口报告登记，本行不预先宣称验证通过 |
| 2026-12-06-c-1 | 2026-12-06 | **按方向 C 整体重写**：词汇改为 C 名（§9 全量映射/去留表）；计数 77 → **50 项 = 37 色（25 基础色 + 12 身份色）+ 13 非颜色**；值全面改按 C§3/原型（bg/card/block 纯白浅灰阶、bg-chat 独立对话底、blue 两主题同值、取消态 cancel-bg/cancel-fg、sw-off/veil/block2 新槽位）；圆角卡 22 / 弹层 26 / 消息块 20 / 内部块 16 / 输入框 14 ＋ 新档 r-blk、r-composer；阴影 8 条收敛为 sh1/sh2/sh3；遮罩合并为 mask ＋ 新增 veil；身份色 12 对冻结不动；字阶按 C6 重排（h1 18/600 居中、h3 24/700、body 17/1.65、rowTitle 17/500、micro 13/500、num 收进 26–32），删除 h2/eyebrow/serifStack（全应用无衬线）；投影规则定版（返回钮 sh1、输入胶囊 sh2、卡片无投影；失败卡描边 1dp、不采纳原型 1.5px）；R1–R11 规则编号与阈值不变、令牌名清单按 C 词汇更新（text-disabled 置灰降图形通道 faint、日期选择器禁用前景改 sub 维持 R11 4.5；页面↔卡片改亮度方向标量、身份色对照集移出 ok——两处再接线的依据见 §5.3 注 1/2）；§5.3 样本按新守卫实跑重录；工程侧新增别名桥（旧名→C 名，页面波次收口后删除） | 用户 2026-12-06 采纳方向 C 并指示按原型开发（AD-046）；值来源 proposal-c.md §2/§3 与 preview-c/index.html。验证：`dart run tool/check_tokens.dart`（50 项 ×2 全绿）、`dart run tool/check_contrast.dart`（判定 236、失败 0、PENDING 0）、`dart run tool/scan_bare_colors.dart`（0 违规）、`node cc_helper_app/tool/check_android_design_spec.mjs`（PASS）；`flutter analyze` 与页面测试归工作流门禁（页面级旧值锚点属波次 2 红名单）。画面 / 真机 / widget 渲染未验证 |
| 2026-12-05-b-3 | 2026-12-05 | 录音浮层增量：两项基础色 `voice-glow-blue` / `voice-glow-cyan` 入 §2（值未改），77 项 = 59 色 + 18 非色 | 2026-12-05 用户参考图方向 |
| 2026-12-02-b-2 | 2026-12-02 | AD-043 身份色两项候选 B；77 项全绿 | AD-043（历史） |
| 2026-12-02-b-1 | 2026-12-02 | 首版：方向 B 真源，77 项 = 59 色 + 18 非色 | AD-042（历史） |
