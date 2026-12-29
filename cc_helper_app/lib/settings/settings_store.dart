// ============================================================================
// settings/settings_store.dart —— 设置页的**读写通道**（信封 + 轻偏好）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-1（主信封字段）
//       + docs/android/requirements/aux-ui.md §2（各分组落位）
//       + requirements/overview.md OV-2（写入以落盘成功为成功）
//
// 【写入口径】
//   · **一切写走 `StorageService.commit`**（改内存库 → `save()` → 失败**快照
//     回滚**）；本文件**不碰 RawStore**（文件 IO 只在 storage 层发生）；
//   · 体重设置（单位 / 身高 / 目标）走 `PersistedWeightRepository.saveProfile`
//     → 与对话里的 `weight.settings` 工具**同一份数据**（aux-ui §2「两入口同源」）；
//   · 轻偏好（免打扰时段 / 今日简报 / 界面语言 / 每日规划仪式）走
//     `shared_preferences`（§1.3「轻偏好 KV」；**密钥不入此库**）。
//
// 【只读纪律】
//   设置页**不产生任何业务记录**（aux-ui §2）→ 这里只改偏好与阈值；
//   体重单位切换**只改展示单位**，历史克数不动（B1.2/B1.7 不重算）。
// ============================================================================

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../agent/briefing.dart';
import '../agent/context_window.dart';
import '../agent/daily_ritual.dart'
    show DailyRitualPrefKeys, DailyRitualSettings;
import '../agent/data_repositories.dart';
import '../agent/domain_models.dart';
import '../agent/persisted_data.dart';
import '../core_logic/core/core.dart';
import '../core_logic/memory/background_budget.dart' show kBackgroundBudgetPref;
import '../notify/dnd_window.dart' show parseHhMmToMinute;
import '../storage/envelope.dart'
    show kNoteHistoryMaxLimit, kNoteHistoryMinLimit;
import '../storage/storage_service.dart';
import 'settings_models.dart';

/// 轻偏好键（**集中登记**，避免各页面各写各的）。
class SettingsPrefKeys {
  const SettingsPrefKeys._();

  /// 免打扰开始（`HH:mm`）。
  static const String dndStart = 'cc_helper.dnd_start';

  /// 免打扰结束（`HH:mm`）。
  static const String dndEnd = 'cc_helper.dnd_end';

  /// 今日简报开关。
  static const String briefingEnabled = 'cc_helper.briefing_enabled';

  /// 今日简报**频控日**（本地自然日 `YYYY-MM-DD`；每自然日一次）。
  static const String briefingSentDate = 'cc_helper.briefing_sent_date';

  /// 晚报按本地日期独立防重。
  static const String eveningSentDate = 'cc_helper.evening_sent_date';

  /// 通知域 · **挂起台账**（免打扰静默计数 / 通知未发出的补报条目）。
  ///
  /// ⚠️ 批 6（client-notify-b6）新增：内容 = JSON 数组（itemId + 到期日 + 档位）。
  static const String pendingAlerts = 'cc_helper.pending_alerts';

  /// 通知域 · **准点预排台账**（已排程的「物品 + 档位 + 到达日」）。
  ///
  /// ⚠️ 批 6（client-notify-b6）新增：内容 = JSON 数组。
  static const String scheduledAlerts = 'cc_helper.scheduled_alerts';

  /// 通知域 · **是否已请求过通知权限**（再次被拒不反复索权 · PRO-AC-05）。
  static const String notifyPermissionRequested =
      'cc_helper.notify_permission_requested';

  /// 通知域 · **一次性引导是否已展示**（PRO-AC-05）。
  static const String notifyGuideShown = 'cc_helper.notify_guide_shown';

  /// 通知域 · **电池优化白名单一次性引导是否已展示**（批 P0-3 · 提醒必达：
  ///   未加入时只引导一次，再次打开设置页不反复打扰）。
  static const String batteryGuideShown = 'cc_helper.battery_guide_shown';

  /// 通知域 · **准点提醒一次性引导是否已展示**（批 P0-3 · 提醒必达：
  ///   未授权时只引导一次，再次打开设置页不反复打扰）。
  static const String exactAlarmGuideShown =
      'cc_helper.exact_alarm_guide_shown';

  /// 通知域 · **未送达提醒已读确认键**（批 P0-3 · 提醒必达：
  ///   内容 = JSON 数组 `todoId|deadlineRevision`；确认只认领本周期，
  ///   新一轮提醒 revision 变了 → 重新出现）。
  static const String missedReminderAcks = 'cc_helper.missed_reminder_acks';

  /// todo 提醒 · **「待办到期提醒」总开关**（批 10 · AD-030 · AUX-AC-19；
  ///   未设置 → **开**）。
  ///
  /// ⚠️ 与信封 `db['notify']` 的「**物品**到期提醒」**分键**：那一键只管物品
  ///   扫描链（`alert_orchestrator.dart`），本键只管 todo 发布链 → 两条链
  ///   各自可关、互不误伤（AD-030：行改标「物品到期提醒」）。
  static const String todoReminderEnabled = 'cc_helper.todo_reminder_enabled';

  /// 今天页 · **冲突判定缓冲**（分钟；未设置 / 非法 → 默认 0）。
  static const String todayConflictBufferMinutes =
      'cc_helper.today_conflict_buffer_minutes';

