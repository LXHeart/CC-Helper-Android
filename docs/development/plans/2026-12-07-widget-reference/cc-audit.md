# CC 桌面小组件现状与四应用参考复核

日期：2026-12-07。执行并发：2，含主控。本文件是本轮新增的只读代码审计与功能建议；本审计席未修改产品代码、未运行测试或构建、未操作手机。竞品依据为仓库内先前研究及其 APK/截图证据；文中明确标出的本轮真机观察由主控提供，截图与操作证据由主控另行记录。

## 结论

CC 已有六类原生 Android 小组件、统一配色、系统添加入口，以及待办完成/15 秒撤销、习惯打卡/当天撤销。真正值得新增的是：**按实例选择数据、把日常安排带到桌面、直达录入与常用工具、让习惯与账目可回顾**。完成/打卡、画廊、用途说明、事件刷新均不能重新包装为新增功能。

实现前建议先闭合原生状态切换与后台主题问题。本轮只确定现状与可复用路径；不会把 R2-50/36/49/51 的旧排期、或当时“先试一个图表”的专业建议当作用户永久限制。仍按四款应用共同服务 CC 的日常工作流，采用一套 CC 样式。

## 1. 六类现状：数据范围与真实动作

全局共同边界：四类列表投影最多 5 行，原生按高度展示 3 或 5 行；不是可滚动的完整列表。四类列表默认 4×4 格，记账/体重 4×2 格；六类都声明横纵可调整大小。标题文字点击进入对应模块列表；列表行点击进入稳定 ID 详情。大数值卡的值区和卡片空白处没有配置点击动作，不能笼统称“整张卡都能打开”。

| 类型 | 当前真实数据范围、排序 | 当前桌面动作 | 主要可用增量 | 代码证据 |
| --- | --- | --- | --- | --- |
| 待办 | **全部未完成**，包括未来和无日期；逾期优先、截止日升序、ID 打平。顶部独立显示今日/逾期数量；合法 15 秒撤销窗口内的已完成行排在未完成行之前 | 点击标题到列表、点击行到详情；行内完成；15 秒内撤销。命令层负责生成重复任务下一期与撤销规则 | 按实例选今天/未来 7 天/未定日期等范围；紧凑或可滚动任务清单；新建待办直达 | `widget_projection_reader.dart:145`；`widget_projection_compute.dart:201,268,307`；`CcWidgetProviders.kt:41,98` |
| 物品 | 管理中未处理物品；仅有效到期日非空者进入计数/行；按最早有效到期日升序。包含远期，**不是仅临期阈值内**；今日到期数从全量计算 | 标题到物品列表，行到该物品详情；没有桌面处理/删除动作 | 可选“临期与过期”或未来 7 天；与日常安排共用有效到期日和处理状态 | `persisted_data.dart:527`；`widget_projection_reader.dart:114`；`widget_projection_compute.dart:333`；`CcWidgetProviders.kt:219` |
| 笔记 | 最近更新倒序，ID 打平；显示显式标题，缺标题时由正文首行派生，最多 40 个 UTF-16 code units 后加省略号。首行以外正文不进入投影 | 标题到笔记列表，行到具体笔记；无桌面编辑/新增 | 绑定单条便笺、快速记一条；正文展示如需增加，应明确用户选择范围，不能沿用“只显示标题”的披露 | `widget_projection_compute.dart:384`；`widget_projection.dart:739`；`CcWidgetProviders.kt:291` |
| 习惯 | 全部现有习惯的今日状态与连续天数；未打卡优先，创建输入顺序打平；最多 5 行。未打优先意味着完成后可能移到可见列表之外 | 行详情；今日打卡；当天撤销，重复操作由命令层幂等处理 | **单习惯绑定实例**，完成后仍留在原卡；月历/区间计数作为另一种查看形态，复用现有记录，不必先扩大频率模型 | `widget_projection_compute.dart:424,471`；`CcWidgetProviders.kt:339,385`；`widget_projection_actions.dart:119` |
| 本月支出 | 设备当前月份的支出整数分求和，不混收入。全账本空与已有记录但本月 0 支出区分 | 主控真机确认：金额区点击无响应，标题打开“全部月份 / 全部收支 / 全部分类”，丢失本月支出范围；无桌面记账入口 | 先让点击进入同月份支出；快速记账；选范围/分类的汇总；近期每日支出或分类构成图，保留数值与范围文字 | `widget_projection_reader.dart:121`；`widget_projection_compute.dart:493`；`CcWidgetProviders.kt:453`；见 W-A05 |
| 体重 | 最新体重、实际记录日期、显示单位；有前次记录才显示差值，先整数克相减再换算。不等于周均或日曲线 | 标题到体重列表；数值区本身没有动作 | 快速记录；选择观察范围和趋势/均值，对缺测保持真实，不能补成 0 | `widget_projection_compute.dart:523`；`CcWidgetProviders.kt:499` |

