# 批 9 · 主理人查证记录（2026-11-26）

> 草案前置事实。仅记录主理人已查证内容；专业分析见同目录其他文件。

## A. 两个参考 APK 的身份（aapt2 静态读取，未安装、未反编译代码）

| | 用户称 | 包名 / 版本 | 性质 | 可用方式 |
| --- | --- | --- | --- |
| APK1 | 「第一个 APK」 | `org.isoron.uhabits` 2.3.1，应用名 Habits | **Loop Habit Tracker**（开源 GPL-3.0） | 仅作交互参考；**不复制代码/资源/文案** |
| APK2 | 「第二个 APK」 | `com.microsoft.todos` 2.178.8840.02.beta，应用名 To Do β | **Microsoft To Do**（闭源商业软件） | 仅参考公开可见交互概念；**不反编译复制** |

APK1 Manifest：权限 POST_NOTIFICATIONS / RECEIVE_BOOT_COMPLETED / SCHEDULE_EXACT_ALARM / USE_EXACT_ALARM / VIBRATE；
6 个 AppWidget receiver（checkmark 勾选、frequency 频率、history 历史、score 分数、streaks 连续天数、target 目标），带配置活动。

APK2 Manifest：`reminder.AlarmReceiver` / `AlarmBootReceiver`（BOOT_COMPLETED + LOCKED_BOOT_COMPLETED）/
`ReminderDismissReceiver` / `CompleteTaskNotificationReceiver` / `SnoozeReminderActivity` /
`RemindersSettingsActivity` / `ReminderSettingsPopupActivity` / `RoutineReminderReceiver`；
小组件配置活动 `widget.configuration.WidgetConfigurationActivity`。
字符串资源可见其提醒设置含：精确提醒、电池优化白名单、自启动、移除后台限制、防休眠、通知权限说明、排障步骤；
通知文案含「今日到期」单任务/多任务标题。**未读取其代码实现。**

## B. 本仓现状（只读）

- 依赖已具备：`flutter_local_notifications 23.0.3`、`workmanager 0.10.10`、`timezone 0.11.2`、`flutter_timezone 5.1.1`；
  Manifest 已声明 POST_NOTIFICATIONS / SCHEDULE_EXACT_ALARM / RECEIVE_BOOT_COMPLETED / VIBRATE / RECORD_AUDIO / INTERNET。
- `lib/notify/` 已有物品到期提醒全链（`reminder_scheduler` / `alert_orchestrator` / `background_scan` / `notification_service` / `notify_gateway`）。
- **待办目前没有任何提醒排程**：`lib/agent/tools/todo_tools.dart` 只做增改查/完成/撤销；AD-009 曾定「todo 通知首期不做」——
  用户第 6 条等于推翻该项（需在新决定台账明确记录）。
- **无桌面小组件实现**：pubspec 无 home_widget 类依赖；`android/` 下无 AppWidget provider。
- 数据层：`app_flutter/` 下 JSON 信封（`FileRawStore`，`key.json`），主信封 + `_todo` + `_chat` + `_prefs` + `_aikey`。

## C. 用户第 1~3 条的代码定位

### 第 1 条：查看/修改/删除三行冗余
`lib/chat/widgets/result_card.dart:408-422` `_actions()`：动作用 `Wrap(spacing: 12)` 横排，
`_actionButton` 每个钮 `minHeight: 44`、仅 `horizontal: 4` 内边距、无最小宽度。
**截图证据确认**（`docs/testing/cycles/2026-11-25-batch8/evidence/retest-210-kg-same-day.png`：
「查看」「修改」「删除」各占一整行、文字居中）。`Wrap` 的 child 是 `_actionButton` 返回的 `InkWell`，
其 child 为 `Padding→Center→Text`；`Center` 在无界/有界宽度下会**撑满可用宽度**，
于是每个钮都占满整行、`Wrap` 只能逐行换行，文字则因 `Center` 而居中。
→ **纯实现层布局缺陷，不是设计意图**；修法明确（去掉 `Center` 或给钮紧凑宽度/最小宽度），
不需要用户做业务取舍。用户诉求「放到一行」= 恢复设计意图。

### 第 2 条：近六个月支出
`lib/agent/tools/ledger_tools.dart:828-856`：把近 6 个月支出拼成**一行 Disclosure 文本**
`近六个月支出：2026-06 ¥x，2026-07 ¥y，…`，`CardDisclosure(tone: 'hint')` 渲染。
→ **现状根本不是图表**，是一行长文本（用户看到的“排班/柱状”是文本被折行后的观感）。
数据已齐（6 个 `(月份, 支出分)` 点），做成真图表是纯 UI 升级；需要用户选视觉方向。

### 第 3 条：发「提醒我明天领外卖」后多出日历卡 —— 根因已定位（提示词层）
1. **工具描述诱导**：`KitLunarTool.description`（`kit_tools.dart:486-491`）写
   「日期写 YYYY-MM-DD，**不写就按设备本地今天**」，schema `date` 为可选。
   模型在处理「明天」这类相对日期时，倾向于顺手调 `kit.lunar` 解析日期。
2. **系统提示词没有“只调用完成任务所必需的工具”约束**：`lib/ai/prompts.dart:59-69` 六条工具规则
   只规定了“业务数据必须调工具”“数字权威在工具”“缺字段追问”“多笔取第一笔”“确认门”“失败如实”，
   **没有禁止顺带/装饰性工具调用**。
3. **每个工具结果无条件渲染成卡**：`chat_controller.dart:645-682` `_onToolResult` 对任何 `result.card != null`
   都新建/更新卡片条目——`kit.lunar` 的结果卡是 `successFieldsCard`（多字段 kit 卡），
   所以日期一解析就落一张“小工具”卡。
→ 三者叠加：描述诱导 + 无调用克制 + 结果必成卡。修复方向是提示词收紧（必须性约束 + kit 工具描述去掉“不写按今天”的诱导）
+ 可选的产品层策略（内部日期解析结果不渲染卡）。后者是产品取舍，需问用户。

## D. 第 1 条截图证据
`retest-210-kg-same-day.png`（批 8 补测，最终构建 `0a48a8d6`）清晰显示体重结果卡的
「查看 / 修改 / 删除」三钮竖排三行、各自居中——与用户描述一致，根因=动作钮被 `Center` 撑满宽度。
注意：批 8 全部 693 测试与走查均未把“三钮同排”写成断言（仅断言热区 ≥44dp），
所以该缺陷在批 8 交付门未被捕获——属**验收断言缺口**，下批需补“动作行单行排布”的 widget 断言。