  /// 跨域联动 · 规则 ① 开关（P1-5：物品 3 天内到期 → 待办建议；未设置 → 开）。
  static const String linkExpiryTodo = 'cc_helper.link_expiry_todo';

  /// 跨域联动 · 规则 ② 开关（P1-5：待办逾期 → 次日简报置顶；未设置 → 开）。
  static const String linkOverdueBriefing = 'cc_helper.link_overdue_briefing';

  /// 跨域联动 · 规则 ③ 开关（P1-5：习惯连续中断 3 天 → 简报中性事实提示；
  /// 未设置 → 开）。
  static const String linkHabitBreak = 'cc_helper.link_habit_break';

  /// todo 提醒 · **可见通知子项台账**（批 9 S5 · §4.1 分条分组：组摘要按
  ///   当前有效子项数重建；内容 = JSON 数组 `{todoId, notificationId, title}`。
  ///   ⚠️ 仅呈现态（摘要计数），不承载业务事实——权威永远在 todo 信封）。
  static const String todoNotifyChildren = 'cc_helper.todo_notify_children';

  /// 笔记出网 ·「已说明」的**端点指纹集合**（批 9 S7 · AD-024 / 工程设计
  ///   §6.3；内容 = JSON 数组。⚠️ 只存端点指纹，不存密钥明文、不存笔记内容
  ///   ——NOTE-AC-13 日志 / 存储纪律）。读写实装在 `chat/notes_egress_prefs.dart`
  ///   （批 9 S8a 自 S7 并回集中表，键值不变、行为零变化）。
  static const String notesEgressExplained = 'cc_helper.notes_egress_explained';

  /// 界面语言代码。
  static const String cloudAsr = 'cc_helper.cloud_asr';

  /// 显示语言。
  static const String language = 'cc_helper.language';

  /// 主题档位（`system` / `light` / `dark`；独立键，不进主信封）。
  static const String themeMode = 'cc_helper.theme_mode';

  /// 日常安排分组（`date` / `module`；未设置按模块分组，不进业务信封）。
  static const String scheduleGrouping = 'cc_helper.schedule_grouping';

  /// 工具箱 · **开发文本组是否隐藏**（P1-7：未设置 → **显示但默认折叠**）。
  ///
  /// ⚠️ 只影响工具目录浏览态的分组展示：隐藏后首屏不再出现开发文本分组，
  ///   但搜索 / 点「开发文本」分类仍可找到并打开这些工具（不删工具）。
  static const String devToolsHidden = 'cc_helper.dev_tools_hidden';

  /// 工具箱 · **收藏工具集合**（设计 3.3.4 / Q4：内容 = JSON 数组（工具 id
  ///   字符串）；未设置 / 非法 JSON → 按空收藏处理，可由用户重新点星重建）。
  ///
  /// ⚠️ 仅工具目录「收藏」区展示态，不承载业务事实：不进备份信封、不在
  ///   `clearSlots`、不进 `ModuleKey`（同 `devToolsHidden` 轻偏好口径）。
  static const String toolFavorites = 'cc_helper.tool_favorites';

  /// 笔记 · **每条标签个数上限**（PA-0B-gap Q2：设计 2.10 Q2 拍板「标签上限
  ///   由用户在设置里自选，默认 3 个」；内容 = 闭集字符串 `'3'` / `'5'` /
  ///   `'10'`，未设置 / 解析失败 / 闭集外 → 默认 3，不猜）。
  ///
  /// ⚠️ 轻偏好口径（同 `scheduleGrouping` / `themeMode`）：不进业务信封、
  ///   不加备份键、不加清空槽、不进 `ModuleKey`——换机 / 重装后回默认 3
  ///   （设置行文案不承诺迁移，如实口径）。
  static const String noteMaxTags = 'cc_helper.note_max_tags';

  /// 笔记 · **每篇修改记录保留条数**（原型 `noteHistoryLimit`：1–1000，
  ///   默认 10；内容 = 正整数，越界 / 脏值经 [resolveNoteHistoryLimit] 回默认）。
  ///
  /// ⚠️ 轻偏好口径（同 [noteMaxTags]）：上限不进业务信封、不进备份、不加清空
  ///   槽——历史条目本身在笔记信封里随备份迁移，只有这个上限换机后回默认。
  static const String noteHistoryLimit = 'cc_helper.note_history_limit';

  /// 数据中心 · **列表显示偏好**（原型 `savedRecordListSettings`：每页行数
  ///   1–100 默认 10、分页开关默认开）。
  ///
  /// ⚠️ **两项同一个版本化值**（JSON `{rowsPerPage, paginated}`）：避免只写
  ///   一半造成「行数是新值、开关还是旧值」的半截状态；缺键 / 脏值经
  ///   [resolveRecordListSettings] 整条目回默认。
  /// ⚠️ 轻偏好口径（同 [noteMaxTags]）：不进业务信封、不进备份、不加清空槽
  ///   ——换机 / 重装后回默认 10 行 + 分页开。
  static const String recordListSettings = 'cc_helper.record_list_settings.v1';

  /// 对话 · **上下文窗口档位**（PA-0C-gap Q1 · 拍板项 A：设计 4.10 Q1 拍板
  ///   「8 / 12 / 20 三档，默认 12」；存 `int`，缺省 / 非法回退默认档
  ///   [kContextWindowMaxEntries]）。
  ///
  /// ⚠️ 轻偏好口径（同 `noteMaxTags` / `themeMode`）：独立键、不进业务信封、
  ///   不进备份信封、不新增清空槽、不进 journal / `ModuleKey`。
  static const String chatContextWindow = 'cc_helper.chat_context_window';

