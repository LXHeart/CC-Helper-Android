// ============================================================================
// settings/ · 设置页数据模型（**只放状态与常量**，不含控件与副作用）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/aux-ui.md §2（设置页八分组）
//       + docs/design/design-spec.md §3（设置页结构与布局）
//       + docs/android/architecture/development-plan.md §4 批 3
//
// 【口径】
//   · 设置页**不产生任何业务记录**（aux-ui §2 定位）→ 这里只有偏好与阈值；
//   · 单位切换 = **显示换算不重算**（aux-ui §2）→ 体重记录里的克数不动；
//   · 密钥**只在本机**、界面**只显示掩码**（OV-7 / AF-3 备份排除）；
//   · 读不出来就说读不出来（OV-3）→ 状态里有 [loadError]，不伪装成默认值。
//
// 【导出反馈口径（D-B7-03）】
//   · 通道结果分**三态**：成功 / **用户取消** / 调起失败（**不归并**）；
//   · **用户取消不是错误** → 中性文案 + **不走危险色**（不能说「没能调起来」）；
//   · 失败 / 无法确认 → 如实失败文案 + 危险色（OV-2 不假报成功）。
// ============================================================================

import 'dart:convert';

import '../agent/daily_ritual.dart'
    show
        DailyRitualSettings,
        kRitualDefaultEnabled,
        kRitualDefaultMorningPushTime,
        kRitualDefaultEveningPushTime,
        kRitualDefaultWindowStart,
        kRitualDefaultWindowEnd;
import '../storage/backup.dart';
import '../storage/envelope.dart'
    show
        kNoteHistoryDefaultLimit,
        kNoteHistoryMaxLimit,
        kNoteHistoryMinLimit,
        kNoteMaxTags;

/// 界面语言（**首期仅中文**；对话语言跟随界面语言，OQ-05）。
enum InterfaceLanguage {
  /// 简体中文。
  chinese('zh', '中文');

  const InterfaceLanguage(this.code, this.label);

  /// 语言代码（写进轻偏好）。
  final String code;

  /// 语言显示名。
  final String label;

  /// 由代码取语言（**不认识的一律回落中文**，不猜）。
  static InterfaceLanguage fromCode(String? code) {
    for (final item in InterfaceLanguage.values) {
      if (item.code == code) return item;
    }
    return InterfaceLanguage.chinese;
  }
}

/// 临期阈值的合法取值（**闭集**，照搬 storage 层的 `storageThresholdSet`）。
const List<int> kExpiryThresholdOptions = <int>[3, 7, 15, 30];

/// 数据中心列表 · **每页行数下界**（原型 `recordListSettings` 合法范围
///   1–100）。
const int kRecordListMinRows = 1;

/// 数据中心列表 · **每页行数上界**。
const int kRecordListMaxRows = 100;

/// 数据中心列表 · **默认每页行数**（原型 `recordListSettings.rowsPerPage = 10`）。
const int kRecordListDefaultRows = 10;

/// 数据中心「列表显示」偏好（原型 `savedRecordListSettings`）。
///
/// 两项**同进同出**：行数与分页开关写进同一个版本化 JSON 值，避免只落一半
/// 后冷启出现「行数是新值、开关还是旧值」的半截状态。
class RecordListSettings {
  /// 构造偏好。
  const RecordListSettings({
    this.rowsPerPage = kRecordListDefaultRows,
    this.paginated = true,
  });

  /// 默认值（原型：每页 10 行 + 分页开）。
  static const RecordListSettings defaults = RecordListSettings();

  /// 每页显示行数（1–100）。
  final int rowsPerPage;

  /// 是否分页展示（关闭 = 在可滑动窗口里显示全部记录）。
  final bool paginated;

  /// 行数是否落在合法区间。
  bool get isValid =>
      rowsPerPage >= kRecordListMinRows && rowsPerPage <= kRecordListMaxRows;

  /// 复制并覆盖字段。
  RecordListSettings copyWith({int? rowsPerPage, bool? paginated}) {
    return RecordListSettings(
      rowsPerPage: rowsPerPage ?? this.rowsPerPage,
      paginated: paginated ?? this.paginated,
    );
  }

