# 批 6 正确性审查 · REVIEW-correct（review-correct-b6）

> 审查席：fused-android-review-correct「挑得细」· 实例任务名 **review-correct-b6**。
> 基线：commit `965087c` + 工作树未提交改动（`git diff --stat 965087c -- cc_helper_app` 已核，
> 14 改 + 13 新增，全部为本批范围）。审查方式：**源码路径精读 + 纯逻辑推演**；
> 未跑 flutter test/build（主理人已跑全套 464 绿）；未读本轮他审报告；未以作者自述为结论依据。
> 需求依据：proactive.md（PRO-AC-01~15）、expiry F-06 档位矩阵、project prd.md F9.3~F9.5、
> development-plan §3 C-5、DISPATCH-notify.md §三裁定 1~10。

---

## 一、发现分级汇总

| 级别 | 数量 | 编号 |
| --- | --- | --- |
| P1（阻塞） | 2 | C-B6-01、C-B6-02 |
| P2（建议本批修） | 4 | C-B6-03~06 |
| P3（登记） | 6 | C-B6-07~12 |

---

## 二、P1（阻塞）

### C-B6-01 · 免打扰挂起→当日送达的承诺窗口被「不重挂」规则打穿（漏发通知）

- **位置**：`cc_helper_app/lib/notify/alert_orchestrator.dart:239-272`（第⑦段「新到档 → 送达/挂起/补报」）与 `:176-187`（第④段 fresh 计算）的相互作用。
- **触发条件**（纯逻辑可复现，时钟推演）：
  1. 免打扰开（如默认 22:00–08:00），物品在时段内到达档位；
  2. 时段内任一扫描（前台打开或后台兜底）→ `alertsScanAlerts` 已把该档位置盘，`fresh` 含该物品 → 挂起进台账（`PendingReason.dnd`），同时 `inApp` 呈现（这步对）；
  3. **出时段后的第一次扫描**（如每日 08:05 后台任务或 6h 兜底——两者都发生在用户可能尚未打开应用时）→ 第⑥段冲刷台账，`_deliver` 成功 → 通知发出（对）。
  4. **但如果出时段的第一次扫描里 `_deliver` 失败（平台失败 / 权限 `unknown`）且该扫描在后台（`foreground: false`）**：`_Delivery.failed` 分支（:222）走 `kept.add(entry)` 保留 `dnd` 原因 → 下一窗口再试，这条链没问题；**真正的洞在 `permissionDenied` 分支（:212-221）**：后台扫描把它改写为 `PendingReason.undelivered`，而 `undelivered` 的冲刷规则（:225-233）是**仅前台呈现、永不投递通知**。
- **实际影响**：免打扰时段内到档、出时段时权限态短暂读为非 `allowed`（Android 平台通道冷启动慢、后台 isolate 无 Activity 时 `readEnabled` 可能返回 null → `unknown`，见 `notification_permission.dart:49-61`——`unknown` 在 `_deliver` 里与拒权同路径）的一次后台扫描，会把本应「出窗送达」的 dnd 挂起**永久降级为纯应用内补报**——用户不打开应用就再也收不到这条系统通知。这违背 proactive §1.2「当日送达（默认承诺档）」与 PRO-AC-06「解除后经下一个扫描窗口送达」的口径：**权限瞬态不可读 ≠ 用户拒权**，两者不应共用「永久转补报」路径。
- **预期依据**：PRO-AC-06（解除后经下一扫描窗口**送达**）；§三·2 裁定「拒权 → 转未送达」只针对**确属拒权**；`NotificationPermissionState.unknown` 的既有口径是「读不出来不假装」（OV-3），也不假装「用户拒绝了」。
- **修法建议**（不强制）：`_deliver` 三态里区分 `permission == unknown`（→ 按 `failed` 处理：保留 dnd 挂起，下一窗口再试）与 `== denied`（才转 undelivered）。
- **测试缺口**：`alert_orchestrator_test.dart` 拒权用例全部用 `permission: denied` 构造，没有 `unknown` 态的挂起冲刷用例——测试绿不能证明此路径正确。

