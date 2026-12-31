/// 设备提供的原始瞬间和两端各自的 UTC 偏移（秒）。时长只由瞬间决定。
class DeviceSleepTiming {
  /// 构建设备时间来源。
  const DeviceSleepTiming({
    required this.startMs,
    required this.endMs,
    required this.startOffset,
    required this.endOffset,
    required this.origin,
    this.modifiedMs = 0,
  });

  /// 起止瞬间和修改时刻均为毫秒，时区偏移为秒。
  final int startMs, endMs, startOffset, endOffset, modifiedMs;

  /// 健康数据提供方包名。
  final String origin;

  /// 真实经过的完整分钟。
  int get minutes => (endMs - startMs) ~/ Duration.millisecondsPerMinute;

  /// 跨越夏令时或其他时区变化。
  bool get offsetChanged => startOffset != endOffset;

  /// 来源记录的入睡钟面时间。
  DateTime get startWall => wallTime(startMs, startOffset);

  /// 来源记录的起床钟面时间。
  DateTime get endWall => wallTime(endMs, endOffset);

  /// 用 UTC 构造日历字段，避免读取或恢复备份时被当前手机时区再次平移。
  static DateTime wallTime(int ms, int seconds) =>
      DateTime.fromMillisecondsSinceEpoch(ms + seconds * 1000, isUtc: true);

  /// 合法偏移和可存为四位年份的瞬间。
  bool get valid =>
      startOffset.abs() <= 64800 &&
      endOffset.abs() <= 64800 &&
      startMs >= -62135532000000 &&
      endMs <= 253402235999999 &&
      endMs > startMs &&
      modifiedMs >= 0;

  /// 检查时刻、归属日和时长能否从同一来源重建。
  bool matches(Map<dynamic, dynamic> row) =>
      valid &&
      row['source'] == 'health_connect' &&
      row['minutes'] == minutes &&
      row['date'] == endWall.toIso8601String().substring(0, 10) &&
      row['bedtime'] == startWall.toIso8601String().substring(11, 16) &&
      row['wakeTime'] == endWall.toIso8601String().substring(11, 16);

  /// 保存原始时间，供下次读取和同步核对。
  Map<String, dynamic> toMap() => {
    'startMs': startMs,
    'endMs': endMs,
    'startOffset': startOffset,
    'endOffset': endOffset,
    'origin': origin,
    'modifiedMs': modifiedMs,
  };

  /// 解析存储值，缺字段时返回空。
  static DeviceSleepTiming? parse(Object? raw) {
    if (raw case {
      'startMs': final int start,
      'endMs': final int end,
      'startOffset': final int first,
      'endOffset': final int last,
      'origin': final String origin,
      'modifiedMs': final int version,
    }) {
      return DeviceSleepTiming(
        startMs: start,
        endMs: end,
        startOffset: first,
        endOffset: last,
        origin: origin,
        modifiedMs: version,
      );
    }
    return null;
  }
}