  /// 落盘内容（**只要这两项**，以后加字段走新版本号）。
  Map<String, Object?> toJson() => <String, Object?>{
    'rowsPerPage': rowsPerPage,
    'paginated': paginated,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecordListSettings &&
          other.rowsPerPage == rowsPerPage &&
          other.paginated == paginated;

  @override
  int get hashCode => Object.hash(rowsPerPage, paginated);

  @override
  String toString() =>
      'RecordListSettings(rowsPerPage: $rowsPerPage, paginated: $paginated)';
}

/// 解析轻偏好里的「列表显示」值（**唯一口径**）。
///
/// 缺键 / 非 JSON / 行数不是 1–100 的整数 / 开关不是布尔 → 整条目回默认
/// （10 行 + 分页开），**不猜半截值**：宁可回默认，也不把脏数据当真值用。
RecordListSettings resolveRecordListSettings(String? raw) {
  if (raw == null || raw.isEmpty) return RecordListSettings.defaults;
  Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return RecordListSettings.defaults;
  }
  if (decoded is! Map) return RecordListSettings.defaults;
  final rows = decoded['rowsPerPage'];
  final paginated = decoded['paginated'];
  if (rows is! int || paginated is! bool) {
    return RecordListSettings.defaults;
  }
  final candidate = RecordListSettings(
    rowsPerPage: rows,
    paginated: paginated,
  );
  return candidate.isValid ? candidate : RecordListSettings.defaults;
}

/// 临期阈值默认值（expiry PRD §7.3）。
const int kDefaultExpiryThresholdDays = 7;

/// 临期阈值**合法闭集解析**（**唯一口径**：前台 `SettingsStore.threshold` 与
/// 后台 isolate 的运行时设置共用；脏值 → 默认 7）。
///
/// ⚠️ **批 6 · C-B6-03**：后台扫描原先直读信封原始值 → 与前台的闭集校验分叉
///   （脏值会让预排档位算成 `T12` 之类）→ 现在**同一处解析**。
int resolveExpiryThreshold(Object? raw) {
  if (raw is num && kExpiryThresholdOptions.contains(raw.toInt())) {
    return raw.toInt();
  }
  return kDefaultExpiryThresholdDays;
}

/// 物品到期**巡检提醒**的提前天数档位（PA-2B 步骤 9 · 设计第四章 §5 :617 /
/// §9-C5 :678：默认 3 天；用户 2026-12-11 开工确认拍板「做：新增独立设置项」）。
///
/// ⚠️ 与上面的临期阈值 [kExpiryThresholdOptions]（3/7/15/30）是**两套相互
///   独立的提前天数**：临期阈值驱动既有 `alert_orchestrator` 分档提醒，巡检
///   本组只驱动「每天首次打开 APP 一次」的汇总提醒。两者并存是用户知悉并
///   接受的代价（工单 §8 待定项 1）。
const List<int> kExpiryCheckAheadOptions = <int>[1, 3, 7, 14, 30];

/// 巡检提前天数的默认档（设计 :617「默认 3 天」）。
const int kDefaultExpiryCheckAheadDays = 3;

/// 巡检提前天数的**字符串闭集解析**（**唯一口径**：设置页写入、前台巡检
/// 读取共用；脏值 / 未设置 → 默认 3，不猜）。
///
/// ⚠️ **字符串闭集口径**（仿 [resolveNoteMaxTags] / [resolveTodoDefaultTiming]，
///   **不是** [resolveExpiryThreshold] 的 num 口径）：设置项写入侧落字符串，
///   读出后 `int.tryParse` 再判 [kExpiryCheckAheadOptions]；非字符串（含 num）、
///   解析失败、闭集外一律回默认 3。
int resolveExpiryCheckAheadDays(Object? raw) {
  if (raw is String) {
    final parsed = int.tryParse(raw);
    if (parsed != null && kExpiryCheckAheadOptions.contains(parsed)) {
      return parsed;
    }
  }
  return kDefaultExpiryCheckAheadDays;
}

/// 体重显示单位的合法取值（kg / 斤 / lb；照搬 L1 `weightUnits`）。
const List<String> kWeightUnitOptions = <String>['kg', 'jin', 'lb'];

/// 体重单位的显示名。
String weightUnitLabel(String unit) {
  switch (unit) {
    case 'kg':
      return '公斤';
    case 'jin':
      return '斤';
    case 'lb':
      return '磅';
    default:
      return unit;
  }
}