### C-B6-02 · `_reconcileScheduled` 先 cancel 后 reschedule 的非原子窗口 + 当天已过时刻排程抛错被吞 → 预排提醒丢失

- **位置**：`cc_helper_app/lib/notify/alert_orchestrator.dart:499-512`（对账「时刻变了 → cancel + reschedule」）。
- **触发条件**（两个叠加场景，均已核插件源码）：
  - **场景 A（当天、新时刻已过）**：到达日当天早晨（如 06:00 兜底任务跑完预排了 08:00 的通知），用户在 09:00 把免打扰窗改成 10:00 结束 → 下一次扫描对账算出新 `atMinute=600`，此刻 09:00 > 待排时刻 10:00 之前、但场景是当天已过 08:00——更直接的场景：**到达日当天、扫描时刻已过新 atMinute**（例如 11:00 扫描、新快照 10:00）→ `gateway.cancel(id)` 已把系统里 08:00 那条**撤掉**（若已发出则撤的是已发通知，无妨），然后 `scheduleExact(payload, at=当天10:00)`——插件在 `flutter_local_notifications-23.0.3/lib/src/platform_flutter_local_notifications.dart:258` 经 `validateDateIsInTheFuture`（helpers.dart:15-21）**对过去时刻抛 `ArgumentError`** → `notification_service.dart:144` 的 `on Object` 吞成 `false` → 走 `kept.add(entry)`（:511「没排上 → 保留旧账」）。
  - **场景 B（cancel 与 reschedule 之间进程死亡）**：两步之间无事务，强停/进程被杀 → 通知已撤、台账未更新。
- **实际影响**：场景 A 下该档位的 `alerted` 位**已置**（预排即置位）→ 后续所有扫描因 `coreHasBit(raw['alerted'], bit)` 跳过即时补发（`alerts.dart:85`）→ **该档位提醒永久丢失**，且用户刚改过免打扰设置（正是自愈对账该服务的场景）。这正是补充裁定「对账只改投递时刻，不改档位账 → 不产生双发」的反面牺牲品：不双发的保证靠「位已置」，而这里的取消-重排失败让位已置但通知不存在。交付文档 §八·3 只登记了「两次扫描之间存在旧时刻窗口」，未覆盖此丢失路径。
- **预期依据**：补充裁定（重排缺失项）；PRO-AC-13「权限/设置变更后不丢档位」的精神同源——设置变更不应吞掉已承诺的提醒；§三·1「排程失败 → 不置位 → 回落扫描驱动（不丢提醒）」的既有纪律在取消后的重排路径上没有对应物。
- **修法建议**：对账重排前判 `at.isAfter(now)`，当天已过时刻 → 不 cancel（保留旧通知，宁可旧时刻发出）或 cancel 后**撤掉预置位**（复用 `cancelScheduledFor` 的 `_clearBucketBit`）让扫描驱动接管；`scheduleExact` 对 `ArgumentError` 至少应与 `canScheduleExact()==false` 同级处理。
- **测试缺口**：`alert_orchestrator_test.dart:329-356`「窗变更后对账重排」用例的时钟固定在变更前时刻，未覆盖「新时刻当天已过」。

---

## 三、P2（建议本批修）

### C-B6-03 · 后台扫描的运行时阈值读的是信封**原始值**，与前台 `SettingsStore.threshold` 的合法闭集校验分叉

