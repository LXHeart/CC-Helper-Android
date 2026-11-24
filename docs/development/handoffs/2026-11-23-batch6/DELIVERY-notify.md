# 批 6 交付 · client-notify-b6（到期提醒全链 + 今日简报进入播报）

> 角色：fused-android-client / 实例任务名 **client-notify-b6**（2026-11-23）。
> 工程根：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/`；本批基线 = 批 5 收口态（未提交工作树）。
> 计划依据：development-plan §4 批 6 + §3 C-5；需求依据：proactive.md 全文（PRO-AC-01~15）+
> aux-ui.md §2 通知组（AUX-AC-03/13）+ expiry F-06 触发矩阵 + project F9.3~F9.5 + PRD §7.4。
> 裁定依据：派发简报 `DISPATCH-notify.md` §三（主理人架构裁定 1~10）+
> **主理人补充裁定**（预排目标时刻与免打扰窗叠加 / 自愈式对账，见 §二·5）。
> ⚠️ 本批单实例（无并行席）；全套测试 / AVD 走查 / git 提交由主理人收口。
>
> **fix-attempt-1（2026-11-24）**：三审回收（`REVIEW-correct.md` / `REVIEW-security.md` /
> `REVIEW-testing.md`）→ 一次闭合缺陷清单。**本文件已按 fix-attempt-1 更新**：
> 处置结果见 **§十 · 缺陷修复台账**（逐条 + 变异实证），文件清单与测试证据已同步。
> ⚠️ 本次仍**未跑全套测试**（主理人跑）、**未碰 AVD**、**未 git 提交**。
>
> **fix-attempt-2（2026-11-24 · 走查驱动缺陷回流）**：设备走查 TC-B6-101 / TC-B6-103 / TC-B6-304 发现
> ① **简报引导句在设备上不可见**（缺陷档案 `docs/testing/defects/D-B6-05-briefing-guidance-invisible.md`）
> → **D-B6-05 已修**（`briefingCard()` 补 `pageHint`，补**渲染级**回归用例）；
> ② **release 资源优化剥离通知小图标 → release 系统通知全链失效**（P1；
> 缺陷档案 `docs/testing/defects/D-B6-06-release-notification-icon-stripped.md`）
> → **D-B6-06 已修**（新增 `res/raw/keep.xml` 的 keep 通道；**release 构建实证**：
> `aapt2 dump resources app-release.apk | grep -c ic_notification` = **1**）；
> ③ **准点授权跳转成功却误报「跳不过去」**（P3；缺陷档案
> `docs/testing/defects/D-B6-07-exact-alarm-jump-false-failure-copy.md`）
> → **D-B6-07 已修**（**三态如实** + 中性文案 + 非危险色 + 可注入动作口 → 分支可测）。
> 处置结果见 **§十·6**；**未碰 AVD**（release / 设备复验由主理人执行）、**未 git 提交**。

---

## 一、交付范围（文件清单 · 集成点逐处）

### 新增（`lib/notify/` · 本席主写）

| 文件 | 职责 | 契约 |
| --- | --- | --- |
| `lib/notify/notification_service.dart` | **实装**批 0 空壳：插件初始化（渠道 / 点击与动作回调 / 冷启动落点）、`show` / `zonedSchedule(exactAllowWhileIdle)` / 取消 / 权限三态读与请求 / pending 快照读；`NotificationInbox`（跨 isolate 单点，冷启动**缓冲**响应） | C-5 / §三·1/4/5 |
| `lib/notify/notify_gateway.dart` | **平台能力口**（`NotifyGateway`）：编排层与单测**都不直接碰插件**；`ScheduledSnapshot`（pending 读取**可读性**三态） | §三·10 自愈对账 |
| `lib/notify/alert_orchestrator.dart` | **编排层**（本批核心）：扫描 → 外闸 → 台账 → 送达；准点预排（**预排即置位**）；**自愈式对账**；`NotifyRuntimeSettings` / `AlertScanOutcome` | §三·1/2/4/7/8 |
| `lib/notify/alert_payload_codec.dart` | 档位 ↔ L1 去重位映射（`T{N}` 随阈值现读）、**稳定通知 id**（FNV-1a，跨进程一致）、载荷编解码（点击落点 / 动作按钮共用） | C-5 |
| `lib/notify/alert_storage_adapter.dart` | L1 `AlertStorage` → 真信封适配（改内存库 → 落盘 → 失败快照回滚） | §二·2 |
| `lib/notify/notify_prefs.dart` | 通知域**轻偏好口**：挂起台账 / 预排台账 / 权限已请求 / 引导已展示；`PrefsNotifyPrefs`（shared_preferences）+ `MemoryNotifyPrefs`（单测） | §三·2/7 |
| `lib/notify/notify_hooks.dart` | **取消预排钩子**（顶层函数 → 工具层零结构改动） | §三·1 |
| `lib/notify/dnd_window.dart` | 免打扰窗口解析与默认值（`HH:mm` → 分钟；非法 → 回落默认） | §三·2 |
| `lib/notify/background_scan.dart` | **后台 isolate 入口**：workmanager 回调（`@pragma('vm:entry-point')`）、动作按钮后台回调、headless 扫描（自举存储）、两个周期任务注册 | §三·3/5/6 |
| `lib/notify/notify_copy.dart` | 通知 / 补报 / 引导**文案表**（全部中文；AC 映射见 §四） | §四·10 |
| `lib/notify/alert_bits.dart` | **档位去重位的撤销共享口**（fix-attempt-1）：编排层取消钩子 / 对账重排失败 / 后台 ack 写失败补偿**共用同一语义** | D-B6-03 / D-B6-04 |

### 新增（`lib/agent/`）

| 文件 | 职责 |
| --- | --- |
| `lib/agent/briefing.dart` | **实装**批 0 签名级 stub：`LocalBriefingBuilder`（F9.3 四块逐项现算）、`BriefingFrequency` 口、`BriefingCopy` 文案、`briefingCard()` → `CardPayload`；新增 `BriefingBlockState.failed`（读失败 ≠ 0）；**fix-attempt-2 · D-B6-05**：`briefingCard()` 补 `pageHint: briefing.guidance`（引导句**呈现通道**） |

### 新增（测试）

| 文件 | 用例数 | 覆盖 |
| --- | --- | --- |
| `test/notify/dnd_window_test.dart` | 11 | 免打扰解析（合法/非法/回落）、判定（默认窗/自定义窗/跨午夜/**起止相等**）、编排层外闸（时段内挂起 + 终局扫描整趟不跑 + 出窗冲刷 + 按设置页可配时段） |
| `test/notify/alert_orchestrator_test.dart` | 26 | 扫描幂等与 alerted 去重、跨档只发一条、**预排即置位不双发**、无准点权限回落、取消预排撤位、**总开关关闭（通知与补报都不发、档位照常置位）**、拒权（静默 + 补报 + 一次性引导 + 不再索权）、后台→前台补报、落盘失败不投递、平台失败转补报、**预排时刻快照（定时点落窗内后移）**、**窗变更后对账重排**、**对账不改档位账**、**pending 读不出来不误撤**、**失效项取消**；fix-attempt-1 追加：**权限三态（unknown ≠ denied）**、**对账重排防丢（新时刻已过不动 / 重排失败撤位）**、**收养分支档位一致性**、**引导标志门区分 unknown** |
| `test/notify/notify_payload_test.dart` | 9 | 载荷往返 / 不认识载荷 → null / 动作按钮取 id / 通知 id 稳定与互异 / 档位 ↔ 去重位映射 |
| `test/notify/background_ack_test.dart` | 4 | 动作「知道了」写 ackAt 并落盘、**台账保留**、物品不存在不写、**写失败补偿撤位**（fix-attempt-1 · D-B6-04） |
| `test/notify/expiry_cancel_hook_test.dart` | 5 | expiry **update/ack/handle/delete** 四路径均调取消钩子；没装钩子无害 |
| `test/notify/background_settings_test.dart` | 4 | 后台 isolate 运行时设置：阈值**闭集校验**（脏值 → 默认 7 · C-B6-03）、免打扰时段解析、提醒 / 免打扰开关真值 |
| `test/notify/notify_copy_test.dart` | 7 | 通知标题**三分支直测**（期望值照 proactive §1.2 手写）、正文口径、**补报引导句中性化**（不写「昨天」· S-B6-04） |
| `test/notify/notification_response_test.dart` | 4 | 动作响应**只认 actionId='ack'**、**dismissed 响应不进收件箱**（顺手修 12） |
| `test/notify/notify_fakes.dart` | （替身） | 假网关（权限态 / 成功与否 / pending 集合可编排 · fix-attempt-1 加 `permissionAgnostic`）+ 假存储 |
| `test/agent/briefing_test.dart` | 11 | F9.3 逐项：物品 0 条 / 三数（管理中 = 未处理全部物品）/ **整数分累加** / 待办两数 / 体重 0 条、仅 1 条隐藏「较上次」、有历史无今日、两条以上「较上次」符号；**某块读失败 → 如实「读取失败」其余照常**；频控（同日不重发 / 换日可再发）；固定模板引导句 |
| `test/chat/notify_chat_test.dart` | 7 | 前台扫描 → 通知投递 + 应用内提醒卡；拒权 → 不投递 + 补报条目 + 如实披露；落点 → **现读合成卡片** + 聚焦；落点降级（不认识载荷 / 物品已删 → 定位最新）；简报**无 key 照常**播报（卡 + 引导句）；同日不重发；简报开关关整段跳过 |
| `test/settings/notify_permission_row_test.dart` | 1 | 权限行**三态如实显示**（不再是静态「查看」）、准时提醒行授权态 |

### 改（集成点 · **逐处标注**「批 6 / client-notify-b6」）

| 文件 | 集成点（逐处） |
| --- | --- |
| `lib/agent/cards.dart` | ① `CardModule` 增枚举值 **`briefing`**（唯一卡片模型；**新增枚举值 → 消费方必须补分支**，见 `result_card.dart`） |
| `lib/agent/tools/expiry_tools.dart` | ② import `notify/notify_hooks.dart`；③ `expiry.update` 成功后 `cancelScheduledFor(saved.id)`；④ `expiry.delete` 成功后 `cancelScheduledFor(record.id)`；⑤ `expiry.ack` 成功后取消（**单件 + 全部两处**）；⑥ `expiry.handle` 成功后取消 —— **五处调用点**均挂取消预排钩子（§三·1；fix-attempt-1 勘误：原文「四处」实为**五处**） |
| `lib/chat/chat_controller.dart` | ⑦ 新增 provider `notifyGatewayProvider` / `notifyPrefsProvider` / `alertFocusProvider`；⑧ 新增 `runReminderScan()` / `deliverBriefingIfNeeded()` / `handleNotificationPayload()` / `onAppResumed()`；⑨ 新增 `_orchestrator()` / `_runtimeSettings()`（**现读**设置，不抄副本）；⑩ 新增 `_presentScanOutcome()` / `_appendAlertCardEntry()` / `_appendBriefingEntry()` / `_appendLandedCard()` / `_findEntryByItemId()` / `_focusLatest()` |
| `lib/chat/chat_page.dart` | ⑪ `with WidgetsBindingObserver` + `didChangeAppLifecycleState(resumed)` → `onAppResumed()`（**触发源①**）；⑫ 订阅 `NotificationInbox.responses` → 点击落点；⑬ 首帧**历史装载完成后**再跑扫描 + 简报闸；⑭ 落点**滚动定位 + 短暂高亮**（`_focusEntry` / `_highlight` / GlobalKey + `ensureVisible`） |
| `lib/chat/widgets/result_card.dart` | ⑮ 三处 `switch (module)` 补 `briefing` 分支（**编译必需**）；⑯ `_moduleBadge` 底色令牌名分流（数字档 `accent-bg-<n>` vs `planned` 档 `accent-planned-bg`）—— **不新增令牌**（`lib/tokens/**` 不在本批可写范围） |
| `lib/main.dart` | ⑰ `NotificationService.instance.init()` + `scheduleScan()`（**失败不阻断启动**）；⑱ 装 `installScheduledCancelHook(...)`（工具层取消钩子 → 编排层取消口） |
| `lib/settings/notification_permission.dart` | ⑲ 增 `requestNotificationsPermission()`（**首次需要时**请求；三态如实返回） |
| `lib/settings/settings_page.dart` | ⑳ `with WidgetsBindingObserver` + `_refreshNotificationStates()`；㉑ 权限行改**三态如实显示**（不再静态「查看」）；㉒ 准时提醒行显示授权态（已授权 / 去授权），返回后重读 |
| `lib/settings/settings_store.dart` | ㉓ 新增轻偏好键：`briefingSentDate` / `pendingAlerts` / `scheduledAlerts` / `notifyPermissionRequested` / `notifyGuideShown`；㉔ **上移** `settingsPrefsProvider`（通知层也要读偏好；上移后依赖方向仍 `settings → agent/storage`，**不与 `chat_controller.dart` 成环**）；㉕ 新增 `SettingsBriefingFrequency`（简报频控落轻偏好） |
| `lib/settings/settings_controller.dart` | ㉖ 移除已上移的 `settingsPrefsProvider` 与不再需要的 import（**只删不加**） |
| `lib/agent/persisted_data.dart` | ㉗ **fix-attempt-1 · D-B6-01（授权）**：`PersistedRepositoryBase.ensureReadable(moduleKey)` 读盘守卫（信封降级态 + `moduleErrors` 对应模块键 → 抛 `ToolReadException`）；账目 / 保质期 / 体重三仓储的**读方法**逐个接入（`list` / `find` / `findByKeyword` / `stats` / `latest`） |
| `lib/settings/settings_models.dart` | ㉘ **fix-attempt-1 · C-B6-03**：提公共 `resolveExpiryThreshold()`（阈值闭集**唯一口径**；前台 `SettingsStore` 与后台 isolate 共用） |
| `lib/notify/notify_gateway.dart` | ㉙ **fix-attempt-1**：删死接口 `cancelItem`（P2-3a / P3-2） |
| `lib/notify/notification_service.dart` | ㉚ **fix-attempt-1 · 顺手修 12b**：收件箱**过滤 dismissed 响应**（划掉 ≠ 点开）；`NotificationInbox.reset()`（测试用） |
| `lib/notify/background_scan.dart` | ㉛ **fix-attempt-1**：动作响应**只认 actionId='ack'**（抽纯函数 `isAckActionResponse`）；ack 写失败**补偿撤位**（`compensateAckFailure`）；后台运行时设置抽纯函数 `buildBackgroundRuntimeSettings`（C-B6-03） |
| `lib/notify/alert_orchestrator.dart` | ㉜ **fix-attempt-1**：投递结果**四态**（`unknown` ≠ `denied`）；引导标志门只认**明确 denied**；会话内兜底标志位（`NotifySessionMemory`）；对账**重排防丢**（时刻已过不动 / 失败恢复旧时刻 / 仍失败撤位）；收养分支**校验档位一致性**；**预排载荷用「预排那一档」**（修 id 与台账不一致的实缺陷） |
| `lib/chat/chat_controller.dart` | ㉝ **fix-attempt-1 · C-B6-05**：简报频控**进程内兜底**（偏好写失败 → 同一会话不重发） |
| `lib/chat/chat_page.dart` | ㉞ **fix-attempt-1 · C-B6-06**：落点响应**延后到历史装载完成之后**处理（冷启动有卡必有滚动高亮） |
| `lib/settings/notification_permission.dart` | ㉟ **fix-attempt-1 · S-B6-03**：新增 `exactAlarmLabel(bool?)` 三态文案（null → 「状态未知」） |
| `pubspec.yaml` / `pubspec.lock` | ㊱ 见 §五（**仅 §四·8 授权的两项**；fix-attempt-1 **未再动依赖**） |
| `android/app/src/main/res/drawable/ic_notification.xml` | ㊲ **新增**通知小图标（单色矢量；沿启动图标双折角形状语言；不引第三方资源） |
| `android/app/src/main/res/raw/keep.xml` | ㊵ **fix-attempt-2 · D-B6-06（P1）**：AGP 官方「运行期按名引用资源」的 keep 通道（`tools:keep` + `tools:keepnames` 钉住 `@drawable/ic_notification`）→ release 资源优化不再剥离通知小图标（**Gradle / Manifest 未动**） |
| `lib/agent/briefing.dart` | ㊳ **fix-attempt-2 · D-B6-05（走查驱动）**：`briefingCard()` 补 `pageHint: briefing.guidance` —— 引导句走**呈现通道**（卡片条目只画卡片、不画气泡文本 → 只写 `entry.text` 则**设备上不可见**）；**渲染层未动**（`result_card` / `chat_page` 均不改）；`entry.text` 仍保留引导句（卡片不落历史、文本入历史） |
| `test/chat/briefing_render_test.dart` | ㊴ **fix-attempt-2 · D-B6-05**：**渲染级**回归用例（泵起真实页面 → 引导句**在渲染树里可见** + **在 `ResultCard` 之内** + `entry.text` 保留 + 引导句入历史） |
| `lib/settings/notification_permission.dart` | ㊶ **fix-attempt-2 · D-B6-07**：新增 `ExactAlarmJumpResult`（**三态如实**：granted / returnedWithoutGrant / failed）、纯映射 `exactAlarmJumpResultOf`、反馈映射 `exactAlarmFeedback` + `PermissionFeedback`、**可注入动作口** `NotificationActions` + `notificationActionsProvider`、三条文案常量；`openExactAlarmSettings()`（旧 bool 语义）**删除**，改为 `requestExactAlarmsPermission()`（返回三态） |
| `lib/settings/settings_page.dart` | ㊷ **fix-attempt-2 · D-B6-07**：`_openExactAlarmSettings` 改走**三态 + 反馈映射**（不再把「授权现状」当「导航成败」；「回来了但没授权」→ 中性如实、**非危险色**）；`_openNotificationSettings` 改走**动作口**（`openAppNotificationSettings` 返回 = **导航成败** → 原文案**保留**，核对结论已写进注释） |
| `test/settings/exact_alarm_feedback_test.dart` | ㊸ **fix-attempt-2 · D-B6-07**：**逻辑层 5 + 渲染层 3**（有授权返回 / 未授权返回 / 没跳成；断言文案、危险色、反馈贴在触发行下方） |

### 未触碰（禁区复核）

`lib/storage/**`、`lib/core_logic/**`（含 `coreInDnd` 22:00–08:00 硬编码**原样保留**）、
`lib/ai/**`、`lib/theme/**`、`lib/tokens/**`、`lib/data_center/**`、`lib/chat/voice_*.dart`；
`android/app/src/main/AndroidManifest.xml`、`MainActivity.kt`、`build.gradle.kts`、Gradle 配置；
AVD / 模拟器；git 提交（**未提交**，工作树可见）。

---

## 二、实现口径全记录（主理人裁定 → 本席落地）

### 1. 两档送达（§三·1）

| 档 | 实现 | 落点 |
| --- | --- | --- |
| **当日送达**（默认承诺档） | 扫描驱动**即时投递**：任一触发源扫描发现新到档 → 逐条 `show()`；标题「{物品名} · 还剩 N 天到期」 | `alert_orchestrator.scan()` → `_deliver()` → `gateway.show()` |
| **准点**（可选增强） | 仅当 `canScheduleExact()==true`：扫描中对**未来可确定到档日**的物品用 `zonedSchedule(exactAllowWhileIdle)` 预排到「到达日当天定时点」（常量 08:00，`kExactDeliveryMinute`）；**预排即置位** → 到达当天扫描**不再即时补发**（不双发） | `_scheduleExact()` + `_setBucketBit()` |
| 已越档 | 扫描时档位已过 → 照走**即时补报**路径，**不承诺时点** | `_deliver()` |
| 权限撤销 | 插件自动除权 → 回落扫描驱动，**无报错**（PRO-AC-13） | `NotificationService.canScheduleExact()` 读不到 = false |

**「预排即置位」的落地细节**：预排**成功**后才置 `item.alerted` 的档位位（`T{N}` 随阈值现读）；
置位失败/排程失败 → **不置位** → 回落扫描驱动（**不丢提醒**）。
物品被改期 / 删除 / ack / handle → 工具钩子 `cancelScheduledFor()` → 撤通知 + **撤销我们预置的、尚未到达的**去重位（否则改期后的新档位会被旧位吞掉）。

### 2. 免打扰 = 编排层外闸 + 挂起台账（§三·2）

- 外闸用**设置页可配置的窗口**（`dndStart` / `dndEnd` 轻偏好 → `isWithinDndWindow`），
  **不是**硬编码 22:00–08:00；`coreInDnd()`（L1 内层闸）**原样保留** → 只会更严。
- 外闸命中：① **终局扫描整趟不跑**（`alertsScanAlerts` 而非 `alertsScanAll`）→ 绝不提前写 `handledAt`（CR-008）；
  ② 新到档**不弹通知**、**静默挂起**进挂起台账（`PendingReason.dnd`）；
  ③ **应用内可见不受限**（时段内打开应用：扫描照跑、卡片照显）。
- **出时段**的下一扫描窗口：冲刷挂起台账 → 逐条 `show()` → 成功后**清空台账**；
  失败（平台异常）→ 继续挂起（下一窗口再试）；失败（拒权）→ 转「未送达」→ 下次前台扫描**应用内补报**。
- 免打扰窗 / 定时点**不做监听**；靠**每次扫描自愈式对账**（见 §二·5）。

### 3. 三触发源（§三·3）

| 源 | 实现 | 频率 |
| --- | --- | --- |
| ① 前台 / 回前台 | `ChatPage` 的 `WidgetsBindingObserver`（`resumed`）→ `onAppResumed()`；**另**在首帧历史装载完成后跑一趟 | 每次进入 / 回前台 |
| ② 每日定时点（当日送达主路径） | workmanager periodic 24h，`initialDelay` 锚定「明日 08:05」（`kDailyScanHour/Minute`） | 每日 |
| ③ 周期兜底（仅保险） | workmanager periodic 6h（`kFallbackScanHours`，常量可调） | 6h |

②③ 在**后台 isolate** 跑同一套 headless 扫描（自举存储，见 §二·6）。
boot：插件 receiver 自管已排通知的重注册（Manifest 已声明 `ScheduledNotificationBootReceiver`）；
WorkManager 任务跨重启持久 → **无需新增原生代码**。

### 4. 点击落点（§三·4 · PRO-AC-03 / AF-6）

载荷 `expiry-alert|{itemId}|{dateKey}|{bucket}`（`AlertPayloadCodec`）→ 降级链：

1. 当前流里找**含该物品 id** 的卡片条目 → 命中 → 聚焦该条目；
2. 找不到（卡片不落历史 / 冷启动）→ **用 expiry 仓储现读该物品**合成一张 agent 卡片条目（名称 / 分类 / 到期日 / 剩余天数）→ 入流 + **文本部分**持久化 → 聚焦；
3. 再不可用（物品已删 / 载荷不认识）→ **降级定位最新**（AF-6）。

冷启动走 `getNotificationAppLaunchDetails()`（`NotificationService.init` 内，响应进 `NotificationInbox` **缓冲**，
订阅者来了再补发 → 冷启动点击不丢）；运行中走 `onDidReceiveNotificationResponse`。
视图侧：`alertFocusProvider`（单一状态源）→ `ChatPage` 滚动定位（GlobalKey + `Scrollable.ensureVisible`）+ **2 秒高亮**。

### 5. 预排目标时刻与免打扰窗叠加 + 自愈式对账（主理人补充裁定）

- **预排目标时刻 = max(定时点 08:00, 扫描时免打扰窗结束时刻)** 的**快照**
  （定时点落在自定义窗内 → 后移到窗后，PRO-AC-06 不被绕过；默认窗 22:00–08:00 → 仍为 08:00）。
  窗 / 定时点**不做监听**。
- **每次扫描自愈式对账**（`_reconcileScheduled()`）：按 `itemId + bucket` 约定通知 id，对账插件 pending 集合 →
  ① **取消失效项**（载荷不认识 / 物品已不存在）；② **按新快照重排缺失项**（台账有、插件没有 → 重排；
  时刻与新快照不一致 → cancel + reschedule）；③ **对账只改投递时刻，不改档位账**（`alerted` 不动）→ **不产生双发**。
- 插件 pending **读不出来** → 对账**整体跳过**（不因读不到就误撤已排好的提醒）。
- 到达日**已过**的台账条目 → **不重排**（系统那条已发出或已错过；重排会造成双发）。
- **expiry 工具取消钩子与自愈对账共用同一取消口**：`NotifyGateway.cancel(id)` + 预排台账登记。

### 6. 动作按钮「知道了」（§三·5 · PRO-AC-04）

`AndroidNotificationAction('ack', '知道了', showsUserInterface: false)` →
插件在**后台 isolate** 回调 `notificationActionBackgroundHandler`（`@pragma('vm:entry-point')`）→
**自举存储**（`bootstrapStorage()`：FileRawStore + SerialWriteQueue + StorageSession）→ 写 `ackAt`（本地日零点毫秒，L1 同款口径）→ **不打开应用**。
写失败 / 物品不存在 → **不写**（不凭空造记录）。
动作按钮在部分 ROM 不可用时 → 降级 = 点通知体进对话（落点链自带同语义操作）。

### 7. 拒权降级与一次性引导（§三·7 · PRO-AC-05）

- `POST_NOTIFICATIONS` **首次需要时**请求（**前台** + 有东西可发的扫描点；后台 isolate 不索权）。
- 拒权 → **全渠道静默**；`alerted` **照常置位不补发**；应用内「打开即见」照常（扫描结果进对话卡片）。
- 未送达 → 应用内补报引导句「昨天应提醒的 N 件现在补告诉你」+ **一次性**「去系统设置开启通知」引导
  （标志位持久化；**再次被拒不反复索权** → `permissionRequests` 只增一次）。

### 8. 提醒总开关关闭（§三·8 · AUX-AC-03）

通知不发、**补报也不发**（不向对话插提醒条目）；挂起台账**清空**；
`alerted` 置位**照常**（L1 按 `db['notify']` 语义处理）→ 重新开启**不补发历史**；主动查询照常。

### 9. 今日简报（§三·9 · PRO-AC-08/09/10/15）

- **频控**：每自然日一次，键 = 本地日 `todayIso()`（**agent 层时钟链**），存轻偏好 `briefingSentDate`。
- **时机**：当日首次进入对话（`ChatPage` 首帧**历史装载完成后**判定；开关关 = 整段跳过）。
- **内容**：F9.3 四块**逐项**经 `ToolServices` 五端口现算：
  ① 物品 = `expiry.stats()`（**管理中 = `handledAt` 为空的全部物品** = 已过期+即将到期+时间充足+日期无效，
     **不是**工具层 `managed` 一项）；② 记账 = `ledger.list(dateKey: D)`（**整数分累加**后两位小数）；
  ③ 待办 = `todo.list(scope: 'today'/'overdue')`（不含已完成）；④ 体重 = `weight.list()` + `profile()`
     （按 `(date, createdAt)` 有序；**少于 2 条隐藏「较上次」**；0 差值显示 0；**不评价**）。
- **某块读失败** → 该块如实标「读取失败」，其余块照常，**绝不伪装为 0**（PRO-AC-10）。
- **呈现**：agent 角色条目挂简报卡片（`CardModule.briefing`）+ **固定模板**引导句（中性陈述、无催办语气 PE-1/PE-3）。
- **不依赖 key**（PRO-AC-15）：全程零网络请求；**文本部分照常入历史**（卡片不落历史的既有现实不变）。

### 10. 设置页通知组状态行（§三·10 · AUX-AC-13）

「系统通知权限」行：静态「查看」→ **三态如实显示**（已允许 / 未允许 / 状态未知），**返回设置页时刷新**
（`WidgetsBindingObserver` resumed + 跳系统设置后重读）；「准时提醒」行：显示授权态（已授权 / 去授权），
返回后 `canScheduleExact` **重读**。读不出来一律显示「状态未知」（**不假装已允许**，OV-3）。

---

## 三、§四·纪律遵守自查

| 纪律 | 落实 |
| --- | --- |
| Riverpod provider 异常**自动重试** → 一律返回结果对象不抛 | `NotificationService` 全部平台调用包 try/catch → false / 三态；编排层对外只抛在 `runReminderScan` 内被兜住 |
| **双时钟链** | notify 层跟 **core 链**（`coreNow`，判定的都是 core 侧数据）；agent 层（今日简报）跟 `todayIso` 链；`coreInDnd` 未动 |
| Riverpod 覆盖只放**根层** | 生产覆盖仍在 `main.dart` 根层（`storageSessionProvider` 等） |
| **唯一真相源**（派生状态不存副本） | 通知权限态 / 免打扰窗 / 简报开关**一律现读** `settingsStoreProvider` + `settingsPrefsProvider`；落点聚焦走独立 provider（不进 `ChatState`） |
| `material_ui` 独立包 | 新 UI 只用 `material_ui`（`Icons.summarize_outlined` 等） |
| 后台 isolate 隔离 + `@pragma('vm:entry-point')` | `notifyCallbackDispatcher` / `notificationActionBackgroundHandler` 均已标；后台 isolate **不引用主 isolate 单例**（自举存储） |
| 令牌只用 `lib/tokens/` | 新 UI 色值全部走 `tokens.color(...)`；通知小图标为**矢量资源**（无 Dart 色值）；`scan_bare_colors` 0 违规 |
| 文案全部中文 | `notify_copy.dart` + `BriefingCopy` 集中登记 |

---

## 四、文案表（AC 映射）

| # | 位置 | 文案 | AC / 依据 |
| --- | --- | --- | --- |
| 1 | 通知标题（还剩 N 天） | `{物品名} · 还剩 N 天到期` | PRO-AC-01；C-5 契约「{物品名} · 还剩 N 天到期」 |
| 2 | 通知标题（今天到期） | `{物品名} · 今天到期` | proactive §1.2 |
| 3 | 通知标题（已过期） | `{物品名} · 已过期 N 天` | F-06 终局提示 |
| 4 | 通知正文 | `{分类} · 到期日 {YYYY-MM-DD}。点开看详情，或点「知道了」先别提醒。` | proactive §1.2 渠道细则 |
| 5 | 通知正文（终局档） | `{分类} · 到期日 {YYYY-MM-DD}，已过期 N 天。点开看详情。` | PRO-AC-12 / F-06 |
| 6 | 动作按钮 | 「知道了」 | PRO-AC-04 |
| 7 | 应用内提醒卡摘要 | `N 件物品到了提醒的档位` | proactive §1.2「应用内提示」 |
| 8 | 应用内提醒卡引导句 | `点开卡片可以看具体是哪几件，也可以直接说「先别提醒这件」。` | 同上（中性陈述，不催办） |
| 9 | 补报引导句 | `应提醒的 N 件现在补告诉你。`（**中性化**：不写「昨天」——当日失败场景也成立 · S-B6-04） | proactive §1.4；PRO-AC-05 |
| 10 | 一次性权限引导 | `系统通知还没开，到期提醒只能在这里说一声。想开的话，去「设置 → 通知」里打开一下。` | PRO-AC-05（**一次性**） |
| 11 | 拒权披露行（卡内） | `系统通知没开，这次没有发出系统通知；上面的内容是在应用里给你看的。` | proactive §1.4「不谎称已通知」 |
| 12 | 简报引导句（固定模板） | `今天的情况我整理在这儿了，想看哪一块直接说。` | PRO-AC-08/15；PE-1/PE-3 |
| 13 | 简报 · 物品块 | `已过期 N 件 · 即将到期 N 件 · 管理中 N 件` | F9.3 |
| 14 | 简报 · 记账块 | `支出 ¥X.XX · 收入 ¥Y.YY · N 笔` | F9.3（整数分累加） |
| 15 | 简报 · 待办块 | `今日到期 N 项 · 已逾期 N 项` | F9.3 |
| 16 | 简报 · 体重块 | `今日体重 62.5公斤 · 较上次 +0.3公斤` / `上次记录 62.0公斤（2026-11-20）· 今天还没记 · 较上次 -0.5公斤` / `还没有体重记录` | F9.3 / F9.4（**不评价**） |
| 17 | 简报 · 某块读失败 | `读取失败` | PRO-AC-10（**不伪装为 0**） |
| 18 | 落点卡引导句 | `这是你要看的那件物品。` | PRO-AC-03 / AF-6 |
| 19 | 通知渠道名 / 说明 | `到期提醒` / `物品到期前的提醒（含「知道了」快捷动作）` | proactive §1.2（Android 8+ 强制渠道） |

---

## 五、pubspec 变更记录（**仅 §四·8 授权两项**）

| 依赖 | 版本 | 类型 | 理由 |
| --- | --- | --- | --- |
| `timezone` | **0.11.2** | 传递依赖 → **转 direct** | `zonedSchedule` 需要 IANA 时区库；**锁内 0.11.2** = `flutter_local_notifications 23.0.3` 的传递依赖同版本 → **零版本漂移**（授权项之二） |
| `flutter_timezone` | **5.1.1** | **新增** | 取设备本地 IANA 时区名（如 `Asia/Shanghai`）→ 准点排程按本地日计算；2026-11-23 pub.dev latest；要求 Flutter ≥3.22 / Dart ≥3.4（与本工程 Flutter 3.50.1 / Dart ^3.14.0 相容）→ **锁死**（授权项之二） |

`pubspec.lock` 随之变化：`timezone` 由 transitive → direct、`flutter_timezone 5.1.1` + `equatable 3.0.0` 入锁。
**未动**任何其他依赖（`flutter_local_notifications 23.0.3` / `workmanager 0.10.10` 保持原锁）。

---

## 六、测试证据（实现席交付部分）

| 资产 | 用例数 | 结果 |
| --- | --- | --- |
| `test/notify/**`（8 个测试文件 + 1 个替身文件） | **70** | 全绿 |
| `test/agent/briefing_test.dart` + `briefing_persisted_test.dart` | **14** | 全绿 |
| `test/chat/notify_chat_test.dart` + `notify_cold_start_test.dart` + `briefing_render_test.dart` | **11** | 全绿 |
| `test/settings/notify_permission_row_test.dart` | **3** | 全绿 |
| `test/settings/exact_alarm_feedback_test.dart`（fix-attempt-2 · D-B6-07） | **8** | 全绿 |
| **本批新增合计**（含 fix-attempt-1 的 +35、fix-attempt-2 的 +9） | **106** | 全绿 |
| 定向 `flutter test test/notify test/agent test/chat test/settings` | **316**（含既有） | **All tests passed** |
| **全套 `flutter test`**（D-B6-07 门禁要求「全套绿」） | **508** | **All tests passed** |
| 其余目录回归（`test/core_logic test/l1_golden test/storage test/theme test/data_center test/ai test/app_smoke_test.dart`） | **192** | **All tests passed**（本席自查；**全套由主理人串行跑**） |
| `flutter analyze` | — | **No issues found!**（0） |
| `dart run tool/scan_bare_colors.dart` | — | 0 违规（EXIT=0） |
| `dart run tool/check_tokens.dart` | — | 71×2 逐名逐值一致（EXIT=0） |
| `flutter build apk --debug` | — | **EXIT=0**（fix-attempt-1 重建）；`build/app/outputs/flutter-apk/app-debug.apk`（240M；sha256 前 32 位 `a4d760000db70241654c31cc4ed5a420`） |
| `flutter build apk --release`（**fix-attempt-2 · D-B6-06 回归门禁**） | — | **EXIT=0**；`build/app/outputs/flutter-apk/app-release.apk`（58.0MB；sha256 `341db5c665d234a8c95a39afb19fe821c03279aa156f71e491620abab59cf0ce`）；**`aapt2 dump resources … \| grep -c ic_notification` = 1**（修复前 release 无此资源 → **系统通知全链失效**） |

> ⚠️ **未跑全套测试**（按简报 §六：全套由主理人在集成点串行跑）；**未碰 AVD**；**未 git 提交**。

### PRO-AC ↔ 逻辑层用例映射

| AC | 逻辑层用例（实现席交付） |
| --- | --- |
| PRO-AC-01 当日送达 | `alert_orchestrator_test` 前台扫描投递（`delivered`）；`dnd_window_test` 出窗冲刷投递 |
| PRO-AC-02 同档不重复 | `alert_orchestrator_test`「重扫不重发」+「预排即置位 → 到达当天不双发」 |
| PRO-AC-03 点击落点 | `notify_payload_test` 载荷解析；`notify_chat_test` 合成卡片 + 聚焦 + 降级定位最新 |
| PRO-AC-04 动作 ack | `background_ack_test`（ackAt 落库 + 台账保留）；`expiry_cancel_hook_test` |
| PRO-AC-05 拒权降级 | `alert_orchestrator_test` 拒权三态（静默 / 补报 / 一次性引导 / 不再索权）；`notify_chat_test` 补报条目 + 如实披露 |
| PRO-AC-06 免打扰 | `dnd_window_test`（默认/自定义/跨午夜/等值 + 时段内不弹 + 终局不提前 + 出窗冲刷） |
| PRO-AC-07 总开关关闭 | `alert_orchestrator_test`「总开关关闭：通知与补报都不发、档位照常置位」 |
| PRO-AC-08/09 简报 | `briefing_test` F9.3 逐项；`notify_chat_test` 无 key 照常播报 / 同日不重发 |
| PRO-AC-10 损坏块 | `briefing_test`「某块读失败 → 如实标读取失败，其余块照常」 |
| PRO-AC-13 准点授权 | `alert_orchestrator_test`「无准点权限 → 不预排（回落扫描驱动，不报错）」+ 预排即置位 + 对账重排 |
| PRO-AC-14 强停边界 | **设备面**（系统行为）；逻辑面 = 档位去重不补发（`alert_orchestrator_test` 跨档断言） |
| PRO-AC-15 无 key 简报 | `notify_chat_test`「无 key 也照常播报（卡片 + 固定模板引导句）」 |
| AUX-AC-03 / §三·10 | `notify_permission_row_test`（三态如实显示、非静态「查看」） |
| PRO-AC-10（**生产链** · fix-attempt-1） | `briefing_persisted_test`（FakeRawStore 推损坏信封 → 真仓储 → 「读取失败」） |
| PRO-AC-08/15（**渲染级** · fix-attempt-2） | `briefing_render_test`（D-B6-05：泵起真实页面 → 引导句**渲染可见**且**在 ResultCard 内** → 证明走 `pageHint` 通道） |

---

## 七、真机矩阵登记项草稿（**三条 · 按批 8 移交格式预登记**）

| # | 登记项 | 平台/ROM 关注点 | 期望 | 依据 |
| --- | --- | --- | --- | --- |
| 1 | **国产 ROM 自启动管理对后台扫描与开机广播的拦截** | 华为 / 小米 / OPPO / vivo 等：自启动管理 + 电池优化白名单 | workmanager 周期任务（每日 08:05 / 6h 兜底）在被限制时**是否仍被触发**；被拦截时**前台扫描仍兜底**（当日送达不丢） | proactive §6「真机/联调验证」；§三·3 |
| 2 | **电池白名单 / 省电（Doze）对预排准点提醒的影响** |  doze / 应用冻结 / 后台限制 | 预排（`exactAllowWhileIdle`）在白名单内外**准点送达差异**；未授权准点时回落当日送达（不受影响） | proactive §1.2 两档口径；AF-1 |
| 3 | **通知动作按钮「知道了」在国产 ROM 上的表现** | 部分 ROM 折叠/阉割通知动作按钮、通知栏手势 | 动作按钮**可见可点** → 写 ackAt 且**不打开应用**；不可用时降级 = 点通知体进对话执行同语义 | proactive §1.2「动作按钮属标准渠道能力，国产 ROM 表现归真机矩阵」；PRO-AC-04 降级口径 |

---

## 八、遗留与风险（如实登记）

1. **后台 isolate 与主 isolate 的写队列互不可见**（§三·6 已知并发窗口）：动作按钮在后台 isolate 写 `ackAt`
   与主 isolate 的写入**理论上**存在丢更新窗口（罕见）。本批按裁定登记，不做跨 isolate 锁。
   → **测试钉住**「ack 后 `ackAt` 口径正确 / 台账保留」（`background_ack_test`）。
   → **设备面待验**：若后台写不可行，降级 = 动作点击进对话执行同语义（PRO-AC-04 自带降级口径），**请主理人裁定**。
2. **预排 + 强停/关机的丢失窗口**：Android 15 起强停会清除全部 PendingIntent → 预排提醒丢失；
   而「预排即置位」使该档位不再即时补发（**不双发**优先）。此为 PRO-AC-14 明示的系统边界。
   → 应用内「打开即见」在**有预排**时不重复呈现该档（去重位已置），登记为已知取舍。
3. **预排目标时刻是扫描时刻的快照**：免打扰窗 / 定时点变更**不做监听**，靠下一次扫描自愈对账重排
   （cancel + reschedule，**只改投递时刻、不改档位账**）；两次扫描之间存在**旧时刻窗口**（最长一个兜底周期 6h）。
4. **插件 pending 读取不可区分「读失败」与「确实没有」** → 读失败时对账整体跳过（宁可晚点重排，不误撤）。
5. **后台 isolate 里 `canScheduleExact()` 依赖插件通道**：后台引擎无 Activity 上下文 → 读失败即 false
   → 回落扫描驱动（**不报错**、不丢提醒）。
6. **`settingsPrefsProvider` 上移**（`settings_controller.dart` → `settings_store.dart`）：
   为让通知编排层读免打扰时段 / 简报频控而做的**依赖方向调整**（`settings → agent/storage`，不与 `chat_controller` 成环）。
   `settings_controller.dart` 只做**删除**（未加逻辑）；既有设置页测试全绿。
7. **`result_card.dart` 被改动**（简报模块分支 + 底色令牌名分流）：该文件不在简报 §五 的可写清单内，
   但**新增 `CardModule.briefing` 枚举值必然要求消费方补分支**（否则编译不过）→ 记为**编译必需的最小集成改动**；
   底色**复用既有 `accent-planned` / `accent-planned-bg` 令牌**（**未新增令牌**，`lib/tokens/**` 未动）。
8. **`coreInDnd()` 22:00–08:00 硬编码保留**：L1 内层闸比外闸**更严**的时段会多静默一轮终局提示
   （外闸按设置页窗口）→ 登记为口径叠加说明，非缺陷。
9. **设备面未验**：本席**未启动 AVD、未做界面走查**（按简报 §五）→ 全部设备面判定交主理人 / QA 计划执行。
10. **（fix-attempt-1）ack 写失败补偿是尽力而为**：补偿撤位本身也要落盘 → **存储整体不可写时**（损坏态 / IO 持续失败）补偿同样写不进去 → 该次提醒仍可能静默消失（**如实登记**；强停/损坏属 PRO-AC-14 系统边界）。
11. **（fix-attempt-1）预排载荷的内容按「到达当天」的剩余天数生成**（例：预排「3 档」→ 文案「还剩 3 天到期」）→ 若物品在预排后又被改动，通知文案以**预排时刻的档位**为准（取消钩子会撤掉该排程）。
12. **（fix-attempt-1）会话内兜底标志跨重启失效**（进程级内存）→ 偏好写失败的那一次会话结束后，简报 / 引导**可能再重复一次**（罕见且无害；「宁重发」口径不变）。

---

## 九、恢复入口

- 工程根：`/Users/LXH/claude/CC-Helper-Android/cc_helper_app/`
- 新增通知域：`lib/notify/**`（10 个文件）+ `lib/agent/briefing.dart`（实装）
- 集成点：`lib/chat/chat_controller.dart` / `lib/chat/chat_page.dart` / `lib/chat/widgets/result_card.dart` /
  `lib/main.dart` / `lib/settings/{settings_store,settings_controller,settings_page,notification_permission,settings_models}.dart` /
  `lib/agent/{cards,tools/expiry_tools,persisted_data}.dart`
- 测试：`test/notify/**`（8 文件）、`test/agent/briefing_test.dart` + `briefing_persisted_test.dart`、
  `test/chat/notify_chat_test.dart` + `notify_cold_start_test.dart`、
  `test/settings/notify_permission_row_test.dart`
- 资源：`android/app/src/main/res/drawable/ic_notification.xml`（新增）
- 构建产物：`cc_helper_app/build/app/outputs/flutter-apk/app-debug.apk`（EXIT=0；**fix-attempt-1 重建**；sha256 前 32 位 `a4d760000db70241654c31cc4ed5a420`）
- **未提交**（git 工作树可见；提交由主理人收口）

---

## 十、缺陷修复台账（fix-attempt-1 · 2026-11-24）

> 依据：`REVIEW-correct.md`（C-B6-01~12）/ `REVIEW-security.md`（S-B6-01~06）/
> `REVIEW-testing.md`（P1-1~3 / P2-1~5 / P3-1~5）→ 主理人一次性派发的修复清单。
> **纪律**：每条缺陷带**回归测试** + **变异实证**（移除守卫必红）→ 变异记录见 §十·3。
>
> **fix-attempt-2（走查驱动缺陷回流）**见 **§十·6**：D-B6-05（简报引导句设备上不可见）。

### 1. 缺陷修复（计 BUG）

| 编号 | 处置 | 落点 | 回归测试 | 变异 |
| --- | --- | --- | --- | --- |
| **D-B6-01**（P1 · 正确审 P1-3 的实现侧） | **仓储读路径如实失败**：`PersistedRepositoryBase.ensureReadable(moduleKey)`（信封 `readState` 非 ok/empty → 抛；`storage.moduleErrors` 对应模块键非空 → 抛）；账目 / 保质期 / 体重三仓储的读方法逐个接入（对齐 todo 仓储既有做法 `:1003`）。→ 简报损坏块显示「**读取失败**」而非 0（PRO-AC-10 / F9.5） | `lib/agent/persisted_data.dart`（**主理人授权的最小读路径守卫**，带批 6 标注） | `test/agent/briefing_persisted_test.dart`（3 例：账目集合损坏 / 整信封损坏 / 仓储直抛） | **M1 红 3 例** |
| **D-B6-02**（P1 · C-B6-01） | **冲刷路径区分权限三态**：`unknown`（读不出来，瞬态）**保持挂起**（下一窗口再试，**不降级**为 undelivered）；**仅显式 `denied`** 转未送达 + 补报。前台/后台两支同口径 | `lib/notify/alert_orchestrator.dart`（`_Delivery.permissionUnknown` + 冲刷/新到档两处分支） | `test/notify/alert_orchestrator_test.dart`「D-B6-02」组（3 例） | **M2 红 2 例** |
| **D-B6-03**（P1 · C-B6-02） | **对账重排防永久丢失**：① 先用台账 `atMinute` 判是否需要动；② 需要动时**先验新时刻在未来**（到达日新时刻已过 → **不动旧排程**，等扫描路径兜底）；③ 撤旧后重排失败 → **恢复旧时刻重排一次**；仍失败 → **撤销该条 alerted 位**（回落扫描驱动如实补报）→ 绝不停在「已撤 + 已置位 + 无排程」态 | `lib/notify/alert_orchestrator.dart`（`_reconcileScheduled` ① 分支） | 同上「D-B6-03」组（2 例：新时刻已过不动 / 重排失败撤位） | **M3 红 1 例**、**M4 红 1 例** |
| **D-B6-04**（P2 · S-B6-01） | **ack 后台写失败补偿**：`writeAckInBackground` 检查写失败 → `compensateAckFailure`（撤内存里的 `ackAt` + **撤该物品的档位去重位**）→ 下一前台扫描走 fresh 路径**应用内如实补报** | `lib/notify/background_scan.dart` + `lib/notify/alert_bits.dart`（共享撤销口） | `test/notify/background_ack_test.dart`（+1 例） | **M5 红 1 例** |
| **C-B6-03**（P2） | **后台阈值走与前台同一闭集校验**：提公共 `resolveExpiryThreshold()`（脏值 → 默认 7）；后台运行时设置抽纯函数 `buildBackgroundRuntimeSettings` | `lib/settings/settings_models.dart` + `lib/settings/settings_store.dart` + `lib/notify/background_scan.dart` | `test/notify/background_settings_test.dart`（4 例） | **M6 红 1 例** |
| **C-B6-04**（P2） | **收养分支校验一致性**：档位必须等于物品**当前下一个未来档位**，且 `days ≥ 1`；不一致 → **按失效取消**（不让改期后的旧通知合法化弹过期内容） | `lib/notify/alert_orchestrator.dart`（② 分支） | `test/notify/alert_orchestrator_test.dart`「C-B6-04」组（2 例：不一致取消 / 一致收养） | **M7 红 1 例** |
| **C-B6-05**（P2） | **频控标志会话内兜底**：简报频控（`_briefingSentDate`）与引导 / 索权标志（`NotifySessionMemory`）在**偏好写失败**时仍生效 → 同一进程内不重发简报 / 不重复引导；跨重启重发罕见 → 登记 | `lib/chat/chat_controller.dart` + `lib/notify/notify_prefs.dart`（`NotifySessionMemory`） | `test/chat/notify_chat_test.dart`（偏好写失败 → 同会话不重发） | **M8 红 1 例** |
| **C-B6-06**（P2） | **冷启动落点时序**：订阅照旧（不丢响应），但**处理延后到 `initHistory` 完成之后**（`_pendingPayloads` 暂存）→ 有卡必有滚动定位 + 高亮 | `lib/chat/chat_page.dart`（`_drainPendingPayloads`） | `test/chat/notify_cold_start_test.dart`（顺序探针 + 卡片在场 + 聚焦 + 高亮描边） | **M9 红 1 例** |

### 2. 顺手修（不计 BUG）+ 补测（按测试审闭合要求）

| 编号 | 处置 | 回归测试 | 变异 |
| --- | --- | --- | --- |
| S-B6-02 | 引导标志门**区分 unknown**（unknown 不置 `guideShown`） | 「D-B6-02」组第 3 例 | **M10 红 1 例** |
| S-B6-03 | 设置页「准时提醒」行**三态**（null = 「状态未知」）→ 抽纯函数 `exactAlarmLabel(bool?)` | `test/settings/notify_permission_row_test.dart`（+2 例） | **M11 红 1 例** |
| S-B6-04 | 补报文案**中性化**：「应提醒的 N 件现在补告诉你。」（去掉「昨天」断言） | `test/notify/notify_copy_test.dart` + `test/chat/notify_chat_test.dart` | **M12 红 1 例** |
| 顺手修 12 | **actionId 校验**（只认 'ack'）+ **dismissed 响应过滤** | `test/notify/notification_response_test.dart`（4 例） | **M13 红 2 例**、**M14 红 1 例** |
| 交付文档勘误 | 取消钩子「四处」→ **实为五处**（update / delete / ack 单件 / ack 全部 / handle）——本文 §一 已按五处计 | — | — |
| P1-1 | fake 加 `permissionAgnostic`（拆掉 fake 自己的权限闸）→ **编排层拒权闸**有钉子；补「拒权 × 免打扰挂起 → 出窗冲刷」前台/后台两支 | 「P1-1」组（3 例） | **M15 红 3 例** |
| P1-2 | `NotifyCopy.titleForDays` **三分支直测**（期望值照 proactive §1.2 手写）+ `shown` 标题断言 `contains('还剩 3 天')` | `test/notify/notify_copy_test.dart`（7 例） | **M16 红 1 例** |
| P2-1 | `notify_chat_test` 7 例补 `storageSessionProvider.overrideWithValue`（**每用例独立会话**；消除 L1 全局库时序侥幸） | 全部 9 例 | — |
| P2-2 | **正向终局一次**编排层用例（ack 物品过期 → 出窗 `scanAll` → 恰一条含物品名 → `handledAt` → 重扫零新增） | 「补测 · P2-2」组（1 例） | — |
| P2-3a / P3-2 | **死接口 `cancelItem` 删除**（生产编排层从不调用；fake 的 `-1` 假行为一并删） | `lib/notify/notify_gateway.dart` / `notification_service.dart` / `notify_fakes.dart` | — |
| P2-4 | **换日再发**生产链用例（`briefingSentDate` 改昨日 → 新简报出现） | `test/chat/notify_chat_test.dart`（1 例） | — |
| P3-1 | 简报用例补 `scripted.callCount == 0`（**不调 LLM**） | `test/chat/notify_chat_test.dart` | — |
| P3-3 | `markSent` 写失败用例（偏好写失败 → 同会话不重发；**「宁重发」口径不变**但同会话不刷屏） | `test/chat/notify_chat_test.dart`（1 例） | — |
| P3-4 | 落点卡补**剩余天数值**断言（`contains('2 天')`） | `test/chat/notify_chat_test.dart` | — |

### 3. 变异实证记录（**移除守卫必红**；16 次全部红）

| # | 变异（移除 / 篡改的守卫） | 结果 | 钉住它的用例 |
| --- | --- | --- | --- |
| M1 | 删 `PersistedLedgerRepository.list` 的 `ensureReadable` | **红 3** | 简报生产链损坏块 |
| M2 | `unknown` 改判为 `permissionDenied` | **红 2** | D-B6-02 三例 |
| M3 | 删「新时刻必须在未来」判定 | **红 1** | D-B6-03a |
| M4 | 删「恢复旧时刻 / 撤位」兜底 | **红 1** | D-B6-03b |
| M5 | 删 `compensateAckFailure` 的撤位 | **红 1** | D-B6-04 |
| M6 | 后台阈值改直读原始值 | **红 1** | C-B6-03 |
| M7 | 删收养分支的档位一致性校验 | **红 1** | C-B6-04 |
| M8 | 删简报频控的会话内兜底 | **红 1** | C-B6-05 |
| M9 | 删落点处理的「历史装载完成后再处理」闸 | **红 1** | C-B6-06（顺序探针） |
| M10 | 引导门改 `!= allowed`（unknown 也烧标志） | **红 1** | S-B6-02 |
| M11 | `exactAlarmLabel` 去掉 null 三态 | **红 1** | S-B6-03 |
| M12 | 补报文案改回「昨天应提醒的 N 件…」 | **红 1** | S-B6-04 |
| M13 | `isAckActionResponse` 恒真 | **红 2** | 顺手修 12a |
| M14 | 删收件箱的 dismissed 过滤 | **红 1** | 顺手修 12b |
| M15 | 删编排层的拒权守卫 | **红 3** | P1-1 |
| M16 | 通知标题口径改写（「快到期了，剩余 N 天」） | **红 1** | P1-2 |
| M17 | 删 `briefingCard()` 的 `pageHint`（fix-attempt-2 · D-B6-05） | **红 1** | 渲染级用例（`briefing_render_test`） |
| M18 | `exactAlarmFeedback` 的 `returnedWithoutGrant` 退回旧兜底文案 + 危险色（fix-attempt-2 · D-B6-07） | **红 2** | 逻辑层 + 渲染级「未授权返回」 |
| M19 | `exactAlarmJumpResultOf(false)` 判成 `failed`（**语义错位复现** · D-B6-07） | **红 1** | 「插件回的 bool → 三态」 |
| M20 | 设置页 `_openExactAlarmSettings` 退回旧语义（false → 「跳不过去」+ 危险色） | **红 2** | 渲染级「有授权返回」/「未授权返回」 |

> **还原自证**：变异脚本逐个备份 / 改写 / 跑定向 / 还原；收尾 `git status` 无残留
> （`*.bak_mut` 0 个）、`flutter analyze` 0、`flutter test` 307 绿。
> **fix-attempt-2 追加**：M17 同样「备份 → 改写 → 跑定向（红）→ 还原（绿）」，
> 收尾无残留；定向绿数由 307 → **308**。

### 4. 修复过程中**发现并修掉的实缺陷**（原三审未列）

| # | 缺陷 | 后果 | 处置 |
| --- | --- | --- | --- |
| X-01 | **预排通知的 id 用错了档位**（用「当前最紧迫档」而不是「预排的未来档位」）→ 通知 id 与预排台账登记的 id **不一致** | 自愈对账每趟都判「缺失」→ 反复 cancel + 重排（churn），且取消按错 id | `alert_orchestrator._payloadOf/_rebuildPayload` 支持 `bucketOverride` / `daysOverride`；预排与对账一律用**预排那一档**（id 与台账一致；文案用**到达当天**的剩余天数） |
| X-02 | 测试隔离缺口：`NotifySessionMemory` 是**进程级全局** → 跨用例串味（曾让 S-B6-02 的变异不红） | 变异实证失真 | 编排层测试加 `tearDown(NotifySessionMemory.reset)` |

### 5. 登记不修（**遗留区**，按主理人指示）

| 项 | 理由 |
| --- | --- |
| **P2-5 双时钟半钉**（notify 层注入 clock vs L1 真实墙钟） | 批 8 循 `coreNow` 钉法统一处理 |
| **P3-5** 权限行测试依赖「单测环境平台通道必 MissingPlugin」的环境耦合；allowed / denied 两态无 widget 级验证 | 登记；真机面由 QA 覆盖 |
| **S-B6-05** 「清空全部数据」不清通知域轻偏好 | 已核**自愈**（对账 / 冲刷路径 `_rebuildPayload` 返回 null 即撤条目）；偏好残留与既有轻偏好一致 |
| **S-B6-06** 新增轻偏好随 Android 自动备份上云 | 与既有口径一致（业务信封本就保留备份；AF-3 只要求排密钥）；信息量远小于已在备份中的信封本体 |
| **标题 `split('·')` 反解**（C-B6-10） | 展示层瑕疵；卡片 rows 的 payload id 不受影响；登记 |
| **取消钩子「先 cancel 后撤位」中间窗**（C-B6-12） | 低概率窗口（进程死在两步之间 → 通知还在 + 位还在）；登记 |

### 6. fix-attempt-2 · **走查驱动缺陷回流**（2026-11-24）

> 依据：设备走查 TC-B6-101（release `1be860e1`，emulator-5554）——
> **简报卡片展开态语义树与目验均无引导句**「今天的情况我整理在这儿了，想看哪一块直接说。」
> 缺陷档案：`docs/testing/defects/D-B6-05-briefing-guidance-invisible.md`。
> **根因（主理人双通道核实）**：引导句只写进 `entry.text`（模型层），
> 而卡片条目在流里**只画卡片、不画气泡文本**（`chat_page`：`entry.card != null`
> → 不渲染 `entry.text`）→ **零呈现通道**；提醒卡 / 落点卡的引导句经
> `pageHint` 可见，而 `briefingCard()` **没设 pageHint**。
> **测试盲区**：原用例只断言 `entry.text`（模型层）→ **逻辑绿 / 设备瞎**
> （与 REVIEW-testing P1 系列「模型断言 ≠ 呈现断言」同型）。

| 编号 | 处置 | 落点 | 回归测试 | 变异 |
| --- | --- | --- | --- | --- |
| **D-B6-05**（P2 · 走查驱动） | **引导句改走 pageHint 通道**（与提醒卡 / 落点卡同通道）：`briefingCard()` 补 `pageHint: briefing.guidance` → `result_card` 渲染出该行。**渲染层未动**（`result_card` / `chat_page` 均不改） | `lib/agent/briefing.dart`（`briefingCard()`；带「批 6 / client-notify-b6 · fix-attempt-2」标注） | **渲染级**：`test/chat/briefing_render_test.dart`（1 例：泵起真实页面 → 断言引导句**在渲染树里可见** + **在 `ResultCard` 之内**（证明来自 `card.pageHint`）+ `entry.text` 仍保留引导句 + 引导句**入历史**）；**模型级**：`test/chat/notify_chat_test.dart` 简报用例补 `card.pageHint` 断言 | **M17 红 1 例**（删 `pageHint` → 渲染级用例红） |

> **口径未动**：`entry.text` **仍保留**引导句（卡片不落历史、文本入历史 —— 这条链是对的，
> 未改）；本次只**补**呈现通道（同一句在卡片里以 pageHint 呈现）。

#### D-B6-06（**P1 · 走查驱动** · release 资源优化剥离通知小图标 → 系统通知全链失效）

> 依据：设备走查 TC-B6-103（release `1be860e1`，emulator-5554）—— 物品「测A牛奶」
> 前台扫描后**无系统通知**，对话流出现补报卡「应提醒的 1 件现在补告诉你」，
> `dumpsys notification` **无 `expiry_reminder` 渠道**。
> 缺陷档案：`docs/testing/defects/D-B6-06-release-notification-icon-stripped.md`。
> **根因（主理人 APK 双源对照）**：图标仅被 **Dart 字符串**按名引用
> （`AndroidInitializationSettings` / `AndroidNotificationDetails.icon`）→ 静态引用图看不见；
> Flutter Gradle 插件对 release 设 `isMinifyEnabled + isShrinkResources`
> → 资源被删 → 原生 `isValidDrawableResource('ic_notification')` 失败 → `initialize()`
> 整体 false（渠道从未建立）→ 每次 `show()` 抛 INVALID_ICON → 全链失效。
> ⚠️ **debug 构建不跑资源优化** → 既有门禁（`flutter build apk --debug` EXIT=0）与
> 三审静态审**不可能**抓到该缺陷。

| 编号 | 处置 | 落点 | 回归证据 | 变异 |
| --- | --- | --- | --- | --- |
| **D-B6-06**（P1 · 走查驱动） | **AGP 官方「运行期按名引用资源」的 keep 通道**：新增 `res/raw/keep.xml` → `tools:keep="@drawable/ic_notification"`（不被资源优化删除）；**并加 `tools:keepnames`**（插件是 `getIdentifier(name,"drawable",pkg)` 按名取 → 名被折叠同样取不到）。**Gradle / Manifest 未动** | `android/app/src/main/res/raw/keep.xml`（**新增**，主理人裁定授权的 res 域延伸） | **release 构建实证**（见下方「release 资源回归证据」）：`aapt2 dump resources app-release.apk \| grep -c ic_notification` = **1** | 不适用（**资源层缺陷**：无 Dart 逻辑可变异 → 以**构建产物比对**作回归证据） |

**release 资源回归证据（fix-attempt-2 · 本席本地构建）**

```
$ flutter build apk --release                       → ✓ Built build/app/outputs/flutter-apk/app-release.apk (58.0MB)
$ ~/Library/Android/sdk/build-tools/37.0.0/aapt2 dump resources \
      build/app/outputs/flutter-apk/app-release.apk | grep -c ic_notification
1
$ ~/Library/Android/sdk/build-tools/37.0.0/aapt2 dump resources \
      build/app/outputs/flutter-apk/app-release.apk | grep -n ic_notification
683:    resource 0x7f070065 drawable/ic_notification
      () (file) res/vO.xml type=XML
```

- 修复前（主理人 release `1be860e1`）：`aapt2 dump resources` **无** `drawable/ic_notification`
  → 修复后：**1**（且**资源名原样保留**，未被折叠 → `getIdentifier` 可取）。
- 本次 release APK：`build/app/outputs/flutter-apk/app-release.apk`（58.0MB）；
  sha256 = `341db5c665d234a8c95a39afb19fe821c03279aa156f71e491620abab59cf0ce`。
- ⚠️ **未装 AVD**：复验（重装 → `pm clear` 全新态 → TC-B6-101 → 103 顺序跑）由主理人执行。

#### D-B6-07（P3 · 走查驱动）准点授权跳转**成功**却误报「跳不过去」

> 依据：设备走查 TC-B6-304（release `341db5c6`，emulator-5554）—— 点「准时提醒」行
> **成功落**系统「Alarms & reminders」页（证据 44-tc304-system-alarms-page.png），
> 返回后行下方出现红色兜底「本机暂时跳不过去，请手动到『设置 → 应用 → 特殊权限 →
> 闹钟和提醒』里允许。」（证据 45-tc304-row-after-back.png）—— **跳转明明成功**。
> 缺陷档案：`docs/testing/defects/D-B6-07-exact-alarm-jump-false-failure-copy.md`。
> **根因（已核插件源码 `FlutterLocalNotificationsPlugin.java`）**：
> `requestExactAlarmsPermission` 的返回 bool = **返回时的授权现状**
> （`onActivityResult` → `alarmManager.canScheduleExactAlarms()`），**不是导航成败**
> → 「跳过去了但没授权就返回」（引导跳转最常见的路径）必然 false，而**导航事实上成功**
> → 旧代码 `opened ? '已跳到系统授权页。' : manualPathHint` + `_feedbackDanger=true`
> **必然误报红色失败**。

| 编号 | 处置 | 落点 | 回归测试 | 变异 |
| --- | --- | --- | --- | --- |
| **D-B6-07**（P3 · 走查驱动） | ① **三态如实**：新增 `ExactAlarmJumpResult{granted / returnedWithoutGrant / failed}`（`granted`=返回时已授权；`returnedWithoutGrant`=**跳了、回来了、没授权**（导航成功）；`failed`=**真跳不动**（平台通道不可用 / 跳转抛错））；② **文案按态给**：`granted`→「已授权准点提醒，到点会准点送达。」；**`returnedWithoutGrant` → 中性如实**「还没授权就回来了。要准点送达，在那一页打开「允许设置闹钟和提醒」；不去也行，未授权仍按当日送达。」且**不走危险色**；`failed` → 手动路径说明 + 危险色（**只有真失败才报红**，OV-2）；③ **同族核对**：`_openNotificationSettings` 的 `openAppNotificationSettings` 返回 bool = **导航成败**（`resolveActivity` 为空 / 抛错才 false）→ **不是**同型错位 → **原文案保留**（已在代码注释留证）；④ 新增**可注入动作口** `NotificationActions` + `notificationActionsProvider`（真机走插件；测试注入 → 分支可控） | `lib/settings/notification_permission.dart`（三态枚举 / 纯映射 `exactAlarmJumpResultOf` / 反馈映射 `exactAlarmFeedback` / 动作口 + provider / 三条文案）；`lib/settings/settings_page.dart`（`_openExactAlarmSettings` 改走三态 + 反馈映射；`_openNotificationSettings` 改走动作口） | `test/settings/exact_alarm_feedback_test.dart`（**8 例**：逻辑层 5 —— 三态文案/危险色、**插件 bool → 三态**（false ≠ 跳不动）、平台不可用 → failed；渲染层 3 —— **有授权返回** / **未授权返回**（中性文案 + 非危险色 + 反馈贴在行下）/ **没跳成**（手动路径 + 危险色）） | **M18 红 2 例**（文案映射退回旧兜底）、**M19 红 1 例**（插件 false 判成 failed）、**M20 红 2 例**（设置页退回旧语义） |

---
