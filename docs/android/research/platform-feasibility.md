# Android 改造 · 高风险平台能力前置可行性查证报告（P1）

> 任务：android-platform-research-1（fused-android-architect）· 2026-11-21
> 性质：**平台事实查证，非技术选型**。uni-app/Flutter/原生对比留给第三阶段选型报告；涉及栈差异处仅简短注记。
> 输入基线：commit `0526acc` 工作区；[WORKING-CONTEXT](../WORKING-CONTEXT.md) A-C01；[暂缓方案存档摸底事实](../history/2026-11-21-deferred-plan-archive.md)；AD-001~AD-004。
> 业务锚点（2026-11-21 本仓核查；纯逻辑文件已归档）：`cc_helper_app/tool/l1_golden/source/utils/alerts.js`（纯函数扫描+`alerted` 去重位，幂等）、`cc_helper_app/tool/l1_golden/source/utils/ai.js`（MiniMax 直连、密钥独立 storage key、DoD 98 边界）、`cc_helper_app/tool/l1_golden/source/utils/storage-runtime.js`（4 个 raw IO 唯一存储适配点）、`cc_helper_app/tool/l1_golden/source/utils/storage.js:832`（`exportBackup` 12 键 JSON 契约）。页面触发点 `pages/home/index.js:128` / `pages/alert/index.js:80` 是当时核查记录；页面源码未纳入兼容快照。

## 查证方法与环境声明

- developer.android.com 本机网络不可直连；经 Google 官方中国镜像 **developer.android.google.cn**（内容同源）逐页核对原文，本文引用仍给 developer.android.com 规范链接，核对日期 2026-11-21。
- MiniMax 官方文档：国际站 platform.minimax.io（服务端渲染，已核对原文）；国内站 platform.minimaxi.com 为客户端渲染 SPA，**无法直接抽取原文**（下文如实标注）。
- 微信开放文档、uni-app(DCloud) 文档已直连核对。
- 查不到确切口径的一律标 **未核实**，不做推断冒充事实；推论单独标注「推论」。

---

## 1. 本地通知与精确触发

**一句话结论：可行，无平台阻断；但「精确到点」在 targetSdk 31+ 受 `SCHEDULE_EXACT_ALARM` 特殊权限约束，Android 14 起新装默认拒绝——需求侧必须按「当日送达（默认）/ 准点（需用户授权）」两档写 AC。**

### 1.1 通知权限与渠道（POST_NOTIFICATIONS / Channels）

事实与版本条件：