- **位置**：`cc_helper_app/lib/notify/background_scan.dart:123`（`db?['threshold']` 直读）vs `lib/settings/settings_store.dart:196-202`（只认 `kExpiryThresholdOptions` 闭集，脏值回落 7）。
- **触发条件**：信封 `threshold` 为脏值（如导入备份带进 `12`）。装载时 `storage_service.dart:533` 的 `_validThreshold` 会归一——**但仅主键有效分支**；影子键恢复分支 :579 同样归一。所以脏值其实活不过装载……真正的分叉在 `alertsPassAlerts`（`alerts.dart:70`）自身也做 `is num ? toInt : 7` 直读。三个读点口径不一致，任何一处未来演化（如闭集扩到 3/7/15/30 之外的默认值调整）都会让后台预排的档位推算与前台扫描的置位不一致。
- **实际影响**：当前三处恰好都收敛到「num 直读或 7」，实际行为一致；但 `NotifyRuntimeSettings.thresholdDays`（后台路径）与 `SettingsStore.threshold`（前台路径）是**两套来源**，后台在脏值 `12`（若装载归一被绕过，如 `setDB` 直接注入的恢复路径）下会用 `T12` 置位——而 `coreReachedBuckets` 的位串将以 `T12` 落库，用户改回 7 后 `T7` 位不存在 → 触发一次**本不该有的新提醒**（不算漏发，算多一次）。
- **预期依据**：§三·纪律「唯一真相源」；F-06 阈值默认 7（可调 3/7/15/30）。
- **修法建议**：`runHeadlessScan` 复用与 `SettingsStore.threshold` 相同的闭集校验（一行）。

### C-B6-04 · `_reconcileScheduled` 收养分支按**当前剩余天数**重算到达日，与台账原到达日不一致时静默改期

- **位置**：`cc_helper_app/lib/notify/alert_orchestrator.dart:515-548`（「插件里有、台账里没有的 → 收养」）。
- **触发条件**：主 isolate 预排并登记台账成功后，台账偏好**写失败**（`saveScheduled` 的 `setString` 失败被 `PrefsNotifyPrefs` 无声吞掉——`notify_prefs.dart:229-236` 无返回值、无留痕）→ 下一次后台扫描时插件 pending 有、台账无 → 收养分支用 `_remainingDaysOf` **现算** `arrival = today + (days - bucketDays)`。若物品曾被 `expiry.update` 改期（改期钩子 `cancelScheduledFor` 也因台账没有而空转，通知没撤成），现算的到达日会**按新到期日重排到更晚**——但原通知还在系统里按**旧到达日**待发 → 旧内容（旧到期语境）照弹。
- **实际影响**：低概率（需偏好写失败 + 物品改期叠加），表现为「改期后仍按旧日期弹一条」（§三·1 明令禁止的「物品变更后不得再弹出过期内容」的残余窗口）。收养分支还会把**本应被判定失效**的旧通知合法化。
- **预期依据**：§三·1 取消钩子裁定；PRO-AC 场景「物品变更后不弹过期内容」。
- **修法建议**：收养分支的到达日若与 payload 里带的 `dateKey` 推算不一致 → 按「时刻可疑」处理（cancel + 不收养，靠预排位已置 + 下轮 `_scheduleExact` 判 `coreHasBit` 跳过的现实，接受该档丢失或撤位）。至少应在收养时校验 `item.bucket` 与 `_nextFutureBucket(remaining)` 一致——当前完全不校验，`days < 1` 的物品（已到期）若插件里还挂着预排，收养后 `arrival = today + 负数` 得到**过去日期**的台账条目，下一轮对账 `arrivalDateKey < todayKey` 跳过——碰巧不崩，但账实不符。

### C-B6-05 · 简报频控「宁重发不静默吞」的裁定未兑现：`markSent` 失败无任何处理

