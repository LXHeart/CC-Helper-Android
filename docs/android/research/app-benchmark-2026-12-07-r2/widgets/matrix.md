# 61 个小组件静态声明矩阵

## 口径

钱迹16、木函11、习惯6、滴答28。来源为四个 APK 的 widgets.json／providers.txt，证据等级 L4；不代表实际桌面可见数量。每行均保留 receiver，避免同名尺寸误合并。

| App | receiver | 名称 | 最小尺寸 | 目标格数 | 缩放 | 刷新声明 | 功能标志 | 配置活动 | 数据形态依据 | CC启发 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 钱迹记账 | AppWidgetMonthBar4x2Honor | 每日柱状图 | 320×152 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.monthbar.AppWidgetMonthBar4x2ConfigureActivity | @string/app_widget_desc_monthbar 「每日柱状图」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetMonthBar4x2MIUI | 每日柱状图 | 250×110 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.monthbar.AppWidgetMonthBar4x2ConfigureActivity | @string/app_widget_desc_monthbar 「每日柱状图」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetBudget2x2Honor | 预算信息 | 152×132 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.budget2x2.AppWidgetBudget2x2ConfigureActivity | @string/app_widget_desc_widget2x2 「预算信息」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetBudget2x2MIUI | 预算信息 | 110×110 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.budget2x2.AppWidgetBudget2x2ConfigureActivity | @string/app_widget_desc_widget2x2 「预算信息」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetFull2x1Honor | 当月汇总 | 152×132 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.full2x2.AppWidgetFull2x2ConfigureActivity | @string/app_widget_desc_full2x2 「当月汇总」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetFull2x1MIUI | 当月汇总 | 110×110 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.full2x2.AppWidgetFull2x2ConfigureActivity | @string/app_widget_desc_full2x2 「当月汇总」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetDailyInfo2x2Honor | 当天和当月数据 | 152×132 dp | 2×2 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.dailyinfo2x2.AppWidgetDailyInfo2x2ConfigureActivity | @string/app_widget_desc_daily_info2x2 「当天和当月数据」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetDailyInfo2x2MIUI | 当天和当月数据 | 110×110 dp | 2×2 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.dailyinfo2x2.AppWidgetDailyInfo2x2ConfigureActivity | @string/app_widget_desc_daily_info2x2 「当天和当月数据」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetHeatmap2x2Honor | 热力图 | 152×132 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.heatmap2x2.AppWidgetHeatmap2x2ConfigureActivity | @string/app_widget_desc_hotmap2x2 「热力图」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetHeatmap2x2MIUI | 热力图 | 110×110 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.heatmap2x2.AppWidgetHeatmap2x2ConfigureActivity | @string/app_widget_desc_hotmap2x2 「热力图」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetLatestXDays4x2Honor | 最近七日汇总 | 320×152 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.latestxdays4x2.AppWidgetLatestXDaysConfigureActivity | @string/app_widget_desc_latestxdays4x2 「最近七日汇总」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetLatestXDays4x2MIUI | 最近七日汇总 | 250×110 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | reconfigurable | com.mutangtech.qianji.appwidget.latestxdays4x2.AppWidgetLatestXDaysConfigureActivity | @string/app_widget_desc_latestxdays4x2 「最近七日汇总」 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | LauncherWidgetPro4x1 | 钱迹记账 | 250×40 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | AppWidgetFull3x1 | 钱迹记账 | 180×40 dp | 未声明 | horizontal／vertical | 120 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | GracePeriodSmallProvider | 免息期-小 | 110×110 dp | 未声明 | 0 | 30 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 钱迹记账 | GracePeriodMediumProvider | 免息期-中 | 250×110 dp | 未声明 | 0 | 30 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | VerseAppWidget | VerseAppWidget | 150×10 dp | 未声明 | horizontal／vertical | 15 分钟（声明） | 未声明 | com.One.WoodenLetter.activitys.VerseAppWidgetConfigureActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | FlipClockWidget | 翻頁時鐘 4×2 | 280×140 dp | 未声明 | 0 | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.clock.FlipClockWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | FlipClockWidget2x2 | 翻頁時鐘 2×2 | 140×140 dp | 未声明 | 0 | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.clock.FlipClockWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | BookkeepingExpenseWidget | 每日支出 | 300×110 dp | 未声明 | horizontal／vertical | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.bookkeeping.BookkeepingWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | BookkeepingCompositionWidget | 本月消费构成 | 300×110 dp | 未声明 | horizontal／vertical | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.bookkeeping.BookkeepingCompositionWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | WeightWidget | 体重管理 | 300×110 dp | 未声明 | horizontal／vertical | 30 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | WeightWidget2x2 | 本週體重 2×2 | 140×140 dp | 未声明 | 0 | 30 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | AnniversaryWidget | 纪念日 | 300×110 dp | 未声明 | horizontal／vertical | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.anniversary.AnniversaryWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | AnniversaryWidget2x2 | 纪念日 2×2 | 140×140 dp | 未声明 | 0 | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.anniversary.AnniversaryWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | DecisionWidget | 做决定 | 140×140 dp | 未声明 | 0 | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.decision.DecisionWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 一个木函 | NoteWidget4x2 | 笔记 4×2 | 300×110 dp | 未声明 | 0 | 30 分钟（声明） | reconfigurable | com.One.WoodenLetter.app.widget.note.NoteWidgetSettingsActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | CheckmarkWidgetProvider | 标记 | 50×50 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.HabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | HistoryWidgetProvider | 历史 | 100×100 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.HabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | ScoreWidgetProvider | 成绩 | 100×100 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.HabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | StreakWidgetProvider | 连续完成次数 | 100×100 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.BooleanHabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | FrequencyWidgetProvider | 频率 | 100×100 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.HabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 习惯（Loop） | TargetWidgetProvider | 目标 | 100×100 dp | 未声明 | horizontal／vertical | 60 分钟（声明） | 未声明 | org.isoron.uhabits.widgets.activities.NumericalHabitPickerDialog | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderWeek | 周 | 250×180 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetWeekConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProvider4x4 | 翻页 | 250×250 dp | 4×4 | 未声明 | 30.0167 分钟（声明） | 未声明 | com.ticktick.task.activity.widget.AppWidgetPageTurnConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderGrid | 月 | 250×320 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetMonthConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderGridWeek | 日历周视图 | 250×142 dp | 4×2 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetGridWeekConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetScrollable | 标准 | 250×180 dp | 4×4 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetStandardConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderUndoneCount | 角标 | 40×40 dp | 未声明 | 未声明 | 0 分钟（声明） | 未声明 | com.ticktick.task.activity.widget.AppWidgetUndoneConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderHabit | 今日习惯 | 320×142 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetHabitConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderMatrix | 四象限 | 250×250 dp | 4×4 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetMatrixConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderSingleHabit | 今日习惯 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetSingleHabitConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderDailyFocused | 专注 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetSquareFocusConfigActivity | @string/widget_summary_pomo 「快速开始专注」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderFocusDistribution2x2 | 专注时间分布 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetFocusDistributionConfigActivity | @string/widget_focus_distribution_desc 「快速查看本周专注时间分布」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderFocusDistribution4x2 | 专注时间分布 | 250×142 dp | 4×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetFocusDistributionConfigActivity | @string/widget_focus_distribution_desc 「快速查看本周专注时间分布」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderFocusDistribution4x4 | 专注时间分布 | 250×250 dp | 4×4 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetFocusDistributionConfigActivity | @string/widget_focus_distribution_desc 「快速查看本周专注时间分布」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetTodayCalendar | 日历 + 任务 | 320×142 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetTodayCalendarConfigActivity | @string/today_calendar_widget_desc 「快速查看今日安排」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderCourse | 课表 | 250×294 dp | 4×4 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.course.AppWidgetCourseConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderAiAssistant | AI 助手 | 110×110 dp | 2×2 | 0 | 0 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetAiAssistantConfigActivity | @string/ai_assistant_desc 「快速打开 AI 助手」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderQuickAdd | 添加任务 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.add.AppWidgetAddConfigActivity | @string/widget_quick_add_desc 「快速添加任务」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderThreeDay | 时间轴 | 250×250 dp | 4×4 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetThreeDayConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | GoogleTaskAppWidgetProviderLarge | 紧凑 | 180×142 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetCompactConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderPomo | 番茄 | 250×40 dp | 未声明 | horizontal | 0 分钟（声明） | 未声明 | 未声明 | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderHabitWeek | 本周习惯 | 320×142 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetHabitWeekConfigActivity | @string/weekly_habits_widget_desciption 「快速查看本周习惯」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderTaskCompletion | 任务完成统计 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetTaskCompletionConfigActivity | @string/widget_task_completion_desc 「快速查看近期每天任务完成量」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderHabitMonth | 习惯热力图 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetHabitMonthConfigActivity | @string/widget_habit_heat_map_desc 「快速查看本月习惯完成情况」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderHabitProgress4x2 | 习惯周进度 | 250×142 dp | 4×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetHabitProgress4x2ConfigActivity | @string/habit_progress_widget_summary 「快速查看单个习惯在本周的进度」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderHabitProgress2x2 | 习惯周进度 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetHabitProgress2x2ConfigActivity | @string/habit_progress_widget_summary 「快速查看单个习惯在本周的进度」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderSingleTimer | 常用专注 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | 未声明 | @string/widget_single_timer_summary 「在桌面上快速开始专注」 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderCountdownList | 倒数纪念日 | 320×142 dp | 未声明 | horizontal／vertical | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetCountdownListConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |
| 滴答清单 | AppWidgetProviderSingleCountdown | 倒数纪念日 | 110×110 dp | 2×2 | 未声明 | 30.0167 分钟（声明） | reconfigurable | com.ticktick.task.activity.widget.AppWidgetSingleCountdownConfigActivity | 用途仅由名称推断，未验证运行 | 先按数据形态评估，非数量竞赛 |

## 与 CC 的关系

CC 现有六类及待办完成、习惯打卡行为见 [现状](../cc-state/a8-widgets.md)。同域多个尺寸可逐项试验，不能按 61:6 推导整体落后。画廊、名称、预览、投影与写动作已经存在；系统选择器 description 尚缺。

## 尺寸与刷新边界

这里是 APK dp 声明；上一轮运行时整数不能直接标为 dp。截图摘要按假定 density=2.75 换算，宿主占用区域不等于 provider 最小尺寸，二者不能相除推导设备密度。

900000 毫秒只是声明，Android 官方文档说明 updatePeriodMillis 不支持低于30分钟；系统还可能延迟；事件刷新与声明周期分别核对。目标格数未声明的保持未声明，不从 receiver 名称补全。

## 配置与可见性

configure 与 reconfigurable 是独立字段；存在前者不自动意味着可重新配置。预览图不是实机数据，会员边界没有逐项验证。滴答 APK 比运行时清单多出的三个 receiver 需核对运行时完整来源后解释，不猜是 ROM 过滤或版本变化。

## 未覆盖

本轮没有添加61个小组件、改变桌面或验证配置和后台刷新。详情与官方平台来源见 [公开来源](../evidence/continuation/public-sources.md)。
