// ============================================================================
// notify/notify_prefs.dart —— 通知域的**轻偏好口**（挂起台账 / 预排台账 / 标志位）
// ----------------------------------------------------------------------------
// 依据：docs/android/requirements/proactive.md §1.4（免打扰静默计数 → 下一扫描窗口送达）
//       + docs/android/architecture/development-plan.md §3 C-5（准点预排 / 去重位语义）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **只放轻偏好**（小体量、可整体重写）；主信封（物品 / 账目）**不归这里**；
//   · 台账内容**可重放**：条目带足定位信息（itemId + 到期日 + 档位），
//     标题 / 正文在冲刷时按**当前库状态**重算（不存过期文案副本）；
//   · 写入失败**如实吞掉**（本层不抛）→ 上层按「没挂上」处理（宁可不挂，
//     不谎称已挂）。
// ============================================================================

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../settings/settings_store.dart';
import 'reminder_scheduler.dart';

/// 挂起台账条目的**原因**。
enum PendingReason {
  /// 免打扰时段内挂起（**下一扫描窗口且已出时段**时冲刷投递）。
  dnd,

  /// 通知**没发出去**（拒权 / 平台失败）→ 下次打开应用在对话里补报。
  undelivered,
}

/// 挂起台账条目（**持久化**：itemId + 到期日 + 档位 + 原因）。
class PendingAlert {
  /// 构造台账条目。
  const PendingAlert({
    required this.itemId,
    required this.dateKey,
    required this.bucket,
    required this.reason,
  });

  /// 物品 id。
  final String itemId;

  /// 到期日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 档位。
  final AlertBucket bucket;

  /// 挂起原因。
  final PendingReason reason;

  /// 复制一份并替换给定字段。
  PendingAlert copyWith({PendingReason? reason}) {
    return PendingAlert(
      itemId: itemId,
      dateKey: dateKey,
      bucket: bucket,
      reason: reason ?? this.reason,
    );
  }

  /// 序列化成 JSON（**存轻偏好**）。
  Map<String, Object?> toJson() => <String, Object?>{
    'itemId': itemId,
    'dateKey': dateKey,
    'bucket': bucket.name,
    'reason': reason.name,
  };

  /// 反序列化（**不认识的一律丢弃**；不猜、不抛）。
  static PendingAlert? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final itemId = raw['itemId'];
    if (itemId is! String || itemId.isEmpty) return null;
    final bucketName = raw['bucket'];
    if (bucketName is! String) return null;
    AlertBucket? bucket;
    for (final item in AlertBucket.values) {
      if (item.name == bucketName) bucket = item;
    }
    if (bucket == null) return null;
    final reasonName = raw['reason'];
    var reason = PendingReason.dnd;
    for (final item in PendingReason.values) {
      if (item.name == reasonName) reason = item;
    }
    return PendingAlert(
      itemId: itemId,
      dateKey: raw['dateKey'] is String ? raw['dateKey'] as String : '',
      bucket: bucket,
      reason: reason,
    );
  }
}

/// 准点**预排台账**条目（物品 id + 档位 + 到达日 + 预排时刻）。
class ScheduledAlert {
  /// 构造预排条目。
  const ScheduledAlert({
    required this.itemId,
    required this.bucket,
    required this.arrivalDateKey,
    required this.atMinute,
  });

  /// 物品 id。
  final String itemId;

  /// 档位。
  final AlertBucket bucket;

  /// 到达日（`YYYY-MM-DD`；= 该档位到达的那一天）。
  final String arrivalDateKey;

  /// 预排时刻（**当日零点起的分钟数**；= 定时点与免打扰窗的对账快照）。
  final int atMinute;

  /// 复制一份并替换给定字段。
  ScheduledAlert copyWith({String? arrivalDateKey, int? atMinute}) {
    return ScheduledAlert(
      itemId: itemId,
      bucket: bucket,
      arrivalDateKey: arrivalDateKey ?? this.arrivalDateKey,
      atMinute: atMinute ?? this.atMinute,
    );
  }

  /// 序列化成 JSON。
  Map<String, Object?> toJson() => <String, Object?>{
    'itemId': itemId,
    'bucket': bucket.name,
    'arrivalDateKey': arrivalDateKey,
    'atMinute': atMinute,
  };

  /// 反序列化（不认识的一律丢弃）。
  static ScheduledAlert? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final itemId = raw['itemId'];
    if (itemId is! String || itemId.isEmpty) return null;
    final bucketName = raw['bucket'];
    if (bucketName is! String) return null;
    AlertBucket? bucket;
    for (final item in AlertBucket.values) {
      if (item.name == bucketName) bucket = item;
    }
    if (bucket == null) return null;
    final atMinute = raw['atMinute'];
    return ScheduledAlert(
      itemId: itemId,
      bucket: bucket,
      arrivalDateKey: raw['arrivalDateKey'] is String
          ? raw['arrivalDateKey'] as String
          : '',
      atMinute: atMinute is num ? atMinute.toInt() : 0,
    );
  }
}

