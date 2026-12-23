import 'dart:convert';

import '../core_logic/core/core.dart' show getDB;
import '../core_logic/record_image_names.dart';
import '../storage/raw_store.dart';
import '../storage/restore_snapshot.dart';
import '../storage/storage_service.dart';
import 'record_image_store.dart';

/// 清空或覆盖前登记已有引用。中途退出时，冷启动只重查候选文件，不扫草稿目录。
class RecordImageCleanup {
  /// 使用当前会话的写队列与图片目录。
  RecordImageCleanup(this._storage, this._images);
  final StorageService _storage;
  final RecordImageStore _images;
  static const _key = 'record-image-cleanup';

  Future<Set<String>> _references() async {
    final db = getDB();
    if (db == null || !_storage.canWrite) {
      throw StateError('storage unavailable');
    }
    final todos = await _storage.todoStore.loadState();
    final schedules = await _storage.scheduleStore.loadState();
    if (TodoStore.isReadError(todos.state) ||
        ScheduleStore.isReadError(schedules.state)) {
      throw StateError('references unavailable');
    }
    return {
      for (final key in ['items', 'ledgerEntries'])
        for (final record
            in (db[key] as List? ?? const [])
                .whereType<Map<Object?, Object?>>())
          ...normalizeRecordImageNames(record['images']),
      for (final todo in todos.tasks)
        ...normalizeRecordImageNames(todo['images']),
      for (final event in schedules.events) ...event.images,
    };
  }

  Future<Set<String>> _pending() async {
    final read = await _storage.rawStore.read(_key);
    if (read.state == RawReadState.absent) return {};
    if (read.state != RawReadState.present) {
      throw StateError('cleanup unavailable');
    }
    final decoded = jsonDecode(read.value! as String) as List;
    return decoded.whereType<String>().where(isRecordImageName).toSet();
  }

  /// 在业务提交前保存候选文件名。
  Future<bool> prepare([Iterable<String>? names]) => _run(() async {
    final candidates = names == null
        ? await _references()
        : names.where(isRecordImageName).toSet();
    if (candidates.isEmpty) return true;
    candidates.addAll(await _pending());
    return _storage.rawStore.write(_key, jsonEncode(candidates.toList()));
  });

  /// 复核剩余引用并重试未完成的清理。
  Future<bool> finish() => _run(() async {
    final candidates = await _pending();
    if (candidates.isEmpty) return true;
    final live = await _references();
    var ok = true;
    for (final name in candidates.difference(live)) {
      if (!await _images.removeIfPresent(name)) ok = false;
    }
    return ok && await _storage.rawStore.remove(_key);
  });

  Future<bool> _run(Future<bool> Function() operation) async {
    try {
      return await _storage.queue.submit(
        () => RestoreBusinessStore(_storage.rawStore).guarded(false, operation),
      );
    } on Object {
      return false;
    }
  }
}
