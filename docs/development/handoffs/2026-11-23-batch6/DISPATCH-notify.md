# 批 6 派发简报 · client-notify-b6（通知/提醒 + 今日简报）

> 主理人派发（2026-11-23）。计划依据：development-plan §4 批 6 + §3 C-5；需求依据：
> proactive.md 全文（PRO-AC-01~15）+ aux-ui.md §2 通知组（AUX-AC-03/13 行为验收）+
> expiry F-06 触发矩阵与 PRD §7.4 + project F9.3 简报口径；交接依据：
> handoffs/2026-11-23-batch5 README §四。恢复入口：docs/android/WORKING-CONTEXT.md。

## 一、角色与边界

- 角色ID / 实例任务名：fused-android-client / **client-notify-b6**。
- 项目根：`/Users/LXH/claude/CC-Helper-Android`；工程根：`cc_helper_app/`。
- 业务结果：**到期提醒全链可用**（三触发源扫描→两档送达→免打扰→点击落点→ack→boot/强停边界）
  + **今日简报进入播报**（本地聚合、每自然日一次、无 key 照常）。
- 本批单实例（无并行席）；全套测试/AVD 走查/提交由主理人收口。

## 二、现状盘点（已核实，勿重复摸底）

**已就位（批 0/2/3/5 交付）：**
- `lib/notify/reminder_scheduler.dart`：C-5 契约全套类型（AlertBucket/AlertPayload/NotifyResult/
  ReminderScheduler 抽象）+ **`isWithinDndWindow` 纯函数已实现**（含跨午夜窗口）。
- `lib/notify/notification_service.dart`：空壳 stub。
- `lib/agent/briefing.dart`：BriefingItem/Briefing/BriefingBuilder 签名级 stub。
- `lib/core_logic/alerts/alerts.dart`：L1 移植扫描（alertsPassAlerts/alertsPassFinals/alertsScanAll，
  金样本镜像纪律）；`AlertStorage` 抽象（canWrite/commitInternal）**尚无适配器**。
- 设置侧全就位：`settings_models/store`（notifyEnabled/dndEnabled/dndStart/dndEnd/briefingEnabled，
  dndEnabled 在主信封 `db['dnd']`、时段在轻偏好）；设置页通知组 6 行已建（含权限行/准点行）；
  `lib/settings/notification_permission.dart` 读状态+跳转已实现。
- Android 侧就位：Manifest 已声明 POST_NOTIFICATIONS/SCHEDULE_EXACT_ALARM/RECEIVE_BOOT_COMPLETED
  + 三个插件 receiver；desugaring 已配；pubspec 已锁 flutter_local_notifications 23.0.3 +
  workmanager 0.10.10（direct）。
- 聚合数据口：`lib/agent/data_repositories.dart` ToolServices 五端口（expiry.stats/ledger.list(dateKey)/
  todo.list(today/overdue)/weight.latest）+ `toolServicesProvider`。
- 对话侧：ChatEntry 支持 `card`；历史持久化只存 id/role/text/createdAt（**卡片不落历史**——冷启动后
  流里没有旧卡片，落点设计须按此现实）；ChatPage 是 home，**全工程尚无 AppLifecycleState 观察者**。

**关键缺口（本席要接的）：**
- alerts 扫描**从未被任何触发源调用**（core_logic 之外零调用点）。
- `coreInDnd()`（core.dart:1047）硬编码 22:00–08:00，**与设置页可改的 dndStart/dndEnd 不联动**——见 §三·2 裁定。

## 三、主理人架构裁定（按此执行，有异议回传不自行改）

