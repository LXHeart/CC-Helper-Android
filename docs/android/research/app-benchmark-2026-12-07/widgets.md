# 桌面小组件专项调研（2026-12-07）

- 对象：钱迹记账 / 一个木函 / 习惯 / 滴答清单 四家 App 的**桌面小组件（AppWidget）**
- 设备：小米 Mi 10 Ultra / Android 15，`b395b4ae`，1080×2340，MIUI 桌面
- 方法：三层取证
  1. **系统层**（权威）：`adb shell dumpsys appwidget` 读取每个 provider 的运行时参数
  2. **选择器层**：MIUI 桌面「小部件」面板里的渲染预览 + 添加到桌面后的真实渲染
  3. **App 层**：App 内的 widget 配置页 / 预览页
- 证据：`evidence/widget-screenshots/`（19 张）、`evidence/widget-dumps/`、
  `evidence/widget-manifest.json`

> 桌面状态说明：调研过程中向桌面添加了 3 个 widget（钱迹 ×1、滴答 ×2）用于实拍，
**取证完成后已全部移除**，桌面已恢复原状（6 页，第 6 页无 widget）。

## 一、最重要的结论：数量差距是 58 : 6

| App | provider 总数 | MIUI 选择器里展示 | 差距 |
|---|---|---|---|
| 滴答清单 | **25** | 6 | 系统里注册了 25 个，用户能看到的只有 6 个 |
| 钱迹记账 | **16** | 6 | 同上 |
| 一个木函 | 11 | 0 | **MIUI 完全没有收录** |
| 习惯 | 6 | 0 | **MIUI 完全没有收录** |
| **合计** | **58** | 12 | |

这个差距本身就是最重要的设计信号（见 BJ-35~BJ-37）。

## 二、四家的 widget 矩阵（系统层运行时参数）

尺寸单位 dp；`resize` 为系统上报的缩放策略；`upd` 为刷新周期。

### 2.1 钱迹记账（16 个 provider）

| provider | min 尺寸 | 缩放 | 刷新 |
|---|---|---|---|
| AppWidgetMonthBar4x2MIUI | 914×402 | 水平\|垂直 | 7200s |
| AppWidgetMonthBar4x2Honor | 1170×556 | 水平\|垂直 | 7200s |
| AppWidgetLatestXDays4x2MIUI | 914×402 | 水平\|垂直 | 7200s |
| AppWidgetLatestXDays4x2Honor | 1170×556 | 水平\|垂直 | 7200s |
| AppWidgetHeatmap2x2MIUI | 402×402 | 水平\|垂直 | 7200s |
| AppWidgetHeatmap2x2Honor | 556×483 | 水平\|垂直 | 7200s |
| AppWidgetBudget2x2MIUI | 402×402 | 水平\|垂直 | 7200s |
| AppWidgetBudget2x2Honor | 556×483 | 水平\|垂直 | 7200s |
| AppWidgetDailyInfo2x2MIUI | 402×402 | 水平\|垂直 | 7200s |
| AppWidgetDailyInfo2x2Honor | 556×483 | 水平\|垂直 | 7200s |
| AppWidgetFull2x1MIUI | 402×402 | 水平\|垂直 | 7200s |
| AppWidgetFull2x1Honor | 556×483 | 水平\|垂直 | 7200s |
| AppWidgetFull3x1 | 658×146 | 水平\|垂直 | 7200s |
| LauncherWidgetPro4x1 | 914×146 | 水平\|垂直 | 7200s |
| GracePeriodSmallProvider | 402×402 | **不可缩放** | 1800s |
| GracePeriodMediumProvider | 914×402 | **不可缩放** | 1800s |

**关键设计点**：

1. **每个 widget 都做 MIUI / 荣耀双份**（`...MIUI` / `...Honor` 后缀）——同一功能针对不同
   桌面协议各写一套布局，尺寸也不同（MIUI 402×402 vs 荣耀 556×483）。
2. **成对提供 2×2 与 4×2**：Heatmap / Budget / DailyInfo 都有 2×2 与 4×2 两个尺寸版本，
   4×2 用于「最近 N 日」「月度柱状」这类需要横向空间的信息。
3. **全部可缩放**（除 GracePeriod 两个外），且 `updatePeriodMillis=7200s`（2 小时）。
4. **GracePeriod（宽限期）是唯一「不可缩放 + 30 分钟刷新」的一组**——它要精确计时。

### 2.2 滴答清单（25 个 provider）