  /// 对话 · **偏好可信度阈值档位**（PA-1B 裁决 6：设计 1.3.3 / Q1 / Q7 拍板
  ///   「0.3 / 0.5 / 0.7 三档，默认 0.5」；内容 = 闭集字符串 `'0.3'` /
  ///   `'0.5'` / `'0.7'`，未设置 / 解析失败 / 闭集外 → 默认 0.5，不猜）。
  ///
  /// ⚠️ 轻偏好口径（同 [chatContextWindow]）：独立键、不进业务信封、不进备份
  ///   信封、不新增清空槽、不进 journal / `ModuleKey`——换机 / 重装后回默认
  ///   0.5（设置行文案不承诺迁移，如实口径）。
  /// ⚠️ 发送侧过滤（`chat_controller` → `personal_memory_context` 的
  ///   `sendablePreferences`）与设置页共用 [resolvePreferenceConfidenceThreshold]
  ///   解析，**不反向依赖 `settings_controller`**（文件头依赖方向约束）。
  static const String prefConfidenceThreshold =
      'cc_helper.pref_confidence_threshold';

  /// 对话 · **候选提议过期时长档位**（天；PA-1B 裁决 6 拍板 30 / 90 / 180，
  ///   默认 90；存 `int`，缺省 / 脏值回退默认档 90）。
  ///
  /// ⚠️ 只在**生成候选提议时**读取（换算 `expiresAt = now + N 天`）；
  ///   已生成条目的过期时间不随设置变（裁决 6）。轻偏好口径同上。
  static const String prefCandidateTtlDays =
      'cc_helper.pref_candidate_ttl_days';

  /// 物品到期**巡检提醒**的提前天数（PA-2B 步骤 9：设计第四章 §5 :617 /
  ///   §9-C5 :678「物品到期提前 N 天提醒，默认 3 天」，用户 2026-12-11 开工
  ///   确认拍板「做：新增独立设置项」；内容 = 闭集字符串 `'1'` / `'3'` /
  ///   `'7'` / `'14'` / `'30'`，未设置 / 解析失败 / 闭集外 → 默认 3，不猜）。
  ///
  /// ⚠️ 轻偏好口径（同 [noteMaxTags] / [prefConfidenceThreshold]）：不进业务
  ///   信封、不进备份、不新增清空槽、不进 journal / `ModuleKey`——换机 / 重装后
  ///   回默认 3（设置行文案不承诺迁移，如实口径）。
  /// ⚠️ 与信封 `db['threshold']`（临期阈值，默认 7）是**两套相互独立的提前
  ///   天数**：临期阈值驱动既有 `alert_orchestrator` 分档提醒，本键只驱动
  ///   「每天首次打开 APP 一次」的巡检汇总提醒。
  static const String expiryCheckAheadDays =
      'cc_helper.expiry_check_ahead_days';

  /// 物品到期**巡检提醒**的**频控日**（本地自然日 `YYYY-MM-DD`；每天首次
  ///   打开 APP 检查一次，同一物品同一天不重复提醒）。
  ///
  /// ⚠️ 只在四个例外之外写入：免打扰窗口内 / 通知总开关关闭 / 物品读失败
  ///   一律**不写**（条件解除后的下一次进入前台再检查并送达）；没有到期物品 /
  ///   已发送 / 发送失败被拒都照写（照既有物品提醒的降级口径，不重试刷屏）。
  static const String expiryCheckSentDate = 'cc_helper.expiry_check_sent_date';

  /// 自动备份周期（字符串闭集 `daily` / `weekly` / `monthly`）。
  ///
  /// ⚠️ 独立 SharedPreferences 轻偏好：不进业务/备份信封，不新增清空槽、
  ///   journal 或 `ModuleKey`。
  static const String autoBackupCycle = 'cc_helper.auto_backup_cycle';

  /// 自动备份保留份数（int 闭集 2 / 4 / 8）。
  ///
  /// ⚠️ 独立 SharedPreferences 轻偏好：不进业务/备份信封，不新增清空槽、
  ///   journal 或 `ModuleKey`。
  static const String autoBackupRetentionCount =
      'cc_helper.auto_backup_retention_count';

  /// 后台自主思考预算（版本化 JSON，包含用户确认的金额或 Token 上限）。
  static const String backgroundBudget = kBackgroundBudgetPref;
}

/// 自动备份周期的合法轻偏好值（存盘代码为字符串）。
const List<String> kAutoBackupCycleOptions = <String>[
  'daily',
  'weekly',
  'monthly',
  'manual',
];

/// 自动备份周期默认每周。
const String kDefaultAutoBackupCycle = 'weekly';

/// 自动备份保留份数的合法轻偏好值。
const List<int> kAutoBackupRetentionCountOptions = <int>[2, 4, 8];

/// 自动备份保留份数默认 4 份。
const int kDefaultAutoBackupRetentionCount = 4;

/// 轻偏好读写口（**密钥不入此库**，§1.3）。
abstract class SettingsPrefs {
  /// 构造轻偏好。
  const SettingsPrefs();

  /// 读字符串（未设置 = null）。
  String? getString(String key);

  /// 读布尔（未设置 = null）。
  bool? getBool(String key);

  /// 读整数（未设置或存储值非 int = null）。
  int? getInt(String key);