1. **两档送达的实现语义**：
   - **当日送达（默认承诺档）**= 扫描驱动即时投递：任一触发源扫描发现新到档 → 立即 `show()`
     逐条发（通知内容含物品名+「还剩 N 天」口径，沿 expiry §6.3 倒计时文案）。「典型漂移 ≤1 小时」
     由扫描时机保证（前台即时；后台靠每日点/兜底周期，见下）。
   - **准点（可选增强）**= 逐条预排：仅当 `canScheduleExact()==true` 时，扫描中对**未来可确定到档日**
     的物品（到期日已知 → 档位到达日可推）用 `zonedSchedule(exactAllowWhileIdle)` 预排到「到达日
     当天定时点」（定时点常量，默认 08:00，可与免打扰解除对齐）。**预排即置 alerted**（去重位语义=
     该档提醒已安排），并在 expiry.update/delete/ack/handle 四工具路径挂**取消预排**最小钩子
     （物品变更/删除后不得再弹出过期内容）。权限撤销→插件自动除权，回落扫描驱动，无报错（PRO-AC-13）。
   - **【补充裁定 2026-11-23（qa-b6 登记项收口）】预排目标时刻与免打扰窗叠加**：预排通知由插件
     闹钟直发、不经编排层外闸 → 目标时刻 = `max(定时点, 扫描时免打扰窗结束时刻)` 的**快照**
     （定时点落在自定义免打扰窗内时后移到窗后，PRO-AC-06 不被绕过）。免打扰窗/定时点后续变更
     **不做监听**：每次扫描**自愈式对账**——按 itemId+bucket 约定通知 id，对账插件 pending 集合，
     取消失效、按新快照重排缺失；已置 alerted 不因重排重发（对账只改投递时刻，不改档位账）。
     expiry 工具的取消钩子与自愈对账共用同一取消口。
   - 已越档（扫描时档位已过）的照走即时补报路径，不承诺时点。
2. **免打扰 = 编排层外闸 + 挂起台账**：
   - 编排层用**设置页可配置窗口**（dndStart/dndEnd 经 `isWithinDndWindow`）做外闸；`coreInDnd()`
     的 22:00–08:00 硬编码**只作 L1 内层闸保留、不改 core_logic**（内层只会更严、不会违背 CR-008）。
   - 外闸命中时段：不弹通知、静默计数——**挂起台账**（持久化 itemId+dateKey+bucket 列表，存轻偏好
     即可），**下一扫描窗口且已出时段**时冲刷投递（不承诺解除即达，PRO-AC-06）。终局扫描
     （alertsPassFinals）在外闸命中时**整趟不跑**（绝不提前写 handledAt，CR-008）。
   - 时段内打开应用：**应用内可见不受限**（扫描照跑、卡片照显，只有系统通知被闸）。
3. **三触发源**：
   - ① 前台/回前台：WidgetsBindingObserver（放 app 层或 ChatPage），resumed → 扫描。
   - ② 每日定时点（当日送达主路径）：workmanager periodic 24h，initialDelay 锚定「明日 08:05」（出
     默认免打扰窗后），应用每次扫描后可重锚。
   - ③ 周期兜底：workmanager periodic ~6h（常量可调），容忍漂移、仅保险。
   - ②③ 在后台 isolate 跑同一套 headless 扫描（自举存储，见 §四·6）。boot 场景：插件 receiver 自管
     已排通知的重注册；WorkManager 任务自身跨重启持久——无需新增原生代码。
4. **点击落点（PRO-AC-03）**：payload 带 itemId → 打开应用进对话 → 在当前流中**找该物品卡片条目**；
   找不到（卡片不落历史/冷启动）→ **用 expiry 仓储现读该物品合成一张 agent 卡片条目**（附简短引导句）
   入流并持久化文本部分 → 滚动定位+短暂高亮。再不可用（物品已删）→ 降级定位最新（AF-6）。
   冷启动路径用 `getInitialNotificationResponse`，运行中用 `onDidReceiveNotificationResponse`。