| provider | min 尺寸 | 缩放 | 刷新 |
|---|---|---|---|
| AppWidgetProvider4x4 | 914×914 | 不可缩放 | 1801s |
| AppWidgetProviderMatrix | 914×914 | 水平\|垂直 | 1801s |
| AppWidgetProviderThreeDay | 914×914 | 水平\|垂直 | 1801s |
| AppWidgetProviderGrid | 914×1170 | 水平\|垂直 | 1801s |
| AppWidgetProviderGridWeek | 914×519 | 水平\|垂直 | 1801s |
| AppWidgetProviderWeek | 914×658 | 水平\|垂直 | 1801s |
| AppWidgetScrollable | 914×658 | 水平\|垂直 | 1801s |
| AppWidgetProviderFocusDistribution4x4 | 914×914 | 水平\|垂直 | 1801s |
| AppWidgetProviderFocusDistribution4x2 | 914×519 | 不可缩放 | 1801s |
| AppWidgetProviderFocusDistribution2x2 | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderHabit | 1170×519 | 水平\|垂直 | 1801s |
| AppWidgetProviderHabitWeek | 1170×519 | 水平\|垂直 | 1801s |
| AppWidgetProviderHabitMonth | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderHabitProgress4x2 | 914×519 | 不可缩放 | 1801s |
| AppWidgetProviderHabitProgress2x2 | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderSingleHabit | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderTaskCompletion | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderUndoneCount | 146×146 | 不可缩放 | — |
| AppWidgetProviderSingleCountdown | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderCountdownList | 1170×519 | 水平\|垂直 | 1801s |
| AppWidgetProviderTodayCalendar | 1170×519 | 水平\|垂直 | 1801s |
| AppWidgetProviderDailyFocused | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderAiAssistant | 402×402 | 不可缩放 | — |
| AppWidgetProviderQuickAdd | 402×402 | 不可缩放 | 1801s |
| AppWidgetProviderPomo | 914×146 | 水平 | — |

**关键设计点**：

1. **按「数据形态」而非「业务模块」组织**：FocusDistribution（专注分布）一套 3 个尺寸、
   Habit 一套 4 个、HabitProgress 一套 2 个。同一份数据配多个呈现密度。
2. **统一 1801s（30 分钟）刷新**，几乎全部如此；少数（UndoneCount / AiAssistant / Pomo）
   不声明周期。
3. **146×146 的极小尺寸存在**（UndoneCount）——专门做「未完成数」这种单数字。
4. **QuickAdd widget 存在**：桌面直接新建任务的入口。
5. **Pomo（番茄钟）914×146**：一条窄条。

### 2.3 一个木函（11 个 provider）

| provider | min 尺寸 | 缩放 | 刷新 |
|---|---|---|---|
| VerseAppWidget | 549×37 | 水平\|垂直 | 900s |
| NoteWidget4x2 | 1097×402 | 不可缩放 | 1800s |
| WeightWidget | 1097×402 | 水平\|垂直 | 1800s |
| WeightWidget2x2 | 512×512 | 不可缩放 | 1800s |
| AnniversaryWidget | 1097×402 | 水平\|垂直 | 1800s |
| AnniversaryWidget2x2 | 512×512 | 不可缩放 | 1800s |
| BookkeepingExpenseWidget | 1097×402 | 水平\|垂直 | 1800s |
| BookkeepingCompositionWidget | 1097×402 | 水平\|垂直 | 1800s |
| DecisionWidget | 512×512 | 不可缩放 | 1800s |
| FlipClockWidget | 1024×512 | 不可缩放 | 1800s |
| FlipClockWidget2x2 | 512×512 | 不可缩放 | 1800s |

**关键设计点**：

1. **549×37 的 VerseAppWidget 是一根「诗签条」**——只 37dp 高，贴在桌面顶部当一句箴言。
   这是四家里唯一有「非数据型」widget 的设计。
2. **每个业务 widget 都配 2×2 版本**（Weight/Anniversary/FlipClock 都有）。
3. **FlipClock 1024×512**：横版翻页时钟，与 2×2 方版并存。
4. 刷新统一 1800s，Verse 例外（900s，因为它只显示一句诗）。

### 2.4 习惯（6 个 provider）

