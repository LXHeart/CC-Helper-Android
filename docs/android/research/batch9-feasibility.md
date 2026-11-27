# 批 9 · Android 平台可行性研究

> 日期：2026-11-26；角色：批 9 架构师席。性质：只读研究与工程建议，**不是开发完成证明，也不替用户补作业务决定**。
> 写入范围：仅本文件；不修改代码、依赖、需求基线或原型，不派生任务。
> 技术边界：Flutter、本地业务数据、无自有后端；minSdk 26 / targetSdk 36。**实际 compileSdk 为 37，不是 36**。

## 0. 结论与证据等级

| 主题 | 本批结论 | 不能承诺的部分 |
| --- | --- | --- |
| 本地数据与离线页面 | 可行。持久化、查询、表单编辑、习惯打卡、确定性统计及 widget 数据均可完全在设备上完成，不需要后端或联网 | 不能把“数据存在本地”写成“现有所有输入入口已经离线可用”；LLM 自然语言理解与云端语音识别仍需网络 |
| 待办本地提醒 | 可行，可复用通知权限、插件与时区基础设施；须新增待办专用排程和一次性消费账 | exact 授权不等于绝对准时；不精确闹钟、Doze、重启未解锁、强停、撤权及 OEM 限制均可能造成延迟或漏发 |
| 普通迟发与截止时分钟槽 | 【用户已定·D25 / AD026】既有有效未消费周期中，提前/自定义等模式仍须 `now < deadline`；仅“截止时”采用所选这次发生的 **[HH:mm:00, 下一分钟:00)**，同周期最多发布一次，下一分钟起跳过。新建/编辑过去基础点不自动补排，免打扰不绕过 | **插件原生重排/接收器尚无本业务有效性门**，需区分提醒模式及 DST occurrence；系统仍可能拖过整分钟而漏发。D23 已选显式消歧，既有无效/未选歧义仅挂起该条、不消费、不假报安排，其他条不受影响；均非实现或实测证明 |
| 静默默认与单条覆盖 | 可行，须用 Android 通知渠道表达有限的声音配置，并尊重系统设置 | 已存在渠道的声音、震动、重要性不能由应用任意覆盖；“响铃”不等于绕过系统静音/DND，更不是闹钟式持续鸣响 |
| 通知分组与直接完成 | 【用户已定·B9-D24 / D12】分条通知并分组，声音按单条设置，组摘要不额外响铃、不新增提醒消费；通知加“完成”，正文进入本地待办详情，可离线编辑/完成，无稍后提醒 | 完成 action 仍需应用控制的有效性门与后台安全、幂等持久化，不能因回调到达就报完成；旧版本/失效对象不得错改。分组、action 与本地路由尚无新增实现/实测证明，见 §4.7 |
| 六类只读 widget | 可行。推荐原生 Kotlin RemoteViews + 小型 Flutter 平台通道；home_widget 0.10.0 是可选桥接方案 | 不能直接把 Flutter 页面放进桌面；30 分钟是系统周期更新的频率下限，不是刷新延迟上限 |
| 每日习惯与历史日历 | 可行，使用自然日键、按日幂等打卡、确定性连续天数算法即可，不需要每日后台任务来“生成打卡日” | 时区切换、手改日期及 DST 不是简单的 24 小时加减；纯离线无法证明设备时钟真实 |
| 插件与 SDK | 现有依赖组合已有 target 36 / compile 37 的仓内 release 产物；新增 widget 尚无集成构建证据 | **若要求 compileSdk 也固定为 36，则与 flutter_local_notifications 23.0.3 的明确要求冲突**；不能靠 target 36 推导 compile 36 可用 |

标注规则：

- **【已核·仓内】**：本会话亲读的仓内文件、锁定插件产物或已有 APK；只证明读取到的事实。
- **【已核·平台/插件】**：本会话核读的官方 Android / Flutter 文档、插件发布者文档或发布包。引用编号见 §9。
- **【用户已定】**：用户直接确认或由主理人在本轮转述的确认；属于业务决定，不冒充平台事实。新确认覆盖本文此前相反建议，见 §1.2、§8.1；本轮未重新联网查证，§9 来源访问日期不变。
- **【工程建议】**：由事实与已定业务规则推导的实现建议，尚未实现或验收；不替用户扩大决定。
- **【决定状态】**：本轮涉及的 **D12、D24、D23、D25 四项均已由用户真实答复收口，没有这四项的当前业务待决**。按用户提供的台账编号，AD025 对应通知分组与动作，AD026 对应时间边缘；映射见 §8.1，本文不修改外部台账。工程设计/实现与实测缺口分别见 §8.2、§8.3，不能混称业务未答；历史未选方案须明确标“未选、不可执行”。
- **【未核】**：本次没有足够证据，不以推测写成兼容或送达保证。

## 1. 输入基线、复用范围与本批增量

### 1.1 必读输入与优先级

本会话已先读：

1. [WORKING-CONTEXT.md](../WORKING-CONTEXT.md)：Flutter、minSdk 26 / targetSdk 36、无自有后端及批 8 交付背景。
2. [00-lead-findings.md](../requirements/batch9-draft/00-lead-findings.md)：既有 expiry 通知链、todo 无排程、AppWidget 零实现及参考 APK 边界。
3. [platform-feasibility.md](platform-feasibility.md)：2026-11-21 平台研究。
4. [proactive.md](../requirements/proactive.md)：expiry 档位提醒、前台/后台扫描、免打扰与历史 AD-009。

另读 [01-analyst-requirements.md](../requirements/batch9-draft/01-analyst-requirements.md)，仅作尚未确认草稿和代码定位索引。其“习惯可补打卡”“09:00 默认”“widget 可操作”等候选**不作为本批已定需求**。本次用户提供的收敛口径优先于这些草案。

### 1.2 已由用户收敛，不再作为待决的问题

以下包含本轮主理人转述的用户新确认，均为【用户已定】，不再保留为待决：

- 待办日期可带时刻；同一截止排程周期最多一次提醒。默认截止前 1 天，提供 10 分钟 / 1 小时 / 1 天 / 7 天 / 自定义 / 截止时 / 关闭。**已有提醒已触发后，用户改期，仍按新截止日期重新排程**；不能解释成同一 todo 终身只允许提醒一次。
- **仅日期的默认规则**：到期日 D 的前一自然日 07:00，可单条修改通知时刻；默认并不是 D 的 23:59 减 1 天。
- **仅日期的显式偏移规则**：用户显式选择 10 分钟 / 1 小时 / 1 天 / 7 天 / 截止时等偏移时，以到期日 **23:59** 为隐含截止时刻计算；另可直接自定义实际提醒日期/时刻。默认与显式选择必须区分保存，不能因数值同为“1 天”而混成一条规则。
- 有时刻待办跟随**当前设备当地墙钟**，不固定为创建时的绝对瞬间；1 天 / 7 天按当地日历日，10 分钟 / 1 小时按实际时长。**B9-D23 / AD026 已收口，选择 A 显式消歧**：新建/编辑的 gap 改选有效时间，overlap 由用户选第一次/第二次；既有排程重算遇无效或未选歧义，仅挂起该条提醒，标“时间需确认”，保留原值、不消费、不假报安排，其他条不受影响。
- 通知采用全局默认 + 单条覆盖；没有明确要求响铃时，默认静默状态栏通知；已有设置时遵从设置。
- **B9-D24 / AD025 已收口：分条通知并分组**；各条按自身静默/响铃设置，组摘要不可额外响铃，不新增提醒消费。不是把多条任务合成一个共享消费额度的通知。
- **B9-D12 / AD025 已收口：通知可直接完成**；每条通知增加“完成”，正文点击进入对应**本地待办详情**，可离线编辑/完成，**不是跳对话，无“稍后提醒”**。完成结果以本地安全持久化为准，具体工程边界见 §4.7。
- **区分新建/编辑与已排程迟发**：新建或编辑时计算出的基础提醒点已经过去，不自动新排一条历史提醒，需如实说明并允许改到未来；既有有效、未消费周期允许 OS 在本模式有效窗内迟发，不因原计划点已过而一律丢弃，也不重发已消费周期。提前/自定义等模式沿 U15，仍为 **`now < deadline`**，无固定小时宽限。生命周期恢复的工程建议见 §4.6。
- **B9-D25 / AD026 已收口：仅“截止时”使用截止分钟槽**。截止 HH:mm 由 D23 消歧后，取**这次发生**对应的 **[HH:mm:00, 下一分钟:00)**，同截止周期可发布一次，下一分钟起跳过；其他提前/自定义仍 `now < deadline`，不扩展宽限。系统可能拖过整分钟造成漏发；分钟槽不是准点或必达保证，也不能把自定义恰好等于截止时刻自动当成“截止时”模式。
- 待办遵守应用免打扰 **22:00–08:00**；落入则顺延至 **08:05 扫描点**，不消费、不绕过 DND。扫描/实际执行按本模式有效窗复核，超窗即跳过；**日期 only 截止时 23:59 顺延至次日 08:05 已超槽，跳过**。这是业务规则，不是平台准点保证。
- 习惯仅每日，只能当天打卡，不补记；展示连续天数与历史日历。
- todo / items / notes / habits / ledger / weight 六类 widget，只读、固定重点摘要；写入后尽量刷新，时间型内容接受至少 30 分钟的系统周期及延迟。

### 1.3 对旧研究的复用与纠偏

