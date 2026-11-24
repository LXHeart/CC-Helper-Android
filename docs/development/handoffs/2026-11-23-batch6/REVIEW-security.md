# 批 6 安全审查报告 · review-security-b6（通知/提醒 + 今日简报）

- 审查对象：工作树未提交改动（基线 commit `965087c`；`git diff --stat` 共 14 文件 + 12 个未跟踪新文件）。
- 方法：源码只读静态审查（逐文件读改 + import 图/键名/日志面 grep 核验）；**未跑 flutter test/build**（按边界）；设备面未验（NOT-RUN，归主理人/QA）。
- 依据：DISPATCH-notify.md §三裁定 1~10、proactive.md §1.4/§2、aux-ui.md §2、quality.md。

## 一、发现（总数 6：P1=0，P2=1，P3=5）

### S-B6-01（P2）「知道了」后台写 ackAt 失败被静默吞掉，且通知已被插件取消——该档位提醒可见性无补偿、无披露
- 位置：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/notify/background_scan.dart:71-107`（`notificationActionBackgroundHandler` → `writeAckInBackground` 忽略 `writeAckToService` 返回值）+ `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/notify/notification_service.dart:224-232`（`AndroidNotificationAction(cancelNotification: true)`）。
- 触发条件：用户点通知动作「知道了」→ 后台 isolate 自举存储写 `ackAt` 失败（主信封损坏态 `canWrite=false` / IO 失败 / 已登记的跨 isolate 丢更新窗口）。
- 影响：插件**先取消通知**、`writeAckInBackground` 对失败不做任何事 → 用户感知「已处理」，但 `ackAt` 未写、该档位去重位已置（同档不补发、不重通知）、「打开即见」对该档不再呈现 → 该次提醒**静默消失**，直到下一档位或用户主动查询。数据本身未被伪造（「不凭空造记录」成立），丢的是诚实呈现。
- 依据：PRO-AC-04（点「知道了」→ 写 ackAt、不再出现在待处理提醒）；proactive §1.4「不谎称已通知」精神；quality.md 诚实降级。交付文档 §二·6/§八·1 只登记了并发窗口与「写失败不写」，**未覆盖「通知已消失 + 无任何补报呈现」这一组合**。
- 修正要求（建议）：`writeAckInBackground` 检查写失败 → 失败时复用 `cancelScheduledFor` 同款撤位语义（清该物品该档去重位），使下一前台扫描经 fresh 路径在应用内如实补报；或至少登记待补报台账。并发窗口本身已由主理人裁定登记，不重复计数，本条只计「失败无补偿」面。

### S-B6-02（P3）权限态 unknown 可能提前烧掉「一次性引导」标志
- 位置：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/notify/alert_orchestrator.dart:189-197、285-292`。
- 触发条件：首次前台扫描有新到档、`readPermission()` 返回 `unknown`（平台通道读失败）→ `permissionDenied=true` → `markPermissionGuideShown()` 被置位；而索权门要求严格 `== denied`（unknown 不触发请求弹窗）。
- 影响：一次性「去系统设置开启通知」引导在权限态实际未知时被消耗（永不再现）；索权弹窗可能从未出现。概率低（init 在 runApp 前已 await，通道通常就绪）。
- 依据：PRO-AC-05 一次性引导语义。建议：引导与请求门同样区分 unknown（unknown 时不置 guideShown）。

### S-B6-03（P3）设置页「准时提醒」行未读完成/读失败时显示「去授权」
- 位置：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/settings/settings_page.dart:377`（`_exactAlarmAllowed == true ? '已授权' : '去授权'`，null 与 false 同显示）。
- 触发条件：进入设置页首帧未读完或 `canScheduleExact()` 读失败（返回 false）。
- 影响：与同组「系统通知权限」行的「状态未知」三态口径不一致，短暂/持续暗示未授权（AUX-AC-13「如实更新」）。`canScheduleExact` 读失败即 false 属安全兜底，非安全问题，仅如实性小缺口。
- 依据：aux-ui.md §2 通知组、AUX-AC-13；OV-3。

### S-B6-04（P3）补报文案「昨天应提醒的 N 件」对当日失败场景不准确
- 位置：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/notify/notify_copy.dart:70-71`；选用逻辑 `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/chat/chat_controller.dart`（`_presentScanOutcome`，`catchUp.length == inApp.length` 时切换）。
- 触发条件：前台扫描当刻新到档 + 拒权/平台失败（非「昨天」场景）。
- 影响：文案断言「昨天」，与实际「刚刚/今天没发出去」不符（卡内另有披露行兜底）。该句式源自需求示例口径，属需求例句泛化问题，回报裁决官裁量，不算实现擅改。
- 依据：proactive §1.4 补报口径（原文即「昨天应提醒的 2 件物品现在补告诉你」）。

