import 'package:flutter/services.dart';

import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/sleep/device_timing.dart';
import '../core_logic/sleep/overlaps.dart';
import '../core_logic/sleep/sleep.dart' show sleepMaxMinutes, sleepMinMinutes;
import '../storage/envelope.dart' show SleepRecord;
import '../storage/storage_service.dart' show SleepStore;

/// Health Connect 在当前手机上的可用状态。
enum HealthConnectStatus {
  /// 服务可用，可以发起授权和读取。
  available,

  /// 手机需要先更新 Health Connect 服务。
  providerUpdateRequired,

  /// 当前手机没有可用的 Health Connect。
  unavailable,
}

/// 系统当前授予本应用的读取权限。
class HealthConnectPermissions {
  /// 创建权限状态。
  const HealthConnectPermissions({required this.sleep, required this.steps});

  /// 是否已获准读取睡眠。
  final bool sleep;

  /// 是否已获准读取步数。
  final bool steps;

  /// 睡眠和步数中至少有一项获准读取。
  bool get canRead => sleep || steps;
}

/// 一个本地自然日的步数。
class HealthConnectDailySteps {
  /// 创建每日步数。
  const HealthConnectDailySteps({required this.date, required this.steps});

  /// 本地日期，格式为 yyyy-MM-dd。
  final String date;

  /// 当天累计步数。
  final int steps;
}

/// Health Connect 中的一段睡眠记录及其原始来源。
class HealthConnectSleepSession {
  /// 创建设备睡眠分段。
  const HealthConnectSleepSession({
    required this.id,
    required this.startMs,
    required this.endMs,
    required this.source,
    required this.deviceType,
    required this.manufacturer,
    required this.model,
    this.startOffset,
    this.endOffset,
    this.modifiedMs = 0,
  });

  /// Health Connect 中的原始记录 id。
  final String id;

  /// 入睡时间的毫秒时间戳。
  final int startMs;

  /// 起床时间的毫秒时间戳。
  final int endMs;

  /// 来源最后修改时间。旧通道缺省为 0。
  final int modifiedMs;

  /// 来源记录的 UTC 偏移秒数，缺失时按该瞬间的设备本地时区补齐。
  final int? startOffset, endOffset;

  /// 提供这条记录的应用包名。
  final String source;

  /// 设备类型，例如手表、手机或未知设备。
  final String deviceType;

  /// 设备厂商。
  final String? manufacturer;

  /// 设备型号。
  final String? model;

  /// 本机记录键，与同步去重和删除排除标记一致。
  String get localId =>
      id.isEmpty ? 'hc_${source}_${startMs}_$endMs' : 'hc_$id';

  /// 记录时的本地时间与实际经过的分钟数分别计算。
  DeviceSleepTiming get timing => DeviceSleepTiming(
    startMs: startMs,
    endMs: endMs,
    startOffset:
        startOffset ??
        DateTime.fromMillisecondsSinceEpoch(startMs).timeZoneOffset.inSeconds,
    endOffset:
        endOffset ??
        DateTime.fromMillisecondsSinceEpoch(endMs).timeZoneOffset.inSeconds,
    origin: source,
    modifiedMs: modifiedMs,
  );

  /// 用于界面展示的设备名称。
  String get deviceLabel {
    final label = <String>[
      if (manufacturer != null && manufacturer!.isNotEmpty) manufacturer!,
      if (model != null && model!.isNotEmpty) model!,
    ].join(' ');
    return label.isEmpty ? '未知设备' : label;
  }
}

/// 最近七个本地自然日的设备数据。
class HealthConnectSnapshot {
  /// 创建设备数据快照。
  const HealthConnectSnapshot({
    required this.steps,
    required this.dailySteps,
    required this.sleep,
    required this.origins,
    required this.readAt,
  });

  /// 最近七天的累计步数。
  final int steps;

  /// 按本地日期拆分的每日步数。
  final List<HealthConnectDailySteps> dailySteps;

  /// 最近七天的睡眠分段。
  final List<HealthConnectSleepSession> sleep;