| 旧研究位置 | 本批处理 |
| --- | --- |
| platform-feasibility §1.1、§1.2、§1.4、§1.5 | 复用权限、渠道、Doze、重启及强停边界；本批按今日官方原文复核，见 [A01]–[A07]、[A10] |
| §1.3、§4 的 WorkManager | 复用“持久、可延迟、非准点”的定位；**OneTimeWorkRequest 同样不提供精准时刻保证**，不能因为不是周期任务就当作 exact alarm |
| §1.2、§1.6、§4 及风险表中的“≤1h 漂移” | **不能无条件复用**。Android 12+ 不精确闹钟的一小时范围有“未受省电/Doze 等限制”前提，不是所有状态的上限 [A01] |
| §1.6、§4 的 expiry 多触发扫描/补报 | 仅适合既有物品档位业务；**不能直接套给单周期去重的 todo**。本批按 U15 + D25 区分严格截止与仅截止时的分钟槽，按模式有效窗过滤；DND 顺延及 D23 待确认均不消费，不照搬物品档位补报 |
| §5 本地存储 | 复用私有本地文件能力；本仓已选 JSON 信封，不借本研究迁移数据库 |
| 原报告未覆盖的部分 | 本批新增：锁定插件/SDK 兼容表、静默渠道和覆盖约束、插件开机追发风险、六类 widget 集成/刷新语义、习惯自然日/时区/DST |

proactive §3 的“todo 不接系统通知”是旧 AD-009 单项；用户本次已经明确升级需求。本报告指出需由后续需求落账修订，但**不在本次修改原文**。本轮用户已独立确认 todo 的“22:00–08:00 免打扰、顺延至 08:05 扫描点”，该决定取代本文原先相反建议；它不是无条件继承 expiry 的档位补报逻辑，仍须受 todo 截止边界与单周期去重约束。

## 2. 本仓现状与版本边界

### 2.1 已核工程配置及已有产物

【已核·仓内】本会话读取了 `cc_helper_app/pubspec.yaml`、`pubspec.lock`、`.dart_tool/package_config.json`、Android Gradle/Manifest、通知实现和本机锁定插件文件：

| 项目 | 读取结果 | 证据 |
| --- | --- | --- |
| Flutter / Dart | Flutter 3.50.1 stable / Dart 3.14.0 | 本机 Flutter `bin/cache/flutter.version.json`；应用 `pubspec.yaml:8–9` |
| Android SDK | compileSdk 37、targetSdk 36、minSdk 26 | `android/app/build.gradle.kts:27–50` |
| 构建链 | AGP 9.3.1、Gradle 9.5.0、Java/JVM target 17、desugar_jdk_libs 2.1.4 | `android/settings.gradle.kts:50–55`、wrapper、`app/build.gradle.kts:33–38,64–73` |
| Kotlin 兼容开关 | `android.builtInKotlin=false`、`android.newDsl=false` | `android/gradle.properties`；**本报告不更改** |
| 通知权限/receiver | POST_NOTIFICATIONS / SCHEDULE_EXACT_ALARM / RECEIVE_BOOT_COMPLETED / VIBRATE；插件定时、开机和动作 receiver 已声明 | `android/app/src/main/AndroidManifest.xml` |
| 时区 | 初始化内置时区库，读取设备 IANA 标识并设置 tz.local | `lib/notify/notification_service.dart:259–269` |
| 现有后台扫描 | 24 小时周期 + 初始等待至 08:05；另有 6 小时兜底；均为 WorkManager | `lib/notify/background_scan.dart:39–52,202–240`；不是每日 08:05 的准点保证 |
| 现有通知形态 | expiry 专用载荷 itemId/dateKey/bucket；exactAllowWhileIdle；渠道 Importance.high，未设置静默覆盖 | `reminder_scheduler.dart:50–74`；`notification_service.dart:141–153,217–252` |
| AppWidget | 未有 provider、布局或 home_widget 依赖 | 本会话读取 Manifest、pubspec、native/res 目录；与主理人记录 B 节一致 |

【已核·仓内产物】只读检查已有 `cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`：SHA-256 前缀 `0a48a8d68ecb3441`；aapt2 显示 compileSdk 37 / minSdk 26 / targetSdk 36。它与批 8 记录的最终构建前缀一致，证明**已有组合产生过 release 包**，不证明批 9 新能力、所有 API/OEM 或新增 widget 已经通过测试。本次未重建 APK。

### 2.2 锁定依赖兼容性

| 依赖/版本 | 本会话核到的要求与实现事实 | 对本仓 compile 37 / target 36 / min 26 的判断 |
| --- | --- | --- |
| flutter_local_notifications **23.0.3** | 发布包 README：Flutter ≥3.44；CHANGELOG：Dart ≥3.12；app **compileSdk ≥37**；AGP 至少建议 9.1.1；Java 17 / desugaring。Android 库：compile 37、min 24、desugar 2.1.4、androidx.core 1.19.0 [P01] | 当前显式配置满足这些要求，已有上述 APK。**compile 36 不满足**。target 36 与 compile 37 是不同维度；无需为此擅升 target 37 |
| workmanager **0.10.10** → workmanager_android **0.10.9** | 锁文件确认实际 Android 子包。发布信息要求 Flutter ≥3.38 / Dart ≥3.5；子包 Gradle 为 compile 35 / min 23，使用 AndroidX WorkManager 2.11.2，有 AGP 9/Kotlin 条件分支 [P03][P04] | 未见必须把 app target 降至 35 的要求；库 compile 35 不是 app compile/target 上限。当前已有产物；Android 16 作业配额仍适用，不能据“编译兼容”推导“后台必准时” [A11] |
| timezone **0.11.2** | 纯 Dart 包，SDK ^3.10；随包时区数据；本机 CHANGELOG 记录了 2026c/d/e 的数据库更新 [P05] | Dart 3.14 满足约束；不自行改变 Android compile/target；本次未独立解析其二进制数据库版本，也未验证与每台设备 OS tzdata 一致 |
| flutter_timezone **5.1.1** | Flutter ≥3.22 / Dart ≥3.4；Android 库 compile 35 / min 21、Java/JVM 17，有 Kotlin 插件兼容分支；查询设备时区 [P06] | 当前配置/已有产物支持使用；**查询时区不等于自动监听变化，也不等于刷新 tz 数据库** |
| home_widget **0.10.0**（候选，未引入） | pub.dev 元数据：Flutter ≥3.38.1 / Dart ≥3.10。本会话下载并只读检查发布包：compile 35 / min 23；AGP 9 内置 Kotlin 条件分支；Glance 1.2.0、WorkManager KTX 2.11.2、coroutines 1.10.2 [P07] | 表面 SDK 约束满足；与既有 WorkManager 同为 2.11.2，未发现显式版本对冲。**未做 Gradle 依赖解析、与 AGP 9.3.1/当前 Kotlin 开关的整合构建或运行验证，不能标“已兼容通过”** |

【已核·插件】2026-11-26 查询 pub.dev API 与 changelog：flutter_local_notifications 当前最新为 **23.0.4（2026-11-23 发布）**；其条目为 iOS/macOS 非公历回归修复，未列 Android 改动 [P02]。因此不能宣称“升级这个补丁就补齐 todo 的截止过滤、免打扰与生命周期恢复门”。本报告不修改锁版本。其余三个既有包查询到的最新版本与本仓锁定版本相同；home_widget 最新为 0.10.0。这里是**访问时点快照**，不是今后持续成立的事实。

【工程建议】新增 widget 时优先维持现有可构建组合。Flutter 官方说明 AGP 9 迁移期会保留上述旧 DSL/Kotlin 兼容开关；启用 built-in Kotlin 前需确认应用和插件均已迁移 [F02]。不因选了原生 widget 就顺手全局切换构建模式。新增依赖的实际合并清单、资源裁剪与 release 构建必须后续验证，不能拿本次文档研究替代。

## 3. 本地数据、离线页面与网络边界

### 3.1 哪些事情可以不联网

【已核·仓内】业务持久化是应用私有目录的 JSON 信封；主理人记录 B 节已有存储结构。本会话静态查到 `lib/` 引入 Dio 的文件为 `lib/ai/dio_llm_client.dart` 与 `lib/ai/dio_asr_client.dart`，分别是模型与云端识别路径。该结果是本次静态检索，不是全流量抓包结论。

【工程建议】以下路径应只调用本地 repository/纯函数，不经过 LLM、ASR 或网络可用性探测：

- 本地列表、详情、表单新增/编辑/完成待办；笔记读写；当天习惯打卡与历史日历。
- 日期校验、提醒点计算、通知排程、固定文案和确定性统计。
- 六类 widget 的摘要计算、快照读取、点击进入本地页面。

它们不需要网络权限来完成本身的业务，也不需要用户提供 API key；现有应用保留 INTERNET 权限是为可选在线能力，**不应把删掉全应用网络权限作为离线实现手段**。WorkManager 的这些本地任务不得附加“必须联网”约束。

### 3.2 不把“本地存储”误报成“离线入口已具备”

【已核·仓内文档】分析师草稿 F-04 记录了规则引擎尚未接入待办分支；本会话亲读的是该草稿，并未独立逐行复审其引用的整个规则引擎。主理人 B 节也确认 todo 当前没有通知排程。故本报告的结论是**平台允许且工程可做，不是现状已经满足**。

【工程建议】保证“离线页面可用”应提供明确的本地 UI 写入口，不依赖自由文本理解成功；如保留离线对话，规则解析只能覆盖明确句式，失败须如实提示。纯本地表单与规则解析应进入同一套校验/持久化服务。云端 ASR 不能因页面可离线就被描述为离线语音。

本地存储也不等于数据永不离开设备：现有备份规则允许业务数据参与系统备份，App 主动导出及用户主动使用 AI 是独立边界。widget 缓存是另一个敏感数据副本，应仅保留摘要，不能包含密钥；清空数据、恢复备份及退出某模块时需同步失效。**本报告没有确认“禁止系统云备份”这一新业务要求，也不改现有规则。**

## 4. 待办提醒：平台事实与推荐模型

### 4.1 权限和渠道是两道门