  /// 写字符串。
  ///
  /// ⚠️ **非抛语义（评审 C16）**：既有调用方（简报 / 仪式频控 `markSent`）
  ///   是「写完继续呈现」，不能被平台拒写打断；需要在写侧如实判失败的
  ///   路径用 [trySetString]。
  Future<void> setString(String key, String value);

  /// 写布尔（非抛语义同 [setString]；需如实判失败用 [trySetBool]）。
  Future<void> setBool(String key, bool value);

  /// 写整数。
  Future<void> setInt(String key, int value);

  /// 写入字符串并**如实回「有没有落盘」**（评审 C10 / C16）。
  ///
  /// 默认实现：沿用 [setString] 并视为成功（内存实现不会失败）；生产实现
  /// [SharedSettingsPrefs] 覆盖为检查底层 bool。仪式设置写口用这一对方法，
  /// 不改变 [setString] / [setBool] 对既有调用方的语义（否则简报 / 仪式
  /// `markSent` 等“写完再呈现”的路径会被写失败打断）。
  Future<bool> trySetString(String key, String value) async {
    await setString(key, value);
    return true;
  }

  /// 写布尔并如实回「有没有落盘」（同 [trySetString]）。
  Future<bool> trySetBool(String key, bool value) async {
    await setBool(key, value);
    return true;
  }
}

/// 读取失败时允许本地操作，但不能把未加载的偏好当作允许上传。
class UnavailableSettingsPrefs extends MemorySettingsPrefs {}

/// 进程内轻偏好（**测试与偏好读不出来时的兜底**）。
class MemorySettingsPrefs extends SettingsPrefs {
  /// 构造内存偏好。
  MemorySettingsPrefs([Map<String, Object>? initial]) {
    if (initial != null) _values.addAll(initial);
  }

  final Map<String, Object> _values = <String, Object>{};

  @override
  String? getString(String key) {
    final value = _values[key];
    return value is String ? value : null;
  }

  @override
  bool? getBool(String key) {
    final value = _values[key];
    return value is bool ? value : null;
  }

  @override
  int? getInt(String key) {
    final value = _values[key];
    return value is int ? value : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    _values[key] = value;
  }

  @override
  Future<void> setInt(String key, int value) async {
    _values[key] = value;
  }
}

/// `shared_preferences` 实现（**生产口径**）。
class SharedSettingsPrefs extends SettingsPrefs {
  /// 构造偏好实现。
  const SharedSettingsPrefs(this.prefs);

  /// 底层偏好实例。
  final SharedPreferences prefs;

  @override
  String? getString(String key) => prefs.getString(key);

  @override
  bool? getBool(String key) => prefs.getBool(key);

  @override
  int? getInt(String key) {
    final value = prefs.get(key);
    return value is int ? value : null;
  }

  @override
  Future<void> setString(String key, String value) async {
    await prefs.setString(key, value);
  }

  @override
  Future<void> setBool(String key, bool value) async {
    await prefs.setBool(key, value);
  }

  @override
  Future<bool> trySetString(String key, String value) async {
    var saved = false;
    try {
      saved = await prefs.setString(key, value);
    } on Object {
      saved = false;
    }
    if (saved) return true;
    try {
      await prefs.reload();
    } on Object {
      // reload 失败不改变结论：本次没有确认落盘。
    }
    return false;
  }

  @override
  Future<bool> trySetBool(String key, bool value) async {
    var saved = false;
    try {
      saved = await prefs.setBool(key, value);
    } on Object {
      saved = false;
    }
    if (saved) return true;
    try {
      await prefs.reload();
    } on Object {
      // reload 失败不改变结论：本次没有确认落盘。
    }
    return false;
  }

  @override
  Future<void> setInt(String key, int value) async {
    try {
      if (!await prefs.setInt(key, value)) {
        throw StateError('偏好未保存：$key');
      }
    } on Object {
      try {
        await prefs.reload();
      } on Object {
        // 保留原始写失败错误，不暴露未落盘的缓存值。
      }
      rethrow;
    }
  }
}

/// 轻偏好 Provider（**生产 = shared_preferences**）。
///
/// ⚠️ 偏好读不出来（平台通道未就绪 / 测试环境未装 mock）→ **降级为进程内
///   偏好**：不阻断启动，也不谎称「已保存到磁盘」。
///
/// ⚠️ **批 6 / client-notify-b6**：本 Provider 从 `settings_controller.dart`
///   **上移到本文件**——通知编排层（`chat_controller.dart`）也要读轻偏好
///   （免打扰时段 / 简报频控），而上移后依赖方向仍是
///   `settings → agent / storage`，**不与 `chat_controller.dart` 成环**
///   （`settings_controller.dart` 依赖 `chat_controller.dart`，反向依赖会成环）。
final settingsPrefsProvider = FutureProvider<SettingsPrefs>((ref) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return SharedSettingsPrefs(prefs);
  } on Object {
    return UnavailableSettingsPrefs();
  }
});