  /// 实际提供数据的应用包名。
  final List<String> origins;

  /// 本次读取发生的时间。
  final DateTime readAt;
}

/// 睡眠同步结果。
class HealthConnectImportResult {
  /// 创建睡眠同步结果。
  const HealthConnectImportResult({
    required this.added,
    this.duplicate = 0,
    this.invalid = 0,
    this.future = 0,
    this.updated = 0,
    this.conflict = 0,
    this.excluded = 0,
    this.overlapping = 0,
    this.excludedDeviceIds = const <String>{},
    this.overlaps = const {},
  });

  /// 未重复计入的设备分段 ID 与本机采用的主记录。
  final Map<String, SleepRecord> overlaps;

  /// 健康页读取设备数据时也要隐藏这些记录。
  final Set<String> excludedDeviceIds;

  /// 本次新增的睡眠记录数。
  final int added;

  /// 分段按原因互斥计数，跨来源时段重叠和同一记录重复分别统计。
  final int duplicate,
      invalid,
      future,
      conflict,
      excluded,
      overlapping,
      updated;

  /// 本次未写入的分段数。
  int get skipped =>
      duplicate + invalid + future + conflict + excluded + overlapping;

  /// 按本次读取的原始分段计数，包含本机已隐藏的条目。
  String get description => [
    '读取 ${added + updated + skipped} 段，新增 $added 段，跳过 $skipped 段',
    if (updated > 0) '按设备修正 $updated 段',
    if (duplicate > 0) '重复 $duplicate 段',
    if (invalid > 0) '时间或时长无效 $invalid 段',
    if (future > 0) '尚未结束 $future 段',
    if (conflict > 0) '设备与本机记录冲突 $conflict 段，已保留本机记录，请核对',
    if (overlapping > 0) '时段重叠 $overlapping 段',
    if (excluded > 0) '本机已隐藏 $excluded 段',
  ].join('\n');
}

/// 面向用户的健康数据读取错误。
class HealthConnectException implements Exception {
  /// 创建健康数据异常。
  const HealthConnectException(this.message);

  /// 可直接展示给用户的错误说明。
  final String message;

  /// 返回错误说明。
  @override
  String toString() => message;
}

/// Android Health Connect 通道。
class HealthConnectService {
  /// Health Connect 原生通道。
  static const MethodChannel _channel = MethodChannel(
    'cc_helper/health_connect',
  );