- **位置**：`cc_helper_app/lib/chat/chat_controller.dart:1039-1042`（`alreadySent` → `build` → `markSent` → `_appendBriefingEntry` 顺序执行，`markSent` 的 `setString` 失败被 `SettingsBriefingFrequency`（`settings_store.dart:168-178`）无声吞掉）；外层 `on Object` 只兜异常，不兜「写入返回假」。
- **触发条件**：轻偏好写失败（磁盘满 / 平台通道异常）。`markSent` 不抛 → `_appendBriefingEntry` 照常执行 → 用户看到简报；但 `briefingSentDate` 未落 → **下一次 `onAppResumed`（每次回前台都调 `deliverBriefingIfNeeded`）再发一条**。
- **实际影响**：同一自然日内重复播报（PRO-AC-09 直接违背）；且因每次回前台都触发，失败一次 = 当天每次切回应用都重发。裁定原文（§三·9）：「写失败按结果对象纪律如实处理（**宁重发不静默吞**——重发罕见且无害）」——「宁重发」被实现成「必然连发」，且 `SettingsPrefs.setString` 返回 `Future<void>` 连「失败可感知」的通道都没有。同构问题存在于 `markPermissionRequested` / `markPermissionGuideShown`（`notify_prefs.dart:243-244/252-253`）：标志写失败 → 下次扫描再弹一次系统权限请求（违背「不反复索权」）。
- **预期依据**：PRO-AC-09；PRO-AC-05（再次被拒不反复索权）；§三·9 频控写入口径。
- **修法建议**：`markSent` 改为返回 `bool`，失败时在内存会话层补偿（如 ChatController 内 `_briefingSentDate` 当日去重，双写）；至少把「偏好写失败」降级为当日进程内频控。

### C-B6-06 · 前台 `runReminderScan` 的重入守卫用裸 bool，`onAppResumed` 与首帧初始化可并发绕过 `initHistory` 完成语义

- **位置**：`cc_helper_app/lib/chat/chat_controller.dart:1002-1022`（`_scanning` 守卫）；`lib/chat/chat_page.dart:82-88`（首帧 `initHistory` → `onAppResumed`）与 `:101-106`（`didChangeAppLifecycleState`）。
- **触发条件**：首帧 postFrame 回调的 `await controller.initHistory()` 尚未完成时，`didChangeAppLifecycleState(resumed)` 到达（冷启动经通知拉起、或启动即快速切出切入）→ 两个 `onAppResumed()` 并发。`_scanning` 能挡住扫描重入（第二个直接 return，**但连简报闸也被跳过**——`runReminderScan` return 后 `deliverBriefingIfNeeded` 仍会执行，这点没问题）；真正的问题是 `_presentScanOutcome` → `_appendAlertCardEntry` 与 `initHistory` 的 `_loadPage` 并发：历史页装载完成后 `entries: [...older, ...state.entries]`（`chat_controller.dart:439-441`）以**读时快照**合并——若扫描条目恰在 `loadOlder` 的 `await` 间隙插入，合并不丢（`known` 集只过滤历史 id）；但 `_historyAppend` 的异步写与历史装载的**分页读取**之间无顺序保证，冷启动落点（`handleNotificationPayload` 经 `NotificationInbox` flush）插入的合成卡**可能插进历史装载完成前的 entries**，被 `_loadPage` 的 `copyWith(entries: [...older, ...state.entries])` 保留——顺序幸存，但**落点条目会出现在更早历史之上**、且 `alertFocusProvider` 的监听（`chat_page.dart:218-221` 在 build 里 `ref.listen`）在首帧 build 前触发时**丢失聚焦**（listener 尚未挂上，broadcast 流不回放）。
- **实际影响**：冷启动点击通知 → 合成卡已在流里但**不滚动不高亮**（PRO-AC-03 的视图半失效；条目在场，用户手动能找到）。触发窗口=initState 的订阅与 build 的 `ref.listen` 之间的帧间隙，冷启动路径（`_handleLaunchDetails` → `push` → buffer → 首个 listener（initState 里那个）flush）恰好落在这个间隙内——**冷启动是主路径而非边角**。
- **预期依据**：PRO-AC-03（进入对话呈现该物品卡片——含定位高亮语义，C-5 契约明写「滚动定位+短暂高亮」）。
- **修法建议**：`_focusEntry` 处理「条目已在但 ChatPage 未挂监听」：在 `didChangeAppLifecycleState`/initState 订阅回调里先查 `ref.read(alertFocusProvider)` 补一次 `_focusEntry`；或把冷启动 flush 推迟到首帧 build 后（`addPostFrameCallback`）。