/// 每条笔记标签上限的**轻量信号源**（PA-0B-gap Q2 · 步骤 5）。
///
/// 读 [settingsPrefsProvider] 的**当前快照**（`.value`）经
/// [resolveNoteMaxTags] 解析：偏好未就绪（`prefs == null`）→ 传 null →
/// 默认 `kNoteMaxTags` 3（不阻塞、不猜）。
///
/// ⚠️ 它是 `chat_controller.dart` `toolServicesProvider` 的**重建信号源**
///   ——放本文件（settings 层）避免 chat ↔ settings import 环：
///   `SettingsController.setNoteMaxTags` 写成功后 invalidate 本 Provider →
///   连带重建 toolServicesProvider（对话链与界面链同一上限口径）。
///   **不可** watch settings 一组的 Notifier（`settings_controller.dart` 已
///   import `chat_controller.dart`，反向依赖成环；且任意 busy / actionError
///   翻转都会重建全部仓储）。
final noteMaxTagsProvider = Provider<int>((ref) {
  final prefs = ref.watch(settingsPrefsProvider).value;
  return resolveNoteMaxTags(prefs?.getString(SettingsPrefKeys.noteMaxTags));
});

/// 每篇笔记修改记录保留条数的**轻量信号源**（F2）。
///
/// 与 [noteMaxTagsProvider] 同款：读偏好当前快照经 [resolveNoteHistoryLimit]
/// 解析，偏好未就绪 → 默认 10（不阻塞）。写成功后控制器 invalidate 本
/// Provider → 命令层（写侧裁剪）与设置页同帧换值。
final noteHistoryLimitProvider = Provider<int>((ref) {
  final prefs = ref.watch(settingsPrefsProvider).value;
  return readNoteHistoryLimit(prefs);
});

/// 读取每篇笔记修改记录保留条数（偏好未就绪 / 脏值 → 默认 10）。
int readNoteHistoryLimit(SettingsPrefs? prefs) =>
    resolveNoteHistoryLimit(prefs?.getInt(SettingsPrefKeys.noteHistoryLimit));

/// 写入每篇笔记修改记录保留条数（1–1000；越界拒绝、落盘失败返回 `false`）。
///
/// ⚠️ 只写轻偏好；历史的实际裁剪由 `SettingsController.setNoteHistoryLimit`
///   接着做（先发布新值、再裁剪，裁剪失败按旧值回滚，保持两者一致）。
Future<bool> writeNoteHistoryLimit(SettingsPrefs prefs, int limit) async {
  if (limit < kNoteHistoryMinLimit || limit > kNoteHistoryMaxLimit) {
    return false;
  }
  try {
    await prefs.setInt(SettingsPrefKeys.noteHistoryLimit, limit);
    return true;
  } on Object {
    return false;
  }
}

/// 数据中心「列表显示」偏好的**轻量信号源**（原型 `savedRecordListSettings`）。
///
/// 与 [noteMaxTagsProvider] 同款：读偏好当前快照经
/// [resolveRecordListSettings] 解析，偏好未就绪 → 传 null → 默认 10 行 +
/// 分页开（不阻塞首屏）。
///
/// ⚠️ 写成功后 `SettingsController.setRecordListSettings` invalidate 本
///   Provider → 八类列表（含已在导航栈里的页面）同一帧切到新偏好。
final recordListSettingsProvider = Provider<RecordListSettings>((ref) {
  final prefs = ref.watch(settingsPrefsProvider).value;
  return resolveRecordListSettings(
    prefs?.getString(SettingsPrefKeys.recordListSettings),
  );
});

/// 读取对话上下文窗口档位（PA-0C-gap Q1 · 拍板项 A）。
///
/// 偏好未就绪（`prefs == null`）、未设置或存有非法值时，统一经
/// [resolveContextWindowEntries] 回退默认档 [kContextWindowMaxEntries]（12）。
int readChatContextWindow(SettingsPrefs? prefs) {
  return resolveContextWindowEntries(
    prefs?.getInt(SettingsPrefKeys.chatContextWindow),
  );
}

/// 写入对话上下文窗口档位（PA-0C-gap Q1 · 拍板项 A）。
///
/// 只接受 [kContextWindowChoices] 三档（8 / 12 / 20）；闭集外值直接返回
/// `false`（不落盘、不猜；OV-5）。底层写入失败返回 `false`（OV-2：写入以
/// 落盘成功为成功，不假报成功）。
Future<bool> writeChatContextWindow(SettingsPrefs prefs, int entries) async {
  if (!kContextWindowChoices.contains(entries)) return false;
  try {
    await prefs.setInt(SettingsPrefKeys.chatContextWindow, entries);
    return true;
  } on Object {
    return false;
  }
}

/// 读取「偏好可信度阈值」档位（PA-1B 裁决 6：0.3 / 0.5 / 0.7，默认 0.5）。
///
/// 与 [readChatContextWindow] 同款通道：偏好未就绪（`prefs == null`）、
/// 未设置或存有非法值时，统一经 [resolvePreferenceConfidenceThreshold]
/// 回退默认档 [kDefaultPreferenceConfidenceThreshold]（0.5）。
///
/// ⚠️ **发送侧过滤与设置页读同一口径**：`chat_controller` 组装请求时经本函数
///   现读档位并传给 `personal_memory_context` 的 `sendablePreferences`；
///   **不经 `settings_controller`**（反向依赖成环，见文件头）。
double readPreferenceConfidenceThreshold(SettingsPrefs? prefs) {
  return resolvePreferenceConfidenceThreshold(
    prefs?.getString(SettingsPrefKeys.prefConfidenceThreshold),
  );
}