表内路径均相对 `cc_helper_app/lib/`；`CcWidget*.kt` 相对 `cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/`。完整链接见文末。

## 2. 列表、实例、尺寸、预览与错误状态

| 维度 | 已有实现 | 明确缺口/验证边界 |
| --- | --- | --- |
| 列表可滚动 | `LinearLayout` 行容器，`RemoteViews.addView` 填充；每次正常渲染先 `removeAllViews`，避免重复行 | 无 `ListView`、`GridView`、`StackView` 集合或 `setRemoteAdapter`。把卡片拉大只会从 3 行切到 5 行；大于 5 条仍只能打开应用。见 `res/layout/widget_todo.xml:64`、`CcWidgetProvider.kt:263` |
| 每实例配置 | `appWidgetId` 只用于读尺寸、更新及计数；所有同类实例读同一投影文件 | 无 `APPWIDGET_CONFIGURE` Activity、`configure`/`reconfigurable` 声明、按 appWidgetId 的配置存储、重配或删除实例配置清理。两个同类实例只能同内容、不同尺寸；不能宣称已可分别绑定不同习惯。见 Manifest:170 起、六个 `res/xml/widget_*.xml`、`CcWidgetProvider.kt:126` |
| 调整大小 | 六类 `resizeMode="horizontal|vertical"`；四列表 minWidth 250dp/minHeight 248dp，数值卡 minHeight 144dp；`onAppWidgetOptionsChanged` 重画 | 原生 `rowCapacity` 仅用最小高度 ≥352dp 判 5 行，否则 3 行，没有按宽度、实际文字高度、字体比例推导容量；没有 1×1/2×2/4×1 专属布局。本轮未实测宿主 resize、横屏或大字体遮挡。见 `CcWidgetProvider.kt:75,139` |
| 系统选择器 | 六类已有 `previewLayout`、`description`、名称和目标格数；R2-52 已落地 | 不再列“缺用途说明/缺预览”为新工作。previewLayout 引用初始布局，动态行/数值来自运行时填充，不等同具有样本内容的真实桌面预览。旧研究中“无 description”已过时 |
| 应用画廊 | 六类 Flutter 重绘示意、格数/用途、统一添加按钮、系统不支持时手动引导、返回前台读取实际实例数 | 画廊不是嵌入桌面 RemoteViews，也不是实例配置编辑器。钉选请求成功与实际添加区分已有；无需重做。见 `widget_gallery_page.dart:86,201,234,300`、`MainActivity.kt:382` |
| 读取/空数据 | Dart 投影分 `ok/empty/readError`，未计算时中性提示；时间来自真实计算时刻；跨日/时区标注陈旧；写失败行显示错误 | 静态能力已具备，但原生旧树重绘是否完整清理存在缺口，见 §4。没有桌面显式“刷新/重试读取”按钮；可以先到应用刷新。不能把“有状态字段”当作宿主已完整验证 |
| 样式 | 前台按应用浅色/深色/跟随系统令牌输出色板，原生统一标题、线性图标、卡面、状态色；Android 宿主控制外部圆角 | 后台重算漏读显式主题偏好，见 §4。任意透明度、任意配色与圆角编辑并非本轮功能收益前提；可先提供统一紧凑/标准尺寸及可靠深浅色 |

## 3. 现有真实链路及可复用部分

### 数据和刷新

`StorageService` 成功写入 → `changeSignal` → `widget_projection_engine.dart:238` 重算 → `WidgetProjectionReader` 读取原仓储 → `computeWidgetProjection` → Dart/原生通道 → `WidgetProjectionNative` 原子保存唯一投影 → 六个 provider 按各自大小重画。

应用回前台也重算；日期、时区、开机广播由 `WidgetProjectionReceiver.kt:22` 启动 headless。系统周期 `onUpdate` 仅重读当前投影并重画，不更新 `computedAt`，所以“30 分钟声明”不能解释为准时重算保证。`WidgetProjectionNative.kt:288` 的对象锁和 AtomicFile、`CcWidgetProvider.kt:102` 的“仅全应用最后一个实例删除才失效共享文件”已存在。