5. **动作按钮「知道了」（PRO-AC-04）**：AndroidNotificationAction(id=ack) → 后台回调
   （top-level @pragma('vm:entry-point')）在后台 isolate 自举存储写 ackAt，**不打开应用**。
   已知限制如实登记：后台 isolate 与主 isolate 写队列互不可见，理论上有并发丢更新窗口（罕见）——
   交付文档记录，测试用例钉住「ack 后 alerted/handledAt 口径正确」。若 AVD 实证后台写不可行，
   降级=动作点击进对话执行同语义（PRO-AC-04 自带降级口径），如实登记后回传主理人裁定。
6. **后台 isolate 自举**：workmanager 回调与通知动作回调里**不得引用主 isolate 单例**——自建
   FileRawStore+SerialWriteQueue+StorageSession（bootstrap 同款路径），扫完即弃。已知并发窗口同上条。
7. **拒权降级与一次性引导（PRO-AC-05）**：POST_NOTIFICATIONS **首次需要时请求**（首次有东西可发的
   前台扫描点）；拒权 → 全渠道静默、alerted 照常置位不补发、应用内「打开即见」照常（扫描结果进对话
   卡片+补报引导句「昨天应提醒的 N 件现在补告诉你」口径）+ **一次性**「去系统设置开启通知」引导
   （对话内系统提示条 + 设置页既有行；已引导标志持久化，再次被拒不反复索权）。
8. **提醒总开关关闭（PRO-AC-07/AUX-AC-03）**：通知不发、**补报也不发**（不向对话插提醒条目）；
   alerted 置位照常（L1 已按 db['notify'] 语义处理 freshOut）；主动查询照常。
9. **今日简报（PRO-AC-08/09/10/15）**：
   - 频控：每自然日一次，键=本地日 `todayIso()`（agent 层时钟链），存轻偏好；写失败按结果对象纪律
     如实处理（宁重发不静默吞——重发罕见且无害，登记口径）。
   - 时机：当日首次进入对话（ChatPage 首帧历史装载完成后判定；开关关=整段跳过）。
   - 内容：F9.3 四块口径**逐项照 project/prd.md F9.3 表**经 ToolServices 五端口现算；某块读失败
     （ToolReadException）→ 该块如实标「读取失败」，其余块照常，**绝不伪装为 0**（PRO-AC-10）。
   - 呈现：agent 角色条目挂简报卡片（CardModule 需新增 briefing 枚举值，最小改动+标注）；**固定模板
     引导句**（中性陈述、无催办语气，PE-1/PE-3；体重/记账块不评价），不调 LLM、不依赖 key（PRO-AC-15）。
   - 文本部分照常入历史持久化（卡片不落历史的既有现实不变）。
10. **AUX-AC-03/13 行为面**：设置页「系统通知权限」行现为静态「查看」——改为**状态如实显示**
    （已允许/未允许/状态未知，沿 notification_permission.dart 三态）+ 返回设置页时刷新；
    「准时提醒」行返回后授权状态如实更新（canScheduleExact 重读）。

## 四、坑清单与纪律（前批实证，必须遵守）

1. **Riverpod 3 provider 异常自动重试**（批 3 裁定 #6）：provider/异步口失败一律**返回结果对象**不抛。
2. **双时钟链**（批 4 裁定 B）：core 层 coreNow、agent 层 todayIso，涉日期测试勿混线。
3. **Riverpod 覆盖只放根层**（main.dart overrideWithValue 模式，D-B3-03 实证）。
4. **唯一真相源**（D-B5-03 教训）：派生状态不得存副本——通知权限态/免打扰窗/简报开关一律现读
   settings provider，不抄进 ChatState/Notifier 长期持有。
5. **material_ui 独立包**（非 flutter/material.dart）；新组件先核该包可用集。
6. **后台 isolate 隔离**：见 §三·6；`@pragma('vm:entry-point')` 必须标（release 混淆裁剪）。
7. **令牌只用 `lib/tokens/`，禁裸色**（scan_bare_colors 守卫会跑）；通知渠道本身无 Dart 色值，不受影响。
8. **pubspec 预授权（仅此两项，其余勿动）**：`zonedSchedule` 需 `timezone` 转 direct（锁内 0.11.2，
   零版本漂移）+ 新增 `flutter_timezone`（取 IANA 本地时区名，选与 23.0.3 兼容最新稳定版并锁死）。
   这是共享文件（整合实例=主理人）授权，交付文档记录版本与理由。