| 条件 | 已核平台事实 | 本批应如何表达 |
| --- | --- | --- |
| Android 8+ / 本仓 min 26 | 通知必须挂渠道；渠道决定声音、震动和重要性 [A04] | 所有支持设备均应走渠道；Priority 不是覆盖渠道的开关 |
| Android 13+ | POST_NOTIFICATIONS 运行时权限；新装默认关闭；拒绝时本应用普通通知渠道被阻止 [A03] | 拒权不影响本地任务数据；不得写“会提醒/已通知”；按上下文一次性引导，不循环索权 |
| Android 12+ exact alarm | PendingIntent 形式的精确闹钟须具备相应权限/特殊访问；先查 canScheduleExactAlarms [A01][A06] | 沿用 SCHEDULE_EXACT_ALARM；通知权限与准点权限分别展示 |
| Android 14+ 新装 target 33+ | 多数应用不预授 SCHEDULE_EXACT_ALARM [A02] | 未授权必须有明确状态与非精确/不可准点降级；不是声明 Manifest 即可 |
| 用户关闭某渠道 | 渠道可被用户单独禁用/改声音；应用级 areNotificationsEnabled 不足以证明目标渠道可见 [A04] | 如实检查/引导具体渠道；一次 API 返回成功不是用户可见/已读回执 |

不借 USE_EXACT_ALARM 避开授权：它虽安装时授予，但官方限定更窄的闹钟/日历用途，本项目不因侧载就据此包装成闹钟应用 [A01][A02]。也不使用全屏通知、常驻前台服务或播放音频绕过普通待办通知约束。

### 4.2 全局默认 + 单条覆盖，以及静默状态栏

【已核·平台】渠道创建后，应用不能再改其声音、震动和重要性；名称/描述仍可改，最终由用户控制 [A04]。插件 23.0.3 README 也明确同渠道换 sound/vibration 参数不会重新配置已建渠道 [P01]。仓内 `notification_service.dart:241` 注释“渠道创建后不可改名”不准确，但本次不改代码。

【工程建议】

1. 有效配置按“单条显式覆盖 → 全局设置 → 产品默认静默”计算；使用可区分 `inherit` 与显式 `off/silent/sound` 的字段，不能用一个 false 同时表示继承与关闭。
2. todo 新建独立、有限的通知配置渠道。例如静默渠道设 **Importance.low、无声音、无震动**，从而符合默认无声且保留状态栏的意图；不是 Importance.min（平台表述为不显示状态栏）。实际图标/展示方式仍由系统桌面和用户设置决定 [A04]。
3. 有明确响铃设置时选择有声渠道；不默认用 high/heads-up。若仅需普通提示音，可使用默认重要性的有声配置；是否出现横幅由渠道/系统控制。**普通通知声音不是持续闹铃。**
4. 不复用现有 `expiry_reminder` 的 high 渠道来实现 todo 静默默认，也不通过改同一渠道参数假装可以逐条换声音；不擅改既有 expiry 用户设置。
5. 单条“静默”可路由到静默配置，不等于关闭通知；单条“有声”也不能强行盖过用户在系统中关闭声音或禁用渠道。全局设置变化后重新核对尚未消费、未关闭且仍在截止有效窗内的提醒；不重发已消费周期，也不因原计划点已过就直接判定过期。
6. 首期宜有限的静默/有声配置，不为每个 todo 生成一个渠道。用户已确认可自定义**实际提醒日期/时刻**，这不是自选铃声库；若日后另需任意铃声，才另设计配置映射、资源 URI 授权与生命周期。

**【用户已定·B9-F04 / D25 已收口】todo 遵守应用免打扰 22:00–08:00，落入则顺延到随后 08:05 扫描点，不消费、不绕过 DND。**系统 DND 仍是另一层限制；“默认静默通知”不豁免应用免打扰。仅日期任务的默认**基础提醒点**仍为 D−1 07:00，按本规则得到的**顺延目标点**为 D−1 08:05；不是改写默认为 08:00，也不是在 07:00 先发一次静默通知。排程点或实际待投递时刻落入窗口时均须过免打扰门；到 08:05 或系统更晚执行时，按 §4.4 的本模式有效窗复核：提前/自定义仍须 `now < deadline`，仅截止时采用所选这次发生的一分钟半开槽，超窗跳过。

【工程建议】分别保存基础提醒点、顺延目标和顺延原因；08:05 是已定业务扫描点，不代表现有 WorkManager 24 小时周期保证每天当地 08:05 准点执行。不能为赶有效窗绕过免打扰；日期 only 的截止时 23:59 顺延至次日 08:05，已越过 [23:59:00, 次日 00:00:00)，跳过。旧“当点静默或跳过、不顺延”的建议已被用户决定覆盖，不是当前业务选项。

### 4.3 什么时候触发：不要用扫描冒充单次时刻提醒

【已核·平台】

- 不精确闹钟不早于所给时刻；Android 12+ 文档的一小时范围有未受省电/Doze 等约束的前提 [A01]。
- WorkManager 周期最小 15 分钟，接受系统省电/Doze 引起的不精确；持久跨重启不等于按墙钟准时 [A08][A09]。Android 16 对作业配额的变化也影响 WorkManager [A11]。
- Doze 推迟普通闹钟、JobScheduler/WorkManager。allow-while-idle 闹钟可在 Doze 中触发，但仍受每应用频控；官方指南指出不超过每 9 分钟一次，不能将多条相近时刻提醒视为独立、无限准点通道 [A05]。
- 23.0.3 支持 exactAllowWhileIdle 与 inexactAllowWhileIdle 等排程模式；当前仓内只封装了 exact 预排和扫描即发 [P01]、`notification_service.dart:122–158`。

【工程建议】todo 使用专用的一次性排程，不依靠现有“08:05 + 每 6 小时”expiry 扫描凑所有分钟提醒；**免打扰顺延到 08:05 按已定规则执行且不消耗次数**。exact 可用时按授权能力选择；没有 exact 时如实说明系统可能延迟，不能保证所选时刻。【用户已定·U15 + B9-D25 / AD026】既有有效未消费周期按提醒模式分别过发布门：提前/自定义等仍须 **`now < deadline`**；仅“截止时”使用该截止 HH:mm **这次发生**对应的 **[HH:mm:00, 下一分钟:00)**，同截止周期最多一次，下一分钟起跳过。新建/编辑过去基础点不自动补排的规则不变。

**截止时分钟槽已是用户决定，不再是待批准的建议。**例如截止 15:00，15:00:00.020 位于本次槽内，可以在其他有效性门均通过后认领发布；15:01:00.000 起跳过。不能对所有模式统一用 `now >= deadline` 丢弃，也不能把这一分钟扩给提前/自定义。系统仍可能把回调拖过整分钟而漏发，不能承诺“当日必达”或“exact 必达”。分钟槽不绕过 DND；日期 only 23:59 顺延次日 08:05 超窗跳过。

**【用户已定·B9-D24 已收口】同刻多条采用“分条通知并分组”**，不是合成一条业务通知；静默/响铃分别遵从每条设置，组摘要不可额外响铃，也不新增提醒消费。同一触发批次仍可统一处理，但每个截止排程周期独立过有效性门、独立去重；用户改期后的新周期另行排程。组摘要及通知“完成”/本地详情的工程边界见 §4.7，不再作为合并待决。Doze 频控、OEM 与系统调度意味着 **即使获准 exact，也不是实时系统的绝对交付 SLA**。

### 4.4 时间字段、已定有效窗与改期后的单次排程

**【用户已定】基础提醒点规则：**

| 任务/选择 | 基础提醒点的计算 |
| --- | --- |
| 仅日期任务，未显式选偏移 | D−1 07:00，可单条修改通知时刻；**不从 D 23:59 减一天推导默认值** |
| 仅日期任务，显式选择偏移 | 隐含截止取 D 23:59。10 分钟前为 D 23:49，1 小时前为 D 22:59，截止时为 D 23:59；显式选 1 天/7 天按当地日历日回退并保留 23:59 |
| 自定义实际提醒日期/时刻 | 直接使用用户给定的实际提醒日期/时刻，不再叠减默认提前量；仍按自定义模式的严格截止门，不因数值碰巧等于截止而获得分钟槽 |
| 有时刻任务 | 跟随当前设备当地墙钟；1 天/7 天按当地日历日回退，10 分钟/1 小时按实际时长回退；DST 按 D23 已选显式消歧，见 §7.3 |

**【用户已定·D25 / AD026】发布有效窗按模式区分：**设 `D` 是由当前设备 zone 与 D23 所选 occurrence 解析的截止瞬间，`M0`、`M1` 是截止 HH:mm **这次发生**所对应的分钟起止瞬间。

| 提醒模式 | 发布前的时间条件 | 等值与超窗处理 |
| --- | --- | --- |
| 默认/提前/自定义等非“截止时”模式 | 已到基础点/有效顺延点，且 **`now < D`** | `now = D` 起跳过；不扩展一分钟或小时宽限 |
| 仅“截止时”模式 | **`M0 <= now < M1`**，即 [HH:mm:00, 下一分钟:00)；同截止周期最多发布一次 | 起点包含、上界排除；例如 15:00:00.020 在槽内，15:01:00.000 起跳过；系统拖过整分钟仍会漏发 |

这是业务已定门，不是所有条件均满足的充分保证。两类都还须通过身份/当前版本、未完成/未关闭、未消费、DST 已消歧及免打扰门。分钟槽按所选 occurrence 的瞬间边界比较，不能按 HH:mm 字符串比较，也不能把秋季第二次出现的同一标签当作本槽续期；更不能仅凭 `remindAt == D` 给自定义模式加槽。

以上基础点尚未处理免打扰；进入 22:00–08:00 时顺延至随后 08:05、不消费，实际执行再检查本模式有效窗，不绕 DND。日期 only 的显式提前 10 分钟得到 D 23:49，顺延后已超严格截止；日期 only“截止时”23:59 的槽为 [D 23:59:00, D+1 00:00:00)，顺延次日 08:05 也超槽，二者均跳过。

**是否可投递仍须区分来源，不能只检查 `plannedAt < now`：**

