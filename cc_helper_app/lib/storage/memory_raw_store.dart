// ============================================================================
// storage/memory_raw_store.dart —— RawStore 的**进程内后端**（默认绑定用）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.4（RawStore 抽象 +
//       三态语义）+ §1.1（分层纪律：storage/ 只经 RawStore 抽象碰文件 IO）
//
// 【它是什么 / 不是什么】
//   · **是**：`RawStore` 的一个**真实实现**（进程内 Map 落盘）——生产由
//     `main.dart` 引导期绑定 `FileRawStore`（应用文档目录 JSON 文件）；
//   · **不是**：`test/support/fake_raw_store.dart` 那个**可编排故障**的测试替身
//     （那个只在 test/ 内用，能注入「某键写失败 / 读抛错 / 删失败」）。
//
// 【为什么默认绑定要有一个后端】
//   `toolServicesProvider` / `storageServiceProvider` 是**进程级单例**；
//   单测与「未引导场景」（如 `flutter test` 直接 `pumpWidget`）里没有
//   `main.dart` 的引导 → 需要一个**不会崩、也不会伪装成有数据**的后端。
//   ⚠️ **生产不会走到这里**：`main.dart` **总是**用 `FileRawStore` 覆盖绑定；
//     引导失败时也覆盖（写不进去就如实失败），**绝不静默回退到内存**。
//
// 【纪律（与文件实现同形）】
//   · 三态语义 `present / absent / ioError` **原样**；
//   · `absent` 由**键枚举**证明（不靠「读失败」推断）。
// ============================================================================

import 'dart:async';

import 'raw_store.dart';

/// 进程内内存后端（**默认绑定**；生产用 [FileRawStore] 覆盖）。
class MemoryRawStore implements RawStore {
  /// 构造内存后端。
  MemoryRawStore([Map<String, Object>? initial]) {
    if (initial != null) _disk.addAll(initial);
  }

  final Map<String, Object> _disk = <String, Object>{};
  Future<void> _transactionTail = Future<void>.value();

  @override
  Future<T> transaction<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _transactionTail = _transactionTail.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  /// 直接看盘（只读视图；**拷贝**）。
  Map<String, Object> get disk => Map<String, Object>.from(_disk);

  /// 只有不可变的序列化值可用于对账批次复核。
  String? reminderRevision(String key) {
    final value = _disk[key];
    return value is String ? value : null;
  }

  /// 塞值（构造前置状态用）。
  void seed(String key, Object value) {
    _disk[key] = value;
  }

  @override
  Future<RawRead> read(String key) async {
    if (!_disk.containsKey(key)) {
      // ⚠️ **只有枚举证明缺席**才算 absent。
      return const RawRead(RawReadState.absent);
    }
    return RawRead(RawReadState.present, _disk[key]);
  }

  @override
  Future<bool> write(String key, Object value) async {
    _disk[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _disk.remove(key);
    return true;
  }

  @override
  Future<RawReadState> removeState(String key) async {
    await remove(key);
    return _disk.containsKey(key) ? RawReadState.present : RawReadState.absent;
  }
}
