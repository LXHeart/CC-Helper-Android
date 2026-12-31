import '../core_logic/sleep/overlaps.dart';
import 'domain_models.dart';

/// 旧版可能已导入多个设备的同一段睡眠。仅在汇总时去重，保留原始记录供核对。
List<SleepEntry> sleepSummaryEntries(List<SleepEntry> entries) {
  bool device(SleepEntry row) =>
      row.source == RecordSource.device || row.id.startsWith('hc_');
  if (!entries.any(device)) return entries;
  final overlaps = sleepOverlaps(
    entries,
    (row) => (
      id: row.id,
      date: row.dateKey,
      wake: row.wakeTime,
      minutes: row.minutes,
      device: device(row),
    ),
  );
  return entries.where((row) => !overlaps.containsKey(row.id)).toList();
}