### 完成、打卡、详情

桌面行内按钮 → `CcWidgetProvider.kt:418` 广播 PendingIntent（action + 稳定 id）→ `WidgetActionReceiver.kt:26` 白名单 → `WidgetProjectionNative.startHeadless` → `widget_projection_headless.dart:88` 自举真实存储 → `widget_projection_actions.dart:73` → 原有 Todo/Habit 命令 → 无论成败重算 → 成功状态或目标行错误回到桌面。不能新增一套仅改组件 UI 的完成/打卡状态。

点击标题/记录行 → `CcWidgetProvider.kt:397` 明确 MainActivity 目标 → 冷启动暂存或运行中 `onNewIntent` → `WidgetLaunchTarget` → `widget_projection_engine.dart:304` → 模块列表或 `ModuleDetailPage(module,id)`。当前解析仅六域；没有日常安排、表单、新建或工具目标。

### 日常安排复用

刚完成的应用内日常安排可复用：

- `today_items.dart:39` 今天/逾期待办，`:69` 临期/过期未处理物品，`:106` 今日尚未打卡习惯；`:147` 未来 7 天/未定日期待办，`:184` 有效到期日范围，`:234` 日期分组。真实记录身份是模块 + id，重复任务仅使用已有期次。
- `today_page.dart:103` 的聚合来源和状态区分、`:357` 的 `TodoDcWrites` 原命令；桌面可继续用已接通的原生动作分发。
- `schedule_preferences.dart:60` 是**应用级显示偏好**，当前不在 widget 投影里。建议新增实例配置 `followApp / date / module`：新实例默认 `followApp`，运行时读取应用日期混排/模块分组偏好；显式选择 `date` 或 `module` 只覆盖该实例。实例改动不写回应用偏好，也不改其他实例；应用分组变化只改变跟随实例的有效分组并触发其刷新，覆盖实例保持选择。日期混排是**组织方式**，不是今天/未来 7 天/未定日期等数据范围，二者分别存储和解析。

不能直接拼接当前 todo/items/habits 三个 widget 域当作“今天”：当前待办含所有未完成、物品含远期、习惯含已打卡，与日常安排范围不同；也不能把已截到 5 行的域拿来重新筛选，因为目标记录可能已被截掉。应从完整原始读取面复用筛选函数，在截断/分页前确定范围、分组和总数；新增桌面 schema/provider/深链仍是实际工程量。原生布局不能直接使用 Flutter `TodayPage` 控件。

### 木函启发的工具直接入口

CC 已注册单位换算、日期间隔、BMI、随机选择、金融、开发文本、农历、亲属称谓八族本地计算，见 `agent/tools/kit_tools.dart:25`。生产绑定 `persisted_data.dart:1573` 的 `L1KitService`，应继续复用；`kit_service.dart` 中标注的过渡实现不应成为新生产入口。

但当前 `app.dart:74` 路由、`hub_page.dart:379` 入口清单没有工具直接表单；原生桌面深链只认六域。因此“常用工具快捷条”需要先完成至少一条 **离线表单输入 → 调用现有本地引擎 → 结果/复制** 的真实目的地，再做绑定工具 ID 的桌面入口。工具计算是本地，不代表当前经对话触发时天然无需模型/网络。仅打开聊天或填一段提示词，不能算木函式直接工具使用。

记录类“快速新增”可以复用 `module_list_page.dart:214` 已有 `ModuleFormPage`，但要增加明确 create 目标和冷/热启动消费；不能把 widget 标题进入列表后再点新增称为桌面已可直接新增。

## 4. 新发现的可靠性问题：优先核对，未修改

W-A01～W-A03 是代码路径/算例可核查的静态发现，尚无本轮设备复现结论。W-A04 的金额热区与 W-A05 的记账跳转范围已由主控在小米真机确认；本审计席复核了对应代码路径。