/// 写入「偏好可信度阈值」档位（PA-1B 裁决 6：只接受三档）。
///
/// 闭集外值直接返回 `false`（不落盘、不猜；OV-5）；底层写入失败返回
/// `false`（OV-2：写入以落盘成功为成功，不假报成功）。
Future<bool> writePreferenceConfidenceThreshold(
  SettingsPrefs prefs,
  double value,
) async {
  if (!isPreferenceConfidenceThresholdOption(value)) return false;
  try {
    await prefs.setString(
      SettingsPrefKeys.prefConfidenceThreshold,
      preferenceConfidenceThresholdCode(value),
    );
    return true;
  } on Object {
    return false;
  }
}

/// 读取「候选提议过期时长」档位（天；PA-1B 裁决 6：30 / 90 / 180，默认 90）。
///
/// 偏好未就绪 / 未设置 / 非法值 → 经 [resolvePreferenceCandidateTtlDays]
/// 回退默认档 [kDefaultPreferenceCandidateTtlDays]（90）。
int readPreferenceCandidateTtlDays(SettingsPrefs? prefs) {
  return resolvePreferenceCandidateTtlDays(
    prefs?.getInt(SettingsPrefKeys.prefCandidateTtlDays),
  );
}

/// 写入「候选提议过期时长」档位（天；只接受 [kPreferenceCandidateTtlDayOptions]
/// 三档）。
///
/// 闭集外值返回 `false`（不落盘、不猜；OV-5）；底层写入失败返回 `false`
/// （OV-2）。
Future<bool> writePreferenceCandidateTtlDays(
  SettingsPrefs prefs,
  int days,
) async {
  if (!kPreferenceCandidateTtlDayOptions.contains(days)) return false;
  try {
    await prefs.setInt(SettingsPrefKeys.prefCandidateTtlDays, days);
    return true;
  } on Object {
    return false;
  }
}

/// 读「物品到期巡检提醒」提前天数（PA-2B 步骤 9：1/3/7/14/30，默认 3）。
///
/// 偏好未就绪 / 未设置 / 脏值 → 经 [resolveExpiryCheckAheadDays] 回默认 3
/// （字符串闭集口径；不猜）。
int readExpiryCheckAheadDays(SettingsPrefs? prefs) {
  return resolveExpiryCheckAheadDays(
    prefs?.getString(SettingsPrefKeys.expiryCheckAheadDays),
  );
}

/// 写「物品到期巡检提醒」提前天数（只接受 [kExpiryCheckAheadOptions] 五档）。
///
/// 闭集外值返回 `false`（不落盘、不猜；OV-5）；落盘失败返回 `false`
/// （OV-2：写入以落盘成功为成功，不假报成功）。
Future<bool> writeExpiryCheckAheadDays(SettingsPrefs prefs, int days) async {
  if (!kExpiryCheckAheadOptions.contains(days)) return false;
  try {
    return await prefs.trySetString(
      SettingsPrefKeys.expiryCheckAheadDays,
      '$days',
    );
  } on Object {
    return false;
  }
}

/// 读「物品到期巡检提醒」频控日（本地自然日 `YYYY-MM-DD`；未设置 → null）。
String? readExpiryCheckSentDate(SettingsPrefs? prefs) {
  return prefs?.getString(SettingsPrefKeys.expiryCheckSentDate);
}

/// 写「物品到期巡检提醒」频控日。
///
/// 返回 true = 已落盘。调用方在写失败时用**进程内兜底**防同日重复
/// （照简报 `_briefingSentDate` 先例）。
Future<bool> writeExpiryCheckSentDate(
  SettingsPrefs prefs,
  String dateKey,
) async {
  try {
    return await prefs.trySetString(
      SettingsPrefKeys.expiryCheckSentDate,
      dateKey,
    );
  } on Object {
    return false;
  }
}

/// 读取自动备份周期；未设置 / 非法值 → 默认每周，不猜。
String readAutoBackupCycle(SettingsPrefs? prefs) {
  try {
    final stored = prefs?.getString(SettingsPrefKeys.autoBackupCycle);
    return kAutoBackupCycleOptions.contains(stored)
        ? stored!
        : kDefaultAutoBackupCycle;
  } on Object {
    return kDefaultAutoBackupCycle;
  }
}

/// 写自动备份周期（只接受 [kAutoBackupCycleOptions]；落盘失败返回 `false`）。
Future<bool> writeAutoBackupCycle(SettingsPrefs prefs, String cycle) async {
  if (!kAutoBackupCycleOptions.contains(cycle)) return false;
  try {
    return await prefs.trySetString(SettingsPrefKeys.autoBackupCycle, cycle);
  } on Object {
    return false;
  }
}

/// 读取自动备份保留份数；未设置 / 非法值 → 默认 4 份，不猜。
int readAutoBackupRetentionCount(SettingsPrefs? prefs) {
  try {
    final stored = prefs?.getInt(SettingsPrefKeys.autoBackupRetentionCount);
    return kAutoBackupRetentionCountOptions.contains(stored)
        ? stored!
        : kDefaultAutoBackupRetentionCount;
  } on Object {
    return kDefaultAutoBackupRetentionCount;
  }
}

/// 写自动备份保留份数（只接受 [kAutoBackupRetentionCountOptions]；落盘失败返回 `false`）。
Future<bool> writeAutoBackupRetentionCount(
  SettingsPrefs prefs,
  int count,
) async {
  if (!kAutoBackupRetentionCountOptions.contains(count)) return false;
  try {
    await prefs.setInt(SettingsPrefKeys.autoBackupRetentionCount, count);
    return true;
  } on Object {
    return false;
  }
}