| provider | min 尺寸 | 缩放 | 刷新 |
|---|---|---|---|
| CheckmarkWidgetProvider | 183×183 | 水平\|垂直 | 3600s |
| FrequencyWidgetProvider | 366×366 | 水平\|垂直 | 3600s |
| HistoryWidgetProvider | 366×366 | 水平\|垂直 | 3600s |
| ScoreWidgetProvider | 366×366 | 水平\|垂直 | 3600s |
| StreakWidgetProvider | 366×366 | 水平\|垂直 | 3600s |
| TargetWidgetProvider | 366×366 | 水平\|垂直 | 3600s |

**关键设计点**：

1. **只有两种尺寸**：183×183（2×2 的小格，即单个习惯的一格）与 366×366（4×4）。
   这是「一个 widget 显示一个习惯」与「一个 widget 显示全部习惯」两档。
2. **全部可缩放**，刷新统一 3600s（1 小时，最保守）。
3. **每个 widget 都有配置 Activity**（APK manifest 中确认）：
   `HabitPickerDialog` / `BooleanHabitPickerDialog` / `NumericalHabitPickerDialog`，
   走 `android.appwidget.action.APPWIDGET_CONFIGURE`——
   即添加 widget 时先弹「选哪个习惯」的对话框。
4. **MIUI 未收录**：183×183 与 366×366 的尺寸声明可能未按 MIUI 协议提供。

## 三、视觉与交互设计

### 3.1 钱迹「每日柱状图」（桌面实拍 `w-12-desktop-qj-widget`）

- **形态**：绿青渐变卡（薄荷绿 → 青），大圆角
- **左上**：大号金额（本月支出，白色，超大字号；数值已脱敏），下方小字「本月支出」
- **右上**：环比百分比（独立排布，不加解释文字；数值已脱敏）
- **底部**：一整排圆头竖条柱状图（每日一根，无坐标轴、无刻度、无网格线）
- **标题**：桌面搜索框下方一行小字「钱迹记账」——MIUI 的组件标题
- **无交互控件**：纯只读展示

### 3.2 钱迹 widget 选择器预览（`w-09-qj-widget-p1`）

MIUI 面板里每个 widget 一页，结构固定：

- 顶部：App 名 + 图标（居中）
- 中间大字：widget 名（每日柱状图）
- 下方灰字：一句话说明（展示当月所有收支情况的柱状图）
- 再下方：**真实渲染的 widget 预览图**（带渐变与柱状图，不是线框图）
- 底部：分页点（6 页）+ 蓝色「添加到桌面」按钮

**说明文案是必需的**——用户在添加前就知道这个 widget 显示什么。

### 3.3 滴答「任务」widget（桌面实拍 `w-32-tt-widget-on-desktop`）

- **形态**：白色圆角卡，紧贴桌面壁纸
- **标题行**：`今天` 蓝色粗体 + `⌄` 下拉箭头（可切别的清单/日期）
- **右上角**：深色圆形按钮，内含「下载/同步」图标
- **主体**：任务标题纯文本列表，**没有复选框**（这是只读展示，不是交互式清单）
- **两个 widget 并排**：同屏放两个实例，各自独立

### 3.4 滴答「今日习惯」widget（选择器预览 `w-05-tt-preview-3`）

- **形态**：浅灰圆角容器，内含多个独立白色圆角小卡
- **每张小卡**：左侧彩色圆形图标（喝水=薄荷绿杯、早睡=靛蓝月亮）+ 右侧习惯名
- **特征**：习惯以「卡片列表」呈现而非「勾选框列表」——视觉上更像「今日清单」

### 3.5 滴答 widget 选择器（`w-04-tt-widget-p1`）

与钱迹同样的结构，但分成两组 Tab：**任务** / **今日习惯**，每组内部多页。
选择器标题下写「快速访问任务列表」「养成好习惯，成为理想的自己」。

### 3.6 木函的 widget 预览体系（`mh-14-widgets`）

木函把 widget 预览做进了 App 内（`浏览全部小组件`），一页平铺**真实渲染**：

- 翻页时钟 2×2 / 4×2（数字翻页动效）
- 本周体重 2×2（柱状 + -1kg 差值）
- 做决定 2×2（「今晚吃什么？」+ 点按开始）
- 纪念日 2×2（恋爱 / 已经 377 天）
- 本月消费构成（区间 + 总支出 + 分类占比条）

页首标注「本页面用于预览一个木函小组件的效果与自定义功能，展示的内容为示例内容」。

### 3.7 钱迹的 widget 配置页（`qj-16-widget`）

