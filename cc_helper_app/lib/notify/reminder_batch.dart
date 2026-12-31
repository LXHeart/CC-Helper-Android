import '../storage/file_raw_store.dart';
import '../storage/memory_raw_store.dart';
import '../storage/raw_store.dart';
import '../storage/restore_snapshot.dart';
import '../storage/storage_service.dart';

/// 将版本复核和读取放进同一次业务事务。原生调用始终在事务外。
class ReminderBatch<R extends Object> {
  /// 每个批次只保留上一次成功解码的版本。
  ReminderBatch(this.store, this.key, this.load, this.failed);

  /// 业务事务所在的原始存储。
  final RawStore store;
  /// 复核版本用的业务键。
  final String key;
  /// 版本改变时重新解码。
  final Future<R> Function() load;
  /// 维护期间按仓储约定返回读取失败。
  final R failed;
  String? _revision;
  R? _last;

  /// 未知后端、无版本、维护期均不能沿用旧快照。
  Future<R> read() => RestoreBusinessStore(store).guarded(failed, () async {
    final revision = switch (store) {
      FileRawStore raw => await raw.reminderRevision(key),
      MemoryRawStore raw => raw.reminderRevision(key),
      _ => null,
    };
    if (revision != null && revision == _revision && _last != null) {
      return _last!;
    }
    final result = await load();
    _revision = revision;
    _last = switch (result) {
      TodoReadResult r when TodoStore.isReadError(r.state) => null,
      ScheduleReadResult r when ScheduleStore.isReadError(r.state) => null,
      _ => result,
    };
    return result;
  });
}

/// 索引跟随解码结果回收，不写回仓库或备份。
extension TodoReminderIndex on TodoReadResult {
  static final _indexes = Expando<Map<String, Map<String, dynamic>>>();
  /// 按任务编号查找该版本的待办。
  Map<String, Map<String, dynamic>> get byId => _indexes[this] ??= {
    for (final task in tasks)
      if (task['id'] is String) task['id'] as String: task,
  };
}

/// 只在需要单场定位时建立索引。
extension ScheduleReminderIndex on ScheduleReadResult {
  static final _indexes = Expando<Map<String, int>>();
  /// 编号在当前日程列表中的位置。
  Map<String, int> get positions => _indexes[this] ??= {
    for (var i = 0; i < events.length; i++) events[i].id: i,
  };
}