- Android 13（API 33）起，`POST_NOTIFICATIONS` 为**运行时权限**；新装 App 通知默认关，须请求并获用户同意后才能发（官方原话 "your app's notifications are off by default"）。target ≤12L（API 32）的 App 由系统在首次启动 Activity/建渠道时自动弹权限框。
- 用户选「不允许」→ 除豁免（媒体会话、来电等）外**所有渠道被阻止**，等价于用户在系统设置里关掉全部通知。
- Android 8.0（API 26）起**所有通知必须挂渠道**；target ≥26 且无渠道的通知不展示。
- 依据：[Notification runtime permission](https://developer.android.com/develop/ui/views/notifications/notification-permission) · [Notification channels](https://developer.android.com/training/notify-user/channels)

### 1.2 AlarmManager 精确触发与权限链

事实与版本条件：

- targetSdk 31（Android 12）+ 调用精确闹钟（`setExact` / `setExactAndAllowWhileIdle` / `setAlarmClock`）**必须声明** `SCHEDULE_EXACT_ALARM`（或 target 33+ 改声明 `USE_EXACT_ALARM`），否则 `SecurityException`。依据：[Schedule alarms](https://developer.android.com/develop/background-work/services/alarms/schedule)、[AlarmManager 参考](https://developer.android.com/reference/android/app/AlarmManager)（setAlarmClock 条目原话 "apps targeting SDK level 31 or higher need to request the SCHEDULE_EXACT_ALARM permission to use this API"）。
- **Android 14 起默认拒绝**：`SCHEDULE_EXACT_ALARM` 不再预授予新装的 target 33+ App（官方："Starting in Android 14, the SCHEDULE_EXACT_ALARM permission is no longer being pre-granted to most newly installed apps targeting Android 13 and higher — the permission is denied by default"）。需要用 `canScheduleExactAlarms()` 检查，并用 `ACTION_REQUEST_SCHEDULE_EXACT_ALARM` 引导用户去「闹钟和提醒」特殊权限页授权。依据：[Android 14 behavior changes (all apps)](https://developer.android.com/about/versions/14/behavior-changes-all)。
- `USE_EXACT_ALARM`：自动授予、不可撤销，但限定闹钟/日历类用例且受 Play 政策约束；本仓不发布 Play，声明本身在侧载安装时即生效，但按官方口径仍只应留给「核心功能就是闹钟」的 App。
- 权限被撤销时：**App 停止、未来所有精确闹钟被取消**（官方明说）。
- 三档精确 API 边界：
  - `setExactAndAllowWhileIdle()`：近精确、省电措施生效时也触发；**Doze 内每 App 每 9 分钟最多 1 次**（见 1.4）。
  - `setAlarmClock()`：系统「绝不调整投递时间、必要时退出低电模式提前准备」，最重最准（闹钟级 UX，系统会在状态栏预告下次闹钟），电池代价高，官方仅推荐给闹钟类场景；**同样要求 SCHEDULE_EXACT_ALARM（target 31+）**；允许后台拉起前台服务。
  - 不精确档：`set()` / `setAndAllowWhileIdle()`——target 12+ 系统**在 1 小时内**投递（无省电限制时）；target 12+ 时间窗闹钟最小窗 10 分钟。
- 依据：[Schedule alarms](https://developer.android.com/develop/background-work/services/alarms/schedule)（各方法排序、权限表、默认拒绝段）、[AlarmManager](https://developer.android.com/reference/android/app/AlarmManager)。

### 1.3 WorkManager 能否替代「精确到点」

事实：`PeriodicWorkRequest` **最小周期 15 分钟**（官方 "Periodic work has a minimum interval of 15 minutes"），且明示周期工作接受「因省电优化与 Doze 导致的不精确」；官方原话："If you need to schedule work that happens exactly at a certain time or only during a specific time window, you should consider using OneTimeWorkRequests"。WorkManager 任务**跨 App 重启与设备重启持久**（"persist across app restarts and device reboots"）。依据：[PeriodicWorkRequest 参考](https://developer.android.com/reference/androidx/work/PeriodicWorkRequest) · [WorkManager 概览](https://developer.android.com/develop/background-work/background-tasks/persistent)。
→ **结论：对「到点（分钟级）」不够用；对「当天扫一遍」够用但可能漂移（Doze 推迟 + 周期不准点）。**

### 1.4 Doze 与投递边界

事实（[Doze 和 App Standby](https://developer.android.com/training/monitoring-device-state/doze-standby)）：

- Doze 中：挂起网络、忽略 wakelock、推迟**标准闹钟**（含 `setExact()`）、JobScheduler 不跑（**WorkManager 内部即 JobScheduler，故同样不跑**）、sync 不跑；周期性开「维护窗口」批量放行。
- 例外：`setAndAllowWhileIdle()` / `setExactAndAllowWhileIdle()` 可在 Doze 内触发，但**「Neither ... can fire alarms more than once per nine minutes, per app」**；`setAlarmClock()` 正常触发，且系统在其触发前短暂退出 Doze。

### 1.5 App 被杀后闹钟是否仍触发

事实：

- 闹钟由**系统持有**；触发时系统广播并「automatically starting the target application if it is not already running」——进程被系统回收**不影响**闹钟（[AlarmManager 类文档](https://developer.android.com/reference/android/app/AlarmManager)）。
- 划掉最近任务（swipe away）只是进程死亡，不进入 stopped state → 闹钟保留（**推论**：由上述类文档语义直接推得，官方无逐字直述，后续真机验证）。
- **强制停止（force-stop）**：App 进入 stopped state，收不到广播；**Android 15 起（all apps）进入 stopped state 时系统取消全部 PendingIntent（含闹钟），直到用户再次打开 App**，届时补发 `ACTION_BOOT_COMPLETED` 供重注册（[Android 15 behavior changes (all apps)](https://developer.android.com/about/versions/15/behavior-changes-all)）。
- **设备重启**：默认所有闹钟清除，需 `RECEIVE_BOOT_COMPLETED` 权限 + 开机广播重注册（官方："By default, all alarms are canceled when a device shuts down"；且开机广播「only works if the app has already been launched by the user at least once」，[Schedule alarms → Start an alarm when the device restarts](https://developer.android.com/develop/background-work/services/alarms/schedule)、[Intent.ACTION_BOOT_COMPLETED](https://developer.android.com/reference/android/content/Intent)）。
- 通知点击打开页面：用指向 Activity 的 PendingIntent（系统代发属后台启动例外）；闹钟广播接收器里**不要**直接 `startActivity`——Android 10（API 29）起限制后台启动 Activity（[Background activity launches](https://developer.android.com/guide/components/activities/background-starts)）。

### 1.6 v1 推荐口径（建议，供需求稿与选型参考）

业务先决事实：提醒是**档位区间制**（剩余天数 ≤ 档位值即触发，`alerts.js` `reachedBuckets`），去重位持久化、跨档不补发 → **「当天送达」即满足业务，「分钟级准点」不是必需**。据此：

- v1 基线：**通知渠道 + POST_NOTIFICATIONS 运行时请求 + 每日定时闹钟扫描**（`setExactAndAllowWhileIdle` 首选；`canScheduleExactAlarms()==false` 时降级 `setAndAllowWhileIdle`，官方保证 target 12+ 1 小时内投递）+ **前台打开时扫描**（沿用现有 `scanAll` 语义）+ **WorkManager 周扫兜底**（≥15 分钟、容忍漂移）。
- `SCHEDULE_EXACT_ALARM` 按「可选增强」处理：设置页提供「准时提醒（去系统授权）」入口；未授权不影响当日送达语义（漂移 ≤1h）。
- `setAlarmClock` 留给后续版本「用户点名的准点提醒/强提醒」；全屏通知（FSI）在 Android 14+ 仅限通话/闹钟类 App 默认可用（[Android 14 behavior changes](https://developer.android.com/about/versions/14/behavior-changes-14)），v1 不用。
- 栈注记：原生直接 API；uni-app 精确闹钟需 plus.android 桥接 AlarmManager（本地通知 `uni.createPushMessage` 仅 App 端，[DCloud 文档](https://uniapp.dcloud.net.cn/api/plugins/push.html)）；Flutter 经 flutter_local_notifications/workmanager 插件。

**未核实**：uni-app 桥接层调用精确闹钟在国产 ROM 上的实际表现（属第三阶段选型实测项）；各 ROM「电池优化白名单」厂商行为（Android 官方文档不覆盖，需真机矩阵）。

---

## 2. LLM 直连（MiniMax OpenAI 兼容 · tool_calls 循环 · 流式 SSE）

**一句话结论：可行，无平台阻断——Android 原生对 HTTPS 任意域名直连没有小程序式域名白名单机制；MiniMax OpenAI 兼容端点支持 tools/tool_calls 与流式分块返回（国际站官方文档已核原文），密钥本地存储沿用本仓 DoD 98 边界即可，但注意 EncryptedSharedPreferences 已被官方弃用。**

### 2.1 端点与能力（官方文档核对）

- `POST /v1/chat/completions`，OpenAI Chat Completions 兼容端点，官方明示 "supports streaming and non-streaming"（`stream` boolean 默认 false，true 时按块返回，另有 `stream_options`）。
- `tools`（object[]，"Tool definition list. Function tools are supported."）+ assistant 消息中的 `tool_calls`（`id` / `type:"function"` / `function.name` / `function.arguments`）→ **agent 工具循环可用原生 function calling**，与本仓现有「文本→JSON 抽取 + 规则兜底」并存。
- 示例模型即含 `MiniMax-M3.1-Flash`（与本仓 `ai.js` 在用模型一致）。
- 依据（国际站，已核原文）：[Create Chat Completion (OpenAI Chat Completions API)](https://platform.minimax.io/docs/api-reference/text-chat-openai)。
- **未核实（国内站原文）**：本仓 `ai.js` 用的国内域名 `api.minimaxi.com/v1` 对应平台文档 platform.minimaxi.com 为 SPA 无法抽取原文；国内域名上 **SSE 流式 + tool_calls 的逐字段行为本次未核**（本仓实测跑通的是国内域名非流式 JSON 抽取链路；上一会话存档记录曾核过官方 ChatCompletion 文档的 tool_calls）。开发期需用真实 key 小样本联调核验一次。

### 2.2 网络与 cleartext 约束

事实：Android 9（API 28）起 cleartext（HTTP 明文）**默认禁用**，需 Network Security Config 显式 opt-in（[Network security configuration](https://developer.android.com/privacy-and-security/security-config)）。MiniMax 全部端点为 HTTPS → 无冲突；App 内不需要任何明文放行配置。Android 侧没有「request 合法域名」白名单（对比：小程序须在后台配置 `https://api.minimaxi.com`，`ai.js` §14.5 实测教训在 Android 不复现）。

### 2.3 API key 本地安全存储口径

事实：

- App 沙箱：内部存储私有（其他 App 不可访问，卸载即删；[Data and file storage overview](https://developer.android.com/training/data-storage)）——「存在设备本地」的底线由沙箱保证。
- **`EncryptedSharedPreferences` 已在 androidx.security:security-crypto 1.1.0 弃用**，官方替换建议为普通 `SharedPreferences`（[参考页](https://developer.android.com/reference/androidx/security/crypto/EncryptedSharedPreferences) 原话 "This class is deprecated. Use android.content.SharedPreferences instead."）；更高密钥安全要求用 **Android Keystore**（[Cryptography 指南](https://developer.android.com/privacy-and-security/cryptography)："If your app requires greater key security, use the Android Keystore system"）。
- 该参考页同时警告：加密偏好文件**不得进 Auto Backup**（恢复后密钥不在），需用 backup rules 排除——对任何 at-rest 加密方案同样适用。
- 口径建议（与 DoD 98 对齐）：key 存独立私有文件/KV（不并入业务 DB、不进导出/日志/埋点，沿用 `ai.js` 现边界）；校验 `sk-` 前缀、掩码回显（`maskKey` 语义照搬）；如做 at-rest 加密用 Keystore 包密钥方案而非已弃用的 EncryptedSharedPreferences；密钥文件排除出系统自动备份。
- 用户自带 key 模式：输入框明文仅输入时可见、保存后只显掩码、切换 key 时清旧值——均为 UI/存储约定，平台无限制。栈注记：Flutter/uni-app 侧对应为各平台安全存储插件（flutter_secure_storage 等，选型期评估），原生用上述 API。

---

## 3. 对话为主界面的平台要点（仅事实与边界）

**一句话结论：无阻断项；要点是 IME/inset 适配（Android 15 起强制 edge-to-edge）与长列表虚拟化，语音 TTS/STT 均有平台 API 但离线可用性依设备/引擎而定，不构成可承诺的基线。**

- **软键盘/IME**：`windowSoftInputMode="adjustResize"` 是官方处理「底部有输入控件」的机制（[Handle keyboard input / visibility](https://developer.android.com/develop/ui/views/touch-and-input/keyboard-input/visibility)，原话 "Specifying 'adjustResize' is important if your UI includes controls that the user needs to access while the keyboard is shown"）。**Android 15（target 35）起 edge-to-edge 强制启用**：状态栏/导航栏透明、内容绘制到边，必须自行处理 insets，否则 UI 被遮挡（官方标注 breaking change；[Android 15 behavior changes](https://developer.android.com/about/versions/15/behavior-changes-15)）。→ 对话页「输入框不被键盘遮挡」是必做适配工作量，不是可选项。
- **长消息列表（万条级）**：官方列表组件即按虚拟化/复用设计（RecyclerView："makes it easy to efficiently display large sets of data ... recycles those individual elements"，[Create dynamic lists with RecyclerView](https://developer.android.com/develop/ui/views/layout/recyclerview)；Compose LazyColumn 同理）。万条消息级数据量对平台无阻断；实际性能取决于实现（分页加载、diff 更新），**未做实测**（属实现阶段验证项）。
- **TTS（文字转语音）**：`android.speech.tts.TextToSpeech` 为平台 API，**依赖设备上安装的 TTS 引擎**（构造时可指定 engine）；target Android 11+ 需在 manifest `<queries>` 声明 `TTS_SERVICE`（[TextToSpeech 参考](https://developer.android.com/reference/android/speech/tts/TextToSpeech)）。离线朗读取决于引擎及其已下载数据（**设备相关，未逐引擎核实**）。
- **STT（语音转文字）**：`SpeechRecognizer`（API 8+）需 `RECORD_AUDIO` 权限；官方明示实现「likely to stream audio to remote servers」即在线识别是常态（[SpeechRecognizer 参考](https://developer.android.com/reference/android/speech/SpeechRecognizer)）。**端侧识别**：API 31+ 新增 `createOnDeviceSpeechRecognizer()` + `isOnDeviceRecognitionAvailable()`，可用性**依设备而定**，不保证存在。target Android 11+ 需 `<queries>` 声明语音识别服务。**「Android 13+ 内置识别」的说法在平台 API 层面无统一承诺**（Gboard 语音输入等属设备/输入法实现）——**未核实为平台保证**，只能按「API 31+ 端侧接口 + 设备可用性探测」口径写需求。语音输入若入 v1 范围，须写明 RECORD_AUDIO 权限请求与「文本输入兜底」降级路径。
- 栈注记：uni-app 无对应 STT/TTS 专属 uni API（需 plus 桥或原生插件）；Flutter 有 speech_to_text/flutter_tts 插件（选型期评估）。对话 UI 本身三栈均有成熟方案，不构成可行性差异。

---

## 4. 提醒扫描触发时机（前台 / 开机 / 闹钟点 / 周扫组合）

**一句话结论：四种触发在 Android 均可实现且互补；v1 组合口径 = 前台扫描 + 每日闹钟点扫描（exact 优先、无权限降级 inexact ≤1h）+ WorkManager 周扫兜底 + 开机重注册闹钟；边界是强停后一切静默直到用户再次打开。**

- **业务锚点**：`alerts.js` 扫描是纯函数且幂等（`alerted` 去重位置盘、档位越过静默置位不补发；免打扰静默挂起不写 `handledAt`）→ **任何触发源重复扫都安全**，这是多触发点组合的先决条件（本仓代码事实）。
- **前台扫描**：无任何限制，直接调扫描函数（现有 `scanAll` 语义，进入会话页/提醒页时执行）。
- **开机扫描/重注册**：`RECEIVE_BOOT_COMPLETED`（normal 权限）+ manifest 静态广播接收器；前提是**用户至少手动启动过 App 一次**（官方原话）。Android 15 起 `BOOT_COMPLETED` 还会在 App 离开 stopped state（如强停后首次启动）时补发，官方定位就是「给 App 机会重注册 PendingIntent」（[Intent.ACTION_BOOT_COMPLETED](https://developer.android.com/reference/android/content/Intent)、[Android 15 behavior changes (all apps)](https://developer.android.com/about/versions/15/behavior-changes-all)）。
- **Android 15 变化（boot 侧）**：`BOOT_COMPLETED` 接收器**不得启动** dataSync/camera/mediaPlayback/phoneCall/mediaProjection/microphone 类型前台服务，否则 `ForegroundServiceStartNotAllowedException`（[Android 15 behavior changes](https://developer.android.com/about/versions/15/behavior-changes-15)）→ 本场景在广播接收器内**同步扫库 + 发通知**即可（闹钟广播接收器持有 wake lock 直到 `onReceive` 返回，官方类文档明示），**不需要前台服务**，天然避开该限制。
- **闹钟点扫描**：见第 1 节（exact 权限链与 Doze 9 分钟/次上限、inexact ≤1h 漂移）。多触发源都以同一幂等扫描收敛。
- **WorkManager 周扫**：≥15 分钟、持久跨重启、但 Doze/省电下会被推迟到维护窗口（第 1.3/1.4 节）→ 只能当兜底，不能承诺时刻。
- **强停边界**：force-stop 后 stopped state 收不到任何广播、Android 15 起 PendingIntent（含闹钟）全部取消，直到用户再次打开 App（补发 BOOT_COMPLETED 可重注册）→ 需求稿「提醒保证范围」必须写明：**强停后到下次手动打开前不提醒**（官方行为，非缺陷）。
- 栈注记：原生 = 上述 API 直写；uni-app = 前台扫描直接做，开机/闹钟需 plus.android 桥 + 原生插件；Flutter = workmanager + flutter_local_notifications 插件（boot 支持看插件文档，选型期核）。

**未核实**：国产 ROM「自启动管理」对 `BOOT_COMPLETED` 的拦截行为（厂商层，官方文档不覆盖；真机矩阵验证项）。

---

## 5. 数据与迁移（小程序 storage → Android）

**一句话结论：可行——数据本体是 ≤10MB 的本地 KV，已有 `exportBackup` 12 键 JSON 契约，走「导出 JSON → 中转 → 导入」即可，平台无关；Android 侧 KV/文件/SQLite 三类私有存储对本数据规模全都够用，选型留第三阶段。**

- **微信侧事实**（[wx.setStorageSync 官方文档](https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorageSync.html)）：本地缓存 KV；**单个 key ≤1MB、总量 ≤10MB**；值需原生类型/Date/可 JSON 序列化对象；「除非用户主动删除或因存储空间原因被系统清理，否则数据都一直可用」→ 数据规模天然小且结构化，迁移体量无压力。
- **本仓导出契约**（代码事实）：`storage.js` `exportBackup()` 返回 `{ok, reason, json(12 键+exportedAt+todo), todoState}`，待办读失败即备份失败（不以空数组冒充完整备份）——该 JSON 即迁移载体，Android 端只需实现同构解析 + 校验 + 落库。密钥独立 storage key、结构上进不了导出（`ai.js` §7.3/DoD 98），迁移不携带密钥是**已定契约**。
- **中转通道事实**：小程序侧现状导出到剪贴板（页面行为）；Android 侧可从剪贴板或文件（SAF 系统文件选择器，无需存储权限）读取——均为平台既有能力，无阻断。双向（Android→小程序回迁）同理由导出 JSON 覆盖。
- **Android 存储选型边界（仅事实，不选型）**（[Data and file storage overview](https://developer.android.com/training/data-storage)）：Preferences=私有 KV；App-specific files=私有文件（内部/外部存储专属目录，内部宜放敏感数据）；Databases=Room/私有 SQLite；跨 App 共享文件走 SAF。均不需权限、其他 App 不可访问、卸载即删。10MB 级结构化数据三类皆远超够用；若后续消息记录增长至万条级，属「KV 装不下/查询需求出现」时的事实依据，届时再评估 SQLite/Room（选型阶段决定）。
- 栈注记：uni-app（App 端）storage 即 plus.storage（KV）；Flutter 有 shared_preferences/sqflite/hive 等；原生有 SharedPreferences/DataStore/Room——三栈覆盖同一事实边界，不影响可行性。

**未核实**：微信剪贴板导出 → Android 剪贴板导入在真机上的实际操作路径与字符量上限（长 JSON 剪贴板在部分 ROM 有长度/格式差异；建议迁移功能同时提供文件通道，开发期真机验证）。

---

## 6. 分发与签名（仅边界说明，不涉商店发布）

**一句话结论：本地侧载验证完全可行——adb 安装（开发）或 APK 分发（邮件/网站/局域网）+ 用户按来源开启「安装未知应用」；唯一硬边界是 Android 14 起 targetSdkVersion <23 的 APK 拒绝安装（自建 App 不可能触发）。**

- **adb 安装**：开启开发者选项 USB 调试后 `adb install` 直装，不触发「未知来源」设置（[Run apps on a hardware device](https://developer.android.com/studio/run/device)）；日常开发验证主路径。
- **APK 分发侧载**：Android 8.0（API 26）+ 用户须在系统设置「Install unknown apps」按来源 App（如浏览器/文件管理器）逐一授权；7.1.1 及以下为全局「Unknown sources」开关（官方 [Alternative distribution options](https://developer.android.com/distribute/marketing-tools/alternative-distribution)）。
- **最低 target 门槛**：Android 14 起 **targetSdkVersion <23 的 App 无法安装**（`INSTALL_FAILED_DEPRECATED_SDK_VERSION`；升级到 14 的设备上旧已装 App 保留；adb 可 `--bypass-low-target-sdk-block` 临时绕过测试）（[Android 14 behavior changes (all apps)](https://developer.android.com/about/versions/14/behavior-changes-all)）。2026 年新构建 target ≥33 属常态，此边界自动满足。
- **签名边界**：Android 要求所有 APK 数字签名后方可安装；debug 构建由工具链用 debug keystore 自动签名（Android Studio 默认行为），release 包需自签证书——本地验证用 debug 签名即可。官方签名文档页在镜像已迁移/404，**原文未核实**（规范入口备查：developer.android.com/studio/publish/signing）；机制本身为平台强制常识，不影响侧载结论。
- 范围外：商店发布、混淆/ shrink、Play 签名均不在本期。

---

## 高风险点排序（供需求稿「待架构核验」标记收口）

| # | 风险点 | 影响 | 建议 |
|---|---|---|---|
| 1 | **SCHEDULE_EXACT_ALARM 默认拒绝**（Android 14+ 新装 target 33+；撤销即取消全部闹钟并停 App） | 「到点提醒」不能无条件承诺 | 需求 AC 写两档：默认「当日送达」（降级 inexact ≤1h 漂移）；「准点」为可选增强（设置页引导特殊权限授权） |
| 2 | **POST_NOTIFICATIONS 拒绝 = 全渠道静默** | 用户拒权后提醒功能整体不可见 | 需求含「通知权限被拒的诚实降级 + 再请求引导」AC（对齐现有 `notify` 开关语义，`alerts.js` 已保证关闭期间照常置位不补发） |
| 3 | **强停（stopped state）= 一切静默**；Android 15 起还会清全部 PendingIntent，重启靠 BOOT_COMPLETED 重注册 | 提醒保证范围需明示边界 | 需求稿写明「强停后至下次手动打开前不提醒」；开发侧实现开机/离停重注册 |
| 4 | **MiniMax 国内域名 SSE+tool_calls 未实测**（国内平台文档 SPA 未能核对原文；国际站已核） | agent 对话核心链路（流式+工具循环）的国内域名行为存疑 | 开发期首个垂直切片用真实 key 小样本联调核验；需求稿该处保留「待架构核验」直到联调通过 |
| 5 | **Doze/省电延迟**：WorkManager 周扫不准点、exact 闹钟 Doze 内 9 分钟/App·次上限 | 「免打扰时段退出后的终局提示」等时点敏感逻辑 | 档位区间制为天级容差（业务天然兼容）；免打扰相关 AC 写「下一个扫描窗口送达」而非「退出即达」 |
| 6 | **STT 在线依赖 + RECORD_AUDIO + 端侧可用性不定**（API 31+ on-device 接口存在但依设备） | 语音输入若入 v1 范围有降级义务 | 语音输入列为可选能力，AC 强制「未配置/不可用时文本输入兜底」（对齐 DoD 98「未配置密钥不发声学请求」） |
| 7 | **Android 15 edge-to-edge 强制**（target 35）+ IME inset 处理 | 对话页输入框遮挡适配是必做工作量（非阻断） | 原型阶段即按 inset 处理设计；验收含「键盘弹出输入框可见」用例 |

### 未核实清单汇总（均如实标注，不猜）

1. MiniMax 国内站（platform.minimaxi.com）文档原文（SPA 无法抽取）及国内域名 SSE/tool_calls 实测。
2. 「划掉最近任务不清除闹钟」的官方逐字直述（现有为类文档语义推论，真机验证）。
3. 国产 ROM 自启动管理/电池白名单对 BOOT_COMPLETED 与精确闹钟的厂商拦截行为（官方文档不覆盖）。
4. Android 官方签名文档页原文（镜像迁移 404）；debug keystore 自动签名为工具链常识。
5. 「Android 13+ 内置语音识别」作为平台保证的说法（只核到 API 31+ 端侧接口存在、可用性依设备）。
6. uni-app plus 桥精确闹钟、Flutter 通知/闹钟插件在真机上的表现（选型阶段实测项）。
7. 长剪贴板 JSON 在各 ROM 的长度/格式限制（建议迁移功能并备文件通道）。

> 本报告只写平台事实与边界，不含栈选型结论；第三阶段选型报告将基于本报告的边界与各栈适配成本出对比方案。