### S-B6-05（P3·登记项）「清空全部数据」不清通知域轻偏好
- 位置：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/settings/data_ops.dart:102-111`（clearAll 只清主信封 + 密钥，不动 SharedPreferences）；新键定义 `/Users/LXH/claude/CC-Helper-Android/cc_helper_app/lib/settings/settings_store.dart:45-62`。
- 影响：清空全部后 `scheduledAlerts`/`pendingAlerts` 台账残留——已核**自愈**：对账/冲刷路径 `_rebuildPayload` 返回 null 即撤条目（`alert_orchestrator.dart:493-497、205-206`）；`briefingSentDate`/引导/索权标志残留属偏好残留，与既有轻偏好（主题/免打扰时段）行为一致，非本批新增破坏。隐私面无增量（不含物品名）。登记供裁决知悉，不要求本批修。

### S-B6-06（P3·登记项）新增轻偏好随 Android 自动备份上云
- 位置：`android/app/src/main/res/xml/backup_rules.xml` / `data_extraction_rules.xml`（仅排除 AI key 文件）；本批新增键落 SharedPreferences。
- 影响：挂起/预排台账（itemId+dateKey+bucket）、简报频控日、引导标志进云备份。与既有口径一致（业务信封本就保留备份、AF-3 只要求排密钥），**不违反 OV-7**（OV-7 管密钥与导出）；信息量远小于已在备份中的信封本体。登记知悉，不建议改。

## 二、正面确认项（逐项核验通过）

1. **三个插件 receiver 全部 `exported=false`**（ScheduledNotificationReceiver / ScheduledNotificationBootReceiver / ActionBroadcastReceiver；`AndroidManifest.xml`）——本批未改 Manifest（diff 证实），BOOT_COMPLETED 为系统保护广播，非导出接收器仍可收系统广播，配置安全且功能成立。
2. **通知 payload 最小化**：`AlertPayloadCodec.encode` = `expiry-alert|{itemId}|{dateKey}|{bucket}`，标题/正文明确不进载荷（`alert_payload_codec.dart:91-135`）；解码严格校验（前缀/4 段/非空 id/枚举档位，不认识即 null，不猜不抛）。
3. **点击落点无路由参数注入面**：`handleNotificationPayload`（`chat_controller.dart`）对 itemId 仅做仓储 `expiry.find` 查找与条目聚焦（GlobalKey+ensureVisible），不构造导航/深链参数；载荷不认识或物品已删 → 降级定位最新，无崩溃路径。恶意应用无法以本应用身份投递通知（接收器非导出），构造载荷无现实攻击入口。
4. **密钥纪律零违反**：`lib/notify/**` 与 `lib/agent/briefing.dart` **零** `../ai/`、keyStore、apiKey 引用（grep 证实）；简报全程本地聚合、零网络（PRO-AC-15 成立）；notify 域零 debugPrint/print（无敏感日志面）。
5. **导出排除成立**：`exportBackup` = `coreExportPayload()` 11 键 + todo（`core.dart:1213-1229`、`storage_service.dart:940-983`）；新增五轻偏好键（briefingSentDate/pendingAlerts/scheduledAlerts/notifyPermissionRequested/notifyGuideShown）在 SharedPreferences，**均不进 12 键导出**，既有导出排除（密钥等）未破坏。
6. **后台 isolate 自举路径安全**：`bootstrapStorage()` 用 `getApplicationDocumentsDirectory()`（应用私有目录，外部应用不可读写），写 = temp+rename 原子替换；兜底也只落本应用临时目录，**无静默回退内存**；workmanager 回调 `inputData` 未消费（无输入注入面）；两个入口均标 `@pragma('vm:entry-point')`。
7. **POST_NOTIFICATIONS 一次性索权合规**：请求门 = 前台 + 有东西可发 + denied + 未请求过（`alert_orchestrator.dart:191-196`）；后台 isolate 路径 `foreground: false` **不索权**；拒权后 `hasRequestedPermission` 持久化，不反复索权（PRO-AC-05）。
8. **拒权诚实降级成立**：`show()` 发前如实判权（非 allowed 即 false，不谎称已发出）；补报条目带披露行「系统通知没开，这次没有发出系统通知；上面的内容是在应用里给你看的」（`chat_controller.dart:1152-1155`）。
9. **SCHEDULE_EXACT_ALARM 引导不误导**：行描述明示「可选增强：未授权仍按当日送达」；`canScheduleExact` 读失败即 false 回落扫描驱动、无报错（PRO-AC-13）；跳转用 `requestExactAlarmsPermission`，跳不动给手动路径文案。
10. **锁屏可见性未擅加**：未设 `setVisibility`（平台默认 private，安全锁屏按系统/用户配置隐藏细节）——需求未要求私密选项，本批未加，符合「需求未要求不擅加」边界；通知含物品名/倒计时为需求口径（PRO-AC-01）。
11. **预排失败不隐瞒**：`scheduleExact` 失败（无准点权/平台异常）→ 不置去重位 → 回落扫描驱动（`alert_orchestrator.dart:441-443`）；落盘失败整趟不投递（`result.ok=false` 分支）。
12. **pubspec/供应链**：仅授权两项（timezone 0.11.2 转 direct 零漂移、flutter_timezone 5.1.1 新增锁死）+ 传递依赖 equatable 3.0.0 入锁，sha256 在 lock；Manifest/MainActivity/Gradle 零改动（仅新增自绘单色 `ic_notification.xml`，无第三方资源）。
13. **卡片不落历史边界维持**：提醒卡/简报卡/落点卡仅引导句文本入历史，物品名、金额、体重数值不进会话历史文件（与既有「卡片不落历史」现实一致）。

## 三、回传汇总

- 发现总数 **6**：**P1=0，P2=1（S-B6-01 ack 后台写失败无补偿），P3=5（S-B6-02~06）**。
- 无新增攻击面（组件暴露/密钥泄露/导出越界/注入均核验通过）；P2 属诚实降级完整性问题，修正面小（撤位或补报登记）。
- 未完成/受限：设备面（ROM 动作按钮、强停、准点表现）NOT-RUN，归主理人/QA；未读本轮他审报告；未改任何业务代码。
- S-B6-04 属需求例句泛化，请裁决官裁量是否改口径；S-B6-05/06 为登记知悉项，不建议本批动。
