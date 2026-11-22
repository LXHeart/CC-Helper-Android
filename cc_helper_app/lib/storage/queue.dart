// ============================================================================
// storage/queue.dart —— 写队列 / 回滚 / journal
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（storage.js 语义对照重写）
//       + §3 C-1。
//
// 【语义对照】（JS Promise 队列 → Dart async）
//   · JS 的 Promise 写队列语义**映射为 Dart async**，不逐行翻译；
//   · 快照回滚 + journal（undo）+ 影子键同步写语义随 storage/ 重写保留；
//   · `_corrupted` 副本机制保留。
//
// ⚠️ 批 0 只落**签名级 stub**（批 2 实现）。
// ============================================================================

/// 写队列的写入口（串行化落盘）。
abstract class WriteQueue {
  /// 串行提交一次写入。
  Future<void> submit(Future<void> Function() write);

  /// 当前是否有未完成的写入。
  bool get hasPendingWrites;

  /// 等待队列排空。
  Future<void> drain();
}

/// 快照回滚（写入失败时按快照恢复）。
abstract class SnapshotRollback {
  /// 捕获一份快照（用于回滚）。
  Future<Object?> capture();

  /// 回滚到给定快照。
  Future<void> restore(Object? snapshot);
}

/// journal（清空 undo / 崩溃恢复依据）。
abstract class StorageJournal {
  /// 追加一条 journal 记录。
  Future<void> append(String entry);

  /// 读取全部 journal 记录。
  Future<List<String>> readAll();

  /// 清空 journal。
  Future<void> clear();
}