/// 待办**全局默认提醒时机**的合法取值（批 10 · AD-030 行 · AD-018 口径）。
///
/// ⚠️ **为什么只有四项**：全局默认时机在规划层（`ReminderGlobalSettings.defaultLead`）
///   只能表达「提前量」——`10m` / `1h` 按实际时长回退、`1d` / `7d` 按日历日回退
///   （AD-018）。`custom`（自定义日期时刻）是**单条**语义、`atDeadline` 与 `off`
///   是**排程/模式**语义，都不能作为新建任务的全局提前量 → 全局行只给四项；
///   单条编辑仍是 AD-018 全七项（表单侧归数据中心）。
const List<String> kTodoDefaultTimingOptions = <String>[
  '10m',
  '1h',
  '1d',
  '7d',
];

/// 全局默认提醒时机的产品默认（AD-018：有时刻任务默认提前 1 天）。
const String kDefaultTodoTimingLead = '1d';

/// 全局默认提醒时机的显示名。
String todoTimingLabel(String lead) {
  switch (lead) {
    case '10m':
      return '提前 10 分钟';
    case '1h':
      return '提前 1 小时';
    case '1d':
      return '提前 1 天';
    case '7d':
      return '提前 7 天';
    default:
      return '提前 1 天';
  }
}

/// 全局默认提醒时机的**闭集解析**（**唯一口径**：设置页写入、规划层读取共用）。
///
/// 脏值 / 未设置 → 产品默认 `1d`（AD-018；不猜）。
String resolveTodoDefaultTiming(Object? raw) {
  if (raw is String && kTodoDefaultTimingOptions.contains(raw)) return raw;
  return kDefaultTodoTimingLead;
}

/// 每条笔记标签上限的合法取值（**闭集**；P1-6 · Q2 拍板「上限用户自选」，
/// 档位 3/5/10，仿「临期阈值」选项卡模式；工单 PA-0B-gap §8.7 推荐档位）。
const List<int> kNoteMaxTagsOptions = <int>[3, 5, 10];

/// 每条笔记标签上限的**字符串闭集解析**（**唯一口径**：设置页写入、
/// 命令层 / 界面链读取共用；脏值 / 未设置 → 默认 [kNoteMaxTags] 3，不猜）。
///
/// ⚠️ **字符串闭集口径**（仿 [resolveTodoDefaultTiming]、**不是**
/// [resolveExpiryThreshold] 的 num 口径）：上限存轻偏好键（设置项写入侧
/// `setString` 落**字符串**），读出后 `int.tryParse` 解析、再对
/// [kNoteMaxTagsOptions] 闭集判断——解析失败 / 闭集外 / 非字符串 /
/// 未设置一律回默认，不猜。
int resolveNoteMaxTags(Object? raw) {
  if (raw is String) {
    final parsed = int.tryParse(raw);
    if (parsed != null && kNoteMaxTagsOptions.contains(parsed)) {
      return parsed;
    }
  }
  return kNoteMaxTags;
}

/// 每篇笔记修改记录保留条数的**范围解析**（唯一口径：设置页写入、笔记链
/// 读取共用；下限 [kNoteHistoryMinLimit] 1、上限 [kNoteHistoryMaxLimit] 1000）。
///
/// 未设置 / 非整数 / 越界一律回默认 [kNoteHistoryDefaultLimit] 10（不猜）。
int resolveNoteHistoryLimit(Object? raw) {
  final parsed = switch (raw) {
    int value => value,
    String value => int.tryParse(value.trim()),
    _ => null,
  };
  if (parsed == null ||
      parsed < kNoteHistoryMinLimit ||
      parsed > kNoteHistoryMaxLimit) {
    return kNoteHistoryDefaultLimit;
  }
  return parsed;
}

/// 偏好**可信度阈值的合法档位**（设计 1.3.3 / Q1 / Q7；PA-1B 裁决 6：
///   0.3 / 0.5 / 0.7 三档，默认 0.5）。
///
/// ⚠️ 阈值只决定「进上下文的过滤线」，**不**反过来决定新提议的可信度
///   （候选提议固定 0.5，PA-1B 裁决 10②）。
const List<double> kPreferenceConfidenceThresholdOptions = <double>[
  0.3,
  0.5,
  0.7,
];

