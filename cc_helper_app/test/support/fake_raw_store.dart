// ============================================================================
// test/support/fake_raw_store.dart —— RawStore 的**内存实现**（测试替身）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.4
//       「测试：Node `wx` 桩模式翻译为 Dart `FakeRawStore`（内存实现），
//         A 类存储测试（storage×3/export-backup/todo-store/device-id/
//         clear-results）在此桩上跑金样本」。
//
// 【纪律】
//   · **只在 test/ 内使用**，不进 lib/；
//   · 行为必须**显式可编排**：可注入「某键写失败 / 读抛错 / 删失败」，
//     以覆盖小程序 `wx` 桩的 `__fail__` 注入路径；
//   · 三态语义与「只有枚举证明缺席」纪律必须**与真实实现同形**
//     （否则测试通过 ≠ 真机通过）。
//
// ⚠️ 本文件归 **客户端-L1批2**（client-l1-b2）；`test/support/mocks.dart`
//   归 tools 实例，**勿动**。
// ============================================================================

import 'dart:async';

import 'package:cc_helper_app/storage/raw_store.dart';

/// 内存版 [RawStore]（可编排故障）。
class FakeRawStore implements RawStore {
  /// 构造内存实现。
  FakeRawStore([Map<String, Object>? initial]) {
    if (initial != null) _disk.addAll(initial);
  }

  final Map<String, Object> _disk = <String, Object>{};
  Future<void> _transactionTail = Future<void>.value();

  /// 与 MemoryRawStore 同形：同一实例的事务按提交顺序串行执行。
  /// 回调失败只拒绝本次结果，不阻断后续事务；读写仍走可注入故障的公开方法。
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

  /// 写入失败的键（写入时返回 false）。
  final Set<String> failWriteKeys = <String>{};

  /// 读取抛错的键（读取时返回 ioError）。
  final Set<String> failReadKeys = <String>{};

  /// 删除失败的键（删除时返回 false / ioError）。
  final Set<String> failRemoveKeys = <String>{};

  /// 已发生的写操作（键序列表；供断言「确实写过什么」）。
  final List<String> writeLog = <String>[];

  /// 走**同步通道**的键（照搬 `wx.setStorageSync` 的调用点）。
  ///
  /// ⚠️ **为什么需要**：Dart 的 [RawStore.write] 只有一条**异步**出口，
  ///   而 JS 的 `wx` 桩有两条通道（`wx.setStorage` 异步 / `wx.setStorageSync` 同步）→
  ///   金样本要断言「主键异步写」与「影子键同步写」**各自写了几次、谁先谁后**。
  ///   → 这里按**调用点语义**标注：被标进本集合的键，其写入记在**同步通道**。
  final Set<String> syncChannelKeys = <String>{};

  /// 有序写入通道日志（`async:<key>` / `sync:<key>`；照搬 wx 桩的 `order`）。
  ///
  /// ⚠️ **顺序可保证的事实**：主键成功 → 才写影子键 → 日志里主键一定在前。
  final List<String> writeOrderLog = <String>[];

  /// 已发生的读操作（键序列表）。
  final List<String> readLog = <String>[];

  /// 已发生的删除操作（键序列表）。
  final List<String> removeLog = <String>[];

  /// 直接看盘（只读视图；**拷贝**）。
  Map<String, Object> get disk => Map<String, Object>.from(_disk);

  /// 某键是否存在（**键枚举**语义）。
  bool has(String key) => _disk.containsKey(key);

  /// 直接塞值（绕过故障注入；用于构造前置状态）。
  void seed(String key, Object value) {
    _disk[key] = value;
  }

  @override
  Future<RawRead> read(String key) async {
    readLog.add(key);
    if (failReadKeys.contains(key)) {
      return const RawRead(RawReadState.ioError);
    }
    if (!_disk.containsKey(key)) {
      // ⚠️ **只有枚举证明缺席**才算 absent（枚举结果与 `_disk` 一致）。
      return const RawRead(RawReadState.absent);
    }
    return RawRead(RawReadState.present, _disk[key]);
  }

  @override
  Future<bool> write(String key, Object value) async {
    writeLog.add(key);
    writeOrderLog.add(
      syncChannelKeys.contains(key) ? 'sync:$key' : 'async:$key',
    );
    if (failWriteKeys.contains(key)) return false;
    _disk[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    removeLog.add(key);
    if (failRemoveKeys.contains(key)) return false;
    _disk.remove(key);
    return true;
  }

  @override
  Future<RawReadState> removeState(String key) async {
    final ok = await remove(key);
    if (ok) return RawReadState.absent;
    if (failReadKeys.contains(key)) return RawReadState.ioError;
    return _disk.containsKey(key) ? RawReadState.present : RawReadState.absent;
  }
}
