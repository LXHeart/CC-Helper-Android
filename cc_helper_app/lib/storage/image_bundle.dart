import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../core_logic/record_image_names.dart';
import 'envelope.dart' show StorageKeys;
import 'file_raw_store.dart';
import 'raw_store.dart';

/// 每条消息拥有独立文件。发送时只移动应用生成的临时图片，不移动相册原件。
Directory? chatImageDirectory(RawStore store) => store is FileRawStore
    ? Directory('${store.directory.path}/chat_images')
    : null;

final _chatName = RegExp(r'^ci_[a-z0-9_]+[.]jpg$');
String _unique() =>
    '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 30)}';

String retainChatImage(Directory root, String path) {
  final source = File(path);
  if (source.parent.path == root.path &&
      _chatName.hasMatch(source.uri.pathSegments.last) &&
      source.existsSync())
    return path;
  if (!source.parent.path.endsWith('/attachments') ||
      FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.file ||
      source.lengthSync() == 0)
    throw const FileSystemException('图片无法读取');
  root.createSync(recursive: true);
  return source.renameSync('${root.path}/ci_${_unique()}.jpg').path;
}

/// 只回收被删除记录曾引用的图片。归档或恢复过程中同一文件可能暂时被两个话题引用。
Future<Set<String>?> referencedChatImages(RawStore store) async {
  if (store is! FileRawStore) return null;
  try {
    final paths = <String>{};
    for (final key in store.listKeys()) {
      if (key != StorageKeys.chat &&
          !key.startsWith(StorageKeys.chatArchiveKey('')))
        continue;
      final read = await store.read(key);
      if (read.state == RawReadState.ioError) return null;
      if (read.state == RawReadState.absent) continue;
      final data = read.value is String
          ? jsonDecode(read.value as String)
          : read.value;
      if (data is! Map || data['entries'] is! List) return null;
      for (final entry
          in (data['entries'] as List).whereType<Map<Object?, Object?>>()) {
        final list = entry['attachments'];
        for (final item in [entry['attachment'], if (list is List) ...list]) {
          if (item is Map && item['kind'] == 'image' && item['path'] is String)
            paths.add(item['path'] as String);
        }
      }
    }
    return paths;
  } on Object {
    return null;
  }
}

Future<void> removeUnusedChatImages(
  RawStore store,
  Iterable<String>? candidates,
) async {
  if (candidates == null || candidates.isEmpty) return;
  final kept = await referencedChatImages(store);
  if (kept != null)
    await removeChatImages(store, candidates.where((p) => !kept.contains(p)));
}

Future<bool> removeChatImages(RawStore store, Iterable<String> paths) async {
  final root = chatImageDirectory(store);
  if (root == null) return true;
  var ok = true;
  for (final path in paths.toSet()) {
    final file = File(path);
    if (file.parent.path != root.path ||
        !_chatName.hasMatch(file.uri.pathSegments.last))
      continue;
    try {
      await file.delete();
    } on PathNotFoundException {
      continue;
    } on FileSystemException {
      ok = false;
    }
  }
  return ok;
}

/// 只遍历图片所属的业务字段。文件名来自白名单，导入时重新分配，永不覆盖已有文件。
class ImageBundle {
  ImageBundle(this.chat, this.support);
  final Directory chat;
  final Future<Directory> Function() support;
  final _created = <File>[];
  final _files = <String, String>{};
  final _restored = <String, String>{};
  Future<void> rollback() async {
    for (final file in _created) {
      try {
        await file.delete();
      } on FileSystemException {
        continue;
      }
    }
  }