| 编号/优先级 | 发现与影响 | 证据及最小复核方式 |
| --- | --- | --- |
| W-A01 / P0 | **状态切换未完整重置原生旧视图**。`buildViews` 的空态、读失败、未计算只写 body；没有清除之前 addView 的列表、summary 或数值。数值域从错误回到 ok 又不清 body。宿主复用相同 layout 的 RemoteViews 时，可能出现旧行与“还没有记录”并存、旧金额与“读取失败”并存，或恢复成功仍带错误文字 | `CcWidgetProvider.kt:166,185,263`；同文件 `:275` 已明确说明 reapply 会保留未重放属性；`CcWidgetProviders.kt:475,519` 数值渲染仅改 value/note。应对同一个宿主视图依次 apply/reapply：ok→empty→ok、ok→readError→ok、ok→null，核行树、数字、计数、动作与提示均同步，不仅校验 JSON |
| W-A02 / P1 | **待办“另有 N 条”少算撤销窗口占位**。openTotal 不含已完成，renderRows 的 shown 却包含撤销行；例如 5 条未完成 + 1 条刚完成，容量 3：实际只露出 2 条未完成，应剩 3 条，但 total−shown 算成 2 | `widget_projection_compute.dart:240,253,329`；`CcWidgetProviders.kt:62,67`；`CcWidgetProvider.kt:279,313`。验证不同容量、0/1/多条撤销行，定义尾注是“未展示未完成条数”或“未展示全部可见事项数”，分母分子必须同范围 |
| W-A03 / P1 | **后台重算忽略显式浅/深偏好**。前台 main 注入主题偏好，headless 构造 Reader 未注入，默认 system；用户固定浅色而系统深色时，桌面完成/跨日后台重算可能改色，回应用又恢复 | `main.dart:75`；`widget_projection_headless.dart:94`；`widget_projection_reader.dart:36,230`。同一持久偏好在前台/后台生成的 theme 应一致；覆盖固定浅、固定深、跟随系统三档，随后真机观察动作刷新与重启 |
| W-A04 / P1 交互 | **可打开区域比文案暗示窄**。只有标题 TextView、列表行 root 绑定深链；金额/体重值、“另有 N 条，打开查看”和空态文字本身没有点击。主控真机已确认“本月支出”金额点击无响应；其余热区仍仅经静态核查 | `CcWidgetProvider.kt:171,180,299,308`；数值 provider 未另加 setOnClick。应把明示的值区/更多/空态动作绑定正确目标，保留行内完成与撤销的独立命中；其他热区需要逐项真机复核，不能由金额结果外推 |
| W-A05 / P1 范围 | **“本月支出”标题跳转丢失统计范围**。卡片展示当前投影月份的支出，深链却只传 `ledger`；新列表使用默认空筛选。主控真机确认落地显示“全部月份 / 全部收支 / 全部分类”，用户无法直接核对桌面总额对应明细 | `widget_projection_reader.dart:121`、`widget_projection_compute.dart:493`、`CcWidgetProviders.kt:453` 定义当前月份支出；`CcWidgetProvider.kt:179,397`、`widget_projection_engine.dart:64,304` 仅传模块/行 ID；`module_list_page.dart:48,72` 与 `data_center_controller.dart:260` 默认全部范围。需把已展示投影的 `monthKey`、支出方向及可选分类作为明确范围传入冷/热启动目标，并初始化可见筛选；核对明细整数分合计与卡片一致。跨月旧卡建议仍打开卡面所标月份，不能悄然换成点击时月份 |

W-A01 与 W-A03 是扩新组件前的共同基础问题。W-A02 和 W-A04 可随对应任务列表/快捷入口包闭合；W-A05 应纳入记账小组件基础交互修复，相同范围传递规则也适用于后续日常安排和图表卡。为只读审计，本文件未把以上问题转成产品修改授权。

## 5. 四款应用各自的参考价值与证据边界