/// 偏好可信度阈值的默认档（Q1 / Q7 拍板：0.5）。
///
/// ⚠️ 与发送侧过滤纯函数的缺省兜底
///   `defaultPreferenceConfidenceThreshold`（agent/personal_memory_context.dart）
///   同值：那边是「未接线时的设计默认」，这里是「设置项的默认档」。
const double kDefaultPreferenceConfidenceThreshold = 0.5;

/// 默认阈值档的**存盘形态**（`'0.5'`；`SettingsState` 的缺省值用它，
///   const 构造的默认值只能是 const 表达式）。
const String kDefaultPreferenceConfidenceThresholdCode = '0.5';

/// 阈值档位的**存盘形态**（轻偏好里存闭集字符串 `'0.3'` / `'0.5'` /
///   `'0.7'`；`SettingsState.prefConfidenceThreshold` 同形）。
String preferenceConfidenceThresholdCode(double value) =>
    value.toStringAsFixed(1);

/// 阈值档位是否落在闭集内（写侧拒绝闭集外值，不猜，OV-5）。
bool isPreferenceConfidenceThresholdOption(num value) {
  return kPreferenceConfidenceThresholdOptions.any(
    (option) => (option - value.toDouble()).abs() < 1e-9,
  );
}

/// 阈值档位的**闭集解析**（**唯一口径**：设置页读取、发送侧过滤共用）：
///   `'0.3'` / `'0.5'` / `'0.7'`（或同值 num）原样返回；其余（未设置 /
///   脏值 / 非数字）回默认档 [kDefaultPreferenceConfidenceThreshold]（0.5）。
///
/// ⚠️ 仿 [resolveTodoDefaultTiming] 的字符串闭集口径：解析函数自带默认回退，
///   调用方不再写 `?? current`。
double resolvePreferenceConfidenceThreshold(Object? raw) {
  if (raw is num) {
    for (final option in kPreferenceConfidenceThresholdOptions) {
      if ((option - raw.toDouble()).abs() < 1e-9) return option;
    }
    return kDefaultPreferenceConfidenceThreshold;
  }
  if (raw is String) {
    final parsed = double.tryParse(raw.trim());
    if (parsed != null) return resolvePreferenceConfidenceThreshold(parsed);
  }
  return kDefaultPreferenceConfidenceThreshold;
}

/// 候选提议**过期时长档位**（天；PA-1B 裁决 6 拍板 30 / 90 / 180）。
const List<int> kPreferenceCandidateTtlDayOptions = <int>[30, 90, 180];

/// 候选提议过期时长的默认档（天；PA-1B 裁决 6 / 10①：默认 90 天）。
const int kDefaultPreferenceCandidateTtlDays = 90;

/// 过期时长档位的**闭集解析**（**唯一口径**：设置页读取、生成链换算共用）：
///   三档原样返回；其余（未设置 / 脏值 / 偏好未就绪）回默认档 90（不猜）。
///
/// ⚠️ 生成链在**生成候选提议时**读这一档换算 `expiresAt = now + N 天`；
///   已生成条目的过期时间不随设置变（裁决 6）。
int resolvePreferenceCandidateTtlDays(int? stored) {
  return kPreferenceCandidateTtlDayOptions.contains(stored)
      ? stored!
      : kDefaultPreferenceCandidateTtlDays;
}

/// 目标体重的**存储粒度**（0.1 公斤 = 100 克；批 10 · S10-1 登记的
///   `weight.settings` 既有存储口径——设置页接线**沿用不扩大**）。
const int kSettingsTargetWeightPrecisionG = 100;

/// 免打扰时段默认值（proactive §1.2：22:00–08:00）。
const String kDefaultDndStart = '22:00';

/// 免打扰时段默认值（结束）。
const String kDefaultDndEnd = '08:00';

/// 应用版本（**与 pubspec.yaml 的 version 保持一致**；改动时两处同步）。
///
/// ⚠️ **方向 C（原型版本行「0.2.0+14」含 build 号）**：本常量改含 build 号
///   的完整版本串；升版时须与 `pubspec.yaml` 的 `version:` **两处人工同步**。
const String kAppVersion = '0.2.1+18';