配置页顶部是**实时预览**，下方是可配项：不透明度滑杆（当前 25%）、是否圆角、
显示结余、背景色、文字颜色、副文字颜色；底部「重置 / 保存」。

## 四、对 CC-Helper-Android 的启示

### 现状盘点

CC 已有 6 类 widget（`cc_helper_app/lib/widgets/widget_projection.dart`），
对应 6 个 provider xml（`res/xml/widget_{items,ledger,todo,weight,notes,habits}.xml`）：

| CC widget | 尺寸 | 缩放 | 刷新 |
|---|---|---|---|
| items（物品） | 250×248dp（4×4） | 水平\|垂直 | 1800000ms |
| ledger（记账） | 250×144dp（4×2） | 水平\|垂直 | 1800000ms |
| todo（待办） | 250×248dp（4×4） | 水平\|垂直 | 1800000ms |
| weight（体重） | 250×144dp（4×2） | 水平\|垂直 | 1800000ms |
| notes（笔记） | 250×248dp（4×4） | 水平\|垂直 | 1800000ms |
| habits（习惯） | 250×248dp（4×4） | 水平\|垂直 | 1800000ms |

CC 的设计声明（各 xml 注释）是：**「只读固定摘要；无配置活动、无桌面写控件 WDG-AC-08」**。

### BJ-35 一 widget 一数据形态，而不是一 widget 一业务模块

- **来源**：滴答的 FocusDistribution 备 3 个尺寸、Habit 备 4 个尺寸
- **现状**：CC 的 6 个 widget 是按业务模块切的（物品/记账/待办/体重/笔记/习惯），
  每个只有 1~2 个尺寸。
- **借鉴**：CC 的「今天」是跨模块的聚合视图，但 widget 层没有聚合 widget。
  可考虑加一个「今天总览」widget（今天要做的事 + 待处理物品 + 今日支出），
  尺寸按 4×4 与 4×2 各一版。
- **落点**：`cc_helper_app/lib/widgets/widget_projection.dart`、
  `cc_helper_app/android/app/src/main/res/xml/`
- **优先级**：中

### BJ-36 给 widget 加配置活动，让桌面承载个性化

- **来源**：习惯 App 的三个配置 Activity（HabitPickerDialog / BooleanHabitPickerDialog /
  NumericalHabitPickerDialog，走 APPWIDGET_CONFIGURE）；钱迹的可视化配置页
- **现状**：CC 明确声明「无配置活动」，所有 widget 是同一份固定摘要。
- **借鉴**：最少成本的做法是给 habit widget 加一个「选哪个习惯」的配置 Activity——
  习惯 App 只有 6 个 provider，但它支持一个 widget 只显示一个习惯。
  钱迹更进一步：颜色、透明度、圆角、显示项全可配。
- **落点**：`cc_helper_app/lib/widgets/`、`cc_helper_app/android/app/src/main/res/xml/`、
  `cc_helper_app/android/app/src/main/AndroidManifest.xml`
- **优先级**：中

### BJ-37 widget 选择器里的「一句话说明」是标配

- **来源**：钱迹「展示当月所有收支情况的柱状图」、滴答「快速访问任务列表」
- **借鉴**：CC 的 widget 若将来多形态化，用户需要能提前判断每个 widget 显示什么。
  这属于系统选择器层面的文案，不在 CC 仓库内，但可以作为设计约束写进规范。
- **落点**：`docs/design/android-design-direction.md`
- **优先级**：低

### BJ-38 桌面 widget 应当展示「动作入口」而不只是数据

- **来源**：滴答的 QuickAdd widget（402×402）、Todoist 日历里的「+」
- **对照**：滴答「任务」widget 右上角有一个同步按钮；木函「做决定」widget 内嵌「点按开始」
- **现状**：CC 的 widget 是纯只读摘要，用户必须点进 App。
- **借鉴**：至少给 todo widget 加一个「+」直接新建待办的入口，
  这也是滴答把 QuickAdd 做成独立 widget 的理由。
- **注意**：CC 当前有显式约束「无桌面写控件 WDG-AC-08」，若采纳这条需要先改这条约束
  与对应验收标准（改规则必须同步改验收标准）。
- **落点**：`cc_helper_app/lib/widgets/widget_projection_actions.dart`（已有该文件，
  需确认其契约）、`docs/android/requirements/`
- **优先级**：低（受既有约束限制）

### BJ-39 刷新周期：CC 的 30 分钟下限是合理的，但要区分「谁需要实时」