9. **通知小图标**：Android 通知需 smallIcon drawable——在 `android/app/src/main/res/drawable/`
   新增最小 `ic_notification.xml`（单色矢量，沿启动图标形状语言；不引第三方资源）。
   MainActivity.kt 与 AndroidManifest.xml **不动**。
10. **文案**：全部中文、沿 ChatCopy/prompts.dart 既有风格；通知标题口径「{物品名} · 还剩 N 天到期」；
    简报/补报/引导句先写文案表（带 AC 映射）进交付文档再入码。

## 五、本席禁区

- `lib/storage/**`（写队列/信封只消费不修改——AlertStorage 适配器写在 lib/notify/ 侧）；
  `lib/core_logic/**`（L1 镜像，**含 coreInDnd 硬编码**）；`lib/ai/**`；`lib/theme/**`；
  `lib/tokens/**`；`lib/data_center/**`；`lib/chat/voice_*.dart`（批 5 语音域）。
- 下列文件**仅允许带标注的最小集成改动**（新增口/接线点，不重构既有逻辑）：
  `lib/chat/chat_controller.dart`（简报门+补报条目+落点定位）、`lib/chat/chat_page.dart`
  （生命周期观察+落点滚动高亮+简报时机）、`lib/app.dart`/`lib/main.dart`（插件/workmanager 初始化
  与回调注册）、`lib/agent/cards.dart`（CardModule.briefing 枚举）、
  `lib/agent/tools/expiry_tools.dart`（取消预排钩子）、`lib/settings/settings_page.dart` +
  `lib/settings/notification_permission.dart` + `lib/settings/settings_store.dart`（§三·10 状态行
  与新增轻偏好键）。
- `pubspec.yaml/lock` 仅 §四·8 预授权两项；AndroidManifest/MainActivity/Gradle 不动（res 小图标除外）。
- 不动 AVD/模拟器（设备走查由主理人/QA）；不 git 提交；全套测试由主理人在集成点串行跑。

## 六、测试要求（本席交付的一部分）

- **单测**：免打扰窗口（默认/自定义/跨午夜/等值窗口，isWithinDndWindow 已有则补编排层组合）；
  挂起台账冲刷时序（时段内挂起→出时段下一窗口投递→冲刷后清空）；扫描幂等与 alerted 去重
  （重扫不重发；预排即置位后不双发）；简报频控（本地日切换/同日不重发/开关关跳过）；
  **F9.3 聚合口径逐项**（含 prd F9.3 表边界：0 条/仅 1 条体重/有历史无今日/损坏块如实失败/
  整数分累加）；落点 payload 解析与降级链。
- **集成（Fake 沿既有测试基建）**：前台扫描→通知投递或拒权补报条目；动作 ack→ackAt 落库+
  台账保留；简报→无 key 照常、卡片+引导句在场。
- 定向 `flutter test test/notify test/agent test/chat test/settings` + `flutter analyze` 0。
- 交付文档：DELIVERY-notify.md（实现口径全记录：两档/外闸/台账/预排/后台 isolate 限制与并发窗口、
  文案表 AC 映射、pubspec 变更记录、真机矩阵登记项草稿——国产 ROM 自启动/电池白名单/动作按钮
  ROM 表现三条按批 8 移交格式预登记）。

## 七、完成条件

- 上列单测+集成全绿、analyze 0；`flutter build apk --debug` EXIT=0（后台回调/图标资源编译实证）。
- PRO-AC 逻辑面全部有测试对应（设备面判定链交 QA 计划）；口径决定全记录在交付文档。
- 回传主理人：改动文件清单、测试证据、口径决定、发现的任何需求歧义（不自行发明语义）。