/// 设置页状态（**从信封 / 偏好 / 密钥文件读出的真实值**）。
///
/// ⚠️ 本类**只描述「现在是什么」**，不描述「怎么改」——写入动作在
///   `settings_controller.dart`，落盘纪律在 `settings_store.dart`。
class SettingsState {
  /// 构造设置状态。
  const SettingsState({
    required this.loading,
    this.loadError,
    this.keyConfigured = false,
    this.keyMask,
    this.threshold = kDefaultExpiryThresholdDays,
    this.expiryCheckAheadDays = kDefaultExpiryCheckAheadDays,
    this.notifyEnabled = true,
    this.dndEnabled = false,
    this.dndStart = kDefaultDndStart,
    this.dndEnd = kDefaultDndEnd,
    this.briefingEnabled = true,
    this.ritualEnabled = kRitualDefaultEnabled,
    this.ritualMorningPushTime = kRitualDefaultMorningPushTime,
    this.ritualEveningPushTime = kRitualDefaultEveningPushTime,
    this.ritualWindowStart = kRitualDefaultWindowStart,
    this.ritualWindowEnd = kRitualDefaultWindowEnd,
    this.noteMaxTags = kNoteMaxTags,
    this.noteHistoryLimit = kNoteHistoryDefaultLimit,
    this.recordListSettings = RecordListSettings.defaults,
    this.prefConfidenceThreshold = kDefaultPreferenceConfidenceThresholdCode,
    this.candidateTtlDays = kDefaultPreferenceCandidateTtlDays,
    this.todoSoundDefault = 'silent',
    this.todoReminderEnabled = true,
    this.todoDefaultTiming = kDefaultTodoTimingLead,
    this.linkExpiryTodo = true,
    this.linkOverdueBriefing = true,
    this.linkHabitBreak = true,
    this.weightUnit = 'kg',
    this.heightCm,
    this.targetWeightKg,
    this.targetDate,
    this.language = InterfaceLanguage.chinese,
    this.devToolsHidden = false,
    this.busy = false,
    this.actionError,
  });

  /// 是否仍在读取（**加载态 ≠ 空态**，ux-spec 铁律 1）。
  final bool loading;

  /// 读取失败原因（**非空 = 读不出来**，界面据此显示失败态而不是默认值）。
  final String? loadError;

  /// 是否已配置密钥。
  final bool keyConfigured;

  /// 密钥掩码（**永不回显明文**，OV-7）。
  final String? keyMask;

  /// 临期阈值（天；3/7/15/30）。
  final int threshold;

  /// 物品到期**巡检提醒**的提前天数（PA-2B 步骤 9：1/3/7/14/30，默认 3）。
  ///
  /// ⚠️ 与 [threshold]（临期阈值，默认 7）是**两套相互独立的提前天数**：
  ///   本字段只驱动「每天首次打开 APP 一次」的巡检汇总提醒（见
  ///   `notify/expiry_check.dart`）；轻偏好存储、**不进业务信封与备份** →
  ///   换机 / 重装后回默认 3（设置行副文案如实写明）。
  final int expiryCheckAheadDays;

  /// 到期提醒总开关。
  final bool notifyEnabled;

  /// 免打扰开关。
  final bool dndEnabled;

  /// 免打扰开始（`HH:mm`）。
  final String dndStart;

  /// 免打扰结束（`HH:mm`）。
  final String dndEnd;

  /// 今日简报开关（默认开，AD-008）。
  final bool briefingEnabled;

  /// 每日规划仪式 · **开关**（P1-A · PA-2A 步骤 7；默认开）。
  ///
  /// ⚠️ 关 = 晨间规划与晚间复盘**整段跳过**（推送与入口都不出现）；
  ///   开关**不删**已生成的当日草稿（设计 §3.1：开关只控推送与入口展示，
  ///   草稿自己按当日失效收尾）。
  final bool ritualEnabled;

  /// 每日规划仪式 · 晨间规划推送时刻（`HH:mm`；默认 07:30，设计 §3.1 / A1）。
  final String ritualMorningPushTime;

  /// 每日规划仪式 · 晚间复盘推送时刻（`HH:mm`；默认 20:00，设计 §3.1 / A2）。
  final String ritualEveningPushTime;

