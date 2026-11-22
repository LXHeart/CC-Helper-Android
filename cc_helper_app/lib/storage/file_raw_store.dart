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
//   · 删除 = 先删文件再**枚举回读**确认 absent（不靠「没抛异常」推断）。
//
// 【键 → 文件名的映射】
//   键名原样作为文件名（键名只含 `[A-Za-z0-9_-]`，无路径分隔符风险）；
//   值为 JSON 文本；读出时**原样返回字符串**（与小程序 `wx.getStorage`
//   的 `res.data` 形态一致 —— storage 层负责 JSON.parse）。
// ============================================================================

import 'dart:convert';
import 'dart:io';

import 'raw_store.dart';

/// 应用文档目录下的 JSON 文件实现（**唯一的真实 IO 出口**）。
class FileRawStore implements RawStore {
  /// 构造文件实现。
  ///
  /// [directory] 应用文档目录（由 `path_provider` 给出）。
  FileRawStore(this.directory);

  /// 应用文档目录。
  final Directory directory;

  /// 键 → 文件路径。
  File fileFor(String key) => File('${directory.path}/$key.json');

  /// 列出当前**已存在**的键（**缺席的唯一证明来源**）。
  List<String> listKeys() {
    if (!directory.existsSync()) return <String>[];
    final keys = <String>[];
    for (final entity in directory.listSync()) {
      if (entity is File && entity.path.endsWith('.json')) {
        keys.add(entity.path.split('/').last.replaceAll(RegExp(r'\.json$'), ''));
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

  @override
  Future<bool> write(String key, Object value) async {
    final file = fileFor(key);
    try {
      if (!directory.existsSync()) {
        await directory.create(recursive: true);
      }
      final text = value is String ? value : jsonEncode(value);
      // ⚠️ **原子替换**：先写 temp 文件，再 rename 覆盖目标。
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
      return true;
    } catch (_) {
      return false;
    }
  }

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
    // 删完**枚举回读**确认 absent（不靠「没抛异常」推断）。
    return !listKeys().contains(key);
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
