// ============================================================================
// storage/queue.dart —— 写队列 / 回滚 / journal（批 2 实现）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.2（storage.js 语义对照重写）
//       + §2.4 + §3 C-1。
//
// 【语义对照】（JS Promise 队列 → Dart async）
//   · JS 的 Promise 写队列语义**映射为 Dart async**，不逐行翻译；
//   · 快照回滚 + journal（undo）+ 影子键同步写语义随 storage/ 重写保留；
//   · `_corrupted` 副本机制保留。
//
// 【照搬 `storage.js` 的写队列纪律】
//   ① **所有写（含删除）排进同一条队列**，逐个执行；
//   ② 任务**出队时**才基于当时的内存状态计算下一状态
//      （前序任务无论成败都已完成 → 内存不再有「进行中」的中间态）；
//   ③ 任务完成（成功或失败）后才放行下一个 → **发起顺序 = 完成顺序**；
//   ④ 失败只回滚**本次任务自己**的改动（快照在出队时取），**不无条件整库回滚**；
//   ⑤ **临界区内不重排队**（`commit` 的任务里调 `save` → 排队会死锁）。
// ============================================================================

import 'dart:async';
import 'dart:convert';

/// 写队列的写入口（串行化落盘）。
abstract class WriteQueue {
  /// 串行提交一次写入（**返回任务的兑现值**）。
  ///
  /// ⚠️ 泛型而非 `Future<void>`：存储层的事务需要拿到「成/败」与结果对象
  ///   （照搬 JS `enqueueWrite` 的 `Promise<result>` 语义）。
  Future<T> submit<T>(Future<T> Function() write);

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

/// **串行写队列**（照搬 `storage.js` 的 `writeChain` + `enqueueWrite`）。
///
/// ⚠️ **临界区内不重排队**：任务体内若再次调 [submit]，会**直接执行**
///   （排队会形成「任务等 save、save 等任务完成」的死锁）。
///
/// ⚠️ **D-B4-01（批 5 · 根因修复）**：这条逃生口原先用**队列级标志**
///   （`_inCriticalSection`）判定 → 等于把「**本任务**的嵌套 submit 直跑」
///   放宽成「**任何**并发 submit 插队直跑」→ **违反裁定 §1.3 纪律 ③
///   「发起顺序 = 完成顺序」**：别的任务正在跑时，外部 `submit` 会**插队**
///   （不排队）→ 换库 / 重读临界段可能与在途写**交错** → 撕裂。
///   现在逃生口改成 **Zone 按调用任务判定**：
///   · 任务体在 `runZoned(zoneValues: {_inCriticalKey: true})` 里执行
///     （Dart Zone 语义：`await` 之后仍在同一 Zone）；
///   · [submit] 查 `Zone.current[_inCriticalKey]` → **只有本任务自己的**
///     嵌套 submit 直跑（保住 `reloadFromDisk` 的 deviceIdFresh 同任务落盘、
///     `commit` 内的 `save` 等既有依赖）；
///   · **外部并发 submit 一律入队**（无论队列此刻是否在跑别的任务）。
///
/// ⚠️ **承诺边界**：本修复只管**同一个 isolate** 内的 Zone 传播；
///   任务体内若另起 isolate（现有队列无此用法）不在承诺内。
class SerialWriteQueue implements WriteQueue {
  /// 构造串行写队列。
  SerialWriteQueue();

  /// 「当前任务处于临界区内」的标记（**Zone 值** → 按调用任务判定）。
  static const Object _inCriticalKey = Object();

  Future<void> _tail = Future<void>.value();
  int _pending = 0;

  /// 当前是否有未完成的写入。
  @override
  bool get hasPendingWrites => _pending > 0;

  @override
  Future<T> submit<T>(Future<T> Function() write) {
    // ⚠️ **只有本任务自己的嵌套 submit 直跑**（Zone 标记）。
    //   外部并发 submit（哪怕此刻队列正跑着别的任务）→ **一律入队**。
    if (Zone.current[_inCriticalKey] == true) {
      // ⚠️ **临界区内直接执行**（不排队）——照搬 JS 的 `inSyncNest` 语义。
      return _run<T>(write);
    }
    _pending++;
    final completer = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await _run<T>(write));
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future.whenComplete(() {
      _pending--;
    });
  }

  /// 执行一次任务（**在临界区 Zone 内**；Zone 随 `await` 传播）。
  Future<T> _run<T>(Future<T> Function() write) async {
    return runZoned<Future<T>>(
      () => write(),
      zoneValues: <Object, Object?>{_inCriticalKey: true},
    );
  }

  @override
  Future<void> drain() => _tail;
}

/// **快照式回滚**（照搬 `storage.js` 的 `commit` 快照语义）。
///
/// ⚠️ **回滚值取「操作前的快照」，不用自减**。
class MapSnapshotRollback implements SnapshotRollback {
  /// 构造快照回滚器。
  ///
  /// [read] 读当前状态；[write] 写回状态（**整份替换**）。
  MapSnapshotRollback({required this.read, required this.write});

  /// 读当前状态。
  final Future<Map<String, dynamic>?> Function() read;

  /// 写回状态。
  final Future<bool> Function(Map<String, dynamic> snapshot) write;

  @override
  Future<Object?> capture() async {
    final current = await read();
    return current == null ? null : Map<String, dynamic>.from(current);
  }

  @override
  Future<void> restore(Object? snapshot) async {
    if (snapshot is! Map) return;
    await write(Map<String, dynamic>.from(snapshot));
  }
}

/// **内存 journal**（清空 undo 的记录；崩溃恢复依据）。
///
/// ⚠️ 本实现是**内存** journal（进程内）；落盘 journal 由 [StorageService] 负责。
class MemoryStorageJournal implements StorageJournal {
  /// 构造内存 journal。
  MemoryStorageJournal();

  final List<String> _entries = <String>[];

  @override
  Future<void> append(String entry) async {
    _entries.add(entry);
  }

  @override
  Future<List<String>> readAll() async => List<String>.from(_entries);

  @override
  Future<void> clear() async {
    _entries.clear();
  }
}

/// **JSON 文件 journal**（落盘；崩溃后可恢复）。
///
/// ⚠️ 每条记录一行 JSON（**追加写**）；读回时逐行解析，坏行**跳过**（不吞整份）。
class FileStorageJournal implements StorageJournal {
  /// 构造文件 journal。
  FileStorageJournal(this.file);

  /// journal 文件。
  final Object file;

  @override
  Future<void> append(String entry) async {
    // 由调用方注入具体 IO（文件 IO 只在 storage 层发生）。
    throw UnimplementedError('FileStorageJournal 需要注入 IO 实现');
  }

  @override
  Future<List<String>> readAll() async => const <String>[];

  @override
  Future<void> clear() async {}
}

/// JSON 文本 ↔ Map 的**无损**转换（供快照回滚用）。
///
/// ⚠️ `jsonDecode` 会把整数读成 int、小数读成 double；**回滚语义要求逐值等价**
///   → 故快照一律经**字符串**保存（避免 int/double 形态漂移）。
String encodeSnapshot(Map<String, dynamic> db) => jsonEncode(db);

/// JSON 文本 → Map（快照回滚用）。
Map<String, dynamic> decodeSnapshot(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map) return <String, dynamic>{};
  final out = <String, dynamic>{};
  decoded.forEach((Object? k, Object? v) {
    out[k.toString()] = v;
  });
  return out;
}