| 来源 | 处理口径 |
| --- | --- |
| 新建/编辑，基础点已经过去 | 不自动新排历史点，不立即补发；显示原因，允许用户改到未来提醒点。编辑不自动重置消费额度，也不借 DND 顺延复活原本未排程的历史点 |
| 既有有效未消费周期，系统迟发 | 按 U15 + D25 的本模式有效窗及其他有效性门评估，不因原计划点已过一律丢弃 |
| 既有周期因 DND 挂起 | 保持 deferred、不消费；到随后 08:05 或系统更晚实际执行时复核本模式有效窗，超窗跳过 |
| 既有排程重算遇 gap 或未选 overlap | 【D23 已定】仅挂起该条，标“时间需确认”，保留原值、不消费、不假报安排，其他条不受影响；用户完成消歧后再按来源与本模式有效窗复核 |
| boot、手动打开解除强停、撤权恢复、时间/时区变化后的对账 | 属于原周期恢复，不等同新建过去点。推荐保留仍有效未消费周期，按已定模式门/消歧状态重算再判；见 §4.6，不承诺后台必然获准执行 |

【工程建议，以下字段名仅表达实现契约，不是已完成 schema/迁移设计】

- 保存 `dueDate`（YYYY-MM-DD）和可空的用户截止本地时刻；**仅日期不等于当天 00:00 截止**。区分 default / explicitOffset / atDeadline / customDateTime / off 的业务含义及全局继承/单条覆盖，不能只存“1 天”丢失默认和显式选择，也不能丢失“截止时”模式身份。仅日期参与截止判断时用隐含 23:59，不冒充用户显式填写的时刻。
- 保存原业务墙钟、设备 zone、overlap 选择与解析 revision，派生 `D/M0/M1`、基础点及顺延点。时区变化重新解析；不能固定创建时 epoch，也不能静默归一化 gap。需明确存储、迁移及原生桥接契约后实现，本文未完成该完整方案。
- 将业务截止周期与技术 generation 分开：消费账可按 todoId + deadlineRevision 归属，generation 仅使旧 PendingIntent/回调失效。保存 planned / deferred / timeNeedsConfirmation / consumed / skipped / canceled 等可区分状态，`scheduled` 不冒称 `delivered`；通知 id 避开 expiry 命名空间。状态名与具体 schema 仍是工程建议。
- 【用户已定·改期重排】旧提醒已触发后，用户改到新的未来截止日期，可建立新业务周期重算；仍检查新基础点是否已过，不能凭改期补历史点。保留旧消费记录，不能解释成同一 todo 终身一次。
- 同一截止未变时，普通编辑、完成后撤销、重启、重授权、时区重算或技术 generation 变化，不自动重置提醒额度；重复待办新条目各有自己的周期。
- 关闭、提前完成、清空/恢复等需撤销旧排程并核对身份/数据世代；只恢复能证明属于当前有效未消费周期的既有排程，不把备份任意历史项当迟发。在本模式有效窗内不要求原计划点仍在未来；超窗跳过，已消费不重发；DND 或 DST 待确认挂起均不消费。
- 业务提交成功后再排程；持久化失败不得说“已安排”。主/后台 isolate 独立队列不是跨引擎事务，本仓 `background_scan.dart:10–16` 已登记该窗口，不能假设已有队列可安全保护新消费账。

OS 通知发布与本地文件提交没有覆盖二者的原子事务。工程上应在本模式有效窗、消歧、免打扰等门均通过后原子认领同周期消费，再提交通知；挂起不消费，崩溃/拒权等窗口仍可能漏发，不能为“必达”重发已消费周期。平台接受请求与用户实际看到/听到必须分开记录，业务门已定不代表消费账、桥接或后台链已实现。

### 4.5 按模式有效窗过滤：插件默认行为的关键缺口

【已核·插件源码，23.0.3】

| 路径 | 本会话亲读结果 | 对本批的影响 |
| --- | --- | --- |
| Dart `lib/src/helpers.dart:8–21` | 一次性 zonedSchedule 前检查 scheduledDate 是否早于当前时刻；过去时间抛参数异常 | 只保护 Dart 新调用，不覆盖原生 boot 重排，也不是按 todo 提醒模式判断有效窗的业务门 |
| `ScheduledNotificationBootReceiver.java` | BOOT_COMPLETED / MY_PACKAGE_REPLACED / 两个 quickboot action 调用 rescheduleNotifications | 支持重启/覆盖安装后的重排，但没有读取 todo 当前状态 |
| `FlutterLocalNotificationsPlugin.java:239–255` | 遍历缓存，按原类型重新排；无 exact 权限时记录错误并从缓存移除，不自动替换成 inexact | 插件不是完整业务恢复器，不能依赖它做撤权后自动降级 |
| 同文件 `zonedScheduleNotification:667…` | 原 local date-time + zone 转 epoch，setupAlarm；该路径没有“若已过提醒点则丢弃”的条件 | 原生重排可能重新提交过去的计划点；符合 U15 + D25 本模式有效窗者可评估迟发，超窗/陈旧周期须拦截；也未处理 D23 显式消歧 |
| `ScheduledNotificationReceiver.java` | 解析 notificationDetails 后直接 showNotification，再处理下一次/清缓存 | 缺少 todo 完成/关闭/截止版本/generation/消费/按模式有效窗、DST 待确认和应用免打扰门；不是“先进入 Dart 再决定发不发” |

**【工程建议】不能只新增几次 zonedSchedule 调用就宣称满足本批。**需应用控制的原生触发/恢复门或受控等效适配：

1. 新建/编辑按 §4.4 不自动新排过去基础点；恢复只保留当前有效未消费周期，不能仅筛未来基础点。未来点正常重排，已经过去但仍在本模式有效窗内者受控评估迟发，不把过去时间硬传回 Dart zonedSchedule 绕过参数检查。
2. 发布前重读并核对条目身份、当前截止版本、未完成/未关闭、generation、消费及 D23 消歧状态，再按 D25 区分严格 `now < D` 与仅截止时的 `M0 <= now < M1`。DND 内 deferred、不消费，顺延 08:05 再判；gap/未选 overlap 则仅该条标“时间需确认”、保留原值、不消费、不假报安排，不能阻断其他条；超本模式有效窗跳过。业务边界已定，具体门的设计与实现尚未完成。
3. 全部门通过后才原子认领同周期消费；恢复/撤权不重置额度。不要修改全局 pub cache 或 expiry 的已验语义；可复用插件权限、展示与交互传输，todo 的有效性门、§4.7 的完成命令与本地详情路由由应用掌握。

交互响应回调不是通知发出前的拦截器；事后补扫取消不能阻止 boot receiver 先发出超有效窗通知。反过来，取消所有过去计划点也会误杀业务允许的迟发，统一 `now >= deadline` 过滤则会误杀 D25 已选的截止分钟槽。

### 4.6 生命周期与保证范围矩阵

**【工程建议·与 U15 + D25 的关系】**“恢复”只指持久账可证明曾排程、仍属当前截止版本且未消费的周期，不包含新建过去点、备份旧版本或已消费周期。推荐在系统重新允许执行后按 §4.4 的已定发布窗评估：非截止时仍 `now < D`，仅截止时为所选 occurrence 的 `M0 <= now < M1`；超本模式窗跳过，不能将 D25 一分钟扩给其他模式。D23 未消歧者仅挂起该条，DND 挂起也不消费。该生命周期恢复路线是与已定规则一致的工程建议，不冒充用户逐一确认所有恢复机制，亦不把无范围的“不补发”旧简写当用户拒绝有效周期恢复。

| 状态/事件 | 已核事实 | 推荐处理/边界 |
| --- | --- | --- |
| 断网/无 key | 本地闹钟/本地通知不依赖模型请求 | 已有有效排程按系统能力工作；不连后端兜底，按模式有效窗/消歧/免打扰门不变 |
| 普通进程回收 | 系统持有的 PendingIntent 闹钟可启动目标应用 [A06] | 不常驻 Flutter 保活；回调仍过同周期、有效窗及免打扰门，不把普通进程死亡等同 force-stop |
| 划掉最近任务 | 本次没有取得跨 OEM 的统一保证；旧报告也仅作推论 | 留作设备实测项，不写任何手机都必提醒；获准执行后再按原周期评估 |
| 设备关机/重启 | 关机清除闹钟，需重建；应用至少曾被用户启动；BOOT_COMPLETED 在用户解锁后可访问凭据保护存储 [A01][A07] | 解锁后核对既有周期：未来点重排；已过基础点但仍在本模式窗内、已消歧且未消费者建议允许迟发，超窗跳过，DND 则挂起。未首次解锁前不承诺访问私有 JSON，不引入 Direct Boot 数据副本 |
| Android 15+ force-stop | 取消全部 PendingIntent；widget 暂时变灰禁用；用户再次启动后恢复，离开 stopped state 可收到 BOOT_COMPLETED [A10] | 强停期间不提醒、不刷新、无送达保证，不借 widget/后台任务绕过。用户手动打开且系统允许执行后，建议恢复同一有效未消费周期并按本模式窗/消歧/DND 评估，不追全部历史；不能保证打开后的毫秒/秒级送达 |
| exact 特殊权限撤销 | 应用停止，未来 exact alarms 取消 [A01][A06] | 不承诺撤权瞬间自动改 inexact；下一次允许执行/前台核对时处理当前有效未消费周期及可用降级，不仅限未来基础点。此停止不直接等同 force-stop 的 FLAG_STOPPED |
| exact 再授权 | 授权时系统广播 permission-state-changed，收到后仍须再查权限 [A01][A02] | 幂等恢复：未来点重排，过去点仍按本模式窗受控评估，已消费不重发；插件 boot receiver 不监听此 action，需应用适配，不是每次授权补一轮 |
| 通知权限/渠道关闭后再开 | 关闭时普通通知受阻；重新允许本身不自动证明应该展示哪条业务提醒 [A03][A04] | 如实记未通知，不仅因原计划点已过就标 consumed；重新允许且获准执行后按同周期账、模式窗、消歧/DND 再判。已认领者不盲目重发，超窗跳过；不保证权限恢复广播或立即执行 |
| 时间/时区修改 | 系统有 TIME_SET / TIMEZONE_CHANGED 等广播 [A07]；插件存储固定 zone/date-time | 按当前设备墙钟重算 D/M0/M1、基础点及 DND 目标，失效旧 generation、不重置消费。按 D23 仅挂起无效/未选歧义条，其他条正常；已最终跳过者不因回拨擅自复活。初始化一次 tz.local 不足 |
| OEM 电池/自启动限制 | 插件可行性不能覆盖厂商策略；本次没有 OEM 真机证据 | 如实披露，按需提供系统设置排障，不默认申请白名单或承诺其一定解决 |