- **来源**：滴答统一 1801s；钱迹 7200s（2 小时）；习惯 3600s（1 小时）；
  钱迹 GracePeriod 用 1800s
- **结论**：CC 现在所有 widget 都是 1800000ms（30 分钟，Android 系统下限），这与滴答一致，是合理的。
  但滴答把番茄钟、不计数 widget 排除在周期之外（不声明周期，走事件驱动）——
  CC 若以后加「番茄钟」类 widget，不应套用 30 分钟。
- **落点**：`cc_helper_app/android/app/src/main/res/xml/widget_*.xml`
- **优先级**：低

### BJ-40 图表 widget 的视觉纪律：钱迹「每日柱状图」是可抄的样板

- **来源**：`w-12-desktop-qj-widget`
- **可抄的具体做法**：
  1. 柱状图**无坐标轴、无刻度线、无网格线**——每根柱子只表达「有/无 + 高低」
  2. 柱子是**圆头**细条，不用矩形
  3. 大数字 + 小标签的**左上角对齐**组合，右侧放对比值
  4. 渐变背景提升识别度
- **对照 CC**：CC 的 6 个 widget 目前都是「只读固定摘要」，若加图表，
  这套纪律可直接用。
- **落点**：`cc_helper_app/lib/widgets/`
- **优先级**：中

### BJ-41 「诗签条」型 widget：一种几乎零成本的情绪价值

- **来源**：木函 VerseAppWidget（549×37dp，900s 刷新）
- **机制**：一个 37dp 高的窄条，只显示一句每日一句。
- **借鉴**：CC 是 agent 应用，可以在桌面放一条「每天一句」或「今日待办计数」窄条，
  成本极低（一个 TextView），但能让 CC 在桌面上有存在感。
- **落点**：`cc_helper_app/android/app/src/main/res/xml/`（新增窄条 provider）、
  `cc_helper_app/lib/widgets/`
- **优先级**：低

## 五、CC 现状与四家的差距表

| 维度 | 滴答清单 | 钱迹记账 | 一个木函 | 习惯 | CC 现状 |
|---|---|---|---|---|---|
| provider 数 | 25 | 16 | 11 | 6 | 6 |
| 尺寸档位 | 4 种 | 3 种 | 2 种 | 2 种 | 2 种 |
| 可缩放 | 部分 | 多数 | 部分 | 全部 | 全部 |
| 刷新周期 | 1801s | 7200s | 1800s | 3600s | 1800000ms |
| 配置活动 | 有 | 有（可视化页） | 无 | 有（选习惯） | **无** |
| 桌面写控件 | 有（QuickAdd） | 无 | 有（点按开始） | 无 | **无** |
| 尺寸档位差异 | 2×2/4×2/4×4 | 2×2/4×2/3×1/4×1 | 2×2/4×2 | 2×2/4×4 | 4×2/4×4 |
| MIUI 收录 | 6 个 | 6 个 | 0 | 0 | — |

## 六、未覆盖项

| 项 | 状态 | 原因 |
|---|---|---|
| 一个木函 widget 桌面实拍 | 未覆盖 | **MIUI 选择器未收录木函**（11 个 provider 全部不可见） |
| 习惯 widget 桌面实拍 | 未覆盖 | **MIUI 选择器未收录习惯**（6 个 provider 全部不可见） |
| 滴答 6 页 widget 逐页预览 | 部分覆盖 | 只抓到「任务」「今日习惯」两组的首屏 |
| 钱迹 6 页 widget 逐页预览 | 部分覆盖 | 只抓到「每日柱状图」首屏，MIUI 面板翻页手势未生效 |
| 滴答 widget 全部 25 种渲染 | 未覆盖 | MIUI 只展示其中 6 个 |
| 各家 widget 的交互点击行为 | 未覆盖 | 会产生真实操作，未触发 |

## 七、边界声明

- 本轮**未修改** `cc_helper_app/` 下任何源码、资源、测试与设计真源；
  产出仅落在 `docs/android/research/app-benchmark-2026-12-07/`。
- 调研中向桌面添加的 3 个 widget（钱迹 ×1、滴答 ×2）**已全部移除**，桌面恢复原状。
- 未在四个 App 内产生任何数据；未授予权限；未卸载应用。
- 设备 `/sdcard` 临时文件已清理；本机 `/tmp/cc_apk` 下的 4 个 APK 副本仅用于读取
  widget 元数据，未安装、未修改。