  /// 每日规划仪式 · 可用窗口起点（`HH:mm`；默认 08:00，设计 §3.3 / A3）。
  final String ritualWindowStart;

  /// 每日规划仪式 · 可用窗口终点（`HH:mm`；默认 22:00，设计 §3.3 / A3）。
  final String ritualWindowEnd;

  /// 每条笔记标签上限（P1-6 · Q2：用户在设置里自选，3/5/10；默认 3）。
  ///
  /// ⚠️ 存轻偏好键、**不进备份**（PA-0B-gap §1.3）→ 换机 / 重装后回默认 3
  ///   （如实口径；设置行文案不承诺迁移）。
  final int noteMaxTags;

  /// 每篇笔记**修改记录保留条数**（原型 `noteHistoryLimit`：1–1000，默认 10）。
  ///
  /// ⚠️ 轻偏好口径（同 [noteMaxTags]）：不进业务信封、不进备份——换机 / 重装
  ///   后回默认 10。历史本身在笔记信封里（随备份迁移），只有这个上限是轻偏好。
  final int noteHistoryLimit;

  /// 数据中心 · **列表显示偏好**（原型 `savedRecordListSettings`：每页行数
  ///   1–100、默认 10，分页默认开）。
  ///
  /// ⚠️ 轻偏好口径（同 [noteMaxTags]）：不进业务信封、不进备份、不加清空
  ///   槽——换机 / 重装后回默认 10 行 + 分页开。
  final RecordListSettings recordListSettings;

  /// 对话 · **偏好可信度阈值档位**（PA-1B 裁决 6：0.3 / 0.5 / 0.7 三档，
  ///   默认 `'0.5'`；存闭集字符串，见 [resolvePreferenceConfidenceThreshold]）。
  ///
  /// ⚠️ 低于阈值的偏好不进对话上下文（设计 1.3.3 / 1.4）；本字段只描述
  ///   「现在是什么档」，写入动作在 `settings_controller.dart`。
  final String prefConfidenceThreshold;

  /// 对话 · **候选提议过期时长档位**（天；PA-1B 裁决 6：30 / 90 / 180，
  ///   默认 90；见 [resolvePreferenceCandidateTtlDays]）。
  ///
  /// ⚠️ 只在**生成候选提议时**读取换算 `expiresAt`；已生成条目不变。
  final int candidateTtlDays;

  /// todo 提醒 · **全局默认提醒方式**（批 9 S5 · AD-018：`silent` / `sound`；
  ///   未设置默认静默，U12；单条配置可覆盖）。
  final String todoSoundDefault;

  /// todo 提醒 · **「待办到期提醒」总开关**（批 10 · AD-030 · AUX-AC-19；默认开）。
  ///
  /// ⚠️ 语义收窄的对照：信封 `db['notify']` 的「**物品**到期提醒」只管物品扫描
  ///   链（`alert_orchestrator.dart`）→ 待办链的开关是**独立偏好**
  ///   [SettingsPrefKeys.todoReminderEnabled]，在发布门前置判定（关闭 → 不投递、
  ///   不改账、不消费，候下次开启）。
  final bool todoReminderEnabled;

  /// todo 提醒 · **全局默认提醒时机**（批 10 · AD-030 / AD-018：
  ///   `10m` / `1h` / `1d` / `7d`；默认 `1d`；单条配置可覆盖）。
  final String todoDefaultTiming;

  /// 跨域联动 · 规则 ① 开关（P1-5：物品 3 天内到期 → 待办建议；默认开）。
  final bool linkExpiryTodo;

  /// 跨域联动 · 规则 ② 开关（P1-5：待办逾期 → 次日简报置顶；默认开）。
  final bool linkOverdueBriefing;

  /// 跨域联动 · 规则 ③ 开关（P1-5：习惯连续中断 3 天 → 简报中性事实提示；
  /// 默认开）。
  final bool linkHabitBreak;

  /// 体重显示单位（kg / jin / lb）。
  final String weightUnit;

  /// 身高（厘米；null = 未设）。
  final double? heightCm;

  /// 目标体重（公斤；null = 未设）。
  final double? targetWeightKg;

  /// 目标日期（`YYYY-MM-DD`；null = 未设）。
  final String? targetDate;

  /// 界面语言。
  final InterfaceLanguage language;