---

## 四、P3（登记）

### C-B6-07 · `notificationActionBackgroundHandler` 不校验 `actionId`

- **位置**：`cc_helper_app/lib/notify/background_scan.dart:71-75`。任何带合法 payload 的动作响应（`response.actionId` 任意）都会写 ack。当前只有一个动作无实际影响；未来加「稍后提醒」类动作会误 ack。依据：C-5 动作契约按 id 区分。建议 `response.actionId == NotifyCopy.ackActionId` 才执行。

### C-B6-08 · 前台 `onDidReceiveNotificationResponse` 不区分 `notificationResponseType`（含 `notificationDismissed`）

- **位置**：`cc_helper_app/lib/notify/notification_service.dart:95` → `NotificationInbox.push` 不过滤 → `chat_page.dart:108-113` 对所有响应跑落点链。Android 上 dismiss 回调需 `provideDismissedNotificationResponses`（默认不启用），当前不触发；但插件 23.x 的行为是配置项，启用即误触发落点。登记防演化。

### C-B6-09 · `_presentScanOutcome` 的 `isCatchUp` 判据在「部分补报」时误选文案

- **位置**：`cc_helper_app/lib/chat/chat_controller.dart:1115-1119`。`catchUp.length == inApp.length` 才用补报句；混合场景（1 条新到档 + 1 条补报）用普通引导句——可接受，但「昨天应提醒的 N 件现在补告诉你」的 N 与实际补报数脱钩（补报信息只在卡 rows 里）。文案语义弱化，非口径违背（PRO-AC-05 的补报呈现仍在）。

### C-B6-10 · `_appendAlertCardEntry` 从通知标题反解物品名/剩余天数（`split(' · ')`）

- **位置**：`cc_helper_app/lib/chat/chat_controller.dart:1138-1141`。物品名本身含「 · 」时拆错；且「今天到期/已过期 N 天」标题的 `.last` 段不是天数。展示层瑕疵，卡片 rows 的 payload id 不受影响。

### C-B6-11 · 简报体重块「较上次」在 `delta == 0` 时符号为空串（对），但 `-0.0` 不可能出现（整数克相减），`toStringAsFixed(1)` 对如 `0.04` 类值正确——**核对无误**；真正的登记项：`entries.first` 依赖仓储排序为「日期倒序、同日 createdAt 倒序」（`persisted_data.dart:1098-1102`），F9.3 口径是「有 `date = D` 时取当天**最后一条**」——同日多条时 `entries[0]` 是 createdAt 最新，与「最后一条」语义吻合。核过无问题，此条撤销登记。

### C-B6-12 · `main.dart` 的取消钩子每次调用新建 `AlertOrchestrator`（含 `loadNotifyPrefs` 一次 SharedPreferences 异步读）在**主 isolate 工具事务成功之后**执行

- **位置**：`cc_helper_app/lib/main.dart:54-60` + `lib/agent/tools/expiry_tools.dart` 五处 `await cancelScheduledFor(...)`。钩子在工具 commit 之后 await——若钩子慢（偏好 IO），用户可见的工具卡片回执被拖后；若钩子抛错被 `notify_hooks.dart:38-41` 吞（对）。性能与顺序登记：取消失败时「位已撤/通知未撤」的不一致窗口存在（`cancelScheduledFor` 先 `gateway.cancel` 后撤位，进程死在中间 → 通知还在 + 位还在 → 扫描不补 → 该档提醒由旧通知承担，内容可能过期）。低概率，登记。

---

## 五、正面确认项（核过无问题的面）

