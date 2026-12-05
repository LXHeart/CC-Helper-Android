# 方向 B《清透钴蓝》—— CC Helper 全页面重设计提案

> 日期：2026-12-01 · 作者：方向 B 主设计师 · 状态：**视觉探索稿／待用户择一与授权**（与方向 A 并排；未授权前不是批准实施规格）
> 配套：预览页 `docs/design/redesign-2026-11-30/preview-b/index.html`；实算脚本 `docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs`
> 本文不改任何 Dart 代码、测试或既有文档；所有"现状"引用均来自本次实际打开读取的文件。

---

## 0 本次验证范围（先说清楚哪些是实算、哪些没有核对）

| 项 | 状态 | 依据 |
| --- | --- | --- |
| 现状文档 / 代码 | ✅ 定向回读 | §9、§14 的代码 / 规范引用均标 `path:line`；本轮另核对 `module_list_page.dart:960-1098,1127-1244`、`settings_widgets.dart:542-688`、`settings_page.dart:1171-1189` 与 `design-spec.md:87,129-135,407` |
| 现有截图册 | ⚠️ 仅清点命名与数量；来源 / 视觉对应未核实 | `docs/design/redesign-2026-11-30/preview-shots/b-*.png` 现有 **26 张**（本轮 `find ... -name 'b-*.png' | sort | wc -l` 计数）；文件名包含当前镜头名，但无法证明由当前 HTML 生成或像素一致。按用户指示不删除、不覆盖；**不把这些 PNG 当作本轮 HTML 的有效视觉证据** |
| WCAG 2.x 对比度 / 色差 | 本轮脚本复算 | `node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs`（本轮结果记于 §14 末与附录 A）；正文阈值 4.5、图形 / 控件边界 / 焦点环阈值 3（`docs/design/design-spec.md:407`） |
| 预览页 | ✅ 本轮静态 DOM 核对通过；不代表浏览器目视 / Flutter 验收 | **15 个页面与平台面规格项**；最终 14 个基础镜头 × 浅 / 深 = **28 个预览镜头**（§0.1）。单一 `SHOTS` manifest 同时驱动画廊和 `#shot=`。现有 PNG 与当前 manifest 的关系尚未核实 |
| 浮层/强确认焦点定义 | ✅ 与规范对齐 | 焦点环用深浅均 ≥3:1 的强调色 `primary-deep`；取消先于执行、取消为初始焦点，Escape/系统返回等同取消并归还触发焦点（§3.3、§7.12、§9.6、§14） |
| Flutter / Material 组件实装 | ⛔ 未验证（阻断落地验收） | 任务约束禁止运行 Flutter / Dart 构建或测试；已读 `cc_helper_app/pubspec.yaml:14-47`（`material_ui: 1.11.1`）、日期与时间选择器锁定包源码并实算 disabled 对比，但未验证真实 ThemeData/widget 映射。见 §12.4、§13 与本轮评审回应 |
| 平台参照（Material 3 Expressive / Android 16） | ✅ 官方 URL 可达；数值为交叉核对 | 见 §2：`curl` 对 m3.material.io / material.io 的 8 个官方 URL 返回 200；具体数值经 WebSearch 摘要交叉核对。官方页面正文由前端渲染，**未逐字读取**；Android 16 系统应用的实机截图未核对 |
| 原生文件（启动页 / 小组件） | ⛔ 冻结 | 属 frozenSharedFiles，B 只给对齐方案（§10），改动需主控解冻 |

### 0.1 预览页怎么用

> 方向 B 当前为视觉探索稿，尚未获得产品方向授权；本预览不构成实施规格或代码变更许可。

- 默认打开 `preview-b/index.html` 是**画廊模式**：上半部分浅色一组、下半部分深色一组，每张 375×812 应用窗口框下标注镜头标题与 id（不含系统状态栏）。
- 单镜头模式：URL 加 `#shot=<id>`（例如 `#shot=chat-light`）。此时 `body` 为 375×812、`margin:0`、`overflow:hidden`，手机框贴 (0,0)、无圆角 / 无阴影 / 无标题；预览不绘制 Android 原生系统状态栏，内容以 AppBar 起始，避免把手绘 `9:41` 等误认为设备 chrome。
- 当前预览镜头以 HTML `SHOTS` 数组为唯一 manifest；修订后基础 id：`chat`、`chat-cards`、`chat-empty`、`dc-home`、`dc-list`、`dc-category-manager-initial`、`dc-category-manager`、`dc-category-confirm`、`strong-confirm`、`dc-detail`、`dc-form`、`settings-dialogs`、`habit-calendar`、`settings`。每个 id 追加 `-light` / `-dark`，共 **28 个 `#shot=` id**。画廊和单镜头渲染都由同一个 manifest 生成；请求不存在的镜头会明确显示缺失错误，不伪装成应用窗口。
- 为什么对话页分三个镜头：真实尺寸不能把全部要求内容塞进一屏；`chat` 展示正常流顶部，`chat-cards` 展示底部结果卡族，`chat-empty` 独立呈现空流引导。它们是不同的状态，不是重复装饰帧。
- 方向 B 共 14 个基础场景 × 浅 / 深 = **28 个预览镜头**。新增无遮挡的 `dc-category-manager-initial` 分类管理初始态，同时保留含确认叠层的 `dc-category-manager` 与独立 `dc-category-confirm` 删除确认镜头。现有 PNG 目录实际有 26 张方向 B 文件，文件名与部分当前镜头名相似，但其生成来源、与当前 HTML 的视觉 / 像素对应尚未核实；按用户要求保留，不据此声称已验证或全为旧图。未启动浏览器，未重生成 PNG。

---

## 1 方向一句话与设计原则

**一句话：把「暖纸底 + 梅子紫」换成「冷调中性底 + 钴蓝主色」，用色阶层级代替描边、更大的字号与 28dp 圆角卡片——一眼看上去就是当下的 Material 3 Expressive 应用；但语气不变：温和、条理、有分寸，不催促、不评价。**

与「在暖纸体系内翻新」的路线不同，B 是**换一套调子**——页面底变成近白的冷灰蓝，卡片变成比页面深一档的同色系色阶面（M3 的 surface-container 思路），主色从低饱和梅子紫换成鲜明的钴蓝，页面标题从衬线换成无衬线粗体。品牌字「CC Helper」仍保留衬线 20/700（钉在 `test/chat/chat_deeplink_s01_s05_test.dart:176-213`），这是新旧之间唯一的一根线。

### 五条设计原则（每条落到可执行规则）

| # | 原则 | 可执行规则 |
| --- | --- | --- |
| P1 | **层次靠色阶，描边只留给"要注意的地方"** | 卡片 / 气泡 / 底栏无边框、无投影，靠 `surface` 色阶分层（页面↔卡片 ΔE00 ≥ 3，实算 4.09 / 4.08）。1dp 描边只允许出现在：失败卡 `line-danger`、输入框 `line-input`、次级按钮 `line-btn`、未选 chip `line-input`、开关关态 `line`、深色角标 `line-danger`、**模块身份徽章（身份色描边，图形通道）**、**回到最新浮钮（`line` 内描边，压在 `surface` 卡片上仍可辨）**。投影只给浮层：浮钮 `shadow-float`、对话框 / 菜单 / SnackBar `shadow-e2` |
| P2 | **颜色只说三件事** | ① 品牌：`primary`（实底）/ `primary-deep`（文字·图标·焦点环，焦点环两主题均 ≥3:1）/ `tag-bg`（品牌染底）；② 状态：`danger` / `warn` / `ok` 及其底，**永远配文字**；③ 身份：`accent-N` 只进图标位底 / 图形，不进文字（V13 不动）。规则：顶栏图标用中性 `text-2`；主色只出现在"可执行 / 已选中"的元素上（用户气泡、发送钮、选中 chip、开关轨、主按钮），不用于焦点环。 |
| P3 | **字够大、够重** | 正文 16/400、次文字 14/400、胶囊 12/500；页面标题 22/700 无衬线；对象标题 18/600；结果卡摘要 16/700；数字一律 tabular |
| P4 | **形状有层级，不统一**（V18） | 卡片 `r-xl` 28 ＞ 对话框 `r-lg` 20 ＞ 气泡·输入框·候选行 `r-md` 16 ＞ 内部块 `r-sm` 12 ＞ 徽章 `r-xs` 8；胶囊与按钮 `r-pill` |
| P5 | **动效短、稳、可关** | 只有 200ms（小件）与 240ms（容器）两档、ease-out；按压不抬阴影；系统去掉动画时给文字（§8） |

---

## 2 现代感的依据：参照出处与落点

### 2.1 本次实际打开的官方出处

| 出处 | 本次核对结果 |
| --- | --- |
| Material Design 官方博客《Start building with Material 3 Expressive》<br>`https://m3.material.io/blog/building-with-m3-expressive` | `curl` 返回 **200**；页面 `<title>` = `M3 Expressive: Engaging UX Design`，JSON-LD `headline` = `Start building with Material 3 Expressive`、`datePublished` = `2025-05-13` |
| M3 形状 token：`https://m3.material.io/styles/shape/corner-radius-scale`、`…/shape/overview-principles` | 均 **200**；`<title>` = `Shape - Material Design 3`，meta 说明「The shape scale defines the levels of corner roundedness」 |
| M3 字阶 token：`https://m3.material.io/styles/typography/type-scale-tokens`、`…/typography/overview` | 均 **200**；`<title>` = `Typography – Material Design 3` |
| M3 颜色角色：`https://m3.material.io/styles/color/roles`、`…/color/system/overview` | 均 **200**；`<title>` = `Color roles - Material Design 3` / `Color - Material Design 3` |
| M3 组件：`https://m3.material.io/components/chips/overview`、`…/dialogs/overview`、`…/buttons/overview` | 均 **200**；标题分别为 Chips / Dialogs / Buttons 的 Material 3 页面 |
| Tone-based surfaces 官方博文：`https://material.io/blog/tone-based-surface-color-m3` | **200**；标题 `Learn About Tone-based Surfaces in Material 3` |
| Android 16 / M3 Expressive 发布与系统应用推送 | **未在官方一手页面逐字读取**：`developer.android.com` 本次 `curl` 超时；以下时间线与「系统设置自 2025-07 起逐步换用」来自 WebSearch 摘要（Android Authority 等二手来源），标注为**二手** |

> 说明：m3.material.io 的正文由 Angular 前端渲染，`curl` 只能拿到 meta / JSON-LD；上面的**具体数值**（28dp、22/16/12sp、surface-container 阶梯）经 WebSearch 摘要与官方 URL 交叉核对，不是从官方正文逐字摘录。落地前若要引用到规范文档，建议由能打开渲染页的一方再核一遍数值。

### 2.2 参照概念 → B 的可执行规则

| 参照（核对级别） | 在 B 里落成什么规则 | 落点 |
| --- | --- | --- |
| M3 的 tonal surface：surface / surface-container-lowest…highest 用同一中性色相的不同明度分层，浅色下容器比页面深、深色下容器比页面亮；卡片靠色阶而不是描边或投影建立层次（官方 200 + 摘要） | 容器阶梯 `bg` → `surface` → `surface-2`（深色下逐级变亮）；`surface-sunken` 是**凹陷面**，两套主题都比 surface 暗，不参与抬升阶梯；P1 无描边卡片；页面↔卡片 ΔE00 4.09（浅）/ 4.08（深），容器内相邻档 2.94（浅）/ 3.57（深），凹陷面 vs 容器面 5.98（浅）/ 2.16（深） | §3.1、§6 |
| M3 shape scale 的 `corner-extra-large` = 28dp；Expressive 新增 `corner-large-increased` = 20dp（官方 200 + 摘要） | `r-xl` 22 → **28** 用于结果卡 / 分组卡 / 底部面板顶角；`r-lg` 20 正好是 Expressive 的 large-increased，留给对话框与空态图标位；其余四档不动 | §5 |
| M3 字阶：title-large 22/28、body-large 16/24、label-medium 12/16（官方 200 + 摘要） | `h1` 22/700 作页面标题；`body` 15 → **16**；`bodySmall` 13 → **14**；`micro` 11 → **12**；新增 `action` 13/600 只给结果卡动作钮（受 design-spec §2.3 的 13/600 约束） | §4 |
| M3 Expressive：更bold的字重对比、更圆的形状、胶囊按钮、约 15 个组件与 35 个新形状选项（官方博客 200 + 摘要） | 结果卡摘要 16/700 vs 字段 14；按钮全部 `r-pill`；模块徽章 24dp / 图标位 48dp 放大；处理中指示用三圆点 + 文字兜底 | §7、§8 |
| M3 Expressive：spring-based motion physics（官方博客 + 摘要） | B **不引入弹簧库**：200ms / 240ms 两档 ease-out（`cubic-bezier(.2,0,0,1)` / `(.05,.7,.1,1)`），避免中低端机掉帧；系统移除动画时给文字。若后续要更接近 M3E，可在 Flutter 内置曲线内调，不新增依赖 | §8 |
| Android 16 系统应用（设置等）自 2025-07 起逐步换用 M3E：行标题更大、分组标题移出卡片、开关与按钮更圆润（**二手，未实机核对**） | 设置行标题 16 / 说明 14、分组标题 14/600 放在卡片外、开关轨更饱满；若实机截图与此不符，只影响 §7.11 / §9 settings，不动令牌 | §7.11、§9.10 |
| M3 深色：主色在深色下通常以浅色前景出现；表面阶梯方向反转（官方 200 + 摘要） | B 的角色分工：`primary` 负责实底（用户气泡 / 发送钮 / 选中 chip），深色提亮到 `#3D6DED` 仍与纯白 4.56:1；`primary-deep` 深色 = `#9FBCFF` 亮蓝，只作文字 / 图标 / 焦点环；**容器阶梯** bg → `surface` → `surface-2` 在深色下逐级变亮，而 **`surface-sunken` 是「凹陷面」：两套主题都比 surface 暗，语义不随主题翻转**（见 §3.4） | §3.4 |
| M3 动态取色（dynamic color） | **不采用**：产品需要跨设备一致的品牌钴蓝与身份色映射（accent-1..7 是冻结资产），动态取色会让六模块身份色漂移；只借 M3 的 tonal 分层方法，不接壁纸取色 | §3、§12 |

"现代"在这里不是形容词，而是上面这张表右列的规则——每一条都能在 §3–§8 找到令牌值与尺寸。B 的取舍是：**结构上学 M3E（色阶、形状、字阶、胶囊），动效与取色上克制（不弹簧、不动态取色、不玻璃），保证 2026 年的观感但不牺牲中低端机与品牌一致性。**