上述“允许”仅是业务允许评估，不是恢复必发或强停期间可运行的保证；模式有效窗、DST 消歧、应用 DND、通知权限/渠道与系统静音/DND 共同约束，exact 仍非必达。

### 4.7 分条分组通知、直接完成与本地详情

**【用户已定·B9-D24 / B9-D12】**每条待办独立通知并分组，静默/响铃按单条设置，组摘要不额外响铃；每条通知有“完成”，正文进入对应本地待办详情，离线可编辑/完成，不跳对话，不增加“稍后提醒”。这些业务选择已关闭；以下仅为工程实现建议，尚无新增构建或实测证明。

**【工程建议·分组与声音】**

- 子通知按 todoId + 截止版本保持独立身份、独立有效性门和一次消费账；分组键只服务呈现。不能为合成组摘要再建一条提醒周期、增加消费，或用摘要替代各条业务账。组摘要不提供“全部完成”等未获授权动作。
- 子通知各自路由到有效静默/有声渠道；分组与摘要的提示策略须明确配置，使发声资格只来自该次本来应响铃的子通知。组摘要创建、刷新、折叠后的重建、完成一项后的更新都只作静默派生展示，**不得额外响铃、重新触发旧子通知提示或消耗提醒次数**。不能用“仅摘要响铃”掩盖混合静默/有声设置，也不能因分组一刀切压掉应有声子项。
- 完成/删除后按当前有效子项重建摘要，末条移除后撤销空摘要；不得为刷新计数重新发布全部历史子项。应用不得自行播放音频补响。渠道、系统静音/DND 及用户系统设置仍具有最终控制权；本建议规定应用提交的行为，不保证任何系统配置下都可强制发声或强制修改既有渠道。混合渠道分组、摘要提示策略与锁定插件的具体组合仍需后续验证，本轮不新增 API 兼容结论。

**【工程建议·完成 action 的应用控制有效性门与后台安全持久化】**

1. action 只携带可核对的任务身份、截止版本、数据世代（区分清空/恢复前后）、操作种类与稳定幂等键，不把通知里的旧标题/完整对象当权威。接收后从本地权威存储重读，并在同一串行写入/互斥范围内校验身份、当前版本、对象存在及完成状态，再提交命令；不能先校验、释放锁后再盲写。旧版本或已失效的数据世代不得误完成当前新版本，也不得从载荷重新创建已删除对象。
2. 这是**用户完成命令的有效性门，不是原样复用通知投递门**：已展示通知通常已消费提醒额度，不能因此拒绝有效“完成”；仍存在对象的完成沿本地管理规则处理，不能因投递截止已过/免打扰而把完成命令当迟发通知丢弃。完成动作本身不新增提醒消费，不重置截止版本，也不偷偷排“稍后提醒”。
3. 回调须走与本地详情相同的业务校验/持久化命令，冷启动或后台引擎先确保存储初始化完成，不依赖网络、LLM、API key 或对话页面。不得让原生 receiver 直接另写一份 JSON 绕过权威服务，也不能把主/后台 isolate 各自写队列误当跨引擎互斥。需受控单写入口或真正互斥，并覆盖后台回调的限时、进程中断与恢复；具体插件回调注册/后台执行链尚未实测。
4. 完成原项、按既有重复待办规则生成下一期、记录幂等结果应作为**可恢复的一次业务提交**设计（例如受控 journal 或等效提交协议，不假设已有 JSON 天然跨文件原子）。同一原项/版本与完成操作重复执行最多产生一次状态转换、一次下一期；若中断后重放，使用同一幂等键核对提交结果，不能每次回调都新建下一期。前台与通知并发完成也走同一保护，不能各自生成一条。
5. 重复点击、已完成对象为幂等无额外写入/不再生成下一期；旧版本、已删除对象返回明确失效结果，不错改其他项或新版本。仅持久化已确认完成时才能反馈“已完成”；读取/初始化/提交失败不假报完成，状态不明时先对账再决定重试，不把系统已接收 action 当完成证明。
6. 提交成功后再撤销该条通知/未执行排程，静默更新组摘要、应用详情与 widget 投影；界面刷新失败不能重新执行完成/生成下一期。若业务完成已落盘而通知清理失败，如实区分“完成已保存、通知待刷新”，由幂等对账清理，不反过来伪报业务未完成或重做整次命令。

**【工程建议·正文点击与失效态】**每条子通知正文只按稳定身份打开对应**本地待办详情**，离线即可读取、编辑和完成，不先跳对话、不发模型请求。对象已删除/清空或通知绑定版本失效时诚实显示“该提醒已失效/待办已删除或更新”；若当前对象仍存在，可在重新读取后展示当前详情并说明旧提醒已失效，不能偷偷把旧完成命令套到新版本/下一期。读取失败应展示“读取失败”而非冒充已删除；不可伪造空详情、恢复旧对象或将路由失败说成已完成。

## 5. Android widget 技术限制与 Flutter 集成

### 5.1 原生能力边界

【已核·平台】widget 是由宿主（通常桌面 launcher）展示的 RemoteViews，不是运行在桌面里的 Flutter 页面 [W01][W02][W05]。需要 provider receiver、AppWidgetProviderInfo XML、初始布局与对应资源；同一 provider 可存在多个 appWidgetId，**不能假设每类只能放一个**。

- RemoteViews 支持有限的原生布局/控件，如 LinearLayout、FrameLayout、RelativeLayout、TextView、ImageView 等；不支持任意自定义 View 及受支持类的任意子类。Android 12/API 31 后才增加 CheckBox/Switch 等能力，本批只读不依赖这些新交互 [W02][W05]。
- 触摸与纵向滑动是 widget 支持的主要手势，不是一个可任意手势导航的应用容器 [W01]。固定摘要无需列表 adapter、内嵌编辑器、交互图表或完整历史日历。
- 资源/尺寸由 launcher 的网格、设备、字体缩放、横竖屏和可调整大小决定；固定内容不等于固定物理像素。API 31+ targetCellWidth/Height 可改善默认格数，API 26–30 需 minWidth/minHeight 等兼容值；适配窄宽度和大字号 [W07][W08]。
- onUpdate/receiver 不能长期占用主线程，官方以约 10 秒为接收器响应边界；重计算交给短后台任务，不能在 receiver 中同步拉起一整套 Flutter 页面/网络流程 [W04]。
- API 26+ requestPinAppWidget 只是请求，须先问 launcher 是否支持；用户拒绝无失败回调，方法接受请求不等于已成功添加 [W06][W09]。保留系统手动添加路径。
- API 35 已弃用部分旧集合刷新 API，参考页建议 RemoteCollectionItems 与 updateAppWidget 等替代 [W06]。本批固定摘要宜避免新增 RemoteViewsService/旧集合架构。
- Android 16/API 36 的 NOT_KEYGUARD 类别表达不应出现在锁屏的意图，但官方注明由宿主尊重，不是对所有桌面/锁屏实现的强制保密保证 [W03]。金额、体重、标题本身就是桌面可见数据；无论是否声明类别，都不能称为“受应用沙箱遮蔽的 UI”。

【已核·平台，区分 target 与 compile】Android 17 文档规定，对 **target ≥37** 的 widget RemoteViews 位图更新严格执行内存上限（6 × 当前显示宽 × 高字节），超限抛 IllegalArgumentException；target ≤36 记录告警 [W10]。**本仓 compile 37 / target 36 不因 compile 版本就触发 target 37 的该项严格分支。**不过位图仍有宿主内存成本，不能据此放大截图。

【已核·实现参考，非稳定 API 契约】AOSP 官方 GitHub 镜像当前 main 的 RemoteViews.java 定义子 RemoteViews 嵌套上限 10；它针对 addView/RemoteViews 组合深度，**不是普通 XML ViewGroup 的十层限制** [I01]。本批不依赖临界值设计布局。该镜像未钉特定 Android 发布 tag，数值不能当 OEM/API 26–36 的统一承诺。

### 5.2 三种主要集成路线

| 方案 | 已核能力/代价 | 本批判断 |
| --- | --- | --- |
| **Kotlin RemoteViews + MethodChannel** | Flutter 官方支持用平台通道传简单结构化数据；需自行写六类 provider/布局、私有缓存及刷新桥；可共用基类/渲染器 [F01][W02] | **推荐**。只读固定摘要的需求与平台能力直接匹配，能避免新引入 Glance/额外 Flutter 引擎生命周期；这是本批建议，不是已经实现 |
| **home_widget 0.10.0 + 原生布局/Glance** | 发布者明确仍需原生 widget；saveWidgetData/updateWidget 提供数据与刷新桥。发布包通过私有 HomeWidgetPreferences 持久化；HomeWidgetProvider 将其交给原生 onUpdate [P07] | 可选。能省桥接样板，但其“有返回值”不证明 launcher 已完成重绘；仍须写数据投影、六类摘要、过期处理。版本整合仍未核通过 |
| **Kotlin Jetpack Glance** | 使用 Kotlin/Compose 风格描述 widget，底层仍是 AppWidget/RemoteViews；不是 Flutter Widget，也不等同直接复用任意 Compose 页面 [W07] | 可行候选。home_widget 包引入 Glance 1.2.0，但本次未独立验证本仓启用 Compose/Glance 构建链；固定摘要不必为此扩大改造 |

【已核·插件】home_widget 0.10.0 的 renderFlutterWidget 是把 Flutter Widget 渲染成 PNG 文件，不是把 Flutter 引擎嵌入 launcher [P07]。**不推荐本批六类文字摘要采用整张截图路线**：图像有内存、字体缩放、可访问性和更新成本；本次未证明在无 UI/headless 场景可可靠复用该渲染路径。包中的 generator 等其他能力未全面核读，不列为本次已验证方案。

