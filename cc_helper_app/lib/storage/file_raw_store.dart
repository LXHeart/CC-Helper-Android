// ============================================================================
// storage/file_raw_store.dart —— RawStore 的**文件实现**（应用文档目录 JSON 文件）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.4
//       「文件实现=应用文档目录 JSON 文件（写=temp 文件+rename 原子替换）」。
//
// 【核心口径】（照搬，勿改）
//   · 三态语义 `PRESENT / ABSENT / IO_ERROR` **原样移植**；
//   · **「只有键枚举证明缺席」纪律**（IF-project-05）：
//     `absent` 必须由**目录枚举**证明键确实不存在；读取异常**不得**伪装成 absent；
//   · 写 = **temp 文件 + rename 原子替换**（避免半截文件）；
//     ⚠️ tmp 纪律（批 10 S10-3 · C06-3）：写失败清残留、remove 顺带清同名 tmp
//     （密钥/journal 的 `.tmp` 在写入窗口是明文 → 不留残；
//       进备份除外清单由 `backup_rules.xml` / `data_extraction_rules.xml` 负责）；
//   · 删除 = 先删文件再**枚举回读**确认 absent（不靠「没抛异常」推断）。
//
// 【键 → 文件名的映射】
//   键名原样作为文件名（键名只含 `[A-Za-z0-9_-]`，无路径分隔符风险）；
//   值为 JSON 文本；读出时**原样返回字符串**（与小程序 `wx.getStorage`
//   的 `res.data` 形态一致 —— storage 层负责 JSON.parse）。
// ============================================================================

import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'dart:isolate';

import 'raw_store.dart';

/// 应用文档目录下的 JSON 文件实现（**唯一的真实 IO 出口**）。
class FileRawStore implements RawStore {
  /// 构造文件实现。
  ///
  /// [directory] 应用文档目录（由 `path_provider` 给出）。
  FileRawStore(this.directory);

  /// 应用文档目录。
  final Directory directory;

  // 同一 isolate 内的并发写即使时钟读数相同，也使用不同的临时路径。
  static int _tempSequence = 0;

  /// 键 → 文件路径。
  File fileFor(String key) => File('${directory.path}/$key.json');

  /// 列出当前**已存在**的键（**缺席的唯一证明来源**）。
  List<String> listKeys() {
    if (!directory.existsSync()) return <String>[];
    final keys = <String>[];
    for (final entity in directory.listSync()) {
      if (entity is File && entity.path.endsWith('.json')) {
        keys.add(
          entity.path.split('/').last.replaceAll(RegExp(r'\.json$'), ''),
        );
      }
    }
    return keys;
  }

  @override
  Future<RawRead> read(String key) async {
    final file = fileFor(key);
    try {
      if (!file.existsSync()) {
        // ⚠️ **只有枚举证明缺席**才算 absent；这里枚举的是同一目录 → 结论可靠。
        final absent = !listKeys().contains(key);
        return RawRead(absent ? RawReadState.absent : RawReadState.ioError);
      }
      final raw = await file.readAsString();
      return RawRead(RawReadState.present, raw);
    } catch (_) {
      // ⚠️ 读取异常**不得**伪装成 absent（IF-project-05）。
      return const RawRead(RawReadState.ioError);
    }
  }

  /// 用独占创建的 marker 协调同目录、遵守本协议的事务；等待上限为 5 秒。
  ///
  /// marker 不是自动释放的 OS 锁：进程 / 引擎崩溃或释放失败可能留下残留，
  /// 后续事务会超时。本实现不猜测残留是否失效、不自动抢锁；崩溃恢复和跨引擎
  /// 可靠性仍需独立验证。外部删除 / 替换 marker 也不在所有权保证内。
  @override
  Future<T> transaction<T>(Future<T> Function() action) async {
    final lock = File('${directory.path}/.raw-store.lock');
    var acquired = false;
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    try {
      while (!acquired) {
        try {
          if (!directory.existsSync()) await directory.create(recursive: true);
          await lock.create(exclusive: true);
          acquired = true;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          if (DateTime.now().isAfter(deadline)) {
            throw RawStoreTransactionException('lockTimeout');
          }
        }
      }
      return await action();
    } on RawStoreTransactionException {
      rethrow;
    } catch (error) {
      throw RawStoreTransactionException('ioError', error);
    } finally {
      // 只有成功独占创建 marker 的事务才可清理；超时等待者不得删除持有者的锁。
      // best-effort 释放不覆盖事务结果；释放失败可能留下 marker（见恢复边界）。
      if (acquired) {
        try {
          if (lock.existsSync()) await lock.delete();
        } catch (_) {}
      }
    }
  }

  @override
  Future<bool> write(String key, Object value) async {
    final file = fileFor(key);
    File? temp;
    try {
      if (!directory.existsSync()) {
        await directory.create(recursive: true);
      }
      final text = value is String ? value : jsonEncode(value);
      // ⚠️ **原子替换**：先写本次写入独有的 temp，再 rename 覆盖目标。
      temp = File(
        '${file.path}.${pid}_${Isolate.current.hashCode}_'
        '${DateTime.now().microsecondsSinceEpoch}_${_tempSequence++}.tmp',
      );
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
      return true;
    } catch (_) {
      // 只清理本次持有的精确路径，不枚举 / 通配删除其他写者的临时文件。
      // legacy `<key>.json.tmp` 仍由显式 remove 清理；不把未知归属的文件当作本次 temp。
      // 密钥 / journal 写入窗口可能含明文；清理失败仍如实返回 false。
      if (temp != null) await _deleteFileQuietly(temp);
      return false;
    }
  }

  /// 删除键并兼容清理 legacy 同名 `.json.tmp` 残留。
  ///
  /// 不清扫未知归属的唯一 temp，因此不证明崩溃后的全部敏感残留已清除。
  /// legacy 清理假定没有仍在写旧式同名 temp 的旧版本写者并行运行。
  @override
  Future<bool> remove(String key) async {
    final file = fileFor(key);
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      return false;
    }
    // ⚠️ **批 10 S10-3 · C06-3**：顺带清理同名 `.tmp` 残留（**best-effort**，
    //   删不掉不影响缺席结论——键枚举只认 `.json`，tmp 本就不参与缺席证明）。
    //   这里只兼容旧式同名残留；未知归属的唯一 temp 可能属于活动写者，不能清扫。
    //   崩溃后唯一 temp 的恢复 / 安全清除仍需额外所有权协议，不能据此声称全部清除。
    await _deleteTempQuietly(file);
    // 删完**枚举回读**确认 absent（不靠「没抛异常」推断）。
    return !listKeys().contains(key);
  }

  /// 兼容清理旧版本的 `<key>.json.tmp`；不清扫其他写者的唯一临时文件。
  Future<void> _deleteTempQuietly(File target) =>
      _deleteFileQuietly(File('${target.path}.tmp'));

  /// 精确删除给定文件（best-effort；不改变调用方结论）。
  Future<void> _deleteFileQuietly(File file) async {
    try {
      if (file.existsSync()) {
        await file.delete();
      }
    } catch (_) {
      // 清理失败可能留下残留；不宣称异常 / 崩溃后的敏感值一定已清除。
    }
  }

  @override
  Future<RawReadState> removeState(String key) async {
    final ok = await remove(key);
    if (ok) return RawReadState.absent;
    // 删不掉 → 再读一次判定是「还在」还是「读不出来」。
    final reread = await read(key);
    return reread.state;
  }
}