| 来源 | 已有研究可靠支持的启发 | CC 当前差距/收益 | 不能从旧证据外推的结论 |
| --- | --- | --- | --- |
| Loop 习惯 | APK 六类 provider 分别声明习惯选择 Activity；包含标记、历史、连续、频率等形态。参见 R2 `widgets/matrix.md:36` 与 `evidence/apk/habit/widgets.json:26` | 单习惯实例可固定关注对象，状态翻转不挤出；同一记录可用月历/区间回顾呈现 | 配置声明不等于已验证两个实例独立保存、改名/删除、重启恢复；不能把数值目标 provider 当成 CC 已有量化习惯模型 |
| 滴答清单 | R2 APK 声明标准列表、周/月、时间轴、单习惯、快速添加等；旧真机看到小部件画廊与“添加任务”详情/引导。参见 `apps/ticktick.md:77`、`widgets/matrix.md:46,55,58` | 让同一事项按范围呈现；桌面直接新建；日常安排/待办集合的清晰入口 | `AppWidgetScrollable` 名称和 layout 声明不是已完成真机滚动测试；不要复制 provider 数量，也不因竞品有四象限就擅加优先级模型 |
| 钱迹 | APK 声明本月汇总、每日柱状、最近七日等形态与重配活动；旧研究有桌面每日柱状实拍及应用配置可见控件 | 账目不仅能“看到一个总数”，还可识别近期变化、进入相同范围明细；配合快速记账 | 旧截图不证明滑杆实时联动或保存隔离；单张图不能证明所有范围统计正确。CC 暂无预算模型，不把预算卡当纯展示小改 |
| 一个木函 | R2 画廊明确示例数据，可见做决定“点按开始”、纪念日、支出构成等；APK声明相应配置活动。参见 `apps/wooden-letter.md:116`、`widgets/matrix.md:25` 和 `evidence/device-20261207/wood-widget-gallery.json` | 工具直达、常用任务聚合和轻量结果展示；先让现有八族真正可直接离线使用 | 应用画廊示例不证明实际桌面动作、实时渲染技术或保存成功；诗句/时钟装饰并不是工具入口的替代交付 |

主控本轮在小米真机经“全部应用”底部的“安卓小部件”入口找到 **Loop 和一个木函**，因此此前“系统不支持/列表里没有”的判断应撤回。Loop 的“标记”卡能够进入配置页，当前显示“找不到习惯”；本轮未创建习惯业务样本，所以只证明入口和配置空态可达，尚未验证习惯选择成功、添加后的桌面行为或多实例绑定隔离。木函已确认出现在该系统入口，其具体桌面动作仍需独立证据。

R2 已纠正首轮的 provider 数量、尺寸单位和“木函无配置”等判断。本轮不沿用首轮“58:6”“只有两种实际尺寸”“预览必然真实 RemoteViews”等未经支持推论。竞品当前设备行为以主控本轮新增证据为准。

## 6. 建议优先级：按能完成的任务组织

| 顺序 | 建议交付能力 | 用户收益与复用点 | 需要一起完成的边界 |
| --- | --- | --- | --- |
| 前置 | 修复并验证 W-A01/W-A03，补原生状态转换回归 | 新组件不继承旧数据残留或主题跳变；保留已有原子投影与命令层 | 同宿主 reapply、固定主题前后台一致；不拿纯 Dart 测试代替 Android 渲染证据 |
| 第一组 | **日常安排桌面卡**，可选今天/未来 7 天/未定日期；日期混排/模块分组 | 对应滴答日期组织与木函日常聚合；复用刚交付的范围、真实 ID、有效到期日和现成动作 | 从完整数据筛选后分组，统一计数；习惯只进今天；按记录目标打开；新增 schedule 深链，打开同一范围/有效分组。建议新实例默认跟随应用分组，允许每实例显式覆盖；应用偏好只影响跟随实例。数据范围与分组分开配置，默认范围留待原型明确；深链落地不写回全局分组偏好 |
| 第一组 | **单习惯 2×2 卡及实例配置基础** | Loop/滴答启发；固定一个习惯，完成后仍可见，减少在列表里寻找 | appWidgetId→稳定 habitId，改名保持绑定，不按名称重新匹配；目标删除后显示未绑定/重新配置，不能自动换到同名习惯。两个实例独立、取消不误绑定、重配、实例删除清理、重启、备份不复制失效宿主 ID。复用已有今日动作与撤销；历史迷你图可沿同实例扩展 |
| 第一组并行设计 | **快速记录/常用工具条** | 钱迹便捷记账、滴答快速添加、木函工具直达汇成一处；至少直接新建待办/账目，工具接一条完整离线表单 | 新建深链落真实 `ModuleFormPage`；工具依赖真实直接表单，取消不写，保存失败保留输入；仅导航不伪装已执行。先提供完整目的地，再暴露桌面按钮 |
| 第二组 | **习惯回顾 + 记账趋势/构成**，各保留关键数值 | Loop 的历史回顾、钱迹的统计形态；复用原 checkins/整数分记录 | 明确月份/区间、创建前与未来日、全零/无数据、缺测、点击回到同范围明细。数据口径可共用，Flutter 图表控件不能直接作为原生 widget；需独立适配与视觉验证 |
| 第二组 | 按容量提供紧凑/标准形态与真实滚动集合 | 小组件占地与信息量匹配，超过五项时桌面仍能处理 | 紧凑数量条与大列表需要不同布局；滚动应改原生集合与相应点击分发/数据读取，不是将 MAX_ROWS 改大；测试滚动中动作、稳定 ID、缩放、大字号与多实例 |