  /// 检查当前手机的 Health Connect 可用状态。
  Future<HealthConnectStatus> status() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('status');
      return _parseStatus(raw?['status']);
    } on MissingPluginException {
      return HealthConnectStatus.unavailable;
    } on PlatformException {
      throw const HealthConnectException('无法读取健康服务状态，请检查系统健康服务版本。');
    }
  }

  /// 读取系统当前授予的睡眠和步数权限。
  Future<HealthConnectPermissions> permissions() async {
    final raw = await _invoke('permissions');
    return HealthConnectPermissions(
      sleep: raw['sleep'] == true,
      steps: raw['steps'] == true,
    );
  }

  /// 请求读取睡眠和步数，并返回授权后的权限状态。
  Future<HealthConnectPermissions> requestPermissions({String? type}) async {
    final raw = await _invoke(
      'requestPermissions',
      type == null ? null : {'type': type},
    );
    return HealthConnectPermissions(
      sleep: raw['sleep'] == true,
      steps: raw['steps'] == true,
    );
  }

  /// 仅睡眠或仅步数获准时返回该项的数据，另一项为空。两项均未获准时返回 null。
  Future<HealthConnectSnapshot?> read() async {
    final raw = await _invoke('read');
    if (raw['permissionRequired'] == true) return null;
    final dailySteps = _mapList(raw['dailySteps']);
    final sleep = _mapList(raw['sleep']);
    final origins = raw['origins'];
    return HealthConnectSnapshot(
      steps: _integer(raw['steps']),
      dailySteps: [
        for (final row in dailySteps)
          HealthConnectDailySteps(
            date: row['date'] as String? ?? '',
            steps: _integer(row['steps']),
          ),
      ],
      sleep: [
        for (final row in sleep)
          HealthConnectSleepSession(
            id: row['id'] as String? ?? '',
            modifiedMs: _integer(row['modifiedMs']),
            startMs: _integer(row['startMs']),
            endMs: _integer(row['endMs']),
            startOffset: row['startOffset'] as int?,
            endOffset: row['endOffset'] as int?,
            source: row['source'] as String? ?? '',
            deviceType: row['deviceType'] as String? ?? 'unknown',
            manufacturer: row['manufacturer'] as String?,
            model: row['model'] as String?,
          ),
      ],
      origins: origins is List
          ? origins.whereType<String>().toList(growable: false)
          : const [],
      readAt: DateTime.fromMillisecondsSinceEpoch(_integer(raw['readAt']))
          .toLocal(),
    );
  }

  /// 打开系统 Health Connect 数据管理页面。
  Future<bool> openSettings() async {
    try {
      return await _channel.invokeMethod<bool>('openSettings') == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<Map<dynamic, dynamic>> _invoke(String method, [Object? args]) async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        method,
        args,
      );
      if (raw == null) {
        throw const HealthConnectException('健康数据服务没有返回结果。');
      }
      return raw;
    } on MissingPluginException {
      throw const HealthConnectException('当前设备无法连接 Health Connect。');
    } on PlatformException {
      throw const HealthConnectException('健康数据操作失败，请检查系统授权和健康服务版本后重试。');
    }
  }

  static HealthConnectStatus _parseStatus(Object? value) => switch (value) {
    'available' => HealthConnectStatus.available,
    'providerUpdateRequired' => HealthConnectStatus.providerUpdateRequired,
    _ => HealthConnectStatus.unavailable,
  };
}