  /// 工具箱 · 开发文本组是否隐藏（P1-7：默认 false = 显示但默认折叠）。
  final bool devToolsHidden;

  /// 是否正在写入（**写入期间禁用重复操作**）。
  final bool busy;

  /// 最近一次写入失败的原因（**失败不假报成功**，OV-2）。
  final String? actionError;

  /// 每日规划仪式的设置视图（开关 / 晨晚推送时刻 / 可用窗口）。
  ///
  /// ⚠️ 值在读盘时已由 `readDailyRitualSettings` 经
  ///   `DailyRitualSettings.resolve` 归一（时刻恒为合法 `HH:mm`、窗口恒满足
  ///   `起点 < 终点`）；这里再过同一解析函数是**幂等**的，只为了让步骤 8 的
  ///   今日规划页与空闲 N 计算能直接拿到值对象，不必各自拼装。
  DailyRitualSettings get ritualSettings => DailyRitualSettings.resolve(
    enabled: ritualEnabled,
    morningPushTime: ritualMorningPushTime,
    eveningPushTime: ritualEveningPushTime,
    windowStart: ritualWindowStart,
    windowEnd: ritualWindowEnd,
  );

  /// 复制一份并替换给定字段。
  SettingsState copyWith({
    bool? loading,
    String? loadError,
    bool? keyConfigured,
    String? keyMask,
    bool clearKeyMask = false,
    int? threshold,
    int? expiryCheckAheadDays,
    bool? notifyEnabled,
    bool? dndEnabled,
    String? dndStart,
    String? dndEnd,
    bool? briefingEnabled,
    bool? ritualEnabled,
    String? ritualMorningPushTime,
    String? ritualEveningPushTime,
    String? ritualWindowStart,
    String? ritualWindowEnd,
    int? noteMaxTags,
    int? noteHistoryLimit,
    RecordListSettings? recordListSettings,
    String? prefConfidenceThreshold,
    int? candidateTtlDays,
    String? todoSoundDefault,
    bool? todoReminderEnabled,
    String? todoDefaultTiming,
    bool? linkExpiryTodo,
    bool? linkOverdueBriefing,
    bool? linkHabitBreak,
    String? weightUnit,
    double? heightCm,
    double? targetWeightKg,
    String? targetDate,
    InterfaceLanguage? language,
    bool? busy,
    String? actionError,
    bool? devToolsHidden,
    bool clearLoadError = false,
    bool clearActionError = false,
    bool clearHeight = false,
    bool clearTargetWeight = false,
    bool clearTargetDate = false,
  }) {
    return SettingsState(
      loading: loading ?? this.loading,
      loadError: clearLoadError ? null : (loadError ?? this.loadError),
      keyConfigured: keyConfigured ?? this.keyConfigured,
      keyMask: clearKeyMask ? null : (keyMask ?? this.keyMask),
      threshold: threshold ?? this.threshold,
      expiryCheckAheadDays: expiryCheckAheadDays ?? this.expiryCheckAheadDays,
      notifyEnabled: notifyEnabled ?? this.notifyEnabled,
      dndEnabled: dndEnabled ?? this.dndEnabled,
      dndStart: dndStart ?? this.dndStart,
      dndEnd: dndEnd ?? this.dndEnd,
      briefingEnabled: briefingEnabled ?? this.briefingEnabled,
      ritualEnabled: ritualEnabled ?? this.ritualEnabled,
      ritualMorningPushTime:
          ritualMorningPushTime ?? this.ritualMorningPushTime,
      ritualEveningPushTime:
          ritualEveningPushTime ?? this.ritualEveningPushTime,
      ritualWindowStart: ritualWindowStart ?? this.ritualWindowStart,
      ritualWindowEnd: ritualWindowEnd ?? this.ritualWindowEnd,
      noteMaxTags: noteMaxTags ?? this.noteMaxTags,
      noteHistoryLimit: noteHistoryLimit ?? this.noteHistoryLimit,
      recordListSettings: recordListSettings ?? this.recordListSettings,
      prefConfidenceThreshold:
          prefConfidenceThreshold ?? this.prefConfidenceThreshold,
      candidateTtlDays: candidateTtlDays ?? this.candidateTtlDays,
      todoSoundDefault: todoSoundDefault ?? this.todoSoundDefault,
      todoReminderEnabled: todoReminderEnabled ?? this.todoReminderEnabled,
      todoDefaultTiming: todoDefaultTiming ?? this.todoDefaultTiming,
      linkExpiryTodo: linkExpiryTodo ?? this.linkExpiryTodo,
      linkOverdueBriefing: linkOverdueBriefing ?? this.linkOverdueBriefing,
      linkHabitBreak: linkHabitBreak ?? this.linkHabitBreak,
      weightUnit: weightUnit ?? this.weightUnit,
      heightCm: clearHeight ? null : (heightCm ?? this.heightCm),
      targetWeightKg: clearTargetWeight
          ? null
          : (targetWeightKg ?? this.targetWeightKg),
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      language: language ?? this.language,
      devToolsHidden: devToolsHidden ?? this.devToolsHidden,
      busy: busy ?? this.busy,
      actionError: clearActionError ? null : (actionError ?? this.actionError),
    );
  }
}