/// 通知域的**轻偏好口**（实现：shared_preferences；单测：内存实现）。
abstract class NotifyPrefs {
  /// 读挂起台账。
  Future<List<PendingAlert>> loadPending();

  /// 写挂起台账（**整体重写**）。
  Future<void> savePending(List<PendingAlert> entries);

  /// 读准点预排台账。
  Future<List<ScheduledAlert>> loadScheduled();

  /// 写准点预排台账（**整体重写**）。
  Future<void> saveScheduled(List<ScheduledAlert> entries);

  /// 是否已请求过通知权限（**再次被拒不反复索权**，PRO-AC-05）。
  Future<bool> hasRequestedPermission();

  /// 标记「已请求过通知权限」。
  Future<void> markPermissionRequested();

  /// 一次性引导是否已展示过（PRO-AC-05）。
  Future<bool> hasShownPermissionGuide();

  /// 标记「一次性引导已展示」。
  Future<void> markPermissionGuideShown();

  /// 电池优化白名单一次性引导是否已展示过（批 P0-3 · 提醒必达）。
  Future<bool> hasShownBatteryGuide();

  /// 标记「电池优化白名单一次性引导已展示」。
  Future<void> markBatteryGuideShown();

  /// 准点提醒一次性引导是否已展示过（批 P0-3 · 提醒必达）。
  Future<bool> hasShownExactAlarmGuide();

  /// 标记「准点提醒一次性引导已展示」。
  Future<void> markExactAlarmGuideShown();

  /// 读未送达提醒已读确认键（批 P0-3 · 提醒必达；`todoId|revision` 集合）。
  Future<Set<String>> loadMissedAcks();

  /// 写未送达提醒已读确认键（**整体重写**）。
  Future<void> saveMissedAcks(Set<String> keys);
}

/// 轻偏好实现（**生产口径**；`shared_preferences`）。
class PrefsNotifyPrefs implements NotifyPrefs {
  /// 构造轻偏好实现。
  const PrefsNotifyPrefs(this.prefs);

  /// 底层偏好实例。
  final SharedPreferences prefs;

  @override
  Future<List<PendingAlert>> loadPending() async {
    final entries = _readList(SettingsPrefKeys.pendingAlerts);
    final out = <PendingAlert>[];
    for (final item in entries) {
      final parsed = PendingAlert.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  @override
  Future<void> savePending(List<PendingAlert> entries) async {
    await prefs.setString(
      SettingsPrefKeys.pendingAlerts,
      jsonEncode(<Map<String, Object?>>[
        for (final item in entries) item.toJson(),
      ]),
    );
  }

  @override
  Future<List<ScheduledAlert>> loadScheduled() async {
    final entries = _readList(SettingsPrefKeys.scheduledAlerts);
    final out = <ScheduledAlert>[];
    for (final item in entries) {
      final parsed = ScheduledAlert.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  @override
  Future<void> saveScheduled(List<ScheduledAlert> entries) async {
    await prefs.setString(
      SettingsPrefKeys.scheduledAlerts,
      jsonEncode(<Map<String, Object?>>[
        for (final item in entries) item.toJson(),
      ]),
    );
  }

  @override
  Future<bool> hasRequestedPermission() async =>
      prefs.getBool(SettingsPrefKeys.notifyPermissionRequested) ?? false;

  @override
  Future<void> markPermissionRequested() async {
    await prefs.setBool(SettingsPrefKeys.notifyPermissionRequested, true);
  }

  @override
  Future<bool> hasShownPermissionGuide() async =>
      prefs.getBool(SettingsPrefKeys.notifyGuideShown) ?? false;

  @override
  Future<void> markPermissionGuideShown() async {
    await prefs.setBool(SettingsPrefKeys.notifyGuideShown, true);
  }

  @override
  Future<bool> hasShownBatteryGuide() async =>
      prefs.getBool(SettingsPrefKeys.batteryGuideShown) ?? false;

  @override
  Future<void> markBatteryGuideShown() async {
    await prefs.setBool(SettingsPrefKeys.batteryGuideShown, true);
  }

  @override
  Future<bool> hasShownExactAlarmGuide() async =>
      prefs.getBool(SettingsPrefKeys.exactAlarmGuideShown) ?? false;

  @override
  Future<void> markExactAlarmGuideShown() async {
    await prefs.setBool(SettingsPrefKeys.exactAlarmGuideShown, true);
  }

  @override
  Future<Set<String>> loadMissedAcks() async {
    final out = <String>{};
    for (final item in _readList(SettingsPrefKeys.missedReminderAcks)) {
      if (item is String && item.isNotEmpty) out.add(item);
    }
    return out;
  }

  @override
  Future<void> saveMissedAcks(Set<String> keys) async {
    await prefs.setString(
      SettingsPrefKeys.missedReminderAcks,
      jsonEncode(<String>[...keys]..sort()),
    );
  }

  /// 读一个 JSON 数组键（**读不出来 / 形状不对 → 空列表**；不猜）。
  List<Object?> _readList(String key) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return const <Object?>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) return decoded;
    } on Object {
      // 形状不对 → 当作空（**不吞掉用户数据**：写回时整体覆盖）。
    }
    return const <Object?>[];
  }
}

/// 进程内实现（**单测用**；也作偏好通道不可用时的兜底）。
class MemoryNotifyPrefs implements NotifyPrefs {
  /// 构造内存实现。
  MemoryNotifyPrefs([Map<String, Object>? initial]) {
    if (initial != null) _values.addAll(initial);
  }