【已核·插件】本会话读到 home_widget 新增的时间型更新工具使用 AlarmManager，可在 exact 可用时使用 exact，否则回落 inexact；并非自动获得不受限制的实时刷新。**本批已经接受 ≥30 分钟周期，不需要为了 widget 去索取 exact 权限或启用该定时增强。**

### 5.3 数据桥与一致性

【工程建议】

- Flutter 业务存储是唯一权威；原生 widget 读取单向、可重建的私有投影，不直接反向写 todo/习惯信封。只读点击只导航，不能偷带勾选/打卡操作。
- 业务提交成功后，在同一写后流程派生摘要并原子提交一个带 schemaVersion、revision、computedAt、dateKey/zone 的投影，再请求更新已添加的 widget。用单个 JSON/单次提交避免多个键逐个写入造成混合版本。home_widget 的 saveWidgetData 是逐次提交，并不会自动把多次调用合成业务事务。
- 缓存读者与写者应保持应用默认进程；不要新增 android:process 后假设 SharedPreferences 仍然具备跨进程强一致性。主/后台多个 Flutter isolate 的 JSON 写队列同样要处理互斥与陈旧快照。
- 失效事件包括：成功写入、删除/完成、清空全部/模块、恢复备份、单位/显示配置变化、日期和时区变化。清空后不能继续展示旧金额/旧笔记。
- 读取失败不同于空库；显示失败或明确保留“上次更新”内容，不把错误写成 0。数据可在 launcher 进程可见，投影应最小化，不含密钥、对话上下文或整本笔记正文。
- 快照只保存“本月支出=100”不足以支持跨月自动变更；todo/习惯等今日摘要也需跨日重算。可用带日期/月键的有限投影供原生选择当前日/月，或由共享后台任务调用同源 Dart 聚合再生成新投影。前者要界定覆盖范围，过期后标陈旧；后者要控制引擎启动成本。**不能周期性重画同一份旧摘要就称为更新了数据。**

## 6. widget 更新时间语义与六类摘要

### 6.1 三种时间，不混为一个 SLA

| 触发 | 已核事实与本批推荐语义 |
| --- | --- |
| 业务写入后更新 | 应用可主动调用 updateAppWidget，不受 updatePeriodMillis 的“30 分钟频率”约束 [W04][W06]；提交成功后尽快投影/请求刷新，不能给未实测的秒级保证 |
| 无写入、时间流逝 | updatePeriodMillis 低于 30 分钟不支持，置 0 可关闭；WorkManager 可做替代周期但也受系统省电限制 [W03][W04]。用户接受的是“配置周期不短于 30 分钟且可能延后”，不是“最长 30 分钟必刷新一次” |
| launcher 真正显示 | 更新请求成功不是绘制完成/用户看见的回执。computedAt 是数据计算时间，不是拿当前时间覆盖一个陈旧快照后的假更新时间 |

【工程建议】六类摘要共用一份数据读取/投影和一个唯一周期任务（例如配置 30 分钟）；只在至少存在一个已添加 widget 时运行，最后一个移除后取消。若选 WorkManager 统一驱动，可将 provider 的 updatePeriodMillis 置 0，避免六个 provider 再叠六份独立周期任务。**30 分钟是本批配置选择，不是 WorkManager 的平台最小值（后者为 15 分钟）。**

保留初次添加、应用启动/恢复前台、数据变更和系统允许的日期/时区事件刷新；不假设 DATE_CHANGED/TIME_TICK 的 Manifest 声明就能保证每夜或每分钟唤醒。系统限制、强停、设备关机期间不作新鲜度保证；恢复后展示当前摘要可更新，但这不构成补发已过期通知。

### 6.2 固定重点摘要的可行落点

**【用户已定】六类摘要如下，不再以工程示例替换已答内容。**右列仅说明刷新原因；容纳条数、排版等仍属后续设计，不改变摘要主题。

| 类别 | 用户已选的固定重点摘要 | 无写入也可能变化的原因/实现边界 |
| --- | --- | --- |
| todo | **逾期/今日计数 + 少量标题** | 本地日期跨日、截止时刻经过、时区变化；复用模块既有分组口径，不另创桌面统计规则 |
| items | **最近到期**的少量物品及到期信息 | 本地日期跨日、时区变化、相对到期文案变化；不能仅用临期/过期计数替代最近到期摘要 |
| notes | **最近更新标题** | 主要由写入驱动；不展开笔记正文，不必为笔记单独建周期引擎 |
| habits | **今日状态 + 连续天数** | 本地日跨日、时区变化；今日状态与连续天数均需从同一日期口径计算 |
| ledger | **本月支出** | 当前设备当地月份变化、时区变化；复用账本既有金额统计口径，不改成今日收支/笔数，跨月须重算而非只改月份标签 |
| weight | **最新值及变化** | 新记录、单位变化；变化的比较基准与单位换算复用体重模块已有口径，不能只显示记录日期而漏掉变化 |

不把完整日历、完整账本、长笔记或每秒倒计时塞入本批 widget；点击进入对应本地模块即可。金额、体重与标题按上述已答摘要展示并遵守 §5.1、§5.3 的桌面可见/最小投影边界；本次不新增隐私开关、筛选器、配置活动或桌面写操作。

## 7. 每日习惯：日期、连续天数、时区与 DST

### 7.1 自然日模型

【已核·平台】Android java.time 自 API 26 可用；LocalDate 表示不含时区的日历日期，ZoneId 提供瞬间与本地日期时间转换所需规则 [T01]。Dart timezone 提供随包时区数据库和 TZDateTime，flutter_timezone 提供设备标识；二者职责不同 [P05][P06]。

【工程建议】每次成功打卡保存唯一键 `(habitId, dateKey)`；dateKey 为操作**提交时**设备有效本地自然日，另保留实际记录时间戳/时区作解释信息。业务是否“今天”不能按 UTC 日期判断。

- 仅允许今天；历史日历只读，过去日期和未来日期都不开放补记。不能沿用分析师草稿的“今天或以前”。
- 同日多次操作幂等，不产生第二次打卡；多 isolate/连续点击须在持久化层保护唯一性。
- 表单/对话开始于 23:59、提交于 00:01 时重新核对日期；不能把旧页面缓存的“今天”写成昨日。必要时请用户确认当前日，不静默补记昨日。
- 历史 dateKey 一旦写入，不因后来换时区将旧时间戳重新归属另一日。日历按日期键渲染，未创建/未打卡/已打卡与读取失败分开。
- 不靠午夜 worker 清零数据；“今日状态”是查询时的派生值。没跑后台任务不影响下次打开正确计算今天。

### 7.2 连续天数的建议口径

【工程建议，统计定义尚待需求落账】今天已打卡，从今天向前数连续已打卡日；今天未打卡而昨日已打卡，则从昨日向前数，今天尚未结束不提前判断；昨日也未打卡则当前连续为 0。不早于习惯创建日，日历保留真实空白，不用负面评价文案。

按年月日/日历日序运算（可将纯日期映射成统一的日期序数），**不能用两个本地零点的 difference.inDays 直接判断相邻日**。DST 日可能为 23 或 25 小时；也不能通过本地时刻连续 add(Duration(days: 1)) 实现每日日期迭代。

### 7.3 时区与 DST 边界

**【用户已定·U17 / B9-F03 + B9-D23 / AD026】有时刻 todo 跟随当前设备当地墙钟；1 天/7 天按当地日历日，10 分钟/1 小时按实际时长；DST 已选择 A“显式消歧”，不再待决。**先解析截止墙钟，再做相应日历或时长运算；日历运算得到的提醒墙钟也可能进入 gap/overlap，须同样处理，不能借库默认行为绕过已定规则。

| 场景 | 已定规则或工程边界 |
| --- | --- |
| 有时刻 todo 跨时区 | 【用户已定】保持业务日期/几点含义，按当前 ZoneId 重算；旧 epoch/偏移仅为派生结果，不永久固定。重算不重置同截止周期消费 |
| 习惯跨时区旅行 | 【工程建议】今天跟设备时区，历史 dateKey 冻结；跨日期变更线按键幂等，不伪造补签。这不是新习惯业务裁决 |
| 系统日期手改 | 【工程建议】保留已有数据，不删暂时显示为未来的记录，当前连续统计不计晚于当前日的键；纯离线无法证明设备时钟真实 |
| 新建/编辑遇 gap | 【D23 已定】要求改选有效时间；不自动把不存在时刻平移、舍入或伪报已排程 |
| 新建/编辑遇 overlap | 【D23 已定】让用户明确选第一次/第二次，保留该 occurrence；不得自动选较早瞬间或在两次各发一次 |
| 既有排程重算遇无效或未选歧义 | 【D23 已定】仅挂起该条提醒，显著标“时间需确认”，保留原值、不消费、不假报安排，其他条不受影响；任务本身不删除，也不让整批停止 |
| 不同 tzdata 版本 | 【未核】Dart 内置规则与 Android OS 可能不同；插件原生重新解释墙钟，不保证与 Dart 派生 epoch 完全一致，双库一致性未实测 |

**已选 A 的工程落点（尚未实现）：**保留原墙钟、zone、第一次/第二次选择及解析 revision；输入或重算先做有效性检查，不把“自动归一化”或“挂起即已安排”当成功。既有待确认条保持独立状态与原值，消歧后按新建/编辑或原周期恢复的来源规则及 §4.4 本模式有效窗复核；不追超窗历史、不重置消费。之后换设备时区仍按新 zone 重新解释，保存偏移不意味着切为固定绝对瞬间。状态字段、UI 提示、持久化与原生桥接的完整设计尚未完成。

> **历史未选、不可执行：**原比较方案 B“gap 按跳时长度自动平移、overlap 固定选较早瞬间”未被用户选择。即使显示了转换说明，也不能将它作为本批默认或后台兜底；库若自动归一化，须在业务门处检测，不能沿用为已选规则。

**【2027 纽约算例，解析核对而非应用实测】**以下沿用此前本机时区库 `America/New_York` 的离线 UTC 往返结果，本轮未重跑或联网，不保证未来时区法律/数据库不变。最终通知仍过 DND、08:05 顺延及本模式有效窗。