这里的“第一组/第二组”是建议价值顺序，不是旧 R2 批次限制，也不表示已批准所有实现。统一视觉采用 CC 卡面、文字层级、线性图标、操作蓝与真实状态色；各领域只保留自身所需的数据表达，不形成四套竞品皮肤。

## 7. 现有测试能支持什么，下一步应验证什么

本轮只读以下测试源，**未重新执行**：

- `test/widgets/widget_projection_test.dart:334` 起：真实 computedAt、空/错分离、各域排序/截 5 行、整数分、读取隔离、写后信号、清空联动、六域深链解析和月份边界。主要证明 Dart 计算与网关请求；不证明 Launcher 实际渲染/点击/滚动。
- `test/widgets/widget_projection_actions_test.dart:140` 起：完成、15 秒撤销边界、当天打卡/撤销、失败行、投影字段、幂等。证明命令与投影路径；不等于真实手机 headless 的进程生命周期或原生点击热区已覆盖。
- `test/settings/widget_gallery_page_test.dart:111` 起与 `widget_gallery_channel_test.dart:103`：画廊大小、选择与异步竞态、钉选取消/返回、实际数量、六类映射。使用假通道，不能替代真实系统钉选。
- `test/today/schedule_projection_test.dart:7` 起与 `schedule_page_test.dart:23` 起：日常安排区间/身份/双排法/来源错误/命令路径，能作为新桌面 schedule 投影的一致性基线。
- 未在 `android/app/src/test` 或 `android/app/src/androidTest` 找到现存 widget 原生渲染测试。扩展时至少补同宿主状态重绘、点击详情/动作/新增目标分离、多个实例配置隔离、改变尺寸后内容数、深浅色与系统大字、跨日和进程重启。设备范围由主控执行并记录。

## 8. 可核查代码与研究入口

- [投影计算](../../../../cc_helper_app/lib/widgets/widget_projection_compute.dart)、[原仓储读取](../../../../cc_helper_app/lib/widgets/widget_projection_reader.dart)、[schema 与最多 5 行](../../../../cc_helper_app/lib/widgets/widget_projection.dart)。
- [共用原生 Provider](../../../../cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProvider.kt)、[六类实现](../../../../cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/CcWidgetProviders.kt)、[原生投影与后台引擎](../../../../cc_helper_app/android/app/src/main/kotlin/com/cchelper/app/widget/WidgetProjectionNative.kt)。
- [动作命令接线](../../../../cc_helper_app/lib/widgets/widget_projection_actions.dart)、[headless](../../../../cc_helper_app/lib/widgets/widget_projection_headless.dart)、[前台引擎与深链](../../../../cc_helper_app/lib/widgets/widget_projection_engine.dart)。
- [列表默认筛选与落地页](../../../../cc_helper_app/lib/data_center/module_list_page.dart)、[记账筛选定义](../../../../cc_helper_app/lib/data_center/data_center_controller.dart)。
- [应用画廊](../../../../cc_helper_app/lib/settings/widget_gallery_page.dart)、[Android 注册](../../../../cc_helper_app/android/app/src/main/AndroidManifest.xml)、[系统待办声明](../../../../cc_helper_app/android/app/src/main/res/xml/widget_todo.xml)、[六类用途文案](../../../../cc_helper_app/android/app/src/main/res/values/widget_strings.xml)。
- [日常安排纯投影](../../../../cc_helper_app/lib/today/today_items.dart)、[页面](../../../../cc_helper_app/lib/today/today_page.dart)、[应用级分组偏好](../../../../cc_helper_app/lib/today/schedule_preferences.dart)、[工具注册](../../../../cc_helper_app/lib/agent/tools/kit_tools.dart)。
- [R2 小组件矩阵](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/android/research/app-benchmark-2026-12-07-r2/widgets/matrix.md)、[R2 原 CC 底稿](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/android/research/app-benchmark-2026-12-07-r2/cc-state/a8-widgets.md)、[R2 原方案](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/android/research/app-benchmark-2026-12-07-r2/proposals/a8-widgets.md)。旧底稿中的用途说明缺口已被当前代码消除；本文件保留其研究时点，不覆盖原文。
- [本轮全局功能方案](../2026-12-07-cross-app-functional-plan.md)、[日常安排交付报告](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/reports/2026-12-07-schedule-grouping/REPORT.md)。
