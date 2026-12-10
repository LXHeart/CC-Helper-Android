import 'dart:convert';

import '../storage/envelope.dart';
import '../storage/maintenance_gate.dart';
import '../storage/queue.dart';
import '../storage/raw_store.dart';
import 'personal_memory.dart';
import 'weekly_summary.dart';

/// A versioned read result for stored weekly summaries.
class WeeklySummaryRead {
  /// Creates a read result without conflating failure and absence.
  const WeeklySummaryRead(
    this.state, {
    this.items = const <WeeklySummary>[],
    this.updatedAt = 0,
  });

  /// One of empty, ok, corrupted, badVersion, ioError, or busy.
  final String state;

  /// Validated records, available only for readable states.
  final List<WeeklySummary> items;

  /// Stored envelope timestamp.
  final int updatedAt;

  /// Whether reading succeeded, including an absent key.
  bool get readable => state == 'ok' || state == 'empty';

  /// Serializes the same envelope used in explicit app backups.
  Map<String, Object> toJson() => <String, Object>{
    'version': 1,
    'items': items.map((item) => item.toJson()).toList(),
    'updatedAt': updatedAt,
  };
}

/// P1-2 摘要层存储：周摘要独立信封，最多保留最近 8 周。
///
/// 同一周重复生成只覆盖同一条记录（按 [WeeklySummary.weekStart] 去重），
/// 不产生重复摘要；与事实层 / 偏好层共用应用写队列与维护闸门。
class WeeklySummaryStore {
  /// Uses the resolved application queue and gate, not independent defaults.
  WeeklySummaryStore({
    required this.rawStore,
    required this.queue,
    required this.gate,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  /// Atomic file storage with cross-instance transaction support.
  final RawStore rawStore;

  /// Shared application write queue.
  final WriteQueue queue;

  /// Application maintenance gate.
  final MaintenanceGate gate;

  /// Injectable clock for deterministic revisions and tests.
  final DateTime Function() now;

  /// Called only after a successful persistent mutation.
  void Function()? onChanged;

  /// 最多保留的周摘要条数（最近 8 周）。
  static const int maxItems = 8;

  /// Used by backup inside its existing queue. This method never queues writes.
  Future<WeeklySummaryRead> loadState() async {
    try {
      final raw = await rawStore.read(StorageKeys.weeklySummaries);
      if (raw.state == RawReadState.absent) {
        return const WeeklySummaryRead('empty');
      }
      if (raw.state == RawReadState.ioError) {
        return const WeeklySummaryRead('ioError');
      }
      final parsed = raw.value is String
          ? jsonDecode(raw.value! as String)
          : raw.value;
      if (parsed is! Map) return const WeeklySummaryRead('corrupted');
      if (parsed['version'] != 1 || parsed['version'] is! int) {
        return const WeeklySummaryRead('badVersion');
      }
      final rows = parsed['items'];
      final updatedAt = parsed['updatedAt'];
      if (rows is! List ||
          rows.length > maxItems ||
          updatedAt is! int ||
          updatedAt < 0) {
        return const WeeklySummaryRead('corrupted');
      }
      final items = <WeeklySummary>[];
      final weeks = <String>{};
      for (final row in rows) {
        final item = WeeklySummary.decode(row);
        if (item == null || !weeks.add(item.weekStart)) {
          return const WeeklySummaryRead('corrupted');
        }
        items.add(item);
      }
      items.sort((a, b) => b.weekStart.compareTo(a.weekStart));
      return WeeklySummaryRead(
        'ok',
        items: List.unmodifiable(items),
        updatedAt: updatedAt,
      );
    } on Object {
      return const WeeklySummaryRead('corrupted');
    }
  }

  /// Latest stored summary, or null when there is none / it cannot be read.
  Future<WeeklySummary?> latest() async {
    final current = await loadState();
    if (!current.readable || current.items.isEmpty) return null;
    return current.items.first;
  }

  /// Saves one summary; the same week overwrites, older weeks roll off
  /// past the 8-week window.
  Future<void> save(WeeklySummary summary) => _mutate((items) {
    final next = <WeeklySummary>[
      summary,
      for (final item in items) if (item.weekStart != summary.weekStart) item,
    ]..sort((a, b) => b.weekStart.compareTo(a.weekStart));
    return next.take(maxItems).toList();
  });

  Future<void> _mutate(
    List<WeeklySummary> Function(List<WeeklySummary>) apply,
  ) async {
    await _transaction(() async {
      final current = await loadState();
      if (!current.readable) throw const PersonalMemoryException('readFailed');
      final next = apply(current.items);
      final updated = now().millisecondsSinceEpoch;
      final ok = await rawStore.write(
        StorageKeys.weeklySummaries,
        jsonEncode(
          WeeklySummaryRead('ok', items: next, updatedAt: updated).toJson(),
        ),
      );
      if (!ok) throw const PersonalMemoryException('saveFailed');
    });
    onChanged?.call();
  }

  Future<T> _transaction<T>(Future<T> Function() action) async {
    if (!gate.isOpen) throw const PersonalMemoryException('busy');
    try {
      return await queue.submit<T>(
        () => rawStore.transaction<T>(() async {
          if (!gate.isOpen) throw const PersonalMemoryException('busy');
          final journal = await rawStore.read(StorageKeys.clearUndo);
          if (journal.state != RawReadState.absent) {
            throw const PersonalMemoryException('busy');
          }
          return action();
        }),
      );
    } on PersonalMemoryException {
      rethrow;
    } on Object {
      throw const PersonalMemoryException('saveFailed');
    }
  }
}