1. **F-06 档位矩阵保真**：`alertsPassAlerts` 的「一次扫描只发最紧迫档、越过档位一并置位」由 `coreReachedBuckets`（区间判据）保证；编排层 `_payloadOf` 的 `bucket` 只影响通知文案与 id，不参与置位——**跨档不补发**（PRO-AC-02/14）链路正确。
2. **CR-008 不提前归档**：外闸命中时 `inDnd ? alertsScanAlerts : alertsScanAll`（`alert_orchestrator.dart:162-164`）——终局扫描整趟不跑，`handledAt` 不会被写。核过 `alertsPassFinals` 只在 `withFinals` 时调用。正确。
3. **总开关关闭**（`alert_orchestrator.dart:155-159`）：只跑 `alertsScanAlerts`（L1 内部按 `db['notify']` 语义不产 fresh）、台账清空、无 inApp/catchUp 补报——PRO-AC-07 / AUX-AC-03 对表正确；「alerted 置位照常」由 `alertsPassAlerts` 的 `db['notify'] == true` 只影响 freshOut 不影响置位保证。
4. **预排即置位不双发**：`_scheduleExact` 成功才 `_setBucketBit`（:441-443），失败回落扫描驱动；到达当天扫描因位已置不再进 fresh。单测 + 代码路径双核一致。
5. **取消钩子撤位边界**：`cancelScheduledFor` 只撤 `arrivalDateKey >= todayKey`（未到达）的位（:318）——已到达档位不撤（该档已消费），改期后新档位不被旧位吞。边界正确。`_clearBucketBit` 的 `T{N}` 分隔符匹配（:627-628）与 `coreHasBit` 口径一致，无子串误伤（`T3` 不会匹配 `T30`——拆分比对）。
6. **后台 isolate 隔离**：`runHeadlessScan` 全部自举（bootstrapStorage + 新 NotificationService 实例），零主 isolate 单例引用；两个 `@pragma('vm:entry-point')` 均已标（`background_scan.dart:54/70`）。核过 import 链无 `chat_controller`/provider 泄漏。
7. **后台 ack 的毫秒口径**：`writeAckToService` 写本地日零点毫秒（:95-96），与 `persisted_data.dart:280-289 _dayMillis` 及 L1 口径一致；工具层读回经 `_dayOf` 转 ISO 无损。跨层一致。
8. **冷启动落点缓冲**：`NotificationInbox` broadcast + buffer + `onListen: _flush`（`notification_service.dart:34-67`）——订阅者（ChatPage initState）来了补发，冷启动点击不丢（消息面；视图面见 C-B6-06）。
9. **`isWithinDndWindow` 跨午夜/等值**：`reminder_scheduler.dart:103-116` 逻辑核过（等值=全天不静默的口径与 L1 `coreInDnd` 的 `start <= h || h < end` 等值行为对照——L1 等值窗口恒 true，编排层恒 false；**比 L1 宽**。但设置页等值窗口本就是无效配置，且 L1 内层闸保留只会更严——符合裁定「只会更严」方向。登记为口径备注，不算缺陷）。
10. **F9.3 简报四块逐项**：物品块 `managed = expired+expiring+managed+invalid`（`briefing.dart:239` 注释+实现）=「handledAt 为空的全部」，与 prd F9.3 表第三行一致（stats() 本身已排除 handledAt，`persisted_data.dart:726`）；记账整数分累加（`briefing.dart:258-264`）后 `BriefingCopy.yuan` 两位小数，无浮点累加；待办两 scope 与 `_inScope`（today=dueISO==D 且未完成 / overdue=dueISO<D 且未完成）对表正确；体重 0 条/仅 1 条/有历史无今日/整数克差值换算 1 位小数/0 差值显示 0——全部对 F9.3 表逐行核过。
11. **某块读失败不伪装 0**：四块各自 try/catch → `_failed` 标记（PRO-AC-10 / F9.5），块间隔离正确；测试用抛 `ToolReadException` 的仓储构造，非镜像实现。但见 C-B6-05 相关联点：主信封 corrupted 时 `ensureReady` 不抛（`ensureLoaded` 只 load）、`listOf` 回落空列表——**整库 corrupted 下简报四块会全显示 0 而非「读取失败」**（`PersistedRepositoryBase.listOf` 对 getDB null/非 List 回空）。这与数据中心侧 `ensureReadable` 守卫（`data_center_controller.dart:66-77`）形成对照——简报路径没有等价守卫。**升级备注：此点严重度介于 P2/P3 之间，主信封损坏是罕见但需求明写的行为（F9.5「已有故障态时数字不伪装为 0」）——建议随 C-B6-05 一并加读态守卫。**
12. **Riverpod 纪律**：新增 provider 均返回值不抛（`notifyPrefsProvider` 降级 Memory）；覆盖只出现在测试（notify_chat_test 的 overrideWithValue 均在测试容器根层）；派生状态无副本（`_runtimeSettings` 每次现读）。`settingsPrefsProvider` 上移后依赖方向 `settings → agent/storage`，与 `chat_controller` 无环（import 链核过）。
13. **生命周期**：ChatPage / SettingsPage 的 observer 成对注册/移除（`chat_page.dart:71/86-87`、`settings_page.dart` initState/dispose），`mounted` 检查在场；`_notifySub` dispose 时 cancel。无 D-B5-01 式重入泄漏。
14. **时钟链**：notify 层统一 `coreNow`/`coreToIso`（编排层 `_clock` 注入可测）；简报层 `todayIso`（agent 链）。两链未混用（`background_scan.dart:96` ack 用 `coreNow`，`briefing.dart:210` 用 `todayIso(_clock())`）。时间跳变（AVD 改系统时间）下：档位判定基于 `coreNow` 与到期日差，跳变等同自然推进——置位语义不受影响；预排闹钟由系统按新时刻触发——行为可接受。
15. **令牌与资源**：`accent-planned-bg`/`accent-planned`/`surface-note`/`primary-deep` 均在令牌表（app_tokens.dart:100-101/53-55/128-130）；`ic_notification.xml` 单色矢量合规，`@drawable/ic_notification` 引用名一致。
16. **测试有效性抽查**：orchestrator 测试断言的是业务可观察量（shown/scheduled/cancelled/alerted 位/台账内容），非镜像实现；`background_ack_test` 断言毫秒口径与台账保留；`expiry_cancel_hook_test` 五处工具路径钩子调用点与 `expiry_tools.dart` diff 逐一对应（update/delete/ack 单件/ack 全部/handle 五处已核，交付文档说「四处」少计一处 ack-all——文档瑕疵非代码问题）。

