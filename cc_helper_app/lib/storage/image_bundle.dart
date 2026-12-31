import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../core_logic/record_image_names.dart';
import 'envelope.dart' show StorageKeys;
import 'file_raw_store.dart';
import 'raw_store.dart';

/// 每条消息拥有独立文件。发送时只移动应用生成的临时图片，不移动相册原件。
Directory? chatImageDirectory(RawStore store) =>
    store is FileRawStore && store.directoryReady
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

/// 完整备份超出系统导入上限，不发布无法恢复的文件。
class BackupTooLarge implements Exception {
  /// 超限时保留源文件。
  const BackupTooLarge();
}

/// 仅携带记录位置和经过校验的图片名。
class InvalidBackupImage extends FormatException {
  /// 指出需要更换的源文件。
  const InvalidBackupImage(this.name);

  /// 应用内文件名，不含路径或正文。
  final String name;
}

/// 只遍历图片所属的业务字段。文件名来自白名单，导入时重新分配，永不覆盖已有文件。
class ImageBundle {
  ImageBundle(this.chat, this.support, {this.decoder = base64Decode});

  /// 仅提交时对去重后的文件解码。
  final List<int> Function(String) decoder;
  final Directory chat;
  final Future<Directory> Function() support;
  final _created = <File>[];
  final _files = <String, File>{};
  int _imageBytes = 0;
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
      (name, isChat, _) async {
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
          final length = await file.length();
          if (length == 0) throw const FormatException();
          _imageBytes += ((length + 2) ~/ 3) * 4;
          _files[name] = file;
        }
        return name;
      },
      exporting: true,
      missing: missing,
    );
    if (missing.isNotEmpty) data['missingImages'] = missing.length;
    return missing;
  }

  /// 与 Android BackupDocument 的累计读取上限一致。
  static const int maxBackupBytes = 64 * 1024 * 1024;

  static int _size(String json) {
    if (json.length > maxBackupBytes) throw const BackupTooLarge();
    var bytes = 0;
    for (final rune in json.runes) {
      bytes += rune < 128
          ? 1
          : rune < 2048
          ? 2
          : rune < 65536
          ? 3
          : 4;
      if (bytes > maxBackupBytes) throw const BackupTooLarge();
    }
    return bytes;
  }

  /// 无文件后端的备份也需要核对导入上限。
  static String encodeWithoutImages(Map<String, dynamic> data) {
    final json = jsonEncode(data);
    _size(json);
    return json;
  }

  /// 保持原 JSON 格式。图片分块写入最终文本，不额外持有整张原图或所有编码串。
  Future<String> encode(Map<String, dynamic> data) async {
    final json = jsonEncode(data);
    final bytes = _size(json);
    if (_files.isEmpty) return json;
    if (bytes + _imageBytes > maxBackupBytes) throw const BackupTooLarge();
    // 追加的图片名和 Base64 均为 ASCII。预留最后两个结束括号。
    final maxLength = maxBackupBytes - bytes + json.length - 2;
    final out = StringBuffer(json.substring(0, json.length - 1));
    if (data.isNotEmpty) out.write(',');
    out.write('"imageFiles":{');
    var first = true;
    for (final entry in _files.entries) {
      if (!first) out.write(',');
      first = false;
      out.write('${jsonEncode(entry.key)}:"');
      final before = out.length;
      await entry.value.openRead().transform(base64.encoder).forEach((chunk) {
        if (out.length + chunk.length + 1 > maxLength) {
          throw const BackupTooLarge();
        }
        out.write(chunk);
      });
      if (out.length == before) throw const FormatException();
      out.write('"');
    }
    return (out..write('}}')).toString();
  }

  // 校验完整编码，但只读取首尾少量字节，避免预检时把整张图解码到内存。
  static void _checkImage(String raw, String name) {
    final text = base64.normalize(raw);
    final padding = text.endsWith('==')
        ? 2
        : text.endsWith('=')
        ? 1
        : 0;
    if (text.length < 40) throw const FormatException();
    const alphabet =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
    final last = alphabet.indexOf(text[text.length - padding - 1]);
    if (padding > 0 && last & (padding == 2 ? 15 : 3) != 0) {
      throw const FormatException();
    }
    // 按结构跳过大段图片内容（如 JPEG 的 EXIF）。每次最多取一个标记头。
    final size = text.length ~/ 4 * 3 - padding;
    List<int> read(int at, int n) {
      if (at < 0 || at + n > size) throw const FormatException();
      final bytes = base64Decode(
        text.substring(at ~/ 3 * 4, (at + n + 2) ~/ 3 * 4),
      );
      return bytes.sublist(at % 3, at % 3 + n);
    }

    int number(int at, int n, {bool little = false}) {
      final bytes = read(at, n);
      return (little ? bytes.reversed : bytes).fold<int>(
        0,
        (x, b) => x * 256 + b,
      );
    }

    String tag(int at) => String.fromCharCodes(read(at, 4));
    bool jpeg() {
      if (number(0, 2) != 0xffd8 || number(size - 2, 2) != 0xffd9) return false;
      var frame = false;
      var pos = 2;
      while (pos < size - 4) {
        final marker = number(pos, 2);
        if (marker == 0xffff) {
          pos++;
          continue;
        }
        if (marker < 0xff01) return false;
        final len = number(pos + 2, 2);
        if (len < 2 || pos + 2 + len >= size - 2) return false;
        if (marker == 0xffda) return frame && len >= 8;
        if (marker >= 0xffc0 && marker <= 0xffc3) {
          frame = len >= 11 && number(pos + 5, 2) > 0 && number(pos + 7, 2) > 0;
        }
        pos += 2 + len;
      }
      return false;
    }

    bool png() {
      if (number(0, 4) != 0x89504e47 ||
          number(4, 4) != 0x0d0a1a0a ||
          number(8, 4) != 13 ||
          tag(12) != 'IHDR' ||
          number(16, 4) == 0 ||
          number(20, 4) == 0) {
        return false;
      }
      var hasData = false;
      var pos = 33;
      while (pos + 12 <= size) {
        final len = number(pos, 4);
        final chunk = tag(pos + 4);
        if (chunk == 'IDAT' && len > 0) hasData = true;
        if (chunk == 'IEND') {
          return hasData &&
              len == 0 &&
              pos + 12 == size &&
              number(pos + 8, 4) == 0xae426082;
        }
        pos += len + 12;
      }
      return false;
    }

    bool webp() {
      if (tag(0) != 'RIFF' ||
          tag(8) != 'WEBP' ||
          number(4, 4, little: true) != size - 8) {
        return false;
      }
      var pos = 12;
      while (pos + 8 <= size) {
        final len = number(pos + 4, 4, little: true);
        if (pos + 8 + len > size) return false;
        switch (tag(pos)) {
          case 'VP8 ':
            return len > 10 && number(pos + 11, 3) == 0x9d012a;
          case 'VP8L':
            return len > 5 && number(pos + 8, 1) == 0x2f;
          case 'ANMF':
            return len > 24 && ['VP8 ', 'VP8L', 'ALPH'].contains(tag(pos + 24));
        }
        pos += 8 + len + len % 2;
      }
      return false;
    }

    final valid = switch (name.split('.').last) {
      'png' => png(),
      'webp' => webp(),
      'jpg' || 'jpeg' => jpeg(),
      _ => false,
    };
    if (!valid) throw const FormatException();
  }

  Future<void> restore(
    Map<String, dynamic> data, {
    required bool commit,
  }) async {
    final files = data.remove('imageFiles') as Map? ?? {};
    await _visit(data, (name, isChat, label) async {
      if (_restored.containsKey(name)) return _restored[name]!;
      final raw = files[name];
      if (raw is! String) throw InvalidBackupImage('$label · $name');
      try {
        _checkImage(raw, name);
      } on FormatException {
        throw InvalidBackupImage('$label · $name');
      }
      final dir = isChat
          ? chat
          : Directory('${(await support()).path}/record_images');
      final fresh =
          '${isChat ? "ci" : "ri"}_${_unique()}.${name.split(".").last}';
      final file = File('${dir.path}/$fresh');
      if (commit) {
        final bytes = decoder(raw);
        if (bytes.isEmpty) throw const FormatException();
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
    Future<String?> Function(String, bool, String) transform, {
    List<String>? missing,
    required bool exporting,
  }) async {
    Future<void> records(Object? rows, String label) async {
      if (rows is! List) return;
      for (final (index, row) in rows.indexed) {
        if (row is! Map) continue;
        final images = row['images'];
        if (images is! List || images.isEmpty) continue;
        if (!recordImagesWritable(images)) throw const FormatException();
        final kept = <String>[];
        for (final name in images.cast<String>()) {
          final value = await transform(name, false, '$label第${index + 1}条');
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
          final saved = await transform(name, true, '对话');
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