  /// 打包可读取的图片，返回缺图的记录。其他读取异常仍中断导出。
  Future<List<String>> export(Map<String, dynamic> data) async {
    final missing = <String>[];
    await _visit(
      data,
      (name, isChat) async {
        if (!_files.containsKey(name)) {
          final dir = isChat
              ? chat
              : Directory('${(await support()).path}/record_images');
          final file = File('${dir.path}/$name');
          final type = await FileSystemEntity.type(
            file.path,
            followLinks: false,
          );
          if (type == FileSystemEntityType.notFound) return null;
          if (type != FileSystemEntityType.file) throw const FormatException();
          final bytes = await file.readAsBytes();
          if (bytes.isEmpty) throw const FormatException();
          _files[name] = base64Encode(bytes);
        }
        return name;
      },
      exporting: true,
      missing: missing,
    );
    if (_files.isNotEmpty) data['imageFiles'] = _files;
    if (missing.isNotEmpty) data['missingImages'] = missing.length;
    return missing;
  }

  Future<void> restore(
    Map<String, dynamic> data, {
    required bool commit,
  }) async {
    final files = data.remove('imageFiles') as Map? ?? {};
    await _visit(data, (name, isChat) async {
      if (_restored.containsKey(name)) return _restored[name]!;
      final raw = files[name];
      if (raw is! String || raw.isEmpty) throw const FormatException();
      final bytes = base64Decode(raw);
      if (bytes.isEmpty) throw const FormatException();
      final dir = isChat
          ? chat
          : Directory('${(await support()).path}/record_images');
      final fresh =
          '${isChat ? "ci" : "ri"}_${_unique()}.${name.split(".").last}';
      final file = File('${dir.path}/$fresh');
      if (commit) {
        await dir.create(recursive: true);
        await file.create(exclusive: true);
        _created.add(file);
        await file.writeAsBytes(bytes, flush: true);
      }
      return _restored[name] = isChat ? file.path : fresh;
    }, exporting: false);
    if (files.length != _restored.length) throw const FormatException();
  }

  Future<void> _visit(
    Map<String, dynamic> data,
    Future<String?> Function(String, bool) transform, {
    List<String>? missing,
    required bool exporting,
  }) async {
    Future<void> records(Object? rows, String label) async {
      if (rows is! List) return;
      for (final row in rows.whereType<Map<Object?, Object?>>()) {
        final images = row['images'];
        if (images is! List || images.isEmpty) continue;
        if (!recordImagesWritable(images)) throw const FormatException();
        final kept = <String>[];
        for (final name in images.cast<String>()) {
          final value = await transform(name, false);
          if (value != null) {
            kept.add(value);
          } else {
            missing!.add(
              '$label · ${row['title'] ?? row['name'] ?? row['id']}',
            );
          }
        }
        row['images'] = kept;
      }
    }

    await records(data['items'], '物品');
    await records(data['ledgerEntries'], '记账');
    await records(data['todo']?['tasks'], '待办');
    await records(data['schedule']?['events'], '日程');
    final archives = data['chat.archives']?['archives'];
    for (final topic in [data['chat'], if (archives is List) ...archives]) {
      if (topic is! Map || topic['entries'] is! List) continue;
      for (final entry
          in (topic['entries'] as List).whereType<Map<Object?, Object?>>()) {
        final attachments = entry['attachments'];
        for (final item in [
          entry['attachment'],
          if (attachments is List) ...attachments,
        ]) {
          if (item is! Map) continue;
          item.remove('pages');
          if (item['kind'] != 'image') {
            item.remove('path');
            continue;
          }
          final path = item['path'];
          if (path == null) continue;
          if (path is! String) throw const FormatException();
          if (exporting && File(path).parent.path != chat.path) {
            // 老版本已清理的临时图片不再有可恢复的内容。
            item.remove('path');
            continue;
          }
          final name = exporting ? File(path).uri.pathSegments.last : path;
          if (!_chatName.hasMatch(name)) throw const FormatException();
          final saved = await transform(name, true);
          if (saved == null) {
            missing!.add('对话 · ${entry['id']}');
            item.remove('path');
          } else {
            item['path'] = saved;
          }
        }
      }
    }
  }
}
