// ============================================================================
// notify/reminder_zone_tz.dart —— ReminderZone 的**真实 tzdata 实现**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §3.7（DST gap /
//       overlap 状态机；`resolveWallClock` 的 timezone 0.11.2 侧实现）
//       + docs/android/research/batch9-feasibility.md §7.3（纽约 2027 算例：
//         春季 02:30 不存在 → gap；秋季 01:30 两次发生 → 第一次 05:30Z /
//         第二次 06:30Z）+ §3.1 分层（S1 留下的 zone 抽象由 S4 接真实 tzdata）。
//
// 【纪律】
//   · **显式检测，不借库默认**：timezone 包的 `TZDateTime(location, …)` 构造
//     会对 gap/overlap **静默归一化**（gap 前移、overlap 取一侧）——这正是
//     D23/U22 禁止的行为。本文件**不走**该构造，而是用 `Location` 的底层
//     offset 查询实现与 java.time `getValidOffsets` 同模型的显式解析：
//       合法偏移 o ⟺ zoneAt(W − o) == o（W = 墙钟按 UTC 刻度的毫秒值）。
//   · **候选序**：overlap 两个候选按**发生先后**排列（第一次 = 偏移大的那个，
//     instant = W − o 更早）→ occurrence 1 = 第一次、2 = 第二次（PRO-AC-68/71）。
//   · **零副作用**：本文件不初始化全局 tz 数据库（初始化在工厂里做，
//     失败 → 回落 [FixedOffsetZone]，如实降级不抛）。
//   · 双库一致性（Dart tzdata vs 设备 java.time）是 §8.3 待实测项，
//     本实现不冒称已实测。
// ============================================================================

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../core_logic/todo/todo.dart';
import 'reminder_planner.dart';

/// **IANA tzdata 时区**（真实世界时区，含 DST gap / overlap）。
///
/// 实现 S1 的 [ReminderZone] 接口；ledger 的 `plannedAtZone` 用 [ianaId] 记录
/// （epoch + IANA zone 双存防单库漂移，§2.2）。
class TzdataReminderZone implements ReminderZone {
  /// 构造（[ianaId] 非法 / 数据库未初始化 → 抛；用 [buildDeviceReminderZone]
  /// 的工厂路径拿已兜底的实例）。
  TzdataReminderZone(this.ianaId, this._location);

  /// IANA 时区标识（如 `Asia/Shanghai`）。
  final String ianaId;

  final tz.Location _location;

  /// 从 IANA 标识构造（标识不认识 → null，不猜）。
  static TzdataReminderZone? tryOf(String ianaId) {
    try {
      final location = tz.getLocation(ianaId);
      return TzdataReminderZone(ianaId, location);
    } on Object {
      return null;
    }
  }

  @override
  ReminderWallClock resolve(String dateKey, String time, {int? occurrence}) {
    final parts = todoParseIsoParts(dateKey);
    final hm = todoNormalizeDueTime(time);
    if (parts == null || hm == null) {
      // 输入墙钟本身非法 = 该墙钟不存在（与 gap 同一处置，不猜）。
      return ReminderWallClockGap(dateKey: dateKey, time: time);
    }
    final seg = hm.split(':');
    final wallAsUtc = DateTime.utc(
      parts['y']!,
      parts['m']!,
      parts['d']!,
      int.parse(seg[0]),
      int.parse(seg[1]),
    ).millisecondsSinceEpoch;

    final offsets = _validOffsetMinutes(wallAsUtc);
    if (offsets.isEmpty) {
      return ReminderWallClockGap(dateKey: dateKey, time: time);
    }
    if (offsets.length >= 2) {
      // ⚠️ 候选按发生先后排列：偏移**大**的瞬间更早（instant = W − o）。
      final ordered = List<int>.of(offsets)..sort((int a, int b) => b - a);
      return ReminderWallClockAmbiguous(
        candidates: <ReminderWallClockValid>[
          for (final offset in ordered)
            ReminderWallClockValid(
              epochMs: wallAsUtc - offset * 60000,
              offsetMinutes: offset,
            ),
        ],
      );
    }
    final offset = offsets.first;
    return ReminderWallClockValid(
      epochMs: wallAsUtc - offset * 60000,
      offsetMinutes: offset,
    );
  }

  @override
  ({String dateKey, int minuteOfDay}) decompose(int epochMs) {
    final offsetMin = _location.timeZone(epochMs).offset.inMinutes;
    final local = DateTime.fromMillisecondsSinceEpoch(
      epochMs + offsetMin * 60000,
      isUtc: true,
    );
    String two(int v) => v.toString().padLeft(2, '0');
    return (
      dateKey: '${local.year}-${two(local.month)}-${two(local.day)}',
      minuteOfDay: local.hour * 60 + local.minute,
    );
  }

  /// 与 java.time `getValidOffsets(localDateTime)` 同模型的显式解析。
  ///
  /// 候选发现（**两路**，确保 gap / overlap 全覆盖）：
  ///   ① 常规两探针（Joda `getOffsetFromLocal` 同款）：naive W 的窗偏移 +
  ///      调整后瞬间的窗偏移；
  ///   ② **边界完整发现**：W ±30h 内每一次时区切换，把切换**前后**两个偏移
  ///      都作为候选（DST 移动 < 2h，30h 窗口宽裕；纯探针法会漏掉 overlap
  ///      的「第二次发生」——它落在切换后的窗里，而 naive W 在切换前）。
  /// 有效性验证：o 合法 ⟺ `zoneAt(W − o) == o`（W − o 即该偏移对应的瞬间）。
  ///   · 1 个有效 → 正常时刻；2 个 → overlap；0 个 → gap。
  List<int> _validOffsetMinutes(int wallAsUtc) {
    final candidates = <int>{};
    final probeLocal = _location.timeZoneFromLocal(wallAsUtc).offset.inMinutes;
    candidates.add(probeLocal);
    final probeAdjusted = _location
        .timeZone(wallAsUtc - probeLocal * 60000)
        .offset
        .inMinutes;
    candidates.add(probeAdjusted);
    const windowMs = 30 * 60 * 60000;
    final transitions = _location.transitionAt;
    final transitionZones = _location.transitionZone;
    final zones = _location.zones;
    for (var i = 0; i < transitions.length; i++) {
      final t = transitions[i];
      if (t <= wallAsUtc - windowMs || t > wallAsUtc + windowMs) continue;
      if (i > 0) {
        candidates.add(zones[transitionZones[i - 1]].offset.inMinutes);
      }
      candidates.add(zones[transitionZones[i]].offset.inMinutes);
    }
    final valid = <int>{};
    for (final offset in candidates) {
      final instant = wallAsUtc - offset * 60000;
      if (_location.timeZone(instant).offset.inMinutes == offset) {
        valid.add(offset);
      }
    }
    return valid.toList(growable: false);
  }
}

/// 构造**设备当前时区**的 zone（引擎/后台统一入口）。
///
/// ⚠️ 初始化 tz 数据库 → 读设备 IANA 标识 → 构造；**任一步失败 → 如实回落**
///   [FixedOffsetZone]（UTC+8 会算错非该偏移设备的墙钟，但**绝不抛**——
///   提醒引擎不可用不能拖死通知/存储链路；回落事实经返回类型可查）。
Future<ReminderZone> buildDeviceReminderZone() async {
  try {
    tz_data.initializeTimeZones();
    final info = await FlutterTimezone.getLocalTimezone();
    return TzdataReminderZone.tryOf(info.identifier) ?? const FixedOffsetZone();
  } on Object {
    return const FixedOffsetZone();
  }
}