  final Map<String, Object> _values = <String, Object>{};

  @override
  Future<List<PendingAlert>> loadPending() async {
    final raw = _values[SettingsPrefKeys.pendingAlerts];
    if (raw is! List) return <PendingAlert>[];
    final out = <PendingAlert>[];
    for (final item in raw) {
      final parsed = PendingAlert.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  @override
  Future<void> savePending(List<PendingAlert> entries) async {
    _values[SettingsPrefKeys.pendingAlerts] = <Map<String, Object?>>[
      for (final item in entries) item.toJson(),
    ];
  }

  @override
  Future<List<ScheduledAlert>> loadScheduled() async {
    final raw = _values[SettingsPrefKeys.scheduledAlerts];
    if (raw is! List) return <ScheduledAlert>[];
    final out = <ScheduledAlert>[];
    for (final item in raw) {
      final parsed = ScheduledAlert.fromJson(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  @override
  Future<void> saveScheduled(List<ScheduledAlert> entries) async {
    _values[SettingsPrefKeys.scheduledAlerts] = <Map<String, Object?>>[
      for (final item in entries) item.toJson(),
    ];
  }

  @override
  Future<bool> hasRequestedPermission() async =>
      _values[SettingsPrefKeys.notifyPermissionRequested] == true;

  @override
  Future<void> markPermissionRequested() async {
    _values[SettingsPrefKeys.notifyPermissionRequested] = true;
  }

  @override
  Future<bool> hasShownPermissionGuide() async =>
      _values[SettingsPrefKeys.notifyGuideShown] == true;

  @override
  Future<void> markPermissionGuideShown() async {
    _values[SettingsPrefKeys.notifyGuideShown] = true;
  }

  @override
  Future<bool> hasShownBatteryGuide() async =>
      _values[SettingsPrefKeys.batteryGuideShown] == true;

  @override
  Future<void> markBatteryGuideShown() async {
    _values[SettingsPrefKeys.batteryGuideShown] = true;
  }

  @override
  Future<bool> hasShownExactAlarmGuide() async =>
      _values[SettingsPrefKeys.exactAlarmGuideShown] == true;

  @override
  Future<void> markExactAlarmGuideShown() async {
    _values[SettingsPrefKeys.exactAlarmGuideShown] = true;
  }

  @override
  Future<Set<String>> loadMissedAcks() async {
    final raw = _values[SettingsPrefKeys.missedReminderAcks];
    if (raw is! List) return <String>{};
    return <String>{
      for (final item in raw)
        if (item is String && item.isNotEmpty) item,
    };
  }

  @override
  Future<void> saveMissedAcks(Set<String> keys) async {
    _values[SettingsPrefKeys.missedReminderAcks] = <String>[...keys]..sort();
  }
}

/// 通知域的**进程内会话兜底**（批 6 · C-B6-05）。
///
/// ⚠️ **跨进程 / 跨重启失效** → 偏好写失败的那一次会话结束后，可能**再重复一次**
///   （引导 / 索权；罕见且无害）→ 如实登记在交付文档遗留区。
class NotifySessionMemory {
  const NotifySessionMemory._();

  /// 一次性「去系统设置开启通知」引导**已展示**（会话内）。
  static bool guideShown = false;

  /// 通知权限**已请求过**（会话内；再次被拒不反复索权）。
  static bool permissionRequested = false;

  /// 电池优化白名单一次性引导**已展示**（会话内；批 P0-3 · 提醒必达）。
  static bool batteryGuideShown = false;

  /// 准点提醒一次性引导**已展示**（会话内；批 P0-3 · 提醒必达）。
  static bool exactAlarmGuideShown = false;

  /// 清空会话兜底（**仅测试用**；避免跨用例串味）。
  static void reset() {
    guideShown = false;
    permissionRequested = false;
    batteryGuideShown = false;
    exactAlarmGuideShown = false;
  }
}

/// 取通知域轻偏好（**读不出来 → 进程内兜底**；不阻断扫描、不谎称已落盘）。
Future<NotifyPrefs> loadNotifyPrefs() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return PrefsNotifyPrefs(prefs);
  } on Object {
    return MemoryNotifyPrefs();
  }
}