| 边界 | 输入与可验证结果 | 已选规则的含义 |
| --- | --- | --- |
| 春季：2027-03-14 | 当地 02:00 跳到 03:00，**02:30 不存在**。强套 -05:00 得 07:30Z，往返为 03:30 -04:00；强套 -04:00 得 06:30Z，往返为 01:30 -05:00，均不等于输入 | 新建/编辑须改选有效时间；既有无效排程仅挂起该条。03:30 -04:00 = 07:30Z 是有效时刻，但不能自动拿它替换用户原值 |
| 秋季：2027-11-07 | **01:30 两次发生**：第一次 **01:30 -04:00 = 05:30Z**，第二次 **01:30 -05:00 = 06:30Z**，相差一小时 | 用户选一次。若又选“截止时”，第一次对应 [05:30Z, 05:31Z)，第二次对应 [06:30Z, 06:31Z)，不能跨两次延长槽或生成第二个消费额度；未选则挂起该条 |

工程复核可用 API 26+ `ZoneId.of("America/New_York").getRules().getValidOffsets(localDateTime)` 检出 0/2 个偏移，再用明确偏移的 `ZonedDateTime.ofStrict(...)` 避免默认归一化；`getTransition(...)` 可辅助说明跳时，不能借其自动平移执行历史未选 B。这是基于 java.time 模型 [T01] 的实现建议，未运行这些 Java API，也未实测 Dart timezone/原生双库。分钟/小时先解析截止瞬间再减实际时长；日级先做日历运算再显式消歧。

现有 `NotificationService.init()` 的 `_ready` 会短路重复初始化；`_initTimezone()` 只在初始化中调用且其 bool 未用于终止 init 成功路径（`notification_service.dart:93–115,259–269`）。故不能把初始化一次取过时区当作已支持 D23/D25。本文只登记已定行为与工程边界，不改 expiry，不构成完整方案、迁移或桥接交付证明。

## 8. 已定映射与待工程设计/实测

### 8.1 已定业务与 AD025 / AD026 映射

**D12、D24、D23、D25 四项均已由用户真实答复关闭，不再列当前业务待决，也不将已选规则写回待批准建议。**以下台账编号按本轮用户提供的信息引用：**AD025 = 通知分组与动作，AD026 = 时间边缘**；本文不修改或冒称重新核查外部台账。工程细节尚需设计/实现/实测，不等于这些业务尚未回答。

| 编号/主题 | 已定内容与适用范围 | 本报告落点 |
| --- | --- | --- |
| B9-F01 / U15 | 既有有效未消费周期允许本模式窗内迟发，不等于新建/编辑过去基础点自动补排。非截止时严格 `now < D`，仅截止时按 D25；不设其他宽限。恢复路线仍属工程一致性建议 | §1.2、§4.3–§4.6 |
| B9-F02 | 默认 D−1 07:00；显式偏移才以 D 23:59 为隐含截止；另可自定义实际提醒日期/时刻，不叠减提前量，各模式区分保存 | §1.2、§4.4 |
| B9-F03 / U17 | 当前设备当地墙钟；1 天/7 天用当地日历日，10 分钟/1 小时用实际时长；DST 依 D23 已选规则 | §4.4、§7.3 |
| B9-F04 | DND 22:00–08:00，落窗顺延 08:05、不消费；实际执行再查本模式窗，不因静默或截止时而豁免 | §4.2–§4.6 |
| B9-D24 / AD025 | 分条通知并分组，声音按单条设置，组摘要不可额外响铃、不新增消费；摘要刷新不重发子项 | §1.2、§4.3、§4.7 |
| B9-D12 / AD025 | 通知直接完成；正文点击本地详情，可离线编辑/完成，不跳对话，无稍后提醒。后台有效性、持久化与幂等边界保留，失效/失败不假报完成 | §1.2、§4.7 |
| B9-D23 / AD026 | 选择 A 显式消歧：新建/编辑 gap 改有效时间，overlap 选第一次/第二次；既有排程重算遇无效或未选歧义仅挂起该条，标时间需确认、保留原值、不消费、不假报安排，其他条不受影响 | §1.2、§4.4–§4.6、§7.3 |
| B9-D25 / AD026 | 仅截止时采用这次发生的 [HH:mm:00, 下一分钟:00)，可发布一次，上界起跳过；提前/自定义仍 `now < D`。系统可拖过整槽而漏发，DND 不绕过，日期 only 23:59 顺延次日 08:05 超窗跳过 | §1.2、§4.2–§4.6、§7.3 |
| 已触发后改期 | 改到新的未来截止日期可建新业务周期重算，仍检查基础点；同周期最多一次，技术 generation/恢复不重置额度 | §4.4 |
| 六类只读 widget | todo 逾期/今日计数+少量标题；items 最近到期；notes 最近更新标题；habits 今日状态+连续天数；ledger 本月支出；weight 最新值及变化 | §6.2 |

**已定边界检查示例：**若截止时选 15:00，15:00:00.000 为包含起点，15:00:00.020 在槽内，15:01:00.000 为排除上界；提前/自定义在 `now = D` 即不允许发布，不共享该槽。秋季必须使用选定的那一次 occurrence，不能第二次同名 HH:mm 再提醒。普通有效性门、同周期消费与 DND 门同时有效，不能由分钟槽反向承诺必达。

> **历史未选、不可执行：**原“所有模式都用严格截止瞬间并取消/放弃截止时”及“把截止时暗改为提前 1 分钟”的比较方案均未选。当前执行口径是 D25；不能继续标为推荐待答，也不能把自定义或其他提前模式扩大一分钟。DST 自动平移/固定选早的未选方案见 §7.3，亦不可执行。

### 8.2 待工程设计与实现，不是业务未答

本研究给出能力依据、已定行为及关键安全边界，**不构成完整工程方案、数据迁移或 Dart/原生桥接已完成的证明**。以下为后续必须补足的设计范围/未实现项，不派生任务、不在本次实施：

| 工程范围 | 尚需明确并实现的契约 | 当前证据状态 |
| --- | --- | --- |
| 时间模型与发布门 | 模式身份、原墙钟/zone/occurrence、D/M0/M1、消歧挂起、DND 顺延及恢复状态的一致表示；按已定半开区间比较，不能由 epoch 相等误判模式 | §4.4 仅示意字段与约束，无完整 schema 或实现 |
| 存储与迁移 | 旧数据兼容、截止版本/数据世代、消费账、清空/恢复、幂等完成与下一期生成的可恢复提交及跨引擎互斥 | JSON 不天然提供这些跨文件/引擎保证；完整迁移、异常恢复方案及验证未完成 |
| 原生触发与后台桥接 | Dart/原生同一时间语义和有效性门，重启/授权/时区事件接入，后台初始化、超时/中断、原生与业务存储交接 | 现有插件默认行为有 §4.5 缺口，受控适配与完整桥接未实现/未验证 |
| 通知分组与动作 | 独立子项与摘要生命周期、有限渠道/提示策略、无额外摘要声音、完成 action 的版本校验/稳定幂等键、提交后清理与失败反馈 | §4.7 安全要求保留，不是动作回调、分组或后台持久化已通过 |
| 本地详情与 widget | 稳定路由/失效态、离线编辑/完成、原子摘要投影、清空失效、六类摘要及单一周期刷新 | 只有可行落点与建议，非页面/数据桥/六类 provider 交付 |

现有静默默认、系统渠道/静音可覆盖响铃意图、exact 非必达、每日习惯不补记及只读 widget 的边界不变。对完整设计/实现缺口的诚实保留，不得反写为重新询问四项已答业务。

### 8.3 未实测范围与验收风险

- 新 todo 排程/消费账、D23 显式消歧、D25 分模式有效窗、数据迁移、受控原生门、通知分组/动作、本地详情和六类 widget 均无本研究新增实现或运行证明；不能拿业务已答或本报告示意字段宣称开发完成。
- home_widget 0.10.0 与既有插件/AGP/Kotlin/资源裁剪的真实整合构建、R8 release、API 26/31/33/34/35/36 及 OEM 真机仍未验证；分组提示策略、后台回调、冷启动与原生/Dart 双时区库亦未集成实测。
- 生命周期风险仍含 OEM 自启动/电池策略、不同 launcher、Doze 相近多条、强停恢复、撤权再授权、关机/首次解锁跨点、手改时间及跨时区。没有跨 OEM 的划掉最近任务或精确送达保证。
- 时间验收需覆盖 D25 的 M0 包含、槽内毫秒延迟、M1 排除及系统拖过整槽；非截止时的 `now = D` 跳过且不扩宽；DND 不消费，日期 only 23:59 顺延次日 08:05 超窗；D23 新建/编辑 gap 改选、overlap 选一次、既有无效/未选歧义仅该条挂起并保留原值/不消费/不假报安排，其他条继续；默认 D−1 07:00 与显式偏移 D 23:59、日历日与实际时长、新建过去点不排、恢复原周期与改期新周期不混淆。
- D12/D24 验收仍需覆盖离线/冷启动直接完成、前后台并发与重复点击幂等、旧版本/已删除/已完成不误改或重复生成下一期、初始化/读取/写入/中断恢复失败不假报完成；正文直达本地详情与诚实失效/读取失败态，不跳对话、无稍后提醒；混合静默/有声分条分组，摘要创建/刷新/清理不额外响铃、不新增消费、不重发子项。六类 widget 仍需验证摘要、清空失效、跨日/月/时区及读取失败。这里只列验收风险，不派生执行任务。
- 旧 APK 静态信息只证明既有基线曾产包；纽约 2027 算例此前仅用本机 Python zoneinfo 离线往返核对，未实测 Java/Dart。本轮只读同一报告并作定向文字修订和全稿一致性审阅；未重开联网调查，未运行校验脚本、应用构建、单测、集成测试、E2E、模拟器/真机、服务或子代理。新增研究运行证据为零，不将文稿收口冒称工程/实测通过。

## 9. 来源登记：标题、URL、访问日期与适用版本