/// 将设备睡眠写入现有睡眠记录。
///
/// 记录 id 由 Health Connect 的记录 id 确定，重复同步不会生成重复记录。
/// 未编辑记录跟随同一来源的更新。保留本机编辑，拒绝过期版本和无效时长。
Future<HealthConnectImportResult> importHealthConnectSleep(
  List<HealthConnectSleepSession> sessions,
  SleepStore store,
) async {
  final initial = await store.loadState();
  if (SleepStore.isReadError(initial.state)) {
    throw const HealthConnectException('现有睡眠记录读不出来，本次未同步。');
  }

  final today = coreNow();
  final createdAt = today.millisecondsSinceEpoch;
  final candidates = <String, SleepRecord>{};
  var invalid = 0, future = 0;
  var excludedBefore = 0, repeated = 0;
  for (final session in sessions) {
    final id = session.localId;
    if (initial.excludedDeviceIds.contains(id)) {
      excludedBefore++;
      continue;
    }
    if (session.endMs <= session.startMs ||
        session.startMs.abs() > 8640000000000000 ||
        session.endMs.abs() > 8640000000000000) {
      invalid++;
      continue;
    }
    if (session.endMs > createdAt) {
      future++;
      continue;
    }
    final timing = session.timing;
    if (!timing.valid ||
        timing.minutes < sleepMinMinutes ||
        timing.minutes > sleepMaxMinutes) {
      invalid++;
      continue;
    }
    if (candidates[id] case final previous?) {
      repeated++;
      if (timing.modifiedMs <= previous.deviceTiming!.modifiedMs) continue;
    }
    final device = session.deviceLabel;
    final source = device == '未知设备' ? session.source : device;
    final note = source.isEmpty ? 'Health Connect 同步' : '设备同步：$source';
    candidates[id] = SleepRecord(
      id: id,
      date: _healthDateKey(timing.endWall),
      bedtime: _healthTimeKey(timing.startWall),
      wakeTime: _healthTimeKey(timing.endWall),
      minutes: timing.minutes,
      note: String.fromCharCodes(note.runes.take(50)),
      source: 'health_connect',
      createdAt: createdAt,
      deviceTiming: timing,
    );
  }

  var overlaps = <String, SleepRecord>{};
  var duplicate = 0, excludedNow = 0, overlapping = 0;
  var added = 0, updated = 0, conflict = 0;
  var excludedIds = initial.excludedDeviceIds;
  List<SleepRecord> select(List<SleepRecord> records, Set<String> excluded) {
    excludedIds = excluded;
    duplicate = excludedNow = conflict = updated = 0;
    final existing = {for (final row in records) row.id: row};
    final pending = <String, SleepRecord>{};
    for (final row in candidates.values) {
      if (excluded.contains(row.id)) {
        excludedNow++;
        continue;
      }
      final old = existing[row.id];
      if (old == null) {
        pending[row.id] = row;
        continue;
      }
      final previous = old.deviceTiming;
      final next = row.deviceTiming!;
      final same =
          old.date == row.date &&
          old.bedtime == row.bedtime &&
          old.wakeTime == row.wakeTime &&
          old.minutes == row.minutes &&
          (previous == null ||
              (previous.startMs == next.startMs &&
                  previous.endMs == next.endMs));
      // 旧版没有保存编辑标记，仅在备注仍是同步时的默认值时升级。
      final legacyEdit =
          previous == null &&
          old.note != 'Health Connect 同步' &&
          old.note != row.note;
      if (old.source != 'health_connect' ||
          (previous != null && previous.origin != next.origin) ||
          (!same &&
              next.modifiedMs > 0 &&
              previous?.modifiedMs == next.modifiedMs)) {
        conflict++;
      } else if (old.edited || legacyEdit) {
        if (same) {
          duplicate++;
        } else {
          conflict++;
        }
      } else if (previous != null &&
          (next.modifiedMs < previous.modifiedMs ||
              (same && previous.modifiedMs == next.modifiedMs))) {
        duplicate++;
      } else {
        pending[row.id] = SleepRecord.fromMap({
          ...row.toMap(),
          'createdAt': old.createdAt,
        });
      }
    }
    overlaps =
        sleepOverlaps<SleepRecord>(
          [
            ...records.where((r) => !pending.containsKey(r.id)),
            ...pending.values,
          ],
          (r) => (
            id: r.id,
            date: r.date,
            wake: r.wakeTime,
            minutes: r.minutes,
            device: r.source == 'health_connect' || r.id.startsWith('hc_'),
          ),
          newIds: pending.keys.toSet(),
        )..removeWhere(
          (id, _) => !candidates.containsKey(id) || excluded.contains(id),
        );
    final before = pending.length;
    pending.removeWhere((id, _) => overlaps.containsKey(id));
    overlapping = before - pending.length;
    updated = pending.keys.where(existing.containsKey).length;
    added = pending.length - updated;
    return pending.isEmpty ? records : [...(existing..addAll(pending)).values];
  }

  HealthConnectImportResult summary() => HealthConnectImportResult(
    added: added,
    updated: updated,
    conflict: conflict,
    duplicate: duplicate + repeated,
    excluded: excludedNow + excludedBefore,
    invalid: invalid,
    future: future,
    overlapping: overlapping,
    excludedDeviceIds: excludedIds,
    overlaps: overlaps,
  );
  select(initial.records, excludedIds);
  if (added + updated == 0) return summary();
  final result = await store.mutateWithExclusions(select);
  if (result['ok'] != true) {
    if (result['reason'] == 'readFailed') {
      throw const HealthConnectException('现有睡眠记录读不出来，本次未同步。');
    }
    throw HealthConnectException(
      '读取 ${sessions.length} 段，新增 0 段，写入失败 ${added + updated} 段。请重试。',
    );
  }
  return summary();
}

String _healthDateKey(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${date.year.toString().padLeft(4, '0')}-'
      '${two(date.month)}-${two(date.day)}';
}

String _healthTimeKey(DateTime date) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.hour)}:${two(date.minute)}';
}

List<Map<dynamic, dynamic>> _mapList(Object? value) {
  if (value is! List) return const [];
  return value.whereType<Map<dynamic, dynamic>>().toList(growable: false);
}

int _integer(Object? value) => value is num ? value.toInt() : 0;