/// 对话上下文窗口档位控制器（PA-0C-gap Q1 · 拍板项 A）。
///
/// 放本文件（settings 存储层）避免 `chat_controller.dart` ↔
/// `settings_controller.dart` 成环（与 [noteMaxTagsProvider] 同口径）：
///   · 读取：未就绪时同步回退默认档 [kContextWindowMaxEntries]（12），
///     [settingsPrefsProvider] 就绪后经 `ref.listen` 合并落盘值（不重建自身）；
///   · 写入：[setEntries] 串行落盘，闭集外值或落盘失败返回 `false` 且不改状态。
class ChatContextWindowNotifier extends Notifier<int> {
  Future<void> _writeTail = Future<void>.value();

  @override
  int build() {
    ref.listen<AsyncValue<SettingsPrefs>>(settingsPrefsProvider, (_, next) {
      final prefs = next.value;
      if (prefs != null) {
        state = readChatContextWindow(prefs);
      }
    });
    return readChatContextWindow(ref.read(settingsPrefsProvider).value);
  }

  /// 写入并落盘新的上下文窗口档位（只接受 [kContextWindowChoices] 三档）。
  ///
  /// 闭集外值或落盘失败返回 `false` 且不改状态（OV-2 / OV-5）。
  Future<bool> setEntries(int entries) {
    if (!kContextWindowChoices.contains(entries)) {
      return Future<bool>.value(false);
    }
    final operation = _writeTail.then((_) async {
      if (!ref.mounted) return false;
      try {
        final prefs = await ref.read(settingsPrefsProvider.future);
        if (!ref.mounted) return false;
        final ok = await writeChatContextWindow(prefs, entries);
        if (!ok || !ref.mounted) return false;
        state = entries;
        return true;
      } on Object {
        return false;
      }
    });
    _writeTail = operation.then((_) {});
    return operation;
  }
}

/// 对话上下文窗口档位 Provider（8 / 12 / 20 三档，缺省 / 非法回退 12）。
final chatContextWindowProvider =
    NotifierProvider<ChatContextWindowNotifier, int>(
      ChatContextWindowNotifier.new,
    );

/// 今日简报的**频控存储**（轻偏好；每自然日一次 · PRO-AC-09）。
class SettingsBriefingFrequency implements BriefingFrequency {
  /// 构造频控存储。
  const SettingsBriefingFrequency(this.prefs);

  /// 轻偏好。
  final SettingsPrefs prefs;

  @override
  Future<bool> alreadySent(String dateKey) async {
    return prefs.getString(SettingsPrefKeys.briefingSentDate) == dateKey;
  }

  @override
  Future<void> markSent(String dateKey) async {
    await prefs.setString(SettingsPrefKeys.briefingSentDate, dateKey);
  }
}

// ---------------------------------------------------------------------------
// 每日规划仪式 · 轻偏好读写（P1-A · PA-2A 步骤 7）
// ---------------------------------------------------------------------------
//
// 【键与默认值的归属】键在 `DailyRitualPrefKeys`、默认值在 `kRitualDefault*`
//   （`agent/daily_ritual.dart`，步骤 5 定义）；归一只有
//   `DailyRitualSettings.resolve` 一处。本段**只搬运键**，不另立默认值。
//   ⚠️ 频控两枚日期键（晨 / 晚）不在本段：实现是步骤 6 的
//     `PrefsDailyRitualFrequency`（`notify/daily_ritual_trigger.dart`，多了
//     headless 写后的 `reload`）——这里**不再写第二份**，避免键逻辑分叉。
//   ⚠️ 不 import `notify/daily_ritual_trigger.dart`：那边 import 了本文件
//     （成环），所以读侧照 `DailyRitualSettings.resolve` 同一路径再包一层，
//     两处等价性由 `test/settings/daily_ritual_settings_test.dart` 钉住。

/// 读每日规划仪式设置（开关 / 晨晚推送时刻 / 可用窗口）。
///
/// 偏好未就绪（`prefs == null`）/ 未设置 / 非法 → 回默认（开 / 07:30 /
/// 20:00 / 08:00–22:00），与 `loadDailyRitualSettings` 同一条解析路径。
DailyRitualSettings readDailyRitualSettings(SettingsPrefs? prefs) {
  return DailyRitualSettings.resolve(
    enabled: prefs?.getBool(DailyRitualPrefKeys.enabled),
    morningPushTime: prefs?.getString(DailyRitualPrefKeys.morningPushTime),
    eveningPushTime: prefs?.getString(DailyRitualPrefKeys.eveningPushTime),
    windowStart: prefs?.getString(DailyRitualPrefKeys.windowStart),
    windowEnd: prefs?.getString(DailyRitualPrefKeys.windowEnd),
  );
}

/// 写「每日规划仪式」开关（默认开）。
///
/// ⚠️ **只写这一枚键**：关 = 晨晚整段跳过，但**不删**已生成的当日草稿
///   （设计 §3.1）；草稿由自己的当日失效收尾。
/// ⚠️ 底层写入失败 → `false`（OV-2：写入以落盘成功为成功）。
Future<bool> writeDailyRitualEnabled(
  SettingsPrefs prefs, {
  required bool enabled,
}) async {
  try {
    return await prefs.trySetBool(DailyRitualPrefKeys.enabled, enabled);
  } on Object {
    return false;
  }
}