**访问日期统一为 2026-11-26。**Android 规范域名 developer.android.com 本机直连超时；本会话通过 Google 官方中国镜像 `https://developer.android.google.cn` 的相同路径（英文 `?hl=en`）核读原文。下表给规范 URL；这不是依赖未读的搜索摘要。部分指南含 API 37 的新增内容，本文按 target 36 与运行版本条件分别使用，未混为本批强制行为。

### 9.1 Android 官方

| 编号 | 标题 / URL | 访问日期 | 适用版本与本次用途 |
| --- | --- | --- | --- |
| A01 | Schedule alarms — https://developer.android.com/develop/background-work/services/alarms/schedule | 2026-11-26 | API 26–36 中相关闹钟语义；12+/14+ 条件、重启、撤权、不精确一小时前提 |
| A02 | Schedule exact alarms are denied by default — https://developer.android.com/about/versions/14/changes/schedule-exact-alarms | 2026-11-26 | Android 14+，新装 target 33+ exact 特殊访问 |
| A03 | Notification runtime permission — https://developer.android.com/develop/ui/views/notifications/notification-permission | 2026-11-26 | Android 13/API 33+；普通通知授权与拒权 |
| A04 | Create and manage notification channels — https://developer.android.com/develop/ui/views/notifications/channels | 2026-11-26 | Android 8/API 26+；重要性、声音、用户控制与不可变属性 |
| A05 | Optimize for Doze and App Standby — https://developer.android.com/training/monitoring-device-state/doze-standby | 2026-11-26 | Android 6/API 23+；本仓支持设备全部覆盖，含 allow-while-idle 频控 |
| A06 | AlarmManager API reference — https://developer.android.com/reference/android/app/AlarmManager | 2026-11-26 | PendingIntent 闹钟、进程回收、权限撤销、低电限制；不同 API 的条件 |
| A07 | Intent API reference — https://developer.android.com/reference/android/content/Intent | 2026-11-26 | BOOT_COMPLETED、LOCKED_BOOT_COMPLETED、TIME_SET、TIMEZONE_CHANGED；Android 15 离开 stopped state 的开机广播语义 |
| A08 | PeriodicWorkRequest API reference — https://developer.android.com/reference/androidx/work/PeriodicWorkRequest | 2026-11-26 | AndroidX WorkManager；周期 ≥15 分钟、可延迟 |
| A09 | Task scheduling — https://developer.android.com/develop/background-work/background-tasks/persistent | 2026-11-26 | WorkManager 持久化、重启恢复；不是准点保证 |
| A10 | Behavior changes: all apps (Android 15) — https://developer.android.com/about/versions/15/behavior-changes-all | 2026-11-26 | Android 15+ 运行时；force-stop 取消 PendingIntent、widget 禁用 |
| A11 | Behavior changes: all apps (Android 16) — https://developer.android.com/about/versions/16/behavior-changes-all | 2026-11-26 | Android 16 运行时；JobScheduler/WorkManager 配额变化 |
| W01 | App widgets overview — https://developer.android.com/develop/ui/views/appwidgets/overview | 2026-11-26 | widget 用途、手势、尺寸与 Android 12 增强 |
| W02 | Create a basic widget — https://developer.android.com/develop/ui/views/appwidgets | 2026-11-26 | provider/元数据/原生布局、launcher 宿主、RemoteViews 限制 |
| W03 | AppWidgetProviderInfo API reference — https://developer.android.com/reference/android/appwidget/AppWidgetProviderInfo | 2026-11-26 | updatePeriodMillis ≥30 分钟；API 31 尺寸、API 36 NOT_KEYGUARD |
| W04 | Create an advanced widget — https://developer.android.com/develop/ui/views/appwidgets/advanced | 2026-11-26 | 全量/局部更新、周期 0 关闭、主动刷新、receiver 时间边界 |
| W05 | RemoteViews API reference — https://developer.android.com/reference/android/widget/RemoteViews | 2026-11-26 | 受支持布局/控件与 API 31 新增控件；不把 API 35 DrawInstructions 当 API 26 基线 |
| W06 | AppWidgetManager API reference — https://developer.android.com/reference/android/appwidget/AppWidgetManager | 2026-11-26 | API 26 pin、主动更新、多实例、API 35 集合 API 弃用 |
| W07 | Create an app widget (Glance) — https://developer.android.com/develop/ui/compose/glance/create-app-widget | 2026-11-26 | 原生 Glance/元数据、API 31 尺寸与低版本兼容属性 |
| W08 | Provide flexible widget layouts — https://developer.android.com/develop/ui/views/appwidgets/layouts | 2026-11-26 | Android 12+ 响应/精确尺寸布局及 launcher 回落边界 |
| W09 | Widget discoverability — https://developer.android.com/develop/ui/views/appwidgets/discoverability | 2026-11-26 | API 26+ pin 请求与用户添加路径 |
| W10 | Behavior changes: Apps targeting Android 17 or higher — https://developer.android.com/about/versions/17/behavior-changes-17#memory-limit-widget | 2026-11-26 | **target ≥37** 位图硬上限；target ≤36 仅告警的区别 |
| T01 | java.time package / LocalDate / ZoneId — https://developer.android.com/reference/java/time/package-summary ; https://developer.android.com/reference/java/time/LocalDate ; https://developer.android.com/reference/java/time/ZoneId | 2026-11-26 | API 26+；自然日、时间戳、时区规则与时长/日历量区别 |

### 9.2 Flutter 官方、插件发布者与实现参考

插件源码核读是**对应版本的发布产物**，不是拿 repository main 假冒已锁版本。P01/P04/P05/P06 的源码来自本机 `.pub-cache/hosted/pub.dev/<包名-版本>/`，版本由应用 lock 与 package_config 核对；P07 来自本会话单独下载的发布归档，只作文本读取，未执行其中代码/构建脚本。

| 编号 | 标题 / URL | 访问日期 | 适用版本与读取方式 |
| --- | --- | --- | --- |
| F01 | Write platform-specific code with platform channels — https://docs.flutter.dev/platform-integration/platform-channels | 2026-11-26 | Flutter 官方当前文档；MethodChannel、结构化消息、线程约束，非特定 widget 插件保证 |
| F02 | Built-in Kotlin migration for app developers — https://docs.flutter.dev/release/breaking-changes/migrate-to-built-in-kotlin/for-app-developers | 2026-11-26 | AGP 9 迁移；Flutter 3.44+ 兼容关闭模式、启用 built-in Kotlin 需 3.47+ 的文档条件 |
| P01 | flutter_local_notifications 23.0.3 README / CHANGELOG / Android 与 Dart 源码 — https://pub.dev/packages/flutter_local_notifications/versions/23.0.3 ; https://pub.dev/api/packages/flutter_local_notifications | 2026-11-26 | 本机锁定 23.0.3 发布产物；README 68、215–378、380–469、926–968 行及 Android boot/schedule/receiver 源码；API 查询版本元数据 |
| P02 | flutter_local_notifications changelog — https://pub.dev/packages/flutter_local_notifications/changelog | 2026-11-26 | 在线核读 23.0.4 与 23.0.3/23.0.0 条目；不能据此宣称 Android 提醒缺口已修 |
| P03 | workmanager package metadata — https://pub.dev/api/packages/workmanager ; https://pub.dev/packages/workmanager | 2026-11-26 | 0.10.10 的 SDK 约束与版本快照；本机 lock 指向 Android 子包 0.10.9 |
| P04 | workmanager_android 0.10.9 发布源码 — https://pub.dev/packages/workmanager_android/versions/0.10.9 | 2026-11-26 | 本机对应版本 `android/build.gradle`、Manifest；compile 35 / min 23 / AndroidX WorkManager 2.11.2 / AGP 9 条件分支 |
| P05 | timezone 0.11.2 package metadata / CHANGELOG — https://pub.dev/api/packages/timezone ; https://pub.dev/packages/timezone | 2026-11-26 | API 元数据 + 本机 0.11.2 CHANGELOG；未独立解析时区二进制数据库 |
| P06 | flutter_timezone 5.1.1 metadata / Android source — https://pub.dev/api/packages/flutter_timezone ; https://pub.dev/packages/flutter_timezone | 2026-11-26 | API 元数据 + 本机对应版本 Gradle/Manifest，Flutter ≥3.22 / Dart ≥3.4 |
| P07 | home_widget 0.10.0 README / changelog / release archive — https://pub.dev/packages/home_widget ; https://pub.dev/packages/home_widget/changelog ; https://pub.dev/api/packages/home_widget ; https://pub.dev/api/archives/home_widget-0.10.0.tar.gz | 2026-11-26 | 本会话下载版本 0.10.0；亲读 pubspec、Android Gradle、HomeWidgetProvider/Plugin/Scheduler、Dart render/update/pin API；未集成构建 |
| I01 | AOSP RemoteViews.java (official GitHub mirror) — https://github.com/aosp-mirror/platform_frameworks_base/blob/main/core/java/android/widget/RemoteViews.java | 2026-11-26 | 原文经 raw.githubusercontent.com 同路径核读；main 未钉发布 tag，仅作嵌套实现参考，不作为 SDK/OEM 统一保证 |

## 10. 范围、原创与执行状态

- 本报告仅研究 Android / Flutter / 插件平台能力；**没有读取、反编译或复制 Loop Habit Tracker 或 Microsoft To Do 的代码、资源、算法实现或文案**。参考 APK 身份仅引用主理人必读记录，不把其 Manifest 当本产品实现方案。
- 本次只读研究使用仓内文件、本机已有插件产物、已有 APK 静态信息及上述官方/发布者资料；未把其他会话遗留的 `/tmp` 文件当证据。
- 仓库唯一写入目标为本文件；不更新 WORKING-CONTEXT、决定台账、草稿、pubspec/lock、代码或原型，不创建派生任务。
- 未启动 Docker、后端、开发服务器、构建、模拟器或测试进程；没有本任务新增运行服务需要回收，也未停止既有服务。外部 `/tmp` 文件保持不碰。本报告的“可行”不表示测试已通过或平台保证送达。