---

## 六、审查方法与范围声明

- 输入：DISPATCH §三裁定 1~10 + 补充裁定；DELIVERY 仅作线索（其中 §八·2「预排+强停丢失窗口」的登记方向正确但未覆盖 C-B6-02 的对账丢失路径）。
- 源码精读范围：`lib/notify/**` 全部 9 文件、`lib/agent/briefing.dart`、`lib/chat/chat_controller.dart`（新增段）、`lib/chat/chat_page.dart`（diff 段）、`lib/main.dart`、`lib/settings/*`（diff 段）、`lib/agent/tools/expiry_tools.dart`（diff 段）、`lib/agent/cards.dart`、`lib/chat/widgets/result_card.dart`；交叉核对 `lib/core_logic/alerts/alerts.dart`、`core.dart`（档位/位串/DND）、`lib/storage/storage_service.dart`（commit/save/回滚/装载）、`lib/storage/queue.dart`（Zone 临界区）、`lib/agent/persisted_data.dart`（仓储口径/ackAt 毫秒/排序/stats）；插件侧核 `flutter_local_notifications 23.0.3` 的 `zonedSchedule` 过去时刻校验、`NotificationResponse.actionId`、`getNotificationAppLaunchDetails` 返回形状、`workmanager 0.10.10` 的 periodic 最小间隔（15 分钟，24h/6h 配置合法）。
- 未执行：flutter test / analyze / build（按派发边界）；设备面行为（AVD）未验——C-B6-01/C-B6-02 的平台分支（unknown 权限态、ArgumentError 吞没）建议进 QA 设备用例。
- 本报告只写本席分配文件 `REVIEW-correct.md`；未改任何业务源码。
