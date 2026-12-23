import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/weekly_summary_collector.dart';
import '../chat/chat_controller.dart' show toolServicesProvider;
import '../storage/change_signal.dart';
import '../storage/storage_session.dart' show storageSessionProvider;
import 'weekly_summary.dart';
import 'weekly_summary_store.dart';

/// P1-2 摘要层：每周本地生成「本周摘要」（不调 LLM，用规则聚合）。
///
/// 页面先调用 [previewWeeklySummary] 展示结果，只有用户明确保存时才调用
/// [saveWeeklySummary] 落库。空周不生成空摘要，读取失败也不是空周。

/// Application-scoped store handle for the weekly-summary layer.
final weeklySummaryStoreProvider = Provider<WeeklySummaryStore>((ref) {
  return ref.watch(storageSessionProvider).service.weeklySummaryStore;
});

/// Fresh summary view, refreshed by successful writes and clear-all.
final weeklySummariesProvider = FutureProvider<WeeklySummaryRead>((ref) async {
  final session = ref.watch(storageSessionProvider);
  void changed(StorageChangeScope scope) {
    if (scope.involves(StorageChangeScope.weeklySummary)) {
      ref.invalidateSelf();
    }
  }

  session.service.changeSignal.addListener(changed);
  ref.onDispose(() => session.service.changeSignal.removeListener(changed));
  await session.ensureLoaded();
  if (!session.service.gate.isOpen) return const WeeklySummaryRead('busy');
  return session.service.weeklySummaryStore.loadState();
});

/// One unsaved summary preview.
class WeeklySummaryPreview {
  const WeeklySummaryPreview._({this.summary, required this.isEmpty});

  /// A real empty week; no summary can be saved.
  const WeeklySummaryPreview.empty() : this._(isEmpty: true);

  /// A preview that can be reviewed and saved.
  const WeeklySummaryPreview.ready(WeeklySummary summary)
    : this._(summary: summary, isEmpty: false);

  /// The generated summary, absent for an empty week.
  final WeeklySummary? summary;

  /// Whether every available domain read successfully and had no activity.
  final bool isEmpty;
}

/// Builds the current week's summary without writing it to storage.
///
/// [now] is injectable for tests; production passes the current time.
Future<WeeklySummaryPreview> previewWeeklySummary(
  WidgetRef ref, {
  DateTime Function()? now,
}) async {
  final clock = now ?? DateTime.now;
  final session = ref.read(storageSessionProvider);
  await session.ensureLoaded();
  final weekStart = mondayKeyOf(clock());
  final stats = await WeeklySummaryCollector().collect(
    services: ref.read(toolServicesProvider),
    weekStart: weekStart,
  );
  if (stats.isEmptyWeek) return const WeeklySummaryPreview.empty();
  final summary = WeeklySummaryBuilder(now: clock).build(stats);
  return WeeklySummaryPreview.ready(summary);
}

/// Saves a reviewed summary; the same week overwrites the same record.
Future<void> saveWeeklySummary(WidgetRef ref, WeeklySummary summary) async {
  final session = ref.read(storageSessionProvider);
  await session.ensureLoaded();
  await session.service.weeklySummaryStore.save(summary);
}