/// 写晨 / 晚推送时刻（`HH:mm`）。
///
/// · 两端都必须是合法时刻（接受 `H:mm` 写法，落盘统一补零成 `HH:mm`）；
///   任一端非法 → `false`，**不落盘、不猜**（OV-5）。
/// · 两枚键先后写：万一第二个写失败，第一个已落盘——本次回 `false`、界面
///   状态不更新，下一次整段写会覆盖（与 `setDndWindow` 的既有写口径一致）。
Future<bool> writeDailyRitualPushTimes(
  SettingsPrefs prefs, {
  required String morning,
  required String evening,
}) async {
  final morningMinute = parseHhMmToMinute(morning);
  final eveningMinute = parseHhMmToMinute(evening);
  if (morningMinute == null || eveningMinute == null) return false;
  try {
    final morningSaved = await prefs.trySetString(
      DailyRitualPrefKeys.morningPushTime,
      _hhmmOf(morningMinute),
    );
    if (!morningSaved) return false;
    return await prefs.trySetString(
      DailyRitualPrefKeys.eveningPushTime,
      _hhmmOf(eveningMinute),
    );
  } on Object {
    return false;
  }
}

/// 写可用窗口（`HH:mm` 起止；空闲 N 的被减数）。
///
/// 必须「两端都合法且起点 < 终点」；否则 `false`，**不落盘、不猜**（OV-5：
/// 空窗口 / 倒置窗口会让空闲 N 恒为 0，不当成用户意图记下）。
Future<bool> writeDailyRitualWindow(
  SettingsPrefs prefs, {
  required String start,
  required String end,
}) async {
  final startMinute = parseHhMmToMinute(start);
  final endMinute = parseHhMmToMinute(end);
  if (startMinute == null || endMinute == null || startMinute >= endMinute) {
    return false;
  }
  try {
    final startSaved = await prefs.trySetString(
      DailyRitualPrefKeys.windowStart,
      _hhmmOf(startMinute),
    );
    if (!startSaved) return false;
    return await prefs.trySetString(
      DailyRitualPrefKeys.windowEnd,
      _hhmmOf(endMinute),
    );
  } on Object {
    return false;
  }
}

/// 分钟数 → `HH:mm`（写侧归一；与 `DailyRitualSettings.resolve` 的输出同形）。
String _hhmmOf(int minute) {
  final hour = (minute ~/ 60).toString().padLeft(2, '0');
  final rest = (minute % 60).toString().padLeft(2, '0');
  return '$hour:$rest';
}

/// 设置页的**信封读写通道**（只改偏好与阈值，不产生业务记录）。
class SettingsStore {
  /// 构造设置仓储。
  SettingsStore({required this.session});

  /// 存储会话（**一次装载、全工程共用**）。
  final StorageSession session;

  /// 存储编排层。
  StorageService get storage => session.service;

  /// 确保存储已装载（**只装一次**）。
  Future<void> ensureReady() => session.ensureLoaded();

  /// 临期阈值（天；**只认合法闭集**，脏值回落默认）。
  ///
  /// ⚠️ **批 6 · C-B6-03**：走**公共解析**（与后台 isolate 同一口径）。
  int get threshold => resolveExpiryThreshold(getDB()?['threshold']);

  /// 到期提醒总开关（默认开）。
  bool get notifyEnabled => getDB()?['notify'] != false;

  /// 免打扰开关（默认关）。
  bool get dndEnabled => getDB()?['dnd'] == true;

  /// 体重设置（单位 / 身高 / 目标体重 / 目标日期）。
  Future<WeightProfile> weightProfile() async {
    final repo = PersistedWeightRepository(session: session);
    return repo.profile();
  }

  /// 写体重设置（**与 `weight.settings` 工具同一份数据**）。
  ///
  /// ⚠️ 只写 `weightSettings`（**不动历史记录的克数**）→ 单位切换是
  ///   「显示换算不重算」（B1.2/B1.7）。
  Future<bool> saveWeightProfile(WeightProfile profile) async {
    final repo = PersistedWeightRepository(session: session);
    try {
      await repo.saveProfile(profile);
      return true;
    } on ToolWriteException {
      return false;
    }
  }

  /// 写信封字段（阈值 / 提醒开关 / 免打扰）。
  ///
  /// ⚠️ **一切写走 `StorageService.commit`**：改内存库 → `save()` 落盘 →
  ///   失败**快照回滚**（OV-2：不改可见数据、不假报成功）。
  Future<bool> patchEnvelope(
    void Function(Map<String, dynamic> db) apply,
  ) async {
    final service = storage;
    return service.commit(() async {
      final db = getDB();
      if (db == null) return false;
      apply(db);
      return service.save(db, quiet: true);
    });
  }

  /// 写临期阈值。
  Future<bool> saveThreshold(int days) {
    if (!kExpiryThresholdOptions.contains(days)) {
      return Future<bool>.value(false);
    }
    return patchEnvelope((db) => db['threshold'] = days);
  }

  /// 写到期提醒总开关。
  Future<bool> saveNotifyEnabled(bool enabled) {
    return patchEnvelope((db) => db['notify'] = enabled);
  }

  /// 写免打扰开关。
  Future<bool> saveDndEnabled(bool enabled) {
    return patchEnvelope((db) => db['dnd'] = enabled);
  }
}

/// 未明确选择云端识别时，录音只在本机转写。
final cloudAsrProvider = Provider<bool>(
  (ref) =>
      ref
          .watch(settingsPrefsProvider)
          .value
          ?.getBool(SettingsPrefKeys.cloudAsr) ??
      false,
);
