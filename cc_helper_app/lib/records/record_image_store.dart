import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../chat/attachment.dart';
import '../core_logic/record_image_names.dart';

/// 记录图片所在的应用私有目录解析器。
typedef RecordImageDirectoryResolver = Future<Directory> Function();

/// 生产环境使用应用支持目录，不随临时缓存自动失效。
final recordImageDirectoryProvider = Provider<RecordImageDirectoryResolver>(
  (ref) => getApplicationSupportDirectory,
);

/// 把选择器产物复制到应用私有存储，并清理草稿放弃的本次新增文件。
class RecordImageStore {
  /// 使用应用私有图片目录创建存储。
  RecordImageStore({required this.directory});

  /// 解析应用支持目录的回调。
  final RecordImageDirectoryResolver directory;
  static int _sequence = 0;

  Future<Directory> _root() async {
    final support = await directory();
    return Directory('${support.path}${Platform.pathSeparator}record_images');
  }

  /// 将一张已压缩图片复制为应用自己的文件，失败时删除半成品并返回 null。
  Future<String?> importImage(ChatAttachment image) async {
    final sourcePath = image.path;
    if (!image.isImage() || sourcePath == null || sourcePath.isEmpty) {
      return null;
    }
    final source = File(sourcePath);
    if (!await source.exists()) return null;
    final ext = _extensionOf(sourcePath);
    _sequence += 1;
    final name = 'ri_${DateTime.now().microsecondsSinceEpoch}_$_sequence.$ext';
    if (!isRecordImageName(name)) return null;
    final root = await _root();
    await root.create(recursive: true);
    final target = File('${root.path}${Platform.pathSeparator}$name');
    final temporary = File('${target.path}.tmp');
    try {
      await source.copy(temporary.path);
      await temporary.rename(target.path);
      return name;
    } on FileSystemException {
      await _deleteQuietly(temporary);
      await _deleteQuietly(target);
      return null;
    }
  }

  /// 删除应用自己创建的记录图片；非法名称或目录外路径一律不碰。
  Future<bool> deleteImage(String name) => _delete(name, allowMissing: false);

  /// 中断后重试清理时，已被删除的文件视为完成。
  Future<bool> removeIfPresent(String name) =>
      _delete(name, allowMissing: true);

  Future<bool> _delete(String name, {required bool allowMissing}) async {
    if (!isRecordImageName(name)) return false;
    try {
      final root = await _root();
      final target = File('${root.path}${Platform.pathSeparator}$name');
      await target.delete();
      return true;
    } on PathNotFoundException {
      return allowMissing;
    } on FileSystemException {
      return false;
    }
  }

  /// 仅删除本次新增、尚未随记录成功保存的图片。
  Future<void> discardNew(Iterable<String> names) async {
    for (final name in names) {
      await deleteImage(name);
    }
  }

  static String _extensionOf(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.jpeg')) return 'jpeg';
    if (lower.endsWith('.png')) return 'png';
    if (lower.endsWith('.webp')) return 'webp';
    return 'jpg';
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // 失败不淹没导入错误；保存或退出时的引用状态仍保持真实。
    }
  }
}

/// 页面共用的记录图片存储。
final recordImageStoreProvider = Provider<RecordImageStore>((ref) {
  return RecordImageStore(directory: ref.watch(recordImageDirectoryProvider));
});

/// 从真实仓储读取仍被物品、记账、待办或日程引用的图片名。
///
/// 任一来源读取失败返回 null，表示引用全集未知，不能据此清理文件。
Future<Set<String>?> referencedRecordImages({
  required Future<Iterable<String>> Function() expiry,
  required Future<Iterable<String>> Function() ledger,
  required Future<Iterable<String>> Function() todo,
  required Future<Iterable<String>> Function() schedule,
}) async {
  final result = <String>{};
  for (final read in <Future<Iterable<String>> Function()>[
    expiry,
    ledger,
    todo,
    schedule,
  ]) {
    try {
      result.addAll(await read());
    } on Object {
      return null;
    }
  }
  return result;
}

/// 删除不再被任何业务记录引用的图片。调用方必须先确认业务删除已成功。
Future<void> deleteUnreferencedRecordImages(
  RecordImageStore store,
  Iterable<String> candidates,
  Set<String>? referenced,
) async {
  if (referenced == null) return;
  for (final name in candidates.toSet()) {
    if (!referenced.contains(name)) await store.deleteImage(name);
  }
}
