# D-B6-07 · 准点授权跳转成功路径误报「跳不过去」兜底文案（P3）

- 发现：批 6 设备走查 TC-B6-304（2026-11-24 12:15，release `341db5c6`，emulator-5554）。
- 现象：设置页点「准时提醒」行 → **成功落**系统「Alarms & reminders」页
  （证据 44-tc304-system-alarms-page.png）；不改授权返回应用后，行下方出现红色
  兜底文案「本机暂时跳不过去，请手动到『设置 → 应用 → 特殊权限 → 闹钟和提醒』里允许。」
  （证据 45-tc304-row-after-back.png）——跳转明明成功，文案却说跳不过去。
- 根因：语义错位。插件 `requestExactAlarmsPermission` 的返回 bool = **返回时的授权现状**
  （`onActivityResult` 回传 `alarmManager.canScheduleExactAlarms()`，
  FlutterLocalNotificationsPlugin.java:2604），**不是导航成败**；而
  `settings_page.dart:491` 把它当导航成败用：
  `opened ? '已跳到系统授权页。' : manualPathHint` → 「去了系统页但没授权就返回」
  （恰是引导跳转最常见的路径）必然落到兜底文案，且 `_feedbackDanger=true` 红色告警样式。
- 影响：P3 文案误导（不挡验收；304 的 AC 断言——落点页、系统页态、返回后行如实——全部成立）。
  行状态本身如实（`_refreshNotificationStates()` 在返回后重读，裁定 §三·10 口径未破坏）。
- 修复要求：`openExactAlarmSettings` 返回 false 时文案改为「还没授权就回来了。要准点送达，
  在那一页打开『允许设置闹钟和提醒』；不去也行，未授权仍按当日送达。」之类**如实中性**表述，
  不再使用「跳不过去」（导航事实上成功了）；`_feedbackDanger` 该路径建议 false。
  同族核对：`_openNotificationSettings`（settings_page.dart:474）的
  `openAppNotificationSettings` 返回值语义是否同型错位，一并核对修正。
- 依据：AUX-AC-13；notification_permission.dart:108 注释「跳不动就说跳不动」的
  前提（返回 false=跳不动）与插件实际语义不符。
- 状态：已回流 client-notify-b6（fix-attempt-1；P3 不挡 Wave 3，修复与复验在批 6 收口前完成）。