参考链接（本次打开的官方页）：
- [Start building with Material 3 Expressive](https://m3.material.io/blog/building-with-m3-expressive)
- [Shape — corner radius scale](https://m3.material.io/styles/shape/corner-radius-scale)
- [Typography — type scale tokens](https://m3.material.io/styles/typography/type-scale-tokens)
- [Color roles](https://m3.material.io/styles/color/roles)
- [Tone-based surfaces in Material 3](https://material.io/blog/tone-based-surface-color-m3)
- [Chips](https://m3.material.io/components/chips/overview) · [Dialogs](https://m3.material.io/components/dialogs/overview) · [Buttons](https://m3.material.io/components/buttons/overview)

---

## 3 完整令牌表（浅色 / 深色两列 · 用途 · WCAG 实算）

### 3.1 颜色令牌（57 个 = 现行 53 基表 + 批 9 增量 4；**名称一个不改、不新增、不删除**）

对比度列口径：**「全底最差」** = 该文字色在 11 个底色（bg / surface / surface-2 / surface-sunken / surface-note / tag-bg / label-bg / warn-bg / ok-bg / danger-bg / track-bg）上的最小值，正文类要求 ≥ 4.5:1，受管描边要求 ≥ 3:1（design-spec.md:407）。全部数值由 `contrast-b.mjs` 用 WCAG 2.1 相对亮度公式实算，表由脚本 `--md` 直接生成后贴入，未手改。

| 令牌 | 浅色 | 深色 | 用途 | 浅色实算（WCAG） | 深色实算（WCAG） |
| --- | --- | --- | --- | --- | --- |
| `bg` | `#FBFCFE` | `#12141A` | 页面底（最亮一档） | text 17.13 / text-sub 7.65 | text 16.26 / text-sub 9.03 |
| `bg2` | `#F3F5FA` | `#0E1015` | 背景渐变终点（停用；比 bg 再深一档） | text 16.12 / text-sub 7.20 | text 16.81 / text-sub 9.33 |
| `surface` | `#ECF1FA` | `#1C2029` | 容器面：卡片 / 气泡 / 对话框 / 底栏 | text 15.52 / text-sub 6.93 | text 14.40 / text-sub 8.00 |
| `surface-2` | `#DFE6F3` | `#262B36` | 容器内次级面：简报块 / 日历容器 / 次级填充 | text 14.03 / text-sub 6.26 | text 12.52 / text-sub 6.96 |
| `surface-sunken` | `#D0D9E8` | `#171A21` | 凹陷 / 置灰填充（**两套主题都比 surface 暗**；深色不再是全站最亮面） | text 12.37 / text-sub 5.52 | text 15.38 / text-sub 8.54 |
| `surface-note` | `#F5F0E6` | `#2C2621` | 中性提示块底（降级横幅 / 录音条 / 落点高亮） | text 15.48 / text-sub 6.91 | text 13.19 / text-sub 7.33 |
| `primary` | `#2563EB` | `#3D6DED` | 主色实底（用户气泡 / 发送钮 / 选中 chip / 开关轨） | 白字 5.17 | 白字 4.56 |
| `primary-deep` | `#1E40AF` | `#9FBCFF` | 强调：动作文字 / 图标 / 焦点描边（深色不作实底） | 全底最差 6.14（on surface-sunken） | 全底最差 6.12（on warn-bg） |
| `tag-bg` | `#DCE6FB` | `#1E2B4C` | 品牌染底：头像 / 选中行 / 空态图标位 / 提示条 | text 14.03 / text-sub 6.26 | text 12.32 / text-sub 6.84 |
| `label-bg` | `#D9DEE8` | `#2C323E` | 分类标签底 / 中性胶囊底 | text 13.03 / text-sub 5.82 | text 11.36 / text-sub 6.31 |
| `label-fg` | `#454D5C` | `#C6CCD8` | 分类标签字 / 中性胶囊字 | 全底最差 5.98（on surface-sunken） | 全底最差 7.18（on warn-bg） |
| `text` | `#151922` | `#EEF1F6` | 主文字 | 全底最差 12.37（on surface-sunken） | 全底最差 10.22（on warn-bg） |
| `text-2` | `#343B48` | `#D4D9E2` | 强调正文 / 行值 / 图标 | 全底最差 7.92（on surface-sunken） | 全底最差 8.16（on warn-bg） |
| `text-sub` | `#4A5262` | `#AFB6C3` | 次文字 / 说明 / 标签 | 全底最差 5.52（on surface-sunken） | 全底最差 5.67（on warn-bg） |
| `text-disabled` | `#545C6C` | `#9EA6B6` | 置灰文字 / 置灰图标（换色不换透明度） | 全底最差 4.73（on surface-sunken） | 全底最差 4.73（on warn-bg） |
| `hint` | `#6B5B47` | `#D2C0A4` | 提示（暖沙墨）：横幅 / 已修改 / 披露行 | 全底最差 4.60（on surface-sunken） | 全底最差 6.51（on warn-bg） |
| `danger` | `#B3261E` | `#FFB4AB` | 危险字 / 浅色未读角标实底 | 全底最差 4.60（on surface-sunken） | 全底最差 6.81（on warn-bg） |
| `danger-bg` | `#F9E3E0` | `#55201B` | 危险底（胶囊 / 失败块 / 危险钮） | text 14.31 / text-sub 6.39 | text 11.53 / text-sub 6.40 |
| `danger-deep` | `#8A1C16` | `#FFDAD5` | 错误详情字 | 全底最差 6.54（on surface-sunken） | 全底最差 8.95（on warn-bg） |
| `warn` | `#855000` | `#FFC96B` | 警告字（即将到期）；不作实底 | 全底最差 4.70（on surface-sunken） | 全底最差 7.61（on warn-bg） |
| `warn-bg` | `#FBEDCF` | `#463712` | 警告底 | text 15.17 / text-sub 6.77 | text 10.22 / text-sub 5.67 |
| `ok` | `#176A41` | `#7FDBA1` | 正常字 | 全底最差 4.65（on surface-sunken） | 全底最差 6.91（on warn-bg） |
| `ok-bg` | `#DCF0E3` | `#1C3A2A` | 正常底 | text 14.75 / text-sub 6.59 | text 10.99 / text-sub 6.10 |
| `line` | `#C5CCDA` | `#353B48` | 主分隔线（卡片动作行之上 / 容器内） | 装饰；on surface 1.42 | 装饰；on surface 1.45 |
| `line-2` | `#CFD6E2` | `#2E3440` | 行间分隔线（装饰；**不再承担输入框 / chip 的控件边界**） | 装饰；on surface 1.29 | 装饰；on surface 1.31 |
| `line-input` | `#667085` | `#98A1B3` | 受管描边：输入框 / 勾选框 / 次级钮 / 标记 / 未选 chip | 全底最差 3.50（on surface-sunken）≥3 | 全底最差 4.45（on warn-bg）≥3 |
| `line-check` | `#667085` | `#98A1B3` | 受管勾选框描边（与 line-input 同值） | 全底最差 3.50（on surface-sunken）≥3 | 全底最差 4.45（on warn-bg）≥3 |
| `line-btn` | `#667085` | `#98A1B3` | 受管次级按钮描边（与 line-input 同值） | 全底最差 3.50（on surface-sunken）≥3 | 全底最差 4.45（on warn-bg）≥3 |
| `line-mark` | `#667085` | `#98A1B3` | 受管标记虚线描边（与 line-input 同值） | 全底最差 3.50（on surface-sunken）≥3 | 全底最差 4.45（on warn-bg）≥3 |
| `line-danger` | `#A85A52` | `#F08C82` | 危险描边（失败卡 / 深色未读角标） | 全底最差 3.48（on surface-sunken）≥3 | 全底最差 4.84（on warn-bg）≥3 |
| `line-warn` | `#E7C78E` | `#6E5A36` | 警告描边（装饰） | 装饰；on surface 1.43 | 装饰；on surface 2.47 |
| `line-disabled` | `#BFC5D0` | `#4A5160` | 禁用控件描边（装饰） | 装饰；on surface 1.53 | 装饰；on surface 2.05 |
| `line-mark-warn` | `#D9CDB6` | `#5A4E42` | 中性提示块虚线描边（装饰） | 装饰；on surface 1.39 | 装饰；on surface 2.02 |
| `track-bg` | `#DCE1EA` | `#272D38` | 骨架条 / 图表网格轨 | text 13.40 / text-sub 5.98 | text 12.21 / text-sub 6.78 |
| `chart-art` | `#C5CBD7` | `#3E4552` | 空态装饰图形 | 装饰图形；on surface 1.44 | 装饰图形；on surface 1.69 |
| `chart-text` | `#FFFFFF` | `#FFFFFF` | 深底纯白字（实底之上的唯一文字色） | on primary 5.17；on danger 6.54 | on primary 4.56（深色 danger / warn 不作实底） |
| `band-1` | `#E4E8F0` | `#1A1E27` | BMI 中性色阶 1（最浅 / 深色最暗） | 中性色阶（不作文字 / 图形）；vs surface 1.08 | 中性色阶（不作文字 / 图形）；vs surface 1.02 |
| `band-2` | `#D4DAE6` | `#2A303C` | BMI 中性色阶 2 | 中性色阶（不作文字 / 图形）；vs surface 1.24 | 中性色阶（不作文字 / 图形）；vs surface 1.23 |
| `band-3` | `#C0C8D7` | `#3C4452` | BMI 中性色阶 3 | 中性色阶（不作文字 / 图形）；vs surface 1.48 | 中性色阶（不作文字 / 图形）；vs surface 1.66 |
| `band-4` | `#A8B2C3` | `#525C6C` | BMI 中性色阶 4 | 中性色阶（不作文字 / 图形）；vs surface 1.89 | 中性色阶（不作文字 / 图形）；vs surface 2.41 |
| `band-5` | `#8A96AA` | `#6E7A8C` | BMI 中性色阶 5（最深 / 深色最亮） | 中性色阶（不作文字 / 图形）；vs surface 2.64 | 中性色阶（不作文字 / 图形）；vs surface 3.75 |
| `accent-1` | `#3F8265` | `#3E9A6A` | 身份色·物品（冻结） | glyph on 自身底 3.99；on surface 4.03 | glyph on 自身底 4.59；on surface 4.69 |
| `accent-2` | `#3C7E9A` | `#7FBBD3` | 身份色·小工具（冻结） | glyph on 自身底 3.90；on surface 3.99 | glyph on 自身底 7.77；on surface 7.73 |
| `accent-3` | `#2B2B82` | `#6364CF` | 身份色·体重（冻结） | glyph on 自身底 9.82；on surface 10.46 | glyph on 自身底 3.44；on surface 3.30 |
| `accent-4` | `#8A6A2F` | `#C9A05E` | 身份色·记账（冻结） | glyph on 自身底 4.34；on surface 4.43 | glyph on 自身底 6.75；on surface 6.73 |
| `accent-5` | `#955D98` | `#CE9BCF` | 身份色·待办（冻结） | glyph on 自身底 4.14；on surface 4.31 | glyph on 自身底 7.36；on surface 7.15 |
| `accent-6` | `#823553` | `#C85F88` | 身份色·笔记（冻结·批 9） | glyph on 自身底 6.96；on surface 7.17 | glyph on 自身底 4.20；on surface 4.23 |
| `accent-7` | `#597B32` | `#7FBC38` | 身份色·习惯（冻结·批 9） | glyph on 自身底 4.24；on surface 4.31 | glyph on 自身底 7.03；on surface 7.11 |
| `accent-bg-1` | `#E8F2EC` | `#1A241E` | 身份色底·物品（冻结） | accent-1 glyph on 它 3.99 | accent-1 glyph on 它 4.59 |
| `accent-bg-2` | `#EAEFF1` | `#152128` | 身份色底·小工具（冻结） | accent-2 glyph on 它 3.90 | accent-2 glyph on 它 7.77 |
| `accent-bg-3` | `#E9E9F1` | `#1B1B2B` | 身份色底·体重（冻结） | accent-3 glyph on 它 9.82 | accent-3 glyph on 它 3.44 |
| `accent-bg-4` | `#F1EEE9` | `#241F18` | 身份色底·记账（冻结） | accent-4 glyph on 它 4.34 | accent-4 glyph on 它 6.75 |
| `accent-bg-5` | `#EFEBEF` | `#231B23` | 身份色底·待办（冻结） | accent-5 glyph on 它 4.14 | accent-5 glyph on 它 7.36 |
| `accent-bg-6` | `#F4EBEF` | `#301A22` | 身份色底·笔记（冻结·批 9） | accent-6 glyph on 它 6.96 | accent-6 glyph on 它 4.20 |
| `accent-bg-7` | `#ECF1E3` | `#1D2313` | 身份色底·习惯（冻结·批 9） | accent-7 glyph on 它 4.24 | accent-7 glyph on 它 7.03 |
| `accent-planned` | `#C6D2CB` | `#7E9C8A` | 预留占位中性色（冻结；B 的简报卡改用品牌徽章，不再使用它） | on accent-planned-bg 1.42（既有缺陷，见 §7.2 / §12.4） | on accent-planned-bg 5.17（深色不构成缺陷；冻结） |
| `accent-planned-bg` | `#F1F5F2` | `#1E2622` | 预留占位浅底（冻结） | —（底色；glyph 见 accent-planned 行） | —（底色；glyph 见 accent-planned 行） |

补充（表里放不下的实底组合）：
- 浅色 `primary #2563EB` + 纯白字 = **5.17**；浅色未读角标 `danger #B3261E` + 纯白 = **6.54**；深色 `primary #3D6DED` + 纯白 = **4.56**。深色 `danger / warn / ok` 是**亮色文字**，不作实底（角色翻转见 §3.4）。
- 浅色 `text-sub` 全底最差 5.52（on surface-sunken）、`text-disabled` 4.73、`warn` 4.70、`ok` 4.65、`hint` 4.60、`danger` 4.60——都过 4.5；其中后五个的余量只有 0.10–0.23，**这是 B 色阶拉开的代价**（见 §13 风险 1）。
- 装饰线（`line` / `line-2` / `line-warn` / `line-disabled` / `line-mark-warn`）不作文字或图形，只做分隔，报告不判定（on surface 1.29–1.53）。

### 3.2 非颜色令牌（18 个，名称全部沿用）

| 令牌 | 浅色 | 深色 | 用途 / 变化 |
| --- | --- | --- | --- |
| `r-xs` | 8 | 8 | 徽章、骨架条、日历格（不变） |
| `r-sm` | 12 | 12 | 容器内部块：简报块 / 错误块 / 提醒预览 / 候选行（不变） |
| `r-md` | 16 | 16 | 气泡、输入框、对话框内选项行（不变） |
| `r-lg` | 20 | 20 | 对话框（含强确认）、空态图标位（不变） |
| `r-xl` | **28** | **28** | 结果卡 / 分组卡 / 底部面板顶角 —— **22 → 28（唯一改值的圆角）** |
| `r-pill` | 999 | 999 | 胶囊、按钮、开关（不变） |
| `shadow-e1` | `0 1px 2px rgba(24,39,75,.05)` | 不变 | 色基暖褐 → 冷墨，α 不变 |
| `shadow-e2` | `0 4px 16px rgba(24,39,75,.08)` | 不变 | 对话框 / 菜单 / SnackBar |
| `shadow-e3` | `0 10px 22px rgba(24,39,75,.24)` | 不变 | 保留层级 |
| `shadow-e4` | `0 16px 40px rgba(24,39,75,.10)` | 不变 | 保留层级 |
| `shadow-seg` | `0 2px 6px rgba(24,39,75,.08)` | 不变 | 保留 |
| `shadow-card-legacy` | `0 4px 18px rgba(24,39,75,.06)` | 不变 | 名称保留（历史兼容）；B 的卡片不用投影 |
| `shadow-fab` | `0 8px 20px rgba(24,39,75,.28)` | 不变 | 保留层级 |
| `shadow-float` | `0 8px 24px rgba(24,39,75,.22)` | 不变 | 「回到最新」浮钮（唯一在用的卡片外投影） |
| `bg-grad` | `180deg #FBFCFE → #FBFCFE` | `#12141A → #12141A` | **停用**（lib/ 零引用）：值收成两端同色平涂 |
| `primary-grad` | `135deg #2563EB → #2563EB` | `#3D6DED → #3D6DED` | **停用**（lib/ 零引用）：同上 |
| `mask` | `rgba(16,24,40,.35)` | `rgba(8,6,5,.62)`（不变） | 底部面板遮罩；浅色只换色基 |
| `mask-strong` | `rgba(16,24,40,.42)` | `rgba(4,3,2,.78)`（不变） | 对话框 / 模态遮罩（现行 lib/ 零引用、走 Flutter 默认 black54；B 起在 8 处 `showDialog` 调用处显式取用，见 §7.12） |

### 3.3 实算方法与结果摘要

- 脚本：`docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs`（WCAG 2.1 §7.3 相对亮度、1.4.3 对比度；色差 CIEDE2000（Sharma 2005）与 OKLab 欧氏距离）
- 命令：`node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs` → **退出码 0**，输出 **260 行 PASS、0 行 FAIL**（2026-12-01 交付前复跑，本机 `node --version` = v22.22.3；`grep -c PASS` = 260、`grep -c FAIL` = 0）
- 判定口径：
  1. 11 个文字色 × 11 个底色全部 ≥ 4.5（禁用文字 `text-disabled` 不豁免）
  2. 浅色实底 `primary` / `danger` 与纯白 ≥ 4.5；深色实底 `primary` 与纯白 ≥ 4.5
  3. 受管描边 `line-input` / `line-check` / `line-btn` / `line-mark` / `line-danger` 在 11 个底色上 ≥ 3（最差 3.50 / 3.48 浅、4.45 / 4.84 深）
  4. 图形及交互边界 ≥ 3：顶栏图标 `text-2` on bg 10.97 / 12.99；动作文字 / 动作图标 `primary-deep` on bg 8.50 / 9.74；**键盘焦点环固定用强调色 `primary-deep`，on bg 8.50 / 9.74、on surface 7.70 / 8.63**；深色 `primary` on surface 3.58 只列为不适用的错误候选值，不用作焦点；通用置灰图标 `text-disabled` on surface-sunken 4.73 / 7.12；体重身份 glyph on 深色 surface = 3.30（评审给出的独立复算值；达图形 ≥3，但边界余量较窄），7 个身份色 glyph 在自身底 3.90–9.82 / 3.44–7.77（不走文字通道）。**M3 日期选择器的默认禁用透明度映射不满足正文标准，须用专用不透明映射覆盖**：材料源码默认禁用日期 / 年份分别是 onSurface / onSurfaceVariant 的 38%，当前日是 primary 的 38%；叠在目标 picker surface `surfaceContainerHigh → surface` 上实算为浅色 2.35 / 2.01 / 1.70，深色 3.24 / 2.83 / 1.56（依次为 day / year / today，低于正文 ≥4.5）。B 将三者 disabled 前景均映射为不透明 `text-disabled`（浅 `#545C6C`、深 `#9EA6B6`）且不再乘透明度；on selector surface 实算浅 5.93 / 深 6.66，均 ≥4.5。
  5. 色差：V11 三浅底两两 OKLab ΔE ≥ 0.028（实算最小 0.0501 浅 / 0.0933 深）；身份色 vs 新主色 / 状态色 OKLab ΔE ≥ 0.085（真源 §6 口径，design-tokens.md:899-900；实算最小 0.0963 = accent-1 vs ok 浅）；身份色两两 ≥ 0.048（实算最小 0.1117）；BMI 色阶 vs 状态色 ≥ 0.048（实算最小 0.3446）
  6. B 自定：页面↔卡片 ΔE00 ≥ 3、容器阶梯相邻档（surface↔`surface-2`）≥ 2.5、**凹陷面 `surface-sunken` 在两套主题里都必须比 `surface` 暗且 ΔE00 ≥ 2**、主色↔强调色 ≥ 3、危险底↔正常底 ≥ 3、各语义底 vs 卡片面 ≥ 3——全部通过（§2 表与附录 A）
- **脚本 [7] 段的语义不变量**（`contrast-b.mjs` 每次实算，FAIL 即退出码 1）：① 凹陷面比容器面暗（浅 0.6886 < 0.8765、深 0.0103 < 0.0144；ΔE00 5.98 / 2.16）；② 选中 chip 的勾与字用纯白 `chart-text`（on primary 5.17 / 4.56）；③ 危险执行钮 `danger` on `danger-bg` ≥ 4.5（5.32 / 7.69）；④ 通用禁用文字 `text-disabled` on `surface-sunken` ≥ 4.5（4.73 / 7.12）；⑤ 次文字与禁用文字可分辨（ΔE00 ≥ 2：浅 3.53 / 深 4.72）。日期选择器禁用日期、年份、当前日专用组合另在下文单独核算；不能由本项替代。
- **次文字 vs 禁用文字**：`text-sub` 已按评审建议压深为浅 `#4A5262` / 深 `#AFB6C3`（原 `#525A6A` / `#A6AEBC`），与 `text-disabled` 的 ΔE00 从 0.72 / 2.47 提升到 **3.53 / 4.72**，"看不出禁用"的风险已消；两者在全部底色上仍 ≥ 4.5（最差 5.52 / 5.67）。

### 3.4 深色角色翻转表（深色不是把浅色调暗）

| 角色 | 浅色 | 深色 | 说明 |
| --- | --- | --- | --- |
| `primary` | 深蓝实底 + 纯白字 | **稍亮的蓝实底 + 纯白字**（仍作实底，4.56:1） | 用户气泡 / 发送钮 / 选中 chip / 开关轨 / 主按钮 |
| `primary-deep` | 更深的蓝：动作文字 / 图标 / 焦点环 | **亮蓝 `#9FBCFF`：只作文字 / 图标 / 焦点环，不作实底** | 沿用 B.3 既有口径 |
| `tag-bg` | 品牌染浅底 | 品牌染深底 | 头像 / 选中候选行 / 空态图标位 / 提示条 |
| `bg` → `surface` → `surface-2`（**容器阶梯**） | 页面最亮 → 容器逐级变深 | 页面最暗 → 容器逐级变亮 | 阶梯方向翻转**只发生在这三档**（ΔE00：4.09 / 2.94 浅，4.08 / 3.57 深） |
| `surface-sunken`（**凹陷 / 置灰面**） | 比 surface 深一档（#D0D9E8 vs #ECF1FA） | **同样比 surface 深**（#171A21 vs #1C2029），**不再是全站最亮面** | **语义不随主题翻转**：禁用 / 凹陷在两套主题里都比容器暗（脚本 [7] 守卫：亮度更低 + ΔE00 ≥2，浅 5.98 / 深 2.16）。深色下它夹在页面底与容器之间，是"挖下去"的一档，不是抬升的一档 |
| `danger` / `warn` / `ok` | 深色文字 | **亮色文字**（FFB4AB / FFC96B / 7FDBA1） | 不作实底 |
| `danger-bg` / `warn-bg` / `ok-bg` | 浅色底 | **深色染底** | 胶囊 / 失败块 / 危险钮的底 |
| `danger-deep` | 错误详情字（更深） | **错误详情字（更亮 FFDAD5）** | 名不变、方向翻转 |
| 未读角标 | `danger` 实底 + 纯白 | `danger-bg` 底 + `danger` 字 + 1dp `line-danger` | 沿用既有口径（scroll_to_latest_fab.dart:41-118） |
| `chart-text` | `#FFFFFF` | `#FFFFFF`（不变） | 实底之上唯一文字色（V22） |
| `hint` | 暖沙墨 | 暖沙亮色 | 保留"暖"：提示块是冷调界面里唯一的暖色（surface-note #F5F0E6 / #2C2621） |

---

## 4 字阶与排版规则

字阶不在 71 令牌计数内（`app_tokens.dart` AppFontScale 注释「不计入 71 令牌」），B 改值不触碰令牌个数纪律。

| 级 | 现行 | **方向 B** | 用途 |
| --- | --- | --- | --- |
| `h1` | 25/700 衬线 1.25 | **22/700 无衬线 1.30，字距 0** | 页面标题：数据中心 / 设置 / 模块列表 / 详情 / 表单 的 AppBar 标题（替代现在借用的衬线 h2） |
| `h2` | 20/700 衬线 1.35 | **不变** | **仅**品牌字「CC Helper」（test/chat/chat_deeplink_s01_s05_test.dart:176-213 钉死） |
| `h3` | 17/700 衬线 1.35 | **18/600 无衬线 1.35** | 对象标题（详情头）、空态问候。（对话框 / 底部面板标题取同字号 18 但字重 700，见 §7.12 / §7.13——与现役强确认标题 700 保持同级分量） |
| `body` | 15/400 1.55 | **16/400 1.60** | 正文、气泡、字段值、设置行标题、列表行标题（行标题 500） |
| `bodySmall` | 13/400 1.5 | **14/400 1.50** | 说明、字段标签、次文字、对话框范围行 |
| `micro` | 11/500 1.4 | **12/500 1.40** | 时间戳、胶囊、页脚、分组标题（分组标题 600） |
| `action`（**新增一级**） | — | **13/600 1.2** | 结果卡动作钮 / 候选卡动作钮：钉在 design-spec.md:108-119「13/600、热区 ≥44×44、间距 ≥12」，不随 bodySmall 变大 |
| `display` / `eyebrow` / `num` / `numLarge` | 34 / 10 / 32 / 44 | 值不变（`display` 衬线标志保留但无引用） | lib/ 零引用，保留不动 |

排版规则：
1. **衬线只剩一处**：品牌字「CC Helper」（`fontFamily: 'serif'` + `serifStack` 兜底，chat_page.dart:370-371）。`SettingsPageTitle`（settings_widgets.dart:707-708）与 `DataCenterAppBar`（data_center_widgets.dart:493-494）两处手写衬线**删除**，改用 `h1`。
   - ⚠️ **这是与现役规范直接冲突的一条**：`design-spec.md` §1.1「衬线范围 = 页面/区块/卡片标题及品牌标记」、`design-tokens.md` §4.3「✅ 用衬线：页面主标题 H1 / 区块标题 H2 / 卡片标题 H3 / 物品名」、`design-direction.md:31「页标题用完整衬线回退栈」` 全部要改写（清单见 §12.0 第 2 条、后果见 §13 风险 13、评审讨论见 §14）。
   - **想保留旧识别点时的最小改法**（供用户在拍板时二选一）：把 `AppFontScale.h1` 的 `serif` 标志由 B 定的 `false` 改回 `true` 即可让页标题继续走衬线栈——**不涉及任何令牌改值**，也不改 h2（品牌字）与 h3；但页标题 22/700 衬线在冷调钴蓝底上偏"复古"，与 M3E 的方向相反。这是产品级取舍，不是排版细节。
2. **数字一律 tabular**：金额、日期、天数、计数、体重（V2 不动）。
3. **字重只做对比**：700 只给标题与结果卡摘要；600 给对象标题、分组标题、动作钮、选中 chip；500 给 micro、行标题；正文 400。
4. 中英文混排沿系统字体（`sansStack`，Android 实际落到 Noto Sans CJK），不内置、不下载字体。
5. 长文本：气泡与说明自然换行、不截断；标题类用 `maxLines: 1` + `FittedBox(scaleDown)`（§11）。
6. 行高：标题 1.30–1.35、正文 1.60、次文字 1.50、胶囊 1.40。

---

## 5 形状体系（圆角 / 描边 / 阴影）

**圆角**（六档只改一档，D-3「卡片圆角 ＞ 内部元素圆角 ＞ 卡片内边距」仍成立：卡片 28 ＞ 内部块 12，且 28 ＞ 横向内边距 16 ＞ 纵向内边距 12，与现行 22 ＞ 12 / 16 同一口径；r-lg=20 与 r-xl=28 分别对应 M3E 的 large-increased / extra-large）：

| 令牌 | 值 | 用在哪 |
| --- | --- | --- |
| `r-xl` | 28 | 结果卡、设置分组卡、详情字段卡、底部面板顶角 |
| `r-lg` | 20 | 所有 AlertDialog（含强确认）、空态图标位（56dp 圆角方） |
| `r-md` | 16 | 用户 / 助手气泡（尾巴 `r-xs`）、输入框、对话框内 48 高选项行、降级横幅 |
| `r-sm` | 12 | 简报块、错误块、提醒预览、候选行、数据中心 48dp 图标位 |
| `r-xs` | 8 | 24dp 模块徽章、骨架条、日历格 |
| `r-pill` | 999 | chip、所有按钮、胶囊、开关、发送 / 语音圆钮（44 方形取 pill 即圆） |

**描边**（见 P1 清单）：描边宽只有 1dp 与 2dp（焦点环 / 聚焦错误）；唯一例外是既有的通知落点高亮 1.5dp（钉在 `test/chat/notify_cold_start_test.dart:170-181`，B 不改）。受管描边统一 `line-input` / `line-btn` / `line-check` / `line-mark` 同值（`#667085` / `#98A1B3`），保证任何底色上 ≥ 3:1；未选 chip 也走 `line-input`，不再用低对比的 `line-2` 当控件边界。**结果卡的模块徽章保留 1dp 身份色描边**（`accent-N` on `accent-bg-N`，实算 3.90–9.82 浅 / 3.44–7.77 深，均 ≥3:1）——身份色只走描边 / 图形通道，不进任何文字通道（V13 不动），这条描边是"这是模块身份色、不是品牌色"的唯一标记，在深色下还能顺带把身份徽章与品牌徽章（`tag-bg` 底）区分开；只有**今日简报卡**例外，它用品牌徽章。**回到最新浮钮**另加 1dp `line` 内描边（浅 `#C5CCDA` / 深 `#353B48`，令牌值），不属于身份色描边；它与结果卡同为 `surface` 底，内圈用于在卡面上维持图形边界，投影继续表达浮层关系。

**阴影**：卡片体系零投影（tonal 代替）。投影只给"浮在内容之上"的件：`shadow-float`（回到最新浮钮）、`shadow-e2`（对话框、菜单、SnackBar）、`shadow-e3` 保留给将来。色基由暖褐 `rgba(63,48,36,α)` 换成冷墨 `rgba(24,39,75,α)`，α 逐值不变；深色全部沿用现行黑色基。

---

## 6 层次与留白节奏

**层级（从后到前）**：

| 层 | 浅色 | 深色 | 用什么分开 |
| --- | --- | --- | --- |
| L0 页面 | `bg #FBFCFE` | `#12141A` | — |
| L1 容器 | `surface #ECF1FA` | `#1C2029` | 色阶（ΔE00 4.09 / 4.08），无描边无投影 |
| L2 容器内块 | `surface-2 #DFE6F3` | `#262B36` | 色阶（2.94 / 3.57），方向随容器阶梯翻转 |
| L3 凹陷 / 置灰 | `surface-sunken #D0D9E8` | `#171A21` | **两套主题都比 L1 容器暗**（ΔE00 5.98 / 2.16）+ 文字换 `text-disabled`；它是"挖下去"的一档，不参与抬升阶梯 |
| 浮层 | `surface` + `shadow-e2` | 同 | 投影 + 遮罩 `mask` |
| 品牌染 | `tag-bg #DCE6FB` | `#1E2B4C` | 色相（vs 卡片 ΔE00 5.31 / 10.72） |
| 语义染 | `danger-bg` / `warn-bg` / `ok-bg` / `surface-note` | 对应深色 | 色相 + **文字** |

**留白**（`AppSpacing` sp1–sp8 不变：4 / 8 / 12 / 16 / 20 / 24 / 28 / 32）：

- 页面左右 16；页顶 8（AppBar 之下）；页底 32（最后一个区块之后）
- 卡片内边距纵向 12 × 横向 16（不变）；卡内元素间 8；卡内分区之间 12
- 卡与卡之间 12（对话流内 10）；区块之间 24（设置分组之间 20）
- 底栏（输入区 / 保存条 / 动作条）内边距纵向 8 × 横向 16 + 底部安全区
- 列表行内边距纵向 10 × 横向 16，行最小高 60（设置行 56）
- 图标与文字 8；胶囊内边距 0×8；按钮内边距 0×16、最小高 44

**节奏**：页面留白永远是 4 的倍数；同一屏最多三层色阶（页面 / 卡 / 块），第四层只用描边或文字，不再叠色。**置灰 / 凹陷是唯一的第四层，且它永远是"比容器更暗"的一档**（两套主题一致，见 §3.4）。

---

## 7 组件规格（13 类）

> 尺寸单位 dp。热区一律 ≥ 44×44；文字色 / 底色全部取 §3 令牌。

### 7.1 气泡（message_bubble.dart）
- 用户气泡：右对齐，`primary` 实底、纯白字 16/400 lh 1.6、无边框，`r-md` 16 + **右下尾巴** `r-xs` 8，最大宽 min(76%, 300dp)，内边距 12×14。
- 助手气泡：左对齐，`surface` 底、`text` 字、**无边框**（现 1dp `line` 去掉），`r-md` + **左下尾巴**，同宽约束。
- 头像：28dp 圆 `tag-bg` + 16dp glyph `primary-deep`，只在连续助手消息首条显示（不变）。
- 失败态：右上 16dp `error_outline` `danger` + 原因行 14 `danger-deep` +「重试」`primary-deep` /「放弃」`text-sub`，热区 ≥ 44，Key `chat-retry-button` / `chat-abandon-button` 不变。
- 状态胶囊「排队中」「已放弃」：`label-bg` / `label-fg`，12/500，`r-pill`，高 22。
- 时间戳：右下 HH:mm，12 `text-sub`，tabular。

### 7.2 结果卡（result_card.dart）
- 基座：占满宽、内边距 12×16、`surface` 底、`r-xl` 28、**无描边无投影**；失败卡保留 1dp `line-danger` 描边（这是唯一的描边卡）。
- 卡头：**24dp 模块徽章**（`accent-bg-N` 底 + 14dp glyph `accent-N`，`r-xs` 8，**保留 1dp 身份色描边**——身份/品牌可分，见 §5）+ 模块名 13/600 `text-2` + 右侧「已修改」胶囊（`hint` / `surface-note`）+ 状态胶囊。
- 卡头的弹性规则（窄屏 / 大字号必须实现）：模块名 `Flexible`（maxLines 1，超长省略），**两个胶囊装进 `Flexible` + `Wrap(alignment: end)`**——可用宽不足时「已修改」/ 状态胶囊整体换到第二行（卡头变两行，卡高 +30），胶囊文字永不截断。依据见 §11「结果卡头」一行。
- 状态胶囊六态（ok / failed / cancelled / confirmPending / needsInput / candidates）：高 22、`r-pill`、12/500、**前置 6dp 圆点与字同色**（文字是状态的第一载体，圆点只是装饰）；配色：ok→`ok`/`ok-bg`，failed→`danger`/`danger-bg`，cancelled→`label-fg`/`label-bg`，其余沿现行映射。
- 摘要：16/700 `text`（「已记一笔支出 · ¥35.00」「这件没加上」）。
- 今日简报卡：摘要「今日简报 · YYYY-MM-DD」16/700 + 引导句 12 `text-sub` + **2×2 块阵**（`surface-2` 底 `r-sm` 12，块内 10×12，块标题 12/500 `text-sub`，块内容 12 `text` tabular）；宽 < 280dp 纵排。简报卡的徽章**改用品牌徽章**（`tag-bg` 底 + `primary-deep` glyph）：现用 `accent-planned` 在自身底上只有 1.42:1（浅色，实算），图标几乎看不见——这是既有缺陷，B 不改冻结令牌值，只在简报卡上换用品牌色（6.96 / 7.38）。
- 字段行：标签 14 `text-sub` 左、值 14 `text` 右，数字 tabular，行高 ≥ 24；默认最多 3 行 +「展开全部字段」/「收起字段」Key `card-expand-fields`。
- 动作行：1dp `line` 分隔 + `Wrap(12/12)` 的 **13/600** 文字钮（`action` 级）`primary-deep`，高 44、宽随文字、Key `card-action-{id}`；危险动作用 `danger`；置灰用 `text-disabled` + `surface-sunken` 底 + 13 `hint` 提示行。
- 失败卡：`failureReason` 14 `danger-deep` + `pageHint` 12 `text-sub`。
- 候选卡：行 `Key card-row-$i`、最小高 44、`r-sm`；选中 `tag-bg` + `check_circle` `primary-deep`，未选 `surface` + `radio_button_unchecked` `text-sub`；行标签 16 / 右值 14 tabular；动作「确定」。
- 趋势折线卡：120 高 CustomPaint，线 `accent-4` 2px，网格与轴线 `track-bg`，点标 k 缩写 12 `text-sub`，「逐月金额」展开后 14 tabular（逻辑不变）。

### 7.3 确认卡（result_card 确认分支）
- 问句 16/700 `text`；范围 14 `text-sub`；不可逆提示 14 `danger` 600。
- 动作：「取消」13/600 `text-sub`；**「确认执行」= 色调危险钮**：`danger-bg` 底 + `danger` 字、**无描边**，最小 120×50，`r-pill`（现为 `line-danger` 描边 + surface 底）。控件类型**仍是 `OutlinedButton`**（`side: BorderSide.none` + `backgroundColor: danger-bg`）——见 §12.3 关于 `find.widgetWithText(OutlinedButton, …)` 断言的说明。
- 文案不变（`card_helpers.dart` 的「确认执行」/「确认」+「取消」）。

### 7.4 输入区（chat_composer.dart）
- 底条：`surface` 底、**去掉上缘 1dp `line`**、内边距 (16,8,16,8+安全区)；键盘弹出时安全区归零（CHAT-AC-21 不变）。
- 输入框：`bg` 底（比底条亮一档）、1dp `line-input` 静息描边、聚焦 2dp `primary-deep`、`r-md` 16、内边距纵向 11 × 横向 12（现行值不变，chat_composer.dart:356-359）、占位「和 CC Helper 说点什么」16 `text-sub`；单行高 44、多行 44–120 自适应。
- 发送钮：44dp 圆，可用 = `primary` 底 + 纯白 `arrow_upward`；禁用 = `surface-sunken` 底 + `text-disabled` 图标；Key `chat-send-button`。
- 语音钮：44dp 圆，可用 = `surface` 底 + 1dp `line-input` + `primary-deep` mic；录音中 = `primary` 底 + 白 mic；置灰 = `surface-sunken` + `line-disabled` + `text-disabled`（换色不换透明度，CHAT-AC-25）；Key `chat-voice-button`。
- 计数行 `chat-counter` 12 `text-sub`，超限「超出上限，请精简」`danger`。
- 录音条 `chat-voice-recording`：`surface-note` 底 + `r-md`、**去掉虚线语义描边**、静态波形 `hint` +「松手结束 · 正在听…」14 `hint`。
- 语音提示行 `chat-voice-hint`：14，失败原因 `danger`，置灰原因五种文案不变。

### 7.5 列表项（DataCenterRowTile，data_center_widgets.dart:21-103）
- 行最小高 60，内边距 10×16，行间 1dp `line-2`（缩进 16）。
- 第一行：标题 16/500 `text`（自然换行）+ 分类标签（`label-bg` / `label-fg` 12/500 `r-xs` 8，与现行一致）；第二行：副标题 14 `text-sub`（「乳品 · 还剩 2 天」）。
- 右侧：状态值 14 tabular（「已过期」→ `danger`、「即将到期」→ `warn`、其余「时间充足 / 已处理」→ `text-2`）+ 6dp 同色圆点 + `chevron_right` 18 `text-sub`；状态文字永远在，圆点只是辅助。
- 筛选 chip 行：高 60 横向滚动；chip 视觉高 32、热区 44、`r-pill`、内边距 0×14、14 字；选中 `primary` + **纯白 `chart-text` 600 字 + 纯白选中勾**（勾由 `checkmarkColor` 画；沿用 `primary-deep` 在 primary 底上只有 1.69:1 / 2.41:1，勾会看不见），未选 `surface` + 1dp `line-input` + `text-2` 500（受管描边 ≥3:1）。
- 分组标签（体重按日期）：12/600 `text-sub`，左 16，上 16 下 4。

### 7.6 详情（module_detail_page.dart）
- 头：对象标题 18/600 `text`（自然换行）+ 状态胶囊（规则同 7.2），下方 12 间距。
- 字段：**装进一张字段卡**（`surface` 底 `r-xl` 28，无描边；现为裸行 + 1dp `line-2`）：行内标签 14 `text-sub` 左、值 16 `text` 右对齐 tabular，行最小高 44，行间 `line-2` 缩进 16；标签列宽 min(96×字号倍数, 卡内宽 42%)，超出即上下堆叠（§11）。
- 待办「通知完成未确认」行：`tag-bg` 底整行可点 + 右侧 `chevron`（语义不变）。
- 笔记正文：小标题「正文」14 `text-sub` + 正文 16/400 `text`（不渲染 Markdown）。
- 习惯：内嵌 `HabitHistoryCalendar`（§9 habit-calendar）。
- 动作条：`surface` 底、**去掉上缘 1dp `line`**、`Wrap(12/8)`；**唯一主动作**（今天打卡 / 标记已处理 / 完成）= `primary` 实底 + 纯白 44 高 `r-pill`；其余 = 次级钮 `surface` 底 + 1dp `line-btn` + `text` 字 44 高 `r-pill`；危险钮（删除 / 撤销今天打卡…）= `danger-bg` 色调钮 + `danger` 字；忙态全部禁用（`surface-sunken` + `text-disabled`）。
- 反馈条：错误 `danger-bg` / `danger-deep` + 20dp `error_outline` `danger`；提示 `tag-bg` / `text-2` + 20dp `info` `primary-deep`；14 字；`r-sm`；贴在动作条上方。
- 页脚「到对话中修改这条」14 `text-sub`；「设为系统闹钟」次级钮。

### 7.7 表单（module_form_page.dart）
- 字段标签 14 `text-sub` 在输入框上方 6；helper 12 `text-sub` 在下方 4。
- 输入框：比所在容器高一档的色阶底（页面 `bg` 上用 `surface`；对话框 `surface` 上用 `bg`）+ 1dp `line-input` + 聚焦 2dp `primary-deep` + `r-md`；数字字段 tabular。
- 选择 / 日期 / 时刻行：48 高、同输入框底与描边、`r-md`，右侧值 16 `text` + `expand_more` 20 `text-sub`。
- 校验错误块：`danger-bg` 底 `r-sm` + 18dp `error_outline` `danger` + 文字 14 `danger-deep`，位于保存条上方，内边距 10×12；**出错的字段本身**同步 1dp `line-danger` 描边（聚焦错误 2dp `danger`），并把焦点送到首个错误字段——错误块负责汇总，字段描边负责定位。
- 保存条：`surface` 底、无上缘线、56 高撑满 `r-pill` FilledButton「保存」/「正在保存…」（`primary` + 纯白 16/600）。
- 提醒预览块：`label-bg`（需确认时刻时 `warn-bg`）`r-sm`，三态不变。
- 脏稿保护对话框、「保存会清除原有的其他到期信息」对话框：走 7.12 规范。

### 7.8 按钮
| 类 | 高 | 形 | 底 / 字 | 用在哪 |
| --- | --- | --- | --- | --- |
| 主按钮 | 56（卡内 50） | `r-pill` | `primary` + 纯白 16/600 | 保存、今天打卡、确认执行（危险版见下） |
| 色调危险钮 | 50（最小 120 宽） | `r-pill` | `danger-bg` + `danger` 14/600 | 确认执行、删除、清空、撤销今天打卡 |
| 次级钮 | 44 | `r-pill` | `surface` + 1dp `line-btn` + `text` 14/600 | 编辑、取消完成、先别提醒、复制到剪贴板 |
| 色调品牌钮 | 44 | `r-pill` | `tag-bg` + `primary-deep` 14/600 | 「去设置」「新增」 |
| 文字钮 | 44 | — | `primary-deep` 13/600（卡内）/ 14/600（其余） | 结果卡动作、对话框动作、「重试」 |
| 中性文字钮 | 44 | — | `text-sub` 14/600 | 「取消」「放弃」 |
| 图标钮 | 44 | 圆 | `text-2` 24dp 图标 | 顶栏数据中心 / 设置 / 溢出、月份切换 |
| 禁用 | 同类 | 同类 | `surface-sunken` 底 + `text-disabled` 字/图标 + 1dp `line-disabled` | 任何类的禁用态 |

### 7.9 胶囊（pill）
- 状态胶囊：高 22、内边距 0×8、12/500、`r-pill`；配色对：`ok`/`ok-bg`、`danger`/`danger-bg`、`warn`/`warn-bg`、`label-fg`/`label-bg`、`hint`/`surface-note`。
- 状态胶囊前置 6dp 圆点（同字色）；列表行的**分类标签**不是状态胶囊，用 `r-xs` 8 的小标签（见 7.5）。
- 胶囊永远有文字，不只靠颜色（V9）。

### 7.10 开关（settings_page.dart:1461-1477）
- 开：轨 `primary`、滑块纯白（`chart-text`）；关：轨 `surface-sunken`、1dp `line` 描边、滑块 `text-2`；忙态禁用。
- 尺寸沿 Material 默认（Material 3 Switch），热区 ≥ 44；开关旁永远有行标题与说明文字（状态不只靠颜色）。

### 7.11 分组卡（SettingsGroup / SettingsRow）
- 分组标题 14/600 `text-sub` **移到卡片外**（左 16、上 20 下 8）；卡片 `surface` 底 `r-xl` 28、**去掉 1dp `line` 描边**；组间 20、页边 16。
- 行最小高 56、内边距 10×16；标题 16/400 `text`、说明 14 `text-sub` 自然换行；右值 14 `text-2`（maxWidth 180）+ `chevron_right` 18 `text-sub`；危险行标题 `danger`。
- 行顶 1dp `line-2`（首行无）并入本行热区；无 onTap 的行无 InkWell。
- 组级说明 14 `text-sub` 在组内末行下方 12。

### 7.12 对话框（AlertDialog / 单选 / 文本输入 / 强确认）
- 基座：`surface` 底、`r-lg` 20、**去掉 1dp `line`**、加一层 `shadow-e2`；宽 min(360dp, 屏宽 − 32)；内边距 24；内容可滚动。对话框可访问名称关联标题，模态期间隔离键盘 / 读屏焦点。
- 焦点与关闭契约（遵循 `design-spec.md:131-135,313,425`）：默认焦点落在「取消」，危险执行钮不得自动取得初始焦点；Tab / Shift+Tab 顺序与视觉 / 阅读顺序一致，窄屏上下排布为「取消」后「执行」，宽屏同排为左取消、右执行。Escape / Android 系统返回 = 取消且不写数据；关闭后焦点归还触发入口，调用方失效时回到其可见祖先。取消是 `TextButton`，危险执行项保留测试所依赖的 `OutlinedButton` 控件类型，但以无描边色调危险填充绘制；非破坏性执行钮仍为主色 FilledButton。不可把焦点环与容器描边混为一项：键盘焦点环用 2dp `primary-deep`，而非深色 primary。
- 标题 18/700 `text`（`h3` 的字号 + 标题字重 700，与现役强确认标题 700 同级）；说明 / 范围行 14 `text-sub` lh 1.5；不可逆行 14 `danger` 600。
- 遮罩：改用令牌 `mask-strong`（真源附录 B.2 注「强遮罩（对话框 / 模态）」；浅 `rgba(16,24,40,.42)` / 深 `rgba(4,3,2,.78)`）。现状是 `lib/` 里 8 处 `showDialog`（settings_widgets.dart:308 / 387 / 575、module_form_page.dart:610 / 892、module_list_page.dart:938 / 1110 / 1160）与 1 处 `showModalBottomSheet`（settings_page.dart:1056）都**没有传 `barrierColor`**，走 Flutter 默认的 black54、不随主题取色，也不受令牌守卫约束；B 落地时对话框调用处传 `barrierColor: tokens.mask('mask-strong')`，底部面板传 `tokens.mask('mask')`。预览页两处对话框遮罩已按此值绘制。
- 单选对话框：选项行 48 高、`r-md`、16 `text`，选中项右侧 20 `check` `primary-deep`；「取消」44 中性文字钮。
- 日期选择器：目标面 `surfaceContainerHigh → surface`。Material 3 默认 disabled 前景不符合正文阈值，须由 `DatePickerThemeData` 显式提供 disabled 状态覆盖，不能只依赖 `ColorScheme`：`dayForegroundColor`（不可选日期）、`yearForegroundColor`（不可选年份）、`todayForegroundColor`（当前日专用状态）在未选中的 `WidgetState.disabled` 时统一返回不透明 `text-disabled`，不得叠加 38% alpha；若 `selected` 与 `disabled` 并存，必须先解析 `selected`，用纯白 `chart-text` 对应 primary 选中底（白字 on primary ≥4.56），不得把禁用墨色压在 primary 底上。enabled / focused / pressed / hovered 仍按各自显式映射保留。锁定源码默认日 / 年 / 当前日 disabled 分别使用 onSurface / onSurfaceVariant / primary 的 38% 透明度；相对 picker surface 实算为浅色 2.35 / 2.01 / 1.70、深色 3.24 / 2.83 / 1.56。改用不透明令牌后均为浅 5.93、深 6.66（本提案内计算器实算；§14「第二轮评审」与附录 A.1）。
- 时间选择器：锁定依赖 `material_ui: 1.11.1` 的 `TimePickerThemeData` / M3 defaults 中没有 `WidgetState.disabled` 颜色分支，默认时钟盘文字和时段控件不暴露独立禁用文字态；不得编造默认禁用态或报告它通过。若产品在时间选择器中增加 disabled 输入控件，必须在调用方显式用 `text-disabled` 不透明色和 `line-disabled` 边界（适用时）映射，再对实际组件目标面实算 ≥4.5 / ≥3。时间 / 日期选择器其它状态仍须经真实 widget 验证。
- 文本输入对话框：标签 14 `text-sub` + 输入框（7.7 规则，底 `bg`）+「取消」/「保存」。
- 强确认（`showStrongConfirm`）：标题 18/700；范围行逐行 14 `text-sub`；不可逆行 `danger` 600；动作「取消」`text-sub` ≥ 44 + 执行钮：破坏性 = **色调危险钮**（`danger-bg` + `danger`，最小 120×50 `r-pill`，无描边），非破坏性 = `primary` 实底 + 纯白。**执行钮的控件类型保持 `OutlinedButton`**（`side: BorderSide.none` + `backgroundColor: danger-bg` + `foregroundColor: danger`）——`test/settings/settings_batch10_test.dart:386-396` 用 `find.widgetWithText(OutlinedButton, '清空记账')` 按控件类型定位，改成 FilledButton / TonalButton 会让断言 0 命中（§12.3 已列为硬约束）。文案规则不变（该测试 360-435 行钉的"写清范围 + 不可逆行 danger 600"保持）。**空间/焦点顺序锁定**：默认 `取消` 获初始焦点；视觉、键盘 Tab 和读屏顺序先取消后执行；宽屏按钮同排时取消在左、执行在右；<300dp 或系统字号 ≥1.5× 则从上至下「取消→执行」垂直堆叠，保持全宽点击区；执行钮绝不默认聚焦。Escape 与 Android 系统返回等同取消、无数据写入，关闭后归还焦点至触发入口；取消热区 ≥44。
- 分类管理 / 新增分类 / 改名 / 脏稿保护 / 清除到期信息确认：全部走本规范；就地错误块同 7.7。类别管理对话框的独立改版与状态见 §9.6、镜头 `dc-category-manager`。

### 7.13 底部面板（showModalBottomSheet）
- `surface` 底、顶角 `r-xl` 28、**去掉 1dp `line`**、拖动柄 4×32 `r-pill` `line-input`；标题 18/700、说明 14 `text-sub`；ListTile 最小高 56、标题 16 `text`、副标题 14 `text-sub`、右侧 24dp `text-2` 图标；遮罩 `mask`。

### 7.14 其它共用件
- 顶栏：56 高、`bg` 底。对话页顶栏保留规范所要求的 `line` 下缘线（`design-spec.md:87`）；数据中心 / 列表 / 详情 / 表单 / 设置按其当前契约保留 `line` 下缘线，只有各调用点的**额外卡片式边框 / 投影**移除（不能把组件设计意图误解为全局删除 DataCenterAppBar 的线）。对话页标题 = 品牌字衬线 20/700；其余页标题 = `h1` 22/700；动作图标 `text-2`，热区 44。
- 回到最新浮钮：视觉 40 圆 `surface` 底 + **1dp `line` 内描边**（在同为 `surface` 的结果卡上仍有边界）+ `shadow-float` + 20dp `arrow_downward` `primary-deep`，热区 44，位移避让不变；角标配色不变（AD-028）。
- 处理中指示：20 高胶囊三圆点（`primary-deep`）+「正在处理…」14 `text-sub`，liveRegion 不变。
- 置灰 / 禁用态：`surface-sunken` 底 + `text-disabled` 字/图标（控件类再加 1dp `line-disabled` 描边）；**该底在两套主题里都比容器暗**（浅 `#D0D9E8` / 深 `#171A21`），所以禁用的发送圆钮在深色下是"沉下去"的圆，而不是全站最抢眼的一块（语义与现行实现一致，见 §3.4 / §13 风险 14）。
- 降级横幅：距页边 16、`r-md` 16、`surface-note` 底、**无边框**、16dp `info_outline` `hint` + 13→14 字 `hint` + 文字钮「去设置」/「重试」`primary-deep`；三态文案不变。
- 通知落点高亮：1.5dp `primary-deep` 描边 + `surface-note` 底，2 秒撤（钉在 notify_cold_start_test.dart:170-181，不动）。
- 空态：列表 / 数据中心用 56dp 圆角方（`r-lg`）`tag-bg` + 28dp glyph `primary-deep`；标题 16/600 `text`；说明 14 `text-sub`；动作 = 色调品牌钮。对话空流引导用 48dp `r-md` 徽章（§9.1），两者大小不同是刻意的（对话页是主入口，徽章略小）。
- 错误态：56dp 圆角方 `danger-bg` + 28dp `error_outline` `danger`；文案 14 `danger-deep`；「数据没有被改动，原始记录还在。」；「重试」色调品牌钮。
- 骨架：`track-bg` 条 `r-xs`，**静态不做闪光**（中低端机）；行高与真实行一致；骨架区上方或旁边给一行 14 `text-sub`「正在读取…」并带 `Semantics(label: '正在读取…')`——加载 ≠ 空，动画被系统关闭时也仍有文字。
- SnackBar：`text` 底 + `bg` 字 14；错误变体 `danger-bg` + `danger-deep`（沿现行清空失败提示）。

---

## 8 动效原则

1. 只有三个时长：**200ms**（chip、开关、按压态、胶囊出现）、**240ms**（对话框、底部面板、卡片进入、浮钮位移）、**2000ms**（通知落点高亮，不变）。全部 ease-out：200ms 用 `cubic-bezier(.2,0,0,1)`，240ms 用 `cubic-bezier(.05,.7,.1,1)`（M3 emphasized-decelerate 的形态）。M3 Expressive 的官方方向是 spring-based motion；B 不引入弹簧库、不改 `AnimationController` 之外的东西，用短时曲线换低端机稳定——这是刻意的取舍，见 §13 风险 11。
2. 按压不抬阴影：按压反馈沿 Material 水波（既有 InkWell），不做阴影位移、不做缩放。
3. 处理中指示：三圆点 1.2s 循环，幅度 4dp；`disableAnimations` 时圆点静止，仅靠「正在处理…」文字 + liveRegion。
4. 骨架静态、无闪光；列表不做进入交错动画。
5. 不做视差、不做模糊、不做渐变动画、不做实时阴影。
6. 系统移除动画时给文字（processing_indicator / 反馈条 / 空态 都有文字兜底）。

---

## 9 逐页改版说明（15 个页面 / 状态 / 平台面，按页面清单）

| 序号 | 页面 / 状态 | 预览 / 说明位置 |
|---|---|---|
| 1 | chat-home 对话主流程 | `chat` |
| 2 | chat-empty 空流引导 | `chat-empty`；§9.1 |
| 3 | chat-cards 结果卡与失败卡流 | `chat-cards` |
| 4 | chat-composer 输入与语音状态 | §9.3 |
| 5 | dc-home 数据中心入口 | `dc-home` |
| 6 | dc-list 模块列表 / 分类筛选 | `dc-list` |
| 7 | dc-category-manager 分类管理 | `dc-category-manager-initial`（无遮挡初始态）、`dc-category-manager`（叠层状态）、`dc-category-confirm`（独立确认），§9.6 |
| 8 | dc-detail 模块详情 | `dc-detail` |
| 9 | habit-calendar 只读习惯历史 | `habit-calendar` |
| 10 | dc-form 新增物品表单与校验 | `dc-form` |
| 11 | settings 设置主页面 | `settings` |
| 12 | settings-dialogs 设置单选与组件家族 | `settings-dialogs` |
| 13 | strong-confirm 全量清除强确认 | `strong-confirm` |
| 14 | home-widgets 桌面小组件原生面 | §9.13 / §10.2（HTML 不仿冒 RemoteViews） |
| 15 | launch-splash 原生启动页 | §9.14 / §10.1（HTML 不仿冒原生窗口） |

镜头计数与页面清单计数不同：原生小组件 / 启动页只给实现规格，不用网页 mock 冒充真实宿主画面；§0.1 的 14 个基础 HTML 镜头覆盖所有可用 HTML 展示的界面和状态。其中类别管理具有初始态、含内嵌删除确认态、独立删除确认态三种独立评审镜头，避免只评估叠层遮挡状态。

### 9.1 chat-home 对话页（主流程）
**现状问题**：顶栏下缘 1dp 线 + 衬线标题（chat_page.dart:353-405）把页面切成"两截"；助手气泡 1dp 描边 + 卡片 1dp 描边 + 底条上缘线，一屏里线太多；暖纸底 + 梅子紫实底气泡饱和度低，和 2026 年的系统应用放在一起显得"旧"；空流引导用 28dp 圆形铃铛（chat_page.dart:754-813）偏小、问候语 17 衬线。
**改成什么样**：
- 顶栏：`bg` 底；**保留 `design-spec.md:87` 要求的 1dp `line` 下缘线**（不采用“无线”概念覆盖现役契约）；品牌字衬线 20/700 不变；数据中心 / 设置 / 溢出三个图标钮 `text-2`、热区 44；溢出菜单仍只有「清空对话历史」。
- 流：页边 16、卡间距 10；用户气泡 `primary` 钴蓝 + 纯白 16 字、`r-md` + 尾巴；助手气泡 `surface` 无描边；头像 28dp `tag-bg`。
- 历史头三态 / 处理中 / 失败态 / 胶囊 / 时间戳 / 落点高亮 / 回到最新浮钮：结构与 Key 全部不变，只换令牌值。
- 空流·无密钥：**48dp `r-md` 品牌徽章**（`tag-bg` + 24dp `notifications_none` `primary-deep`）+「你好，我是 CC Helper。」18/600 + 引导正文 16 `text` +「密钥只存本机，设备直连服务商。」14 `text-sub` +「去设置」色调品牌钮 44；`ChatCopy.noKeyGuide` 文案不变。整组在消息区**垂直居中、文案居中**（不再顶到 40dp 处），上方仍留给降级横幅。
- 空流·已配置密钥：中性欢迎语 `_emptyGuideWithKey` 16 `text-sub` 居中，不出徽章。
- 空流预览独立镜头 `chat-empty`：品牌顶栏、（如无 key）降级提示、消息区垂直居中的问候徽章 / 引导语 /「去设置」按钮、底部空输入区；预览不绘制系统状态栏；深浅主题完全覆盖。此镜头展示已配置和无密钥的一种代表性空态，具体按单镜头标注状态。
- 历史读取失败：只显示顶部 14 `danger-deep` 小字，不出空引导（逻辑不变）。
- 降级横幅：7.14 规范。清空失败 SnackBar：`danger-bg` / `danger-deep`。
- 深色：整页按 §3.4 翻转（气泡仍是 `primary` 实底 + 纯白）。

### 9.2 chat-cards 对话流内结果卡族
**现状问题**：卡片 22 圆角 + 1dp 描边，与气泡、底条的线叠在一起层级靠"框"而不是"面"；20dp 模块图标位带描边显得碎；摘要 15/700、字段 13/14 偏小；危险主钮用描边空心，与"不可逆"的分量不匹配；简报卡图标位 `accent-planned` 在自身底上浅色只有 1.42:1（深色 5.17）几乎看不见。
**改成什么样**：7.2 / 7.3 规范——`surface` 底 28 圆角无描边（失败卡 1dp `line-danger`）；**24dp 模块身份徽章保留 1dp 对应 `accent-N` 身份色描边**，今日简报卡改用品牌徽章（品牌徽章本身无身份色边）；摘要 16/700；字段 14 / 值 14 tabular；状态胶囊加圆点；动作行 13/600 不变；确认卡执行钮改色调危险钮；简报卡 2×2 块 `surface-2` + 品牌徽章；候选行 `r-sm` 选中 `tag-bg`；趋势卡线 `accent-4`、网格 `track-bg`；置灰动作 `surface-sunken` + `text-disabled` + `hint` 提示行。

### 9.3 chat-composer 输入区与语音
**现状问题**：底条 `surface` + 上缘线 + 输入框 `surface-2` + `line-input` 描边，三层线叠在 60dp 里；发送 / 语音圆钮描边偏重。
**改成什么样**：7.4 规范——底条 `surface` 无线；输入框 `bg` 底 + 1dp `line-input`（受管描边 ≥ 3:1 必须保留）+ 聚焦 2dp `primary-deep`；发送 44 `primary` 圆；语音 44 `surface` 圆；置灰 `surface-sunken` + `text-disabled`；录音条 `surface-note` 无虚线描边；五种置灰原因文案与草稿回填逻辑不变。

### 9.4 dc-home 数据中心入口
**现状问题**：40dp 图标位带描边 + 1dp 行分隔线 + 衬线标题，信息密度像设置页；模块说明 11 号字太小。
**改成什么样**：
- 顶栏「数据中心」`h1` 22/700 无衬线；保留规范 `--line` 下缘线（`design-spec.md:87`），不删除 `DataCenterAppBar` 共用线。
- 六行入口：**48dp `r-sm` 图标位**（`accent-bg-N` + 22dp glyph `accent-N`，无描边）+ 名称 16/600 `text` + 说明 14 `text-sub` + 右侧计数 16 tabular `text-2`（失败「读取失败」14 `danger`）+ `chevron_right` 18；行最小高 76、内边距 12×16、行间 `line-2`。
- 骨架 / 失败卡 / 框架异常卡：7.14 规范；文案不变（「数据没有被改动，原始记录还在。」）。
- 模块文案与身份色映射不变（物品 accent-1 / 记账 accent-4 / 待办 accent-5 / 体重 accent-3 / 笔记 accent-6 / 习惯 accent-7）。

### 9.5 dc-list 模块列表页（六模块共用）
**现状问题**：chip 视觉高 35 + 描边、行 56 高 + 13 号副标题 + 右侧 13 号状态值，已过期 / 即将到期只靠小字颜色区分；空态 64dp 圆形图标。
**改成什么样**：
- 顶栏模块名 `h1` +「新增」色调品牌钮（Key `dc-add`）。
- 筛选区：chip 行高 60、chip 32 / 热区 44 / 胶囊 / 选中 `primary` + 纯白；搜索框同 7.7 输入框；记账月份 ◀ ▶ 图标钮 44 `text-2`。
- 行：7.5 规范；**状态永远有文字**：第一行标题 + 分类标签，第二行「分类 · 还剩 N 天」14，右侧状态值 14 tabular（「已过期」`danger`、「即将到期」`warn`、其余 `text-2`），并配 6dp 同色圆点。
- 分页尾部「上拉加载更多」/「已经到底」12 `text-sub`；空态 / 筛选空态 / 骨架 / 失败：7.14 规范，文案与 Key 不变。

### 9.6 dc-category-manager 分类管理对话框（独立镜头）
**现状依据**：`cc_helper_app/lib/data_center/module_list_page.dart:960-1098,1127-1244`；状态包含分类读取中、读取错误、分类行、重命名 / 删除、就地操作错误、新增分类、完成，以及独立删除确认。删除默认分类先行拒绝；非默认分类删除时明确说明物品保留且改为「未分类」，不是删除物品。
**现状问题**：`dialogTheme` 16 圆角 + 1dp 线；行内「改名」「删除」两个文字钮 + 就地错误块，排布紧。原稿虽在列表页章节提过弹窗，没有逐屏说明和独立截图，属于覆盖缺口。
**改成什么样**：7.12 基座（`r-lg` 20 + `shadow-e2` 无描边）；标题「管理分类」18/700；分类行最小高 56、名称 16 `text`、默认项加「默认」标记且仍保留可触发原拒绝提示的删除入口（不伪装 disabled），右侧「改名」14/600 `primary-deep` +「删除」14/600 `danger`，热区各 ≥44；就地错误块 7.7；「新增分类」色调品牌钮 +「完成」主按钮；`_CategoryNameDialog` 输入框底 `bg`、文字验证信息可读；删除分类强确认走 7.12，清晰写出分类名、受影响记录数、保留物品 / 归为未分类、不可撤销。默认焦点「取消」，执行按钮不初始聚焦；窄屏上下按钮先取消后执行；Escape / 系统返回取消且焦点归还「管理分类」调用入口。分类管理分三种镜头：`dc-category-manager-initial`（无遮挡初始对话框，无嵌套确认）、`dc-category-manager`（管理对话框叠加一个删除确认状态）和 `dc-category-confirm`（独立确认），浅深均提供；因此可单独评阅对话框初始布局，也保留危险流程覆盖。

### 9.7 dc-detail 模块详情页
**现状问题**：字段裸排在页面底上、靠 1dp 线分隔，12 个字段的物品详情读起来像表格；动作条上缘线 + 一排空心按钮分不出主次。
**改成什么样**：7.6 规范——对象标题 18/600 + 状态胶囊；字段卡 `surface` 28 圆角无描边、行 44、标签 14 / 值 16 tabular；动作条 `surface` 无线、唯一主动作 `primary` 实底、次级 `line-btn`、危险 `danger-bg` 色调；反馈条带图标；「这条记录已经不在了」走空态规范；强确认（删除 / 标记已处理）走 7.12。

### 9.8 habit-calendar 习惯历史日历
**现状问题**：容器 `surface` + `line-2` 描边 + 16 圆角；日历格 40 高 8 圆角，已打卡 `ok-bg` + 勾，今天 `primary-deep` 描边——在暖纸底上这些都很淡。
**改成什么样**：容器改为 `surface-2` 底 `r-lg` 20 **无描边**（它本身在字段卡之上，用 L2 色阶）；标题「历史日历 · 只读」14/600 `text-sub`；月份导航图标钮 44 `text-2`、边界禁用 `text-disabled`（当前月禁"下一个月"——月浏览范围 = 创建月至当前月，不上探未来），「YYYY 年 M 月」16/600 tabular；星期表头 12 `text-sub`（一 ~ 日，周一起始）；日历格 40 高 `r-xs`、外边距 1：**未打卡格 `bg` 底**（比容器亮，形成"格"感）、已打卡 `ok-bg` + `check` 16 `ok`、今天 **2dp `primary-deep` 描边**（叠在勾上，今天本身不再另给数字 600）、创建前「·」`text-disabled`、未来日期数字 `text-disabled`、过去的未打卡日数字 `text-2` tabular；「查看按日文本」ExpansionTile 行 44；底部说明 12 `text-sub`「日历格没有点击动作，不能补记或修改过去 / 未来日期。」。只读、无点击动作的语义不变（预览镜头 `habit-calendar`）。

### 9.9 dc-form 模块表单页
**现状问题**：输入框 `surface` 底 + `line-2` 描边（描边 1.5:1，不达"受管描边 ≥ 3:1"）、聚焦 `primary-deep`；标签 13 号；错误块在保存条上方但与保存条同色系分不开；保存条上缘线。
**改成什么样**：7.7 规范——标签 14 `text-sub`、输入框高一档色阶底 + 1dp `line-input` + 聚焦 2dp `primary-deep`；错误块 `danger-bg` + 图标 + 14 `danger-deep`，出错字段同步 1dp `line-danger` 并聚焦首错；保存条 `surface` 无线 + 56 高 `primary` 胶囊钮；日期 / 时刻 / 选择行 48 高同款；提醒预览块 `label-bg` / `warn-bg`；校验文案（如「物品名不能是空的。」）不变。日期选择器标题写死「目标日期」是既有缺陷（settings_widgets.dart:533），B 不改文案但建议落地时顺手改为调用方标题——不在本提案范围。

### 9.10 settings 设置页
**现状问题**：分组卡 `surface` + 1dp `line` 描边 + 组标题 16/600 在卡内；行 48 高、标题 15、说明 13；衬线「设置」标题；密钥掩码等右值 14。
**改成什么样**：7.11 规范——分组标题 14/600 `text-sub` 移出卡片；卡 28 圆角无描边；行 56、标题 16、说明 14、右值 14 tabular；开关 7.10；「清除密钥」等危险行标题 `danger`；就地反馈 `SettingsNoteText` 14；八分组顺序、行清单、文案全部不变（AI 能力 / 通知 / 瘦了么 / 保质期 / 显示 / 语言 / 数据 / 隐私与关于）。

### 9.11 settings-dialogs 设置页对话框与底部面板
**现状问题**：单选对话框 16 圆角 + 线；选项行 48 + 20 勾；底部面板 22 顶角 + 线 + 拖动柄。
**改成什么样**：7.12 / 7.13 规范——对话框 `r-lg` 20 + `shadow-e2`、标题 18/700、选项行 48 `r-md` 16 字、勾 20 `primary-deep`（在 `surface` 上 7.70 / 8.63，远高于 3:1；**与 chip 的选中勾不同——chip 底是 `primary`，那里的勾必须纯白**，见 §7.5）；文本输入对话框（密钥 obscure 打码）同款；日期选择器表面随 ColorScheme，但禁用日期 / 年份 / 当前日需显式映射为不透明 `text-disabled`、覆盖默认 38% alpha（§7.12，实算浅 5.93 / 深 6.66）；时间选择器按 Material 3 实有控件状态映射，不声称存在默认 disabled 分支；若之后增加禁用输入控件，依 §7.12 在调用方映射；导出通道面板「备份要放到哪儿？」`r-xl` 28 顶角、ListTile 56、图标 `text-2`；导出反馈三态就地文字不变。（预览镜头 `settings-dialogs` 画的就是 `showSettingsChoice` 的「主题」三档对话框：标题「主题」+ 说明「跟随系统时随系统深浅色自动切换」+ 选项 跟随系统 / 浅色 / 深色 + 选中勾 + 「取消」。）

### 9.12 strong-confirm-dialog 强确认对话框
**现状问题**：`r-lg` 20 + 1dp `line` 描边、标题 17/700 硬编码（settings_widgets.dart:609 附近）、范围行 13、执行钮空心描边——整块像一张卡而不是"需要停下来"的浮层。
**改成什么样**：7.12 强确认规范——`r-lg` 20 + `shadow-e2` 无描边；标题 18/700；范围行 14 `text-sub`；不可逆行 14 `danger` 600；「取消」`text-sub` ≥ 44；执行钮色调危险钮（最小 120×50 `r-pill`，`danger-bg` + `danger`）；非破坏性 `primary` 实底。范围行多时可滚动。文案规则（写明对象与范围、「此操作不可撤销。」）与 Key 不变。

### 9.13 home-widgets 桌面小组件面
**现状问题**：`setBackgroundColor(surface)` 平铺矩形，无圆角 / 描边 / 阴影；排版尺寸其实已接近 B 的字阶（标题 15/600、正文 14、次信息 12、关键值 24/700），但配色仍是暖纸 / 梅子紫的 6 个色键；投影缺失时的 Kotlin 兜底写死 6 个浅色值。
**改成什么样**：6 个主题色键随新令牌自动变成冷调钴蓝体系（surface / text / text-sub / line / danger / ok），布局尺寸与 3 / 5 行逻辑不动；可选新增 28dp 圆角 drawable（RemoteViews 不支持渐变 / 阴影，只做圆角）；Kotlin 兜底 6 行手工同步。详见 §10.2。

### 9.14 launch-splash 启动页
**现状问题**：Flutter 模板默认（浅色纯白 `@android:color/white` / 深色 `?android:colorBackground`），底色只跟系统深浅，不跟应用内主题档；应用内选深色而系统为浅色时，首帧前窗口仍是白（未实机验证闪白程度）。
**改成什么样**：新增 `colors.xml` / `values-night/colors.xml`，把 `cc_bg` 接到令牌 `bg`（`#FBFCFE` / `#12141A`），启动背景与 `NormalTheme.windowBackground` 同引；Android 12+ 用 `windowSplashScreenBackground`。本次只落 `colors.xml` + `values-night`（跟随系统深浅）；应用内档位与原生窗口对齐待安卓侧选定机制后再做（与 §10.1 第 3 步一致）。

---

## 10 启动页与桌面小组件的对齐方式

> 这两处是原生文件，属 frozenSharedFiles；以下为**对齐方案**，改动需主控解冻后由安卓侧落地。B 不改任何原生文件。

### 10.1 启动页
**现状**：Flutter 模板默认（`launch_background.xml:4` 纯白 / `?android:colorBackground`；`LaunchTheme` parent `Theme.Light.NoTitleBar` / night `Theme.Black.NoTitleBar`），底色只跟系统深浅，不跟应用内档位——应用内选「深色」而系统为浅色时首帧前窗口为白（未实机验证闪白程度）。
**对齐方案**（两步，由小到大；第 3 步本次不做）：
1. 新增 `res/values/colors.xml` 与 `res/values-night/colors.xml`：`cc_bg` = 令牌 `bg` 的值（浅 `#FBFCFE` / 深 `#12141A`），**手工同步**（与 Kotlin 兜底色同一纪律）；`launch_background.xml`（两套）改引 `@color/cc_bg`；`NormalTheme` 的 `windowBackground` 同改。效果：启动底色 = 新页面底色，首帧无色差。
2. Android 12+：新增 `res/values-v31/styles.xml`，`LaunchTheme` 设 `android:windowSplashScreenBackground=@color/cc_bg`、`windowSplashScreenAnimatedIcon` 暂不设（沿用默认图标；要不要品牌徽章留待用户裁决——不在本次范围）。
3. **不落地 AppCompatDelegate（本次明确不做）**：`AppCompatDelegate.setDefaultNightMode` 需要新增 `androidx.appcompat` 依赖（`cc_helper_app/android/app/build.gradle.kts:70-74` 现只有 `coreLibraryDesugaring`），且它会**重建 Activity**，与 `docs/design/design-spec.md:332`（§5.4）「主题切换不能清空草稿或重建导航栈」直接冲突；真源 `design-tokens.md:1716`（B.6 #3）的原文也是「机制**待选型**落地」，不是已定方案。因此本次只做第 1 步（`colors.xml` + `values-night`，跟随系统深浅）；**应用内档位与原生窗口的对齐保留为待选型**：候选是 `Configuration.uiMode` 手动切换（不改依赖、不触发 Flutter 侧重建，但要验证 Flutter 首帧前的窗口底色时机），由安卓侧裁决后再回写 B.6 #3。
`test/theme/theme_mode_test.dart:447` 只钉 Flutter 侧首帧，不覆盖原生窗口——闪白程度需真机验证（本角色未验证）。

### 10.2 桌面小组件
**现状**：`setBackgroundColor(surface)` 平铺矩形（无圆角 / 描边 / 阴影）；主题通道只下发 6 个色键（surface / text / textSub / line / danger / ok）；Kotlin 兜底 6 个浅色值写死（CcWidgetProvider.kt:150-155），不受 `check_tokens` 与裸色守卫约束。
**对齐方式**：
- **色值**：6 个键的值随令牌自动变（reader 读 `tokens.raw(...)`），**不新增色键**。Kotlin 兜底 6 行必须**手工同步**为下面的浅色值（这是唯一不受 `check_tokens` 与裸色守卫覆盖的色值面）：

| 投影键 | 浅色 | 深色 | 小组件里的角色 |
| --- | --- | --- | --- |
| `surface` | `#ECF1FA` | `#1C2029` | 根底 / 卡片底 |
| `text` | `#151922` | `#EEF1F6` | 标题 / 正文 |
| `textSub` | `#4A5262` | `#AFB6C3` | 摘要 / 页脚 |
| `line` | `#C5CCDA` | `#353B48` | header 分隔线 |
| `danger` | `#B3261E` | `#FFB4AB` | 逾期 / 已过期 |
| `ok` | `#176A41` | `#7FDBA1` | 无逾期 / 今天已打卡 |
- **圆角**：RemoteViews 不能 `setBackgroundColor` 出圆角；要对齐 28dp 圆角需新增 `res/drawable/widget_bg.xml`（rounded-rect 28dp、`android:color` 留空由 `setInt(..., "setBackgroundResource")` + `setColorFilter` 填色）——属原生改动，需解冻；不做也成立（系统桌面多数会给小组件套圆角遮罩，未验证）。
- **字号与排版**：布局 XML 的尺寸不动（标题 15sp bold、正文 14、次信息 12、关键值 24 bold、行触达 ≥ 44dp，design-spec §6.4），它们与 B 的字阶方向一致。
- **状态色纪律不变**：逾期 / 已过期 → danger，无逾期 → ok，并配文字（「逾期 N」「已过期 N 天」）。
- **尺寸**：4×4（minHeight 248dp）与 4×2（minHeight 144dp）、3 / 5 行逻辑不变。

---

## 11 320dp 宽与 2.0 倍字号：不溢出、不截断

| 场景 | 规则 | 落点 |
| --- | --- | --- |
| 顶栏标题 | 品牌字与短页标题 `maxLines: 1` + `FittedBox(fit: scaleDown)`；长模块名（「习惯」等 ≤ 4 字）不会触发；320dp 下标题区可用 ≈ 320 − 16×2 − 3×48 = 176dp，22 号字 7 个汉字以内不缩 | AppBar title |
| 气泡 | 最大宽 min(76%, 300dp)：320dp 下 243dp；16 号字约 15 字/行，自然换行，不截断 | message_bubble |
| 结果卡字段 | 标签 / 值两端对齐；值 `Flexible` + 右对齐 + 自然换行；结果卡的标签固定为 2 字（收支 / 分类 / 金额 / 日期 / 备注），2.0× 下标签 ≈56 + 金额「¥12,345.67」≈168 + 间距 12 = 236dp < 320dp 屏的卡内宽 256dp，仍单行；若调用方给长标签则自动上下堆叠，金额不省略、不截断 | result_card |
| 结果卡头 | 卡内可用宽 = 320 − 16×2（页边）− 16×2（卡内横边距）= **256dp**；最坏组合 = 徽章 24 + 8 + 模块名「记账」2 字 ×13sp×2.0 = 52 + 「已修改」胶囊（3 字 ×24 + 内边距 16 = 88）+ 6 + 状态胶囊「待确认」（3 字 ×24 + 16 = 88）≈ **266dp > 256dp** → **胶囊组整体换行**：徽章 + 模块名一行，「已修改」/ 状态胶囊用 `Flexible` + `Wrap(alignment: end)` 落到第二行（卡头两行，卡高 +30），胶囊文字永不截断；模块名 `Flexible`（maxLines 1，超长省略）。现役实现（result_card.dart:139-163）只有 `Spacer` 是弹性、文本不缩不换，B 落地必须补这两处弹性 | result_card |
| 详情字段卡 | 标签列宽 = min(96 × 字号倍数, 卡内宽 42%)；2.0× 时 42% ≈ 121dp，长标签（「免打扰后目标」6 字 × 28 = 168）放不下 → **上下堆叠**（标签在上、值在下），值不截断 | module_detail_page |
| 列表行 | 标题自然换行（无 maxLines）；右侧值固定列 ≤ 96dp，超出换行；2.0× 时右侧值移到第二行末尾 | DataCenterRowTile |
| 设置行 | 右值 maxWidth 180；2.0× 时右值移到说明下方一行；说明自然换行 | SettingsRow |
| 动作行 | `Wrap` 按声明顺序换行，间距 12×12（设置 / 表单 12×8），每个热区仍 ≥ 44；强确认两钮在 < 300dp 或字号 ≥ 1.5× 时上下堆叠（取消在上） | result_card / 详情动作条 / showStrongConfirm |
| chip 行 | 横向滚动，不换行、不截断；chip 文字不缩 | module_list_page |
| 底栏 | 高度随内容增长（输入框多行最高 120 + 计数行 + 安全区）；保存条 / 动作条随 `Wrap` 增高，并给 ListView 底部 padding = 条高，最后一项不被遮 | composer / form / detail |
| 日期 / 金额 / 名称 | 一律 tabular、不省略号；名称类（物品名 ≤ 30 字）在列表行与详情头自然换行；日期「2026-12-01」10 字符在 2.0× 下 ≈ 160dp，单行可容 | 全局 |

---

## 12 落地迁移说明

### 12.0 前置（产品级授权门；必须先于任何实施代码）
> **方向 B 当前仅为视觉探索稿，尚未获产品方向授权，不是已批准实施规格。** 当前 `docs/requirements/project/prototypes/design-direction.md:1-8,30-35` 仍记暖纸 / 梅子紫及衬线页标题；该既有真源继续有效。B 只有经用户明确择定、完成产品方向授权记录（AD-xxx）并由主控确认同步范围后，才能转为可实施方案；在此之前禁止把本文、令牌或 HTML mock 当作实施指令，亦不得据此改代码或真源。
1. **AD-005 / design-spec.md:17 / design-direction.md:1、:8**：若用户授权采用 B，换调子 = 推翻现行项目级视觉方向（暖纸 / 梅子紫，D-022 / D-050 / D-051）与「既有 71 令牌一个值不改」。用户择定并完成 AD-xxx 是必要但不充分条件，须同时同步改写 `design-direction.md`、`design-spec.md` §0 与 §1、`design-tokens.md` §2.1 / 附录 B.2 的值，且主控明确开放实施。`tool/check_tokens.dart` 逐名逐值核对 `design-tokens.md` ↔ `app_tokens.dart`：**令牌名不变（71 + 4），只改值**，所以该工具的期望表（md）与载体（dart）必须在同一次提交里改。
2. 规范条文需随 B 改写（**逐条清单，落地时必须同批改，否则规范与实现直接矛盾**）：
   - **衬线范围**（评审 B1）：`design-spec.md` §1.1 沿用映射表「衬线范围 = 页面/区块/卡片标题及品牌标记」；`design-tokens.md` §4.3（:593-602）「✅ 用衬线：页面主标题 H1 / 区块标题 H2 / 卡片标题 H3 / 物品名」；`design-direction.md:31`「页标题用完整衬线回退栈」；V1 的白名单口径（design-tokens.md:1136 附近的 V1「衬线体不得用于正文 / 按钮 / 表单 / 状态胶囊 / 占位符」保留不变，但"白名单只剩品牌标记"要写进规范）——**B 把这三处的"页面 / 区块 / 卡片标题"与"物品名"从衬线改为无衬线，衬线只留品牌字「CC Helper」**。这是弃用旧识别点的**产品级后果**，必须随 AD-xxx 由用户裁决；若用户要保留页标题衬线，最小改法见 §4 规则 1（`AppFontScale.h1` 的 `serif` 标志改回 true，不动任何令牌值）。
   - **V3**「暖纸底上不得用纯白作卡片面」→ B 口径「浅色卡片不得亮于页面底：卡片 = `surface` 色阶面，与页面 ΔE00 ≥ 3」。
   - **V5**「阴影基色一律暖棕」→ 「阴影基色一律冷墨 `(24,39,75)`，深色黑基」。
   - **D-3 口径不变**（卡片 28 ＞ 内部块 12，且 28 ＞ 横向内边距 16 ＞ 纵向 12）。
   - **§3.3 对比度表**按附录 A 重算（`contrast-b.mjs` 的 `--md` 输出直接贴回真源）。
   - **B.6 #3**（design-tokens.md:1716）原文「机制待选型落地」**保留不动**；本次只落地 `colors.xml` + `values-night`，**不引入 `AppCompatDelegate`**（需新增 androidx.appcompat 依赖 + 会重建 Activity，与 design-spec.md:332 冲突，详见 §10.1 第 3 步）；待安卓侧选定不触发重建的机制后再回写真源。
   - **本文新增的语义不变量**（§3.3 [7] 段）建议写进真源附录 A：凹陷面在两套主题里都比容器暗且 ΔE00 ≥ 2；次文字与置灰文字 ΔE00 ≥ 2；选中 chip 的勾与字用纯白（≥4.5）。
3. 工作方式：遵守全局 AGENTS.md 单栈与串行约束；改版前先确认批 12 两片是否已落盘提交（本次 `git log -5` 可见 `2ece6f63 feat(android): complete batch 12 fixes…` 已提交，但三审与真机 integration 状态本角色未核实）。

### 12.1 令牌增删（与返回值一致）
- **改名 0 / 删除 0 / 新增 0**。75 个名称全部沿用（71 基表 + 批 9 增量 4）。
- **改值 53 个**（按令牌计，浅深两列一起改，§3.1 / §3.2）：中性阶梯 6（bg / bg2 / surface / surface-2 / surface-sunken / surface-note）、主色 2、品牌染 1、标签 2、文字 4、提示 1（hint）、状态 7（danger / danger-bg / danger-deep / warn / warn-bg / ok / ok-bg）、线 10、图表 / 色阶 7（track-bg / chart-art / band-1..5）、遮罩 2（仅浅色色基）、阴影 8（仅浅色色基）、渐变 2（停用为平涂）、圆角 1（`r-xl`）——合计 53。另有字体层级 `action` 1 个（不计入 75 令牌，见 §4）。
- **评审修订后的三处值再调整**（本轮新增，仍在上述 53 内）：深色 `surface-sunken` `#303643` → **`#171A21`**（凹陷面回到"比 surface 暗"，语义两套主题一致，评审 B4）；浅色 `text-sub` `#525A6A` → **`#4A5262`**、深色 `#A6AEBC` → **`#AFB6C3`**（与 `text-disabled` 的 ΔE00 从 0.72 / 2.47 提到 3.53 / 4.72，评审建议 5）。三处都已重算全部对比度与色差（`contrast-b.mjs` 260 项 PASS / 0 FAIL）。
- **值不变**：身份色 `accent-1..7` / `accent-bg-1..7` / `accent-planned` / `accent-planned-bg`（16 个，冻结）、`chart-text`、`r-xs` / `r-sm` / `r-md` / `r-lg` / `r-pill`、深色遮罩、深色阴影。
- **停用（名称保留）**：`bg-grad`、`primary-grad`（lib/ 零引用，值收成平涂）。

### 12.2 主题层要改什么（`lib/theme/app_theme.dart`，落地时执行）
| 处 | 现状 | B |
| --- | --- | --- |
| `cardTheme` | `r-xl` + 1dp `line` side | `r-xl`（=28）、**无边框**、elevation 0 |
| `dialogTheme` | `surface` + 1dp `line` + `r-md`、elevation 0 | `surface` + **无边框** + `r-lg` + elevation 对应 `shadow-e2` |
| `bottomSheetTheme` | 顶 `r-xl` + 1dp `line` | 顶 `r-xl`（=28）、**无边框** |
| `inputDecorationTheme` | fill `surface-2`、静息 `line-input` 1dp、聚焦 `primary-deep` 2dp | fill `surface`（页面内）/ `bg`（对话底条与容器内；composer / 对话框调用方用 `InputDecoration.fillColor` 覆盖）、静息 `line-input` 1dp **不变**、聚焦 `primary-deep` 2dp 不变、错误 `line-danger` / 聚焦错误 `danger` 2dp 不变、禁用 `surface-sunken` + `line-disabled` |
| `chipTheme` | 选中 `tag-bg` + `primary-deep` 字 + `primary-deep` side；未选 `surface` + `line` | 选中 **`primary` 底 + `chart-text`（纯白）600 字 + `checkmarkColor = chart-text` + side 无**；未选 `surface` + 1dp `line-input` + `text-2`；禁用 `surface-sunken` 底 + `text-disabled` 字 + `disabledSide = line-disabled`；`r-pill`。**`checkmarkColor` 必须用纯白**：沿用 `primary-deep` 在 primary 底上只有 1.69:1（浅）/ 2.41:1（深），选中勾几乎不可见（评审 B3） |
| `buttonStyle` | min 44×44、13/600、`primary-deep` 前景、elevation 0 | 文字钮同前；FilledButton/ 主按钮前景 `chart-text`、底 `primary`；OutlinedButton 走 `line-btn` + `text`；形状 `r-pill` |
| `switchTheme` | 在 settings_page.dart:1461-1477 手写 `_switch` | 角色不变（开 `primary` + 白滑块 / 关 `surface-sunken` + `line` + `text-2`），值随令牌 |
| `ColorScheme` | `primary/onPrimary/primaryContainer/surface* /error/errorContainer/outline/outlineVariant` | 映射不变，值随令牌；补 `onPrimaryContainer = primary-deep`、`secondaryContainer = label-bg`、`onSecondaryContainer = label-fg` 供 Material 组件（菜单等）取色；**不得以 ColorScheme 代替 DatePickerThemeData 的 disabled 覆盖**，日期 / 年份 / 当前日用 `text-disabled` 不透明前景，见 §7.12 |
| `datePickerTheme` | 依赖 Material 3 `ColorScheme` 默认 | `DatePickerThemeData` 显式设 `dayForegroundColor`、`yearForegroundColor`、`todayForegroundColor`：非 selected 的 disabled → 不透明 `text-disabled`；selected（含 selected+disabled）优先纯白 `chart-text`，确保 `primary` 实底字色正确。其余 enabled / interaction states 逐态映射并 widget 实测；不以默认 38% alpha 代替禁用状态配色（§7.12） |
| `timePickerTheme` | 依赖 Material 3 `ColorScheme` 默认 | `TimePickerThemeData` 默认源码无 `WidgetState.disabled` 分支，不虚构禁用色状态；若调用方添加 disabled 输入，则该控件显式使用 `text-disabled` 不透明前景及适用边界并复算目标面。其余 selector state 需经 widget 实测 |
| `_buildTextTheme` | bodyLarge=body、bodyMedium=bodySmall、titleLarge=h2、titleMedium=h3、labelSmall=micro | bodyLarge=body(16)、bodyMedium=bodySmall(14)、**titleLarge=h1(22 无衬线)**、titleMedium=h3(18/600)、labelLarge=`action`(13/600)、labelSmall=micro(12) |
| 字阶 `AppFontScale` | §4 现行列 | §4 B 列：`h1` 22/700 无衬线、`h3` 18/600 无衬线、`body` 16、`bodySmall` 14、`micro` 12、**新增 `action` 13/600** |
| 衬线手写 3 处 | chat_page.dart:370-371（品牌，**保留**）、settings_widgets.dart:707-708、data_center_widgets.dart:493-494 | 后两处删除，改 `h1` |

页面层改动面（只动呈现，不碰命令层）：`chat_page.dart`（顶栏保留规范线、空流引导）、`message_bubble.dart`（助手气泡去描边）、`result_card.dart`（徽章、胶囊圆点、确认钮、简报徽章）、`chat_composer.dart`（底条无线、输入框底色）、`degradation_banner.dart`（去描边、圆角）、`data_center_page.dart`（48dp 图标位、行高 76）、`data_center_widgets.dart`（行 60、chip 32、空态 / 错误态 56dp 圆角方、保留规范下缘线的 AppBar）、`module_list_page.dart`（新增钮、分类对话框）、`module_detail_page.dart`（字段卡、动作条）、`habit_calendar.dart`（容器色阶）、`module_form_page.dart`（输入框底、错误块、保存条）、`settings_page.dart` / `settings_widgets.dart`（分组标题外移、行高、对话框、强确认）；另有 8 处 `showDialog` / 1 处 `showModalBottomSheet` 调用处补 `barrierColor`（§7.12）。

### 12.3 受影响的测试（落地时必须跑；本角色未运行）
| 测试 | 现在钉的 | B 之后 | 处置 |
| --- | --- | --- | --- |
| `test/chat/chat_deeplink_s01_s05_test.dart:176-213` | AppBar 品牌字 serif 20/700 + serifStack 兜底 + **下缘 1dp `line`** | 品牌字与 `line` 下缘线均保留 | 相关断言预期不变；颜色与周边底色随令牌同步 |
| `test/theme/theme_mode_test.dart:98-101` | `cardTheme.shape` = `r-xl` + side = `line` 1dp | 无 side | 改断言 |
| `test/theme/theme_mode_test.dart:164-168` | 输入框各态圆角 `r-md`、静息 `line-input`、聚焦 2dp | 不变（B 保留受管描边与 r-md） | 预期不变 |
| `test/theme/theme_mode_test.dart:186-209` | chip 选择与禁用态线索：`selectedColor = tag-bg`、`checkmarkColor = primary-deep`、`WidgetState.selected` 的 labelStyle = `primary-deep`、`disabledColor = surface-sunken`、`disabledSide = line-disabled` | `selectedColor = primary`、`checkmarkColor = chart-text`、selected labelStyle = `chart-text`；`disabledColor` / `disabledSide` 不变 | **改断言**（这三处随 B 的 chip 配色变；`disabledSide` 与 `disabledColor` 预期不变）。漏改这条 = 选中勾按 `primary-deep` 画在 primary 底上只有 1.69:1 / 2.41:1，勾几乎不可见（评审 B3） |
| `test/settings/settings_row_hitarea_test.dart:327` | 读取 `r-xl` 的数值 | 22 → 28（断言若写死 22 需改） | 按令牌读则不变；写死需改 |
| `test/settings/settings_batch10_test.dart:360-367` | 强确认标题 17/700 | 18/700 | 改断言 |
| `test/settings/settings_batch10_test.dart:372-373` | 范围行 `bodySmall` 且 = 13 | `bodySmall` = 14 | 改断言（去硬编码 13） |
| `test/settings/settings_batch10_test.dart:386-396` | **按控件类型定位执行钮**：`find.widgetWithText(OutlinedButton, '清空记账')` + 高 ≥ 50 | 执行钮**仍是 `OutlinedButton`**（`side: BorderSide.none` + `backgroundColor: danger-bg`） | **预期不变**（控件类型与最小高都不动）；若实现改成 FilledButton / TonalButton，这条断言 0 命中、必须同时改断言——B 不建议改类型（评审 B2） |
| `test/chat/result_card_test.dart:303, 448-452` | 按令牌名读 `r-sm` 等 | 值不变 | 预期不变 |
| `test/chat/chat_widget_test.dart:821-858, 862-913` | 角标配色角色、浮钮 40/44 | 角色不变 | 预期不变 |
| `test/chat/notify_cold_start_test.dart:170-183` | 落点高亮 Container + 1.5 `primary-deep` 描边 | 不变 | 预期不变 |
| `test/widgets/widget_projection_test.dart:1163-1171` | 主题 6 键夹具 | 键不变、值变 | 夹具若写死旧值需同步 |
| `tool/check_tokens.dart` | 71×2 逐名逐值 | 名不变值变 | 与真源 md 同提交 |
| `tool/scan_bare_colors.dart` | lib 裸色守卫（仅令牌文件 + `#FFFFFF` 豁免） | 不变（`message_bubble.dart` 用户白字字面量 `Color(0xFFFFFFFF)` 仍豁免） | 预期不变 |

### 12.4 不在 B 范围、需另行裁决
- 日期选择器标题写死「目标日期」（settings_widgets.dart:533）。
- **日期 / 时间选择器 ThemeData 接入与 Flutter / Material 实装有效性**：当前工程声明 `material_ui: 1.11.1`（`cc_helper_app/pubspec.yaml:42-47`）。本轮已静态读取该锁定依赖源码并定义 DatePicker disabled 覆盖，但未修改任何 Dart，也未在真实 `ThemeData` / widget 编译验证；DatePickerThemeData 对应生成 API、非 disabled 状态映射及 TimePickerThemeData 的全体主题映射仍是实施阶段阻断项。依据任务边界，本轮不运行 Flutter / Dart；不得把静态 HTML mock 或静态源码阅读当作运行时兼容证明。
- 简报卡徽章 1.42:1 既有缺陷（B 给了品牌徽章方案，但改的是 `result_card.dart` 的 `_moduleBadge` 分流）。
- 启动页 / 小组件原生改动（§10）需解冻。
- `design-tokens.md:1716`（B.6 #3）与实现不符的文档回写。

---

## 13 已知风险与取舍

1. **对比度余量变薄**：为拉开色阶（页面↔卡片 ΔE00 ≥ 3），浅色 `surface-sunken` 到了 `#D0D9E8`，`hint` / `danger` / `ok` / `warn` / `text-disabled` 在其上只剩 4.60–4.73；`text-sub` 按评审建议压深后余量升到 5.52（浅）/ 5.67（深）。全部 ≥ 4.5，但最紧的仍是 `text-disabled` 4.73 与 `hint`/`danger` 4.60——任何后续把 sunken 再加深、或把这些文字调亮的改动都会破线。**已把 `contrast-b.mjs` 做成守卫脚本**（任一必须达标组合不过就退出码 1），建议落地时移进 `tool/` 并在 CI 跑（评审建议 5）。
2. **身份色 accent-3（体重，靛蓝）与新主色（钴蓝）色相相邻**：CIEDE2000 浅 21.46 / 深 7.32，OKLab 0.98 / 1.35，均远高于真源阈值 0.085，但深色下肉眼会觉得"体重图标有点像品牌色"。身份色是冻结资产，B 不改；**按评审建议 2，B 保留模块徽章的 1dp 身份色描边**（身份色只走描边 / 图形通道，不违反 V13），让"身份色 ≠ 品牌色"有明确标记；若用户仍介意，可在落地时单独裁决 accent-3 换色（需改真源 §6）。
3. **「暖」只剩提示块**：`surface-note` / `hint` 的暖沙色是冷调界面里唯一的暖色；persona「暖管家」的暖度靠它和品牌衬线字承担。若用户觉得整体偏冷，可把 `bg` / `surface` 的蓝相从 220° 往 230°（更冷）或往 215°（更灰）微调，不破任何对比度（需重跑脚本）。
4. **对话页一屏放不下要求的全部元素**：今日简报卡 + 助手文字 + 两条用户气泡 + 两张成功卡 + 一张失败卡 + 输入区，按 B 的真实尺寸约 1,100dp，超过 812dp 可视区。预览页用两个镜头覆盖（`chat` 顶部：简报 / 助手文字 / 首条用户气泡 / 记账成功卡 / 输入区；`chat-cards` 滑到底部：第二条用户气泡 / 体重成功卡 / 失败卡 / 输入区），单镜头模式下两帧都可单独截图。**如果要求必须在一个 375×812 帧里同时出现全部元素，只能压缩字号、删字段或把卡片叠起来——那是失真的假稿，B 不这么做。**
5. **M3 tonal 卡片在浅色下"卡片比页面深"**：与现行"纸白卡片浮在暖纸上"相反，老用户第一眼会觉得"反了"。这是有意的（§1 P1），但需要用户看过预览再裁决。
6. **Kotlin 兜底色与原生资源不受守卫约束**：CcWidgetProvider.kt:150-155 的 6 个浅色值、`launch_background.xml`、（若新增的）colors.xml 都要手工同步，漏改不会被告警发现；6 个值见 §10.2 表。
7. **平台参照的核对边界**（§0 / §2）：官方 URL 本次 200，但 m3.material.io 正文由前端渲染，具体数值来自 WebSearch 摘要交叉核对，不是逐字读取官方正文；Android 16 系统应用的推送时间线是二手来源。若后续核对发现形状 / 字阶数值不同，只影响 §5 / §4 / §7.11，不动令牌与对比度。
8. **强确认对话框执行钮从"空心描边"改为"色调实底"**：更醒目也更"重"；**控件类型仍是 `OutlinedButton`**（`side: BorderSide.none` + `backgroundColor: danger-bg`），因此 `settings_batch10_test.dart:386-396` 那条按控件类型定位的断言仍然命中（§12.3 已列）；若用户偏好现行空心样式，只需改 7.12 / 7.3 两处，不影响令牌、也不影响测试。
9. **字阶整体 +1 号**（15→16 / 13→14 / 11→12）会让长列表与设置页变长约 6–8%；320dp 与 2.0× 规则见 §11，但未在真机验证。
10. ~~**`text-sub` 与 `text-disabled` 明度接近**~~ → **本轮已修**（评审建议 5）：`text-sub` 压深为浅 `#4A5262` / 深 `#AFB6C3`，两者 ΔE00 由 0.72 / 2.47 提升到 **3.53 / 4.72**（脚本 [7] 段守卫 ≥2），最差对比度 5.52 / 5.67 仍 ≥4.5；禁用态同时还有 `surface-sunken` 底 + `line-disabled` 描边 + 图标三重线索。
11. **M3E 的 spring 动效没有照搬**：B 用 200 / 240ms ease-out；观感更"稳"，但不如 M3E 的弹簧"活"。若用户要更接近 M3E，可在 Flutter 内置 `Curves` 内调，不新增依赖；不改令牌。
12. **未选 chip 的描边从 `line-2` 改为 `line-input`**：满足 ≥3:1 的控件边界，但视觉上比现行的 1.3:1 细线更重；若用户觉得 chip 太"框"，可退回 `line-2` 并把 chip 的选中态差异做得更强——但那会牺牲 WCAG 1.4.11 的控件边界余量。
13. **弃用衬线标题 = 弃用旧识别点**（评审 B1 + 建议 1）：现役规范要求 H1/H2/H3 与物品名用衬线（design-spec §1.1、design-tokens §4.3、design-direction.md:31），B 只保留品牌字「CC Helper」一处衬线——产品的"纸感 / 暖管家"识别点从 4 级缩到 1 处，是用户最容易感到"不像同一个产品"的地方。**这是产品级后果，必须随 AD-xxx 由用户裁决**（§12.0 第 2 条已把三条规范写进改写清单）；若要保留页标题衬线，最小改法见 §4 规则 1（`AppFontScale.h1` 的 `serif` 标志改回 true，不动任何令牌值），B 不替用户默认选。
17. **日期选择器默认禁用文字的对比度不足**：本轮依锁定 Material 3 默认源码复算 day / year / today disabled 透明度结果，最低仅浅 1.70:1、深 1.56:1，不满足正文 ≥4.5:1。B 规定显式用 `text-disabled` 的不透明色覆盖三类状态，浅 5.93、深 6.66；但这个 ThemeData 接入尚未在 Flutter widget 中编译与显示验证，因此仍是授权后落地的阻断验收项，不得以脚本颜色计算代替实现验证。
14. **深色 `surface-sunken` 由"最亮面"改回"比 surface 暗"**（评审 B4）：初版把深色 sunken 设成 `#303643`（全站最亮），会让禁用 / 置灰变成最抢眼的块，与浅色观感相反；本轮改为 `#171A21`，两套主题统一为"凹陷 = 比容器暗"。代价是深色 sunken 与 surface 的 ΔE00 只有 2.16（浅 5.98），靠脚本 [7] 段的"亮度更低 + ΔE00 ≥2"守卫；若后续要再拉开，需重新评估整条深色阶梯。
15. **深色身份图形的区分余量**：体重身份 glyph `#6364CF` on `surface #1C2029` = 3.30:1（图形阈值 3，满足）；角色差异采用 `accent-N` 图形和身份染底编码（`design-tokens.md:302` 禁止身份色进入文字通道，不禁止图形）。此值刚过 3:1 线 0.30，且与钴蓝色相邻；不把它误报为 WCAG 违规，也不把身份色挪入文字通道。保留图标形态和徽章染底区分，目视仍待真实设备验证。
16. **Material 组件接入仍是阻断项**：工程 `pubspec.yaml:42-47` 锁 `material_ui: 1.11.1`，本任务禁止 Flutter/Dart build 与 widget tests；因此 B 中新的主题状态映射、disabled/selected、AlertDialog / Button / Switch 与 M3 DatePicker / TimePicker 默认色都未结合工程编译验证。该不确定性不能靠 HTML 静态预览消除。落地验收前必须由具备授权的 Android 实施阶段在受支持 SDK / 组件版本上编译并完成聚焦 widget 测试；在此之前 B 是视觉提案，不是已验证的实现方案。

---

## 附录 A 实算命令与关键输出（2026-12-01 修订前后复跑，node v22.22.3）

> 以下为原有令牌脚本的输出**节选**，完整输出本轮执行成功。原 [7] 组件专项 10 项 PASS；本轮新增 [8] DatePicker disabled 专项 8 项 PASS；`contrast-b.mjs` 本轮退出码 0。

```
$ node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs
==== 方向 B 令牌对比度实算（WCAG 2.x）====
── LIGHT ──
[1] 文字色 × 全部底色（要求 ≥4.5:1；列出最差三项）
  PASS text 最差 12.37 on surface-sunken ｜ text-2 7.92 ｜ text-sub 5.52 ｜ text-disabled 4.73
  PASS hint 4.60 ｜ label-fg 5.98 ｜ primary-deep 6.14 ｜ danger 4.60 ｜ danger-deep 6.54 ｜ warn 4.70 ｜ ok 4.65
[2] 实底 + 纯白：#FFFFFF on primary 5.17 ／ on danger 6.54 ／ on warn 6.68
[3] 受管描边 × 全部底色（≥3）：line-input 系 3.50（on surface-sunken，on surface 4.39）／ line-danger 3.48（on surface 4.36）
[4] 图形（≥3）：primary-deep on bg 8.50 / on surface 7.70 / on tag-bg 6.96；primary on bg 5.03 / on surface 4.56；
    text-disabled on surface-sunken 4.73；accent-1..7 on 自身底 3.99 / 3.90 / 9.82 / 4.34 / 4.14 / 6.96 / 4.24
[5] 色差：V11 OKLab 0.0501 / 0.0844 / 0.1226；阶梯 ΔE00 4.09（bg↔surface）/ 2.94（surface↔surface-2）；凹陷面 vs 容器面 ΔE00 5.98；
    tag-bg vs label-bg 4.61；身份色 vs 状态色最小 OKLab 0.0963（accent-1 vs ok）；身份色两两最小 0.1117
── DARK ──
[1] PASS text 10.22 ｜ text-2 8.16 ｜ text-sub 5.67 ｜ text-disabled 4.73 ｜ hint 6.51 ｜ primary-deep 6.12 ｜ danger 6.81 ｜ warn 7.61 ｜ ok 6.91
[2] 实底 + 纯白：#FFFFFF on primary 4.56
[3] 受管描边：line-input 系 4.45 ／ line-danger 4.84
[4] 图形：primary-deep on bg 9.74 / on surface 8.63 / on tag-bg 7.38；primary on bg 4.04 / on surface 3.58；
    text-disabled on surface-sunken 7.12；accent-1..7 on 自身底 4.59 / 7.77 / 3.44 / 6.75 / 7.36 / 4.20 / 7.03
[5] 色差：V11 OKLab 0.1008 / 0.0933 / 0.1529；阶梯 ΔE00 4.08 / 3.57；凹陷面 vs 容器面 ΔE00 2.16；
    tag-bg vs label-bg 9.04；主色 vs accent-3 ΔE00 7.32（OKLab 1.3527）
[7] 组件专项与语义不变量（新增，10 项全 PASS）
  light surface-sunken vs surface：亮度 0.6886 < 0.8765，ΔE00 5.98 ≥2      dark surface-sunken vs surface：亮度 0.0103 < 0.0144，ΔE00 2.16 ≥2
  light chart-text on primary = 5.17 ≥4.5                                dark chart-text on primary = 4.56 ≥4.5
  light danger on danger-bg = 5.32 ≥4.5                                 dark danger on danger-bg = 7.69 ≥4.5
  light text-disabled on surface-sunken = 4.73 ≥4.5                       dark text-disabled on surface-sunken = 7.12 ≥4.5
  light text-sub vs text-disabled：ΔE00 3.53 ≥2                    dark text-sub vs text-disabled：ΔE00 4.72 ≥2
令牌计数：颜色 57 + 遮罩 2 + 渐变 2 + 圆角 6 + 阴影 8 = 75（现行：颜色 53 基表 + 批 9 增量 4 = 57；与 app_tokens.dart 的 71 + 4 一致）
全部必须达标组合通过。  （退出码 0；260 行 PASS / 0 行 FAIL）
```

本轮新增专项实算输出（同一命令，node v22.22.3）：

```
[8] DatePicker 禁用态专项（默认透明映射诊断 + B 不透明覆盖）
PASS light 默认 disabled day #9a9fa8 on surface = 2.35（低于 4.5）
PASS light 默认 disabled year #aeb5c0 on surface = 1.82（低于 4.5）
PASS light 默认 disabled today #a0bbf4 on surface = 1.70（低于 4.5）
PASS light 三种 disabled 前景统一 text-disabled on surface = 5.93 ≥4.5
PASS dark 默认 disabled day #6c6f77 on surface = 3.24（低于 4.5）
PASS dark 默认 disabled year #545964 on surface = 2.32（低于 4.5）
PASS dark 默认 disabled today #293d73 on surface = 1.56（低于 4.5）
PASS dark 三种 disabled 前景统一 text-disabled on surface = 6.66 ≥4.5
```

脚本的 `--md` 模式直接输出 §3.1 的令牌表（57 行）；本轮 Node 内联脚本逐项比较 `contrast-b.mjs` 的 `T` ↔ HTML `TOKENS` ↔ 本文 §3.1，57 个颜色令牌均 PASS。

### A.1 本轮预览页的静态核对（非截图，仅 DOM 层）

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 14 个 HTML 基础镜头 × 浅 / 深全部可渲染 | `node /tmp/preview-b-static-check-revision.cjs` | 本轮实际 28/28 输出非空，且不含缺镜头错误、`undefined` / `NaN` / `[object Object]`，退出码 0 |
| 有效 ID 与 renderer 覆盖 | 同上 | 14/14 基础 ID 各有浅深实体；无遮挡 `dc-category-manager-initial`、叠层管理与独立确认均存在；未知 id 显示非 phone 错误说明 |
| 无外部资源与系统状态栏 | 同上 | 无 HTTP 外链、`@import`、`<link>`、CSS `url()`；系统 chrome 检查 absent |
| PNG 截图册 | 本轮 `find docs/design/redesign-2026-11-30/preview-shots -maxdepth 1 -type f -name 'b-*.png' -print | sort | wc -l` | 发现 26 张文件；文件名与当前镜头命名相似不证明其 HTML 来源或视觉一致。未启动浏览器 / 未重生成；保留且不视为有效截图证据 |
| DatePicker 禁用态对比度 | `node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs` | `[8]` 逐项实算默认 day/year/today 透明混色与覆盖态；默认组合为浅 2.35 / 1.82 / 1.70、深 3.24 / 2.32 / 1.56；覆盖为浅 5.93、深 6.66；专项共 8 项 PASS |
| 令牌三方一致 | 本轮 Node 内联逐项比较脚本 `T` ↔ HTML `TOKENS` ↔ 本文 §3.1 | 57 个颜色令牌逐值一致，HTML 与脚本、提案表均 PASS |
| `contrast-b.mjs` 总计数 | `node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs` | 本轮执行退出码 0；原令牌检查 260 项与新增 DatePicker 专项 8 项均 PASS；未将预期不合规的框架默认色当作设计通过值 |

---

## 14 评审回应（2026-12-01 多轮修订 · 逐条对应独立评审）

> 评审对象：`proposal-b.md` + `preview-b/index.html` 第一版。本节逐条列出**改了什么 / 改在哪一节 / 依据是什么**。凡本次实跑过脚本或静态核对的，都给出命令与结果；凡是本角色没跑的（Flutter 编译 / 测试 / 真机），一律标注"未运行"，不充作已验证。
> 本轮修订复算：`node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs` → **本轮执行、退出码 0，WCAG / 色差整体 PASS，新增 DatePicker 专项 8 项 PASS**；`node /tmp/preview-b-static-check-revision.cjs` → **14 基础镜头 × 浅 / 深 = 28/28 可渲染，画廊 28 框 / 28 标题，未知 ID 清晰报错；无外部资源且无手绘系统 chrome**。本轮未重新生成 PNG，也未运行 Flutter / Dart。

| 编号 | 评审意见 | 本轮处置 | 落点 |
| --- | --- | --- | --- |
| B1 | 规范一致性：衬线范围改写没进 §12.0，且没登记风险 | **已改**：§12.0 第 2 条新增「衬线范围」子项，逐条点名三处规范原文与改法；新增风险 13 | §12.0、§13-13、§4 规则 1 |
| B2 | 落地失败·测试断言：强确认执行钮按控件类型定位 | **已改**：执行钮明确"仍是 `OutlinedButton`"；§12.3 增行 | §7.3、§7.12、§12.3、§13-8 |
| B3 | 落地失败·勾选隐形 + 测试表漏项 | **已改**：chip 选中态勾与字改纯白；§12.3 增行并标"改断言" | §7.5、§12.2、§12.3 |
| B4 | 深色语义反转：深色 sunken 成了全站最亮面 | **已改**：深色 `surface-sunken` `#303643` → `#171A21`，两套主题统一"凹陷 = 比容器暗" | §3.1、§3.3 [7]、§3.4、§6、§13-14 |
| B5 | 窄屏 / 大字号：结果卡头无弹性、§11 缺"结果卡头"行 | **已改**：§7.2 补弹性规则，§11 新增「结果卡头」行并给出 266dp > 256dp 的算式 | §7.2、§11 |
| B6 | 启动页机制：§10.1 与 §12.0 自相矛盾 | **已改**：§10.1 第 3 步重写为"本次不落 `AppCompatDelegate`"；§12.0 保持 B.6 #3「机制待选型落地」不动 | §10.1、§12.0 |
| 建议 1 | 保留衬线识别 | **部分采纳**：品牌字「CC Helper」保留衬线（唯一保留点），并把"弃用衬线标题 = 弃用旧识别点"显式登记为风险 13 交用户裁决 | §4 规则 1、§12.0、§13-13 |
| 建议 2 | 保留模块徽章的身份色描边 | **已采纳**：徽章 1dp 身份色描边保留（身份色只走描边 / 图形通道，不违反 V13） | §5、§1 P1、§7.2、§13-2 |
| 建议 3 | 预览页补返回箭头与浮钮描边 | **已采纳**：设置页镜头加 24dp 返回图标钮；FAB 改 `0 8px 24px rgba(24,39,75,.22), inset 0 0 0 1px var(--line)`，保证浮钮压在同一底色的卡片上仍有边界 | `preview-b/index.html` |
| 建议 4 | 补设置页对话框与习惯日历镜头 | **已采纳**：新增 `settings-dialogs`（主题三档单选对话框）与 `habit-calendar`（历史日历只读）镜头；本轮恢复 `chat-empty`，再补 `dc-category-manager` / `dc-category-confirm`，全部由同一份 `SHOTS` manifest 渲染 | `preview-b/index.html`、§0.1 |
| 建议 5 | 对比度余量 / 压深次文字 | **已采纳**：`text-sub` 浅 `#4A5262` / 深 `#AFB6C3`，与 `text-disabled` 的 ΔE00 由 0.72 / 2.47 提到 3.53 / 4.72；脚本 [7] 段加守卫 | §3.1、§3.3、§12.1、§13-1、§13-10 |
| 建议 6 | 未运行 flutter / 测试 | **如实披露**：本角色全程未运行 `flutter` / `dart`、未启模拟器、未跑测试；§12.3 列出受影响测试清单与处置，交落地时执行 | §0 表、§12.3 |

### 第二轮评审：方向授权、Material 禁用态与证据边界

- **日期选择器禁用态**：已把 7.12 原“日期 / 时间选择器随 ColorScheme”拆开修订为明确的 DatePickerThemeData 覆盖：day / year / today 三个 `WidgetState.disabled` 前景统一采用不透明 `text-disabled`，不沿用默认 38% alpha；ColorScheme 对照行与 9.11 也同步说明。证据：锁定 `/Users/LXH/.pub-cache/hosted/pub.dev/material_ui-1.11.1/lib/src/generated/date_picker_defaults_m3.g.dart:73-80,120-128,140-147` 的默认分别为 onSurface、primary、onSurfaceVariant 38%；`cc_helper_app/lib/theme/app_theme.dart:94-104` 将 onSurface → text、onSurfaceVariant → `text-sub`、surfaceContainerHigh → surface。`node docs/design/redesign-2026-11-30/preview-b/contrast-b.mjs` 实算默认 day/year/today 浅 2.35 / 1.82 / 1.70、深 3.24 / 2.32 / 1.56；显式令牌浅 5.93、深 6.66。脚本 `[8]` 的 8 项专项实跑 PASS。没有修改 Dart，实际 DatePickerThemeData/widget 接入仍未验证。
- **时间选择器禁用态**：不创造锁定组件并不存在的默认分支。`material_ui-1.11.1/lib/src/generated/time_picker_defaults_m3.g.dart:75-100,138-146,176-200,233-265` 的时段 / 时钟盘 states 没有 `WidgetState.disabled` 处理，`TimePickerThemeData` 也没有统一的 disabled-foreground 属性；方案要求若新增禁用输入由调用方以不透明禁用色和适用边界映射并实算。该点为静态源码核查，未运行 Flutter。
- **产品授权门**：方案顶部和 §12.0 明确 B 是视觉探索稿；`design-direction.md:1-8,30-35` 仍是暖纸 / 梅子紫并保留衬线页标题，尚未获得方向授权。只有用户明示择定、形成 AD-xxx、同步必要真源且主控开放后，B 才可能成为实施方案；之前不得以本文 / HTML / mock 为代码实施指令。本文仍保留“页标题衬线”作为方向选择讨论项，不替用户授权。
- **PNG 证据**：本轮 `find docs/design/redesign-2026-11-30/preview-shots -maxdepth 1 -type f -name 'b-*.png' -print | sort | wc -l` 实得 26 张；改正旧文的 22 张计数和“全部是旧版”的未经证实断言。只知其命名与当前镜头类似；无法证明生成来源或像素对应，所以不当作本轮截图验收证据。保留文件，不启动浏览器、不生成新图。
- **预览状态栏与类别镜头**：删除 HTML 手绘固定 `9:41`、信号 / Wi-Fi / 电池系统栏；预览现在从 AppBar 开始并在画廊说明中声明不仿 Android chrome；新增 `dc-category-manager-initial-light/dark` 无确认遮挡初始态，保留 `dc-category-manager` 内嵌删除确认和独立 `dc-category-confirm`。
- **验证**：`node /tmp/preview-b-static-check-revision.cjs` 实跑 PASS：14/14 基础 ID、28/28 单镜头、28 框 / 28 标题，无 statusbar/9:41、无遮挡分类管理初始态存在、强确认范围齐全、未知 ID 明确报错、无外部资源。对比度脚本整体退出码 0。未运行 Flutter/Dart、浏览器或 PNG 生成；HTML DOM 核验不等于目视验收。

### B1 规范一致性（衬线范围）——改法与依据

- **评审点**：初版把 H1/H2/H3 与物品名从衬线改为无衬线，却没进 §12.0 的规范改写清单，也没登记后果。
- **改法**：§12.0 第 2 条「规范条文需随 B 改写」下新增 **「衬线范围」** 子项，点名四处原文：
  - `docs/design/design-spec.md:36`「衬线范围 = 页面/区块/卡片标题及品牌标记」；
  - `docs/requirements/project/prototypes/design-tokens.md:593-602` §4.3 表格：✅ 用衬线 = 页面主标题 H1 / 区块标题 H2 / 卡片标题 H3 / 物品名 / 品牌标记；❌ 不用衬线 = 正文 / 统计大数 / 工具名 / 按钮文字 / 状态胶囊文字 / 表单标签；
  - `docs/requirements/project/prototypes/design-direction.md:31`「页标题用完整衬线回退栈」；
  - V1 白名单口径（衬线体不得用于正文 / 按钮 / 表单 / 状态胶囊 / 占位符）**不变**，只是把白名单收窄到"只剩品牌标记"。
- **B 的改法**：H1 / H2 / H3 / 物品名改无衬线，**衬线只留品牌字「CC Helper」**（`chat_page.dart:370-371` 不动；`settings_widgets.dart:707-708`、`data_center_widgets.dart:493-494` 两处手写衬线删除并改 `h1`）。
- **后果与最小改法**：§13 风险 13 登记"弃用旧识别点 = 产品级后果，必须随 AD-xxx 由用户裁决"；若用户要保留页标题衬线，最小改法见 §4 规则 1 —— 把 `AppFontScale.h1` 的 `serif` 标志改回 true，**不动任何令牌值、不动任何测试断言**。

### B2 强确认执行钮与测试断言——改法与依据

- **评审点**：`cc_helper_app/test/settings/settings_batch10_test.dart:386-388`（断言体 386-396）用 `find.widgetWithText(OutlinedButton, '清空记账')` **按控件类型**定位执行钮并断言高 ≥ 50。初版 §7.3 / §7.12 写"色调实底"，若实现顺手改成 `FilledButton` / `TonalButton`，这条断言 0 命中 → 测试红。
- **改法**：§7.3 与 §7.12 均写明"**控件类型仍是 `OutlinedButton`**（`side: BorderSide.none` + `backgroundColor: danger-bg`）"——只换视觉（无描边 + 实底 + `danger` 字），不动控件类型；§12.3 增一行把 `settings_batch10_test.dart:386-396` 标为**「预期不变」**（控件类型与最小高都不动），并注明"若实现改成 FilledButton / TonalButton，这条断言 0 命中、必须同时改断言——B 不建议改类型"。
- **顺带修正初版的一处错述**：初版 §12.3 / §13 把这条断言列为"改断言（随字号变化）"，属于误判（该断言钉的是**控件类型 + 高度**，与字号无关）；本轮已改成"预期不变"，风险条目改为"执行钮视觉更重、但控件类型不变"。

### B3 chip 选中态勾选隐形 + 测试表漏项——改法与依据

- **评审点**：若把选中 chip 做成"primary 底 + `primary-deep` 字"，勾选标记（Material 的 `Chip.checkmarkColor`）也按 `primary-deep` 画在 primary 底上。实算：`primary-deep` `#1E40AF` on primary `#2563EB` = **1.69:1**（浅）、`#9FBCFF` on `#3D6DED` = **2.41:1**（深）——远低于 3:1，选中勾几乎不可见。
- **改法**：§7.5 与 §12.2 的 `chipTheme` 规格写死 **选中态 = `primary` 底 + `chart-text`（纯白）600 字 + `checkmarkColor = chart-text` + side 无**；实算纯白 on primary = **5.17（浅）/ 4.56（深）**，均 ≥ 4.5。
- **测试表漏项**：§12.3 补 `test/theme/theme_mode_test.dart:186-209` 一行——该测试现在钉住 `selectedColor = tag-bg`、`checkmarkColor = primary-deep`、`WidgetState.selected` 的 labelStyle = `primary-deep`、`disabledColor = surface-sunken`、`disabledSide = line-disabled`；B 之后前三项变（`primary` / 纯白 / 纯白），后两项不变 → 处置标为**「改断言」**。

### B4 深色语义反转——改法与依据

- **评审点**：初版把深色 `surface-sunken`（凹陷 / 置灰面）设成 `#303643`，比 `surface` `#1C2029` **更亮**，成了全站最抢眼的块，与浅色"凹陷 = 比容器暗"相反，也与现役实现相反。
- **依据（本次实读）**：`cc_helper_app/lib/tokens/app_tokens.dart:134-136` 深色 `surface-sunken` = **`#191615`**（比 `surface` `#262220` 暗）；`cc_helper_app/lib/chat/widgets/chat_composer.dart:415-421` 禁用发送钮 = `surface-sunken` 底 + `text-disabled` 图标——"凹陷 = 置灰 = 比容器暗"是现役语义，不是 B 新造的。
- **改法**：深色 `surface-sunken` → **`#171A21`**（Y = 0.0103 < surface 0.0144）；§3.1 用途列改为「凹陷 / 置灰填充（**两套主题都比 surface 暗**；深色不再是全站最亮面）」；§3.4 深色角色翻转表加"凹陷面"行；§6 层次表同步；脚本 [7] 段把"sunken 亮度低于 surface 且 ΔE00 ≥ 2"变成**硬断言**（浅 5.98 / 深 2.16，均 PASS）。
- **代价**（§13 风险 14）：深色 sunken 与 surface 的 ΔE00 只有 2.16（浅色 5.98），是整条深色阶梯里最紧的一档；若后续要再拉开，需重算整条阶梯。

### B5 窄屏 / 大字号——改法与依据

- **评审点**：`cc_helper_app/lib/chat/widgets/result_card.dart:139-163` 的 `_head` 返回 `Row` = 徽章 + `SizedBox(8)` + `Text(_moduleName(...))` + `Spacer()` + 「已修改」胶囊 + 状态胶囊。`Spacer` 只让**空白**弹性，模块名 `Text` 既不 `Flexible` 也不换行，胶囊组也没有换行能力 → 320dp / 2.0× 时溢出。
- **算式（写进 §11）**：卡内可用宽 = 320 − 16×2（页边）− 16×2（卡内横边距）= **256dp**；最坏组合 = 徽章 24 + 8 + 模块名 2 字 ×13sp×2.0 = 52 + 「已修改」胶囊 88 + 6 + 状态胶囊 88 ≈ **266dp > 256dp**。
- **改法**：§7.2 新增「卡头的弹性规则（窄屏 / 大字号必须实现）」——模块名 `Flexible`（maxLines 1，超长省略）+ 胶囊组 `Flexible` + `Wrap(alignment: end)`，可用宽不足时胶囊整体落到第二行（卡高 +30），**胶囊文字永不截断**；§11 新增「结果卡头」一行，注明"现役实现只有 `Spacer` 是弹性、文本不缩不换，B 落地必须补这两处弹性"。

### B6 启动页机制——改法与依据

- **评审点**：初版 §10.1 提到 `AppCompatDelegate`，§12.0 却又说 B.6 #3"按 §10.1 实际落地回写"，两处自相矛盾。
- **依据（本次实读）**：`cc_helper_app/android/app/build.gradle.kts:70-74` 的 `dependencies {}` 里只有 `coreLibraryDesugaring`，**没有 `androidx.appcompat`**；`docs/design/design-spec.md:332`（§5.4）明确「主题切换不能清空草稿或**重建导航栈**」；`docs/requirements/project/prototypes/design-tokens.md:1716`（B.6 #3）原文是「主题切换 = 应用层改 `AppCompatDelegate` 夜间模式 / `Configuration.uiMode`（**机制待选型落地**）」。
- **改法**：§10.1 第 3 步重写为"**本次不落 `AppCompatDelegate`**：引入它要新增 `androidx.appcompat` 依赖，且 `setDefaultNightMode` 会触发 Activity 重建，与 design-spec.md:332『主题切换不能重建导航栈』冲突"；§12.0 第 2 条保持 B.6 #3 原文「机制待选型落地」**不动**，本次只落 `colors.xml` + `values-night`，待安卓侧选定不触发重建的机制后再回写真源。
- **§12.4「不在 B 范围」**同步保留 `design-tokens.md:1716` 这一条。

### 本轮评审回应（2026-12-01）

#### 严重项 1：15 项页面覆盖与类别管理镜头
- 评审指出：§9 标题写 14 页，清单实际 15 项，类别管理只在列表章节提及且无截图（本次用户评审说明；原文可见旧 `proposal-b.md:418,456-458`）。
- 已改：§9 标题改为 15 个页面 / 状态 / 平台面，新增对照表逐项列出 15 项；类别管理独立章节加入现状证据 `module_list_page.dart:960-1098,1127-1244`、视觉规格、状态、默认分类保护与“物品保留、改归未分类”的准确语义。HTML 新增 `dc-category-manager-light/dark`（管理弹层内含确认状态）与 `dc-category-confirm-light/dark` 独立镜头，确认文案和焦点规则可单独评阅。
- 检查：第一轮执行 `node /tmp/preview-b-static-check.cjs` → `manifest=13/13 base IDs`、`single shots=26/26 rendered`、`gallery=26 phone frames/26 captions`、`Result: PASS`；这是修改前状态的 DOM 静态检查，不是第二轮最终镜头集合。第二轮以 `node /tmp/preview-b-static-check-revision.cjs` 复验最终 14/14 基础镜头、28/28 单镜头和 28 框 / 28 标题，结果 PASS；未生成 PNG。

#### 严重项 2：镜头 manifest 与 PNG 证据边界（第一轮记录，第二轮已校正）
- 第一轮评审指出：PNG 中含 `chat-empty`，首轮 HTML 对它返回错误占位；强确认图语义也与全量清除范围不符（依据为当时评审说明）。第一轮曾写“22 张 B PNG”，但第二轮重新 `find` 清点得到 **26 张**，因此该旧数值和基于“全部过时”的推断均已被第二轮评审回应更正；详见上方「第二轮评审：方向授权、Material 禁用态与证据边界」。不能据旧记录推断文件是否由当前 HTML 生成或证明像素一致。
- 已改：恢复 `chat-empty`，新增无遮挡分类管理初始态与两种删除确认镜头，强确认改为设置页“清空全部数据”案例，范围说明具体列明会清除六类记录、密钥和临时状态，及不清对话历史 / 设置偏好；HTML 画廊与单镜头共享 `SHOTS` manifest；不存在 ID 改显示明确错误页，不再包装成 phone。
- 用户指示保留 PNG，不删除或覆盖；第二轮记录 26 张文件，但生成来源及视觉对应无法证实，故均不被当作本轮 HTML 的有效截图证据。本轮不启动浏览器 / 渲染图像，未重生成 PNG。

#### 严重项 3：深色身份 glyph 对比与通道定义
- 用户给的复算证据：体重身份 glyph `#6364CF` on `#1C2029` = 3.30:1，达 design-spec 图形 ≥3 门槛但定义需说明；该色不违反 `design-tokens.md:302` 的“文字通道”禁用规则。
- 已处理：§3.1 和 §3.4 已将身份色用途限定为徽章底 / 图形 / 描边，强调“不进文字通道”；§3.3 报告深色 3.30:1 和仅 0.30 余量，§13-15 登记目视区分风险；不改冻结身份色，也不将这组误报为阻断级 WCAG 失败。该值来自评审提供，不是本轮重新编写的脚本专项组合。

#### 严重项 4：深色焦点环颜色冲突
- 评审指出：原文字把深色强调色作焦点环，但对比表将 primary on surface 3.58 报作焦点环；强调色对比更高（本次用户评审说明）。
- 已改：统一使用 `primary-deep` 作为两主题的 2dp 键盘焦点环，primary 只用于实底与选中 / 执行动作，不作焦点环。`contrast-b.mjs` 的图形组合实际按强调色 `on bg / surface` 核算；焦点环最低 `7.70:1`（浅 on surface），深色 `8.63:1`，超过 3:1。全站正文复算脚本照常逐项执行。

#### 严重项 5：顶栏规范、强确认焦点与排布契约
- 用户提供的证据：`design-spec.md:87` 明确 DataCenterAppBar 下缘 `--line`；`design-spec.md:131-135` 要求危险执行不初始聚焦、两钮顺序、系统返回取消并归还焦点；原 §7.12 / §11 未完整携带该契约。
- 已改：撤回删除 `DataCenterAppBar` 下缘线的提议；对话和所有共享数据中心顶栏保留 `line`。强确认规则写明默认焦点取消、视觉与键盘顺序一致、宽屏左取消右执行、窄屏先取消后执行、危险钮不初始聚焦、Escape / Android 返回取消不写入并将焦点还回触发入口；HTML 强确认和类别删除镜头都突出取消的焦点环。
- 当前工程依据本轮读取：`data_center_widgets.dart:470-498` 的 DataCenterAppBar 使用 AppBar；`design-spec.md:87` 定义 `--line` 下缘；`design-spec.md:132-134` 定义布局和回焦。以上是设计契约，未经 Flutter 实装测试。

#### 严重项 6：Flutter / Material 实装兼容性
- 评审指出工程 `material_ui 1.11.1`、Flutter ≥3.47，HTML mock 无法验证 ThemeData / Chip / DatePicker 等接入。本轮读取 `cc_helper_app/pubspec.yaml:14-47`，确认 SDK 声明 Dart `^3.14.0`，material_ui `1.11.1`，未从该文件取得 Flutter SDK 精确版本。
- 已改：§0 与 §13 把真实组件映射登记为**未验证阻断项**，明确必须 Android 实施阶段做编译和目标 widget 测试；本轮没有运行 Flutter / Dart 构建或测试，也不声明实现可落地通过。此处不应声称已运行“对比 Flutter 3.50.1”，因为该运行未执行。

#### 可采纳建议与取舍
- 横向滤镜已增加滚动条隐藏、右侧渐隐提示；分类过滤同样滚动，文字不截断，见 `preview-b/index.html` 样式 `.chip-strip`。
- 强确认继续采用低饱和危险色调实底（不改文案、范围、取消语义与按钮最小尺寸）；`dc-category-manager` 镜头示范类别删除范围。该视觉判断仍是 mock，真实控件态待 Android 端验证。
- 现有 PNG 遵照用户明确指示保留，不做批量文件清理。

### 两条建议里 B **没有全盘采纳**的部分（如实说明）

1. **建议 1「保留衬线识别」**：B 采纳的是"品牌字保留衬线"，**没有**采纳"页标题继续用衬线"——那会让 H1/H2/H3 与物品名继续承担层级，与 B 的"靠字号 / 字重 / 留白分层"（§1 原则 3）冲突，也与 §5 的形状与字阶改写不匹配。因此 B 把"衬线只留品牌字"作为**需要用户裁决的产品级后果**登记在 §13 风险 13 与 §12.0 第 2 条，并给出最小回退开关（`AppFontScale.h1` 的 `serif` 标志），而不是自行替用户保留。
2. **上一轮镜头数量取舍已撤销**：第一轮恢复 `chat-empty`，新增 `dc-category-manager` 与 `dc-category-confirm` 后有 13 个基础镜头；第二轮按评审建议增加无遮挡 `dc-category-manager-initial`，最终为 14 个基础镜头 × 浅 / 深 = 28 个 `#shot=` id。§9 的 15 项清单说明其中两项平台面只给原生实施规格，不用 HTML mock 冒充；最终 manifest / 计数由 `node /tmp/preview-b-static-check-revision.cjs` 实跑确认。

### 本轮新增的、评审未点名但同源的两处

- **§3.3 新增 [7] 组件专项与语义不变量**（10 项硬断言）： sunken 亮度低于 surface 且 ΔE00 ≥ 2（两套主题）、纯白 on primary ≥ 4.5（两套主题）、danger on `danger-bg` ≥ 4.5、`text-disabled` on sunken ≥ 4.5、`text-sub` vs `text-disabled` ΔE00 ≥ 2。脚本退出码非 0 即失败，可直接搬进 `tool/` 跑 CI（§13 风险 1 的建议）。
- **§12.0 第 2 条**把这些不变量列为"建议写进真源附录 A"，让它们不只活在提案里。