/// **导出通道的呈现级反馈**（**文案 + 是否告警**；D-B7-03）。
///
/// ⚠️ **为什么要有这一层**：通道层只给「成 / 不成 + 原因码」，**界面文案**
///   是**另一层的事** → 两层分开才谈得上「用户取消」与「调起失败」**不同态**。
class ExportChannelFeedback {
  /// 构造反馈。
  const ExportChannelFeedback({required this.text, required this.danger});

  /// 反馈文案（如实；**不承诺做不到的事**）。
  final String text;

  /// 是否走危险色（**只有失败态**；OV-2 不用成功提示假装）。
  final bool danger;
}

/// 导出通道结果 → **呈现级反馈**（**三态可区分**；D-B7-03）。
///
/// ⚠️ **分享通道三态**（`share_plus` 的 `ShareResult`）：
///   · `success` → **成功**（现成功文案：含字节数、不含密钥）；
///   · `shareDismissed` → **用户主动取消**（分享面板**确实调起过**）→
///     **中性文案**「已取消分享。数据已生成，可随时再试。」+ **不走危险色**
///     （**不是错误**；说「没能调起来」与事实不符 → D-B7-03 的根因）；
///   · `shareUnavailable` → **没能确认分享结果** → 如实失败文案 + 危险色；
///   · 异常（`shareFailed` 等）→ **没能调起来** → 如实失败文案 + 危险色。
/// ⚠️ **剪贴板 / 文件通道口径不变**（失败即如实失败；文件通道的取消与
///   失败在平台侧同码，文案已如实涵盖两种 → 不改）。
ExportChannelFeedback exportChannelFeedback({
  required ExportChannel channel,
  required bool ok,
  required String? reason,
  required int byteSize,
}) {
  if (ok) {
    return ExportChannelFeedback(
      text: switch (channel) {
        ExportChannel.clipboard => '已导出数据（$byteSize 字节）并复制到剪贴板；数据不含密钥。',
        ExportChannel.share => '已导出数据（$byteSize 字节）并调起系统分享；数据不含密钥。',
        ExportChannel.file => '已导出数据（$byteSize 字节）并存成文件；数据不含密钥。',
      },
      danger: false,
    );
  }
  switch (channel) {
    case ExportChannel.clipboard:
      return const ExportChannelFeedback(
        text: '数据已生成，但没能复制到剪贴板（换个通道再试）。',
        danger: true,
      );
    case ExportChannel.share:
      // ⚠️ **D-B7-03**：**用户取消** → 中性如实（不走危险色）。
      if (reason == 'shareDismissed') {
        return const ExportChannelFeedback(
          text: '已取消分享。数据已生成，可随时再试。',
          danger: false,
        );
      }
      // ⚠️ **没能确认结果**（平台没回报）→ 如实失败（不猜）。
      if (reason == 'shareUnavailable') {
        return const ExportChannelFeedback(
          text: '数据已生成，但没能确认分享结果（换个通道再试）。',
          danger: true,
        );
      }
      return const ExportChannelFeedback(
        text: '数据已生成，但系统分享没能调起来（换个通道再试）。',
        danger: true,
      );
    case ExportChannel.file:
      return const ExportChannelFeedback(
        text: '数据已生成，但没能存成文件（系统文件界面可能不可用；换个通道再试）。',
        danger: true,
      );
  }
}
