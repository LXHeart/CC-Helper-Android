import '../core_logic/scheduled_task/scheduled_task.dart';
import '../storage/scheduled_task_store.dart';

/// 自动执行和手动执行共用的认领结果写入。校验与写入使用同一个存储事务。
class ScheduledTaskResults {
  /// 复用执行引擎的任务仓储。
  const ScheduledTaskResults(this.store);

  /// 存放认领记录的仓储。
  final ScheduledTaskStore store;

  /// 写回执行结果（**只改本次认领的那一条**：`lastRunAt` 必须仍是本执行点）。
  ///
  /// 返回 false = 结果没写进去（此时盘上仍是认领时的占位失败态，如实不谎报）。
  Future<bool> finish({
    required String taskId,
    required int point,
    required String result,
    required String? error,
    required int nowMs,
  }) async {
    final written = await store.mutate((List<ScheduledTaskRecord> tasks) {
      final idx = tasks.indexWhere((ScheduledTaskRecord t) => t.id == taskId);
      if (idx < 0) return null;
      final current = tasks[idx];
      if (current.lastRunAt != point) return null;
      final next = List<ScheduledTaskRecord>.of(tasks);
      next[idx] = current.copyWith(
        lastResult: result,
        lastError: error,
        updatedAt: nowMs,
      );
      return next;
    });
    return written['ok'] == true;
  }
}
