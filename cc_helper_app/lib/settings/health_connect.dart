import 'package:flutter/services.dart';

import '../core_logic/core/core.dart' show coreNow;
import '../core_logic/sleep/sleep.dart'
    show sleepDurationMinutes, sleepMaxMinutes, sleepMinMinutes, sleepParseTime;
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

  /// 睡眠和步数是否都已获准读取。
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
  });

  /// Health Connect 中的原始记录 id。
  final String id;

  /// 入睡时间的毫秒时间戳。
  final int startMs;

  /// 起床时间的毫秒时间戳。
  final int endMs;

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

  /// 当前时区下的本地入睡时间。
  DateTime get startLocal =>
      DateTime.fromMillisecondsSinceEpoch(startMs).toLocal();

  /// 当前时区下的本地起床时间。
  DateTime get endLocal => DateTime.fromMillisecondsSinceEpoch(endMs).toLocal();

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
    required this.skipped,
    this.excludedDeviceIds = const <String>{},
  });

  /// 健康页读取设备数据时也要隐藏这些记录。
  final Set<String> excludedDeviceIds;

  /// 本次新增的睡眠记录数。
  final int added;

  /// 已存在或未导入的原始分段数。
  final int skipped;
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

  /// 未同时取得睡眠和步数权限时返回 null。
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
            startMs: _integer(row['startMs']),
            endMs: _integer(row['endMs']),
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
/// 手动记录不会被覆盖，过短、过长或与分钟时刻无法对齐的原始分段会跳过。
Future<HealthConnectImportResult> importHealthConnectSleep(
  List<HealthConnectSleepSession> sessions,
  SleepStore store,
) async {
  final initial = await store.loadState();
  if (SleepStore.isReadError(initial.state)) {
    throw const HealthConnectException('现有睡眠记录读不出来，本次未同步。');
  }

  final existingTimes = initial.records
      .map((r) => (r.date, r.bedtime, r.wakeTime))
      .toSet();
  final existingIds = initial.records.map((record) => record.id).toSet();
  final today = coreNow();
  final todayKey = _healthDateKey(today);
  final createdAt = today.millisecondsSinceEpoch;
  final candidates = <SleepRecord>[];
  for (final session in sessions) {
    final start = session.startLocal;
    final end = session.endLocal;
    if (!end.isAfter(start)) continue;
    final dateKey = _healthDateKey(end);
    if (dateKey.compareTo(todayKey) > 0) continue;

    final bedtime = _healthTimeKey(start);
    final wakeTime = _healthTimeKey(end);
    final bedMinutes = sleepParseTime(bedtime);
    final wakeMinutes = sleepParseTime(wakeTime);
    if (bedMinutes == null || wakeMinutes == null) continue;
    final minutes = sleepDurationMinutes(bedMinutes, wakeMinutes);
    final actualMinutes = end.difference(start).inMinutes;
    if (minutes < sleepMinMinutes || minutes > sleepMaxMinutes) continue;
    if ((minutes - actualMinutes).abs() > 1) continue;

    final id = session.localId;
    if (initial.excludedDeviceIds.contains(id) ||
        existingIds.contains(id) ||
        !existingTimes.add((dateKey, bedtime, wakeTime))) {
      continue;
    }
    final device = session.deviceLabel;
    final note = device == '未知设备' ? 'Health Connect 同步' : '设备同步：$device';
    candidates.add(
      SleepRecord(
        id: id,
        date: dateKey,
        bedtime: bedtime,
        wakeTime: wakeTime,
        minutes: minutes,
        note: String.fromCharCodes(note.runes.take(50)),
        source: 'health_connect',
        createdAt: createdAt,
      ),
    );
    existingIds.add(id);
  }
  if (candidates.isEmpty) {
    return HealthConnectImportResult(
      added: 0,
      skipped: sessions.length,
      excludedDeviceIds: initial.excludedDeviceIds,
    );
  }

  var added = 0;
  var excludedIds = initial.excludedDeviceIds;
  final result = await store.mutateWithExclusions((records, excluded) {
    excludedIds = excluded;
    final ids = records.map((record) => record.id).toSet();
    final times = records.map((r) => (r.date, r.bedtime, r.wakeTime)).toSet();
    final missing = candidates
        .where(
          (record) =>
              !excluded.contains(record.id) &&
              !ids.contains(record.id) &&
              times.add((record.date, record.bedtime, record.wakeTime)),
        )
        .toList();
    added = missing.length;
    return missing.isEmpty ? records : [...records, ...missing];
  });
  if (result['ok'] != true) {
    throw const HealthConnectException('设备睡眠没能写入，请重试。');
  }
  return HealthConnectImportResult(
    added: added,
    skipped: sessions.length - added,
    excludedDeviceIds: excludedIds,
  );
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
