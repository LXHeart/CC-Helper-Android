import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../agent/weekly_summary_collector.dart';
import '../chat/chat_controller.dart' show toolServicesProvider;
import '../storage/change_signal.dart';
import '../storage/storage_session.dart' show storageSessionProvider;
import 'weekly_summary.dart';
import 'weekly_summary_store.dart';

/// P1-2 摘要层：每周本地生成一次「本周摘要」（不调 LLM，用规则聚合）。
///
/// 生成动作只走 [generateWeeklySummary]：采集（[WeeklySummaryCollector]，
/// 本地现算）→ 聚合（[WeeklySummaryBuilder]，纯规则）→ 落库
/// （[WeeklySummaryStore]，同一周覆盖同一条）。UI 只调本函数，
/// 不直接碰存储与各域仓储。

/// Application-scoped store handle for the weekly-summary layer.
final weeklySummaryStoreProvider = Provider<WeeklySummaryStore>((ref) {
  return ref.watch(storageSessionProvider).service.weeklySummaryStore;
});

/// Fresh summary view, refreshed by successful writes and clear-all.
final weeklySummariesProvider = FutureProvider<WeeklySummaryRead>((
  ref,
) async {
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

/// Generates the current week's summary (local rules only, no LLM) and
/// stores it; the same week overwrites the same record.
///
/// [now] is injectable for tests; production passes the current time.
Future<WeeklySummary> generateWeeklySummary(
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
  final summary = WeeklySummaryBuilder(now: clock).build(stats);
  await session.service.weeklySummaryStore.save(summary);
  return summary;
}
