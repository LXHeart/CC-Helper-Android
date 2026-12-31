import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'chat_backup.dart';
import 'file_raw_store.dart';
import 'image_bundle.dart';
import 'migrate.dart';
import 'queue.dart';
import 'raw_store.dart';

/// 自动备份目录的状态。只有成功枚举后，空列表才表示从未自动备份。
class AutoBackupResult {
  AutoBackupResult._listed(_BackupIndex index, [this.reason])
    : timestamps = List<DateTime>.unmodifiable(index.valid.keys),
      invalidCount = index.invalid.length,
      coverage = index.valid.values.firstOrNull;

  const AutoBackupResult._failed(this.reason)
    : timestamps = null,
      invalidCount = 0,
      coverage = null;

  /// 操作是否完整成功，包括写入后的滚动清理。
  bool get ok => reason == null;

  /// 失败原因码，不回显路径、文件内容或平台异常。
  final String? reason;

  /// 损坏或不可读的文件单独保留，不占轮转名额。
  final int invalidCount;

  /// 最近有效文件自带的范围记录，旧文件可能没有。
  final BackupCoverage? coverage;

  /// 校验通过的备份文件名中的本地时间，最新在前。无法确认目录状态时为 null。
  final List<DateTime>? timestamps;

  /// 最新一份的时间，精确到秒。读取失败时应先处理 [reason]。
  DateTime? get lastBackupAt {
    final values = timestamps;
    return values == null || values.isEmpty ? null : values.first;
  }

  /// 当前有效份数，不以设置的保留上限代替。
  int? get count => timestamps?.length;
}

class _BackupIndex {
  final valid = SplayTreeMap<DateTime, BackupCoverage?>(
    (a, b) => b.compareTo(a),
  );
  final invalid = <DateTime>{};
}

/// 管理应用文档目录下独立的 `auto_backups/`。不写时间戳键，不参与清空事务。
class AutoBackupStore {
  /// 测试可将应用文档目录定位到临时目录。
  AutoBackupStore({
    SerialWriteQueue? backupQueue,
    this.canRestore,
    Future<Directory> Function()? documentsDirectory,
    Future<FileRawStore> Function()? openFiles,
  }) : _queue = backupQueue ?? SerialWriteQueue(),
       _openFiles =
           openFiles ??
           (() => _BackupFiles.open(
             documentsDirectory ?? getApplicationDocumentsDirectory,
           ));

  /// 生产环境复用导入预检，覆盖业务字段、归档及图片。
  final Future<bool> Function(Map<String, dynamic>)? canRestore;

  /// 保留份数的三个可选档位。
  static const Set<int> retentionOptions = <int>{2, 4, 8};

  /// 默认滚动保留最近四份。
  static const int defaultKeep = 4;

  // 备份使用独立目录事务。慢写、回读和轮转不能阻塞业务提交。
  final SerialWriteQueue _queue;
  final Future<FileRawStore> Function() _openFiles;

  // FileRawStore 为键统一添加 .json 后缀。
  static final RegExp _pattern = RegExp(r'^cc-helper-backup-(\d{8})-(\d{6})$');

  static String _key(DateTime t) {
    String two(int value) => value.toString().padLeft(2, '0');
    return 'cc-helper-backup-${t.year.toString().padLeft(4, '0')}'
        '${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }

  static DateTime? _parse(String key) {
    final match = _pattern.firstMatch(key);
    if (match == null) return null;
    final date = match[1]!;
    final clock = match[2]!;
    final time = DateTime(
      int.parse(date.substring(0, 4)),
      int.parse(date.substring(4, 6)),
      int.parse(date.substring(6, 8)),
      int.parse(clock.substring(0, 2)),
      int.parse(clock.substring(2, 4)),
      int.parse(clock.substring(4, 6)),
    );
    // DateTime 会把 2 月 30 日等越界值正规化，须回拼一致才可参与轮转。
    return _key(time) == key ? time : null;
  }

  Future<BackupCoverage?> _inspect(Object? text) async {
    if (text is! String || text.isEmpty) throw const FormatException();
    final data = jsonDecode(text);
    if (data is! Map<String, dynamic> ||
        data['schemaVersion'] is! int ||
        (data['schemaVersion'] as int) < 1 ||
        (data['schemaVersion'] as int) >
            EnvelopeMigratorImpl().currentSchemaVersion ||
        (canRestore != null
            ? !await canRestore!(data)
            : !data.keys.any(
                const {
                  'items',
                  'threshold',
                  'todo',
                  'notes',
                  'chat',
                  'habits',
                  'schedule',
                  'sleep',
                  'ledgerEntries',
                  'weights',
                }.contains,
              ))) {
      throw const FormatException();
    }
    return BackupCoverage.fromChat(data['chat']);
  }

  // 同一会话反复回前台只重验发生变化的文件。仅缓存成功结果，不保留聊天或图片内容。
  final _verified = <String, ({FileStat stat, BackupCoverage? coverage})>{};

  Future<BackupCoverage?> _read(FileRawStore raw, String key) async {
    final file = raw is _BackupFiles ? raw.fileFor(key) : null;
    final stat = await file?.stat();
    if (file != null && stat != null) {
      if (stat.type != FileSystemEntityType.file ||
          stat.size > ImageBundle.maxBackupBytes) {
        throw const FormatException();
      }
      final cached = _verified[file.path];
      if (cached != null &&
          cached.stat.size == stat.size &&
          cached.stat.modified == stat.modified &&
          cached.stat.changed == stat.changed) {
        return cached.coverage;
      }
      _verified.remove(file.path);
    }
    final read = await raw.read(key);
    if (read.state != RawReadState.present) throw const FormatException();
    final coverage = await _inspect(read.value);
    if (file != null && stat != null) {
      _verified[file.path] = (stat: stat, coverage: coverage);
    }
    return coverage;
  }

  Future<_BackupIndex> _scan(FileRawStore raw) async {
    final index = _BackupIndex();
    final keys = raw.listKeys();
    if (raw is _BackupFiles) {
      final paths = keys.map((key) => raw.fileFor(key).path).toSet();
      _verified.removeWhere((path, _) => !paths.contains(path));
    }
    for (final key in keys) {
      final time = _parse(key);
      if (time == null) continue;
      try {
        final coverage = await _read(raw, key);
        index.valid[time] = coverage;
      } on Object {
        index.invalid.add(time);
      }
    }
    return index;
  }

  /// 每次重新枚举文件名。尚未生成过备份时无需创建目录或写入任何状态。
  Future<AutoBackupResult> list() => _queue.submit(() async {
    try {
      final raw = await _openFiles();
      return AutoBackupResult._listed(await _scan(raw));
    } on Object {
      return const AutoBackupResult._failed('autoBackupReadFailed');
    }
  });

  /// 只按当前目录和保留上限清理，不创建、覆盖或导出备份。
  Future<AutoBackupResult> prune(int keep) => _queue.submit(() async {
    if (!retentionOptions.contains(keep)) {
      return const AutoBackupResult._failed('autoBackupInvalidKeep');
    }
    try {
      final raw = await _openFiles();
      return await raw.transaction(
        () async => _prune(raw, await _scan(raw), keep),
      );
    } on Object {
      return const AutoBackupResult._failed('autoBackupReadFailed');
    }
  });

  Future<AutoBackupResult> _prune(
    FileRawStore raw,
    _BackupIndex index,
    int keep,
  ) async {
    final times = index.valid;
    while (times.length > keep) {
      try {
        if (await raw.remove(_key(times.lastKey()!))) {
          times.remove(times.lastKey());
          continue;
        }
      } on Object {
        // 删除可能已生效，重新枚举后报告实际份数。
      }
      final remaining = await _scan(raw);
      return AutoBackupResult._listed(
        remaining,
        remaining.valid.length > keep ? 'autoBackupPruneFailed' : null,
      );
    }
    return AutoBackupResult._listed(index);
  }

  /// 将手动导出链路成功生成的 [json] 原样写入，先原子落盘再滚动删旧。
  /// 同秒冲突或时钟回拨到保留窗口之前时，保留现有备份并报告失败。
  Future<AutoBackupResult> write(
    String json, {
    DateTime? now,
    int keep = defaultKeep,
  }) => _queue.submit(() async {
    if (!retentionOptions.contains(keep)) {
      return const AutoBackupResult._failed('autoBackupInvalidKeep');
    }
    if (json.isEmpty) return const AutoBackupResult._failed('emptyPayload');
    final key = _key((now ?? DateTime.now()).toLocal());
    final time = _parse(key);
    if (time == null) {
      return const AutoBackupResult._failed('autoBackupInvalidTime');
    }

    var reason = 'autoBackupReadFailed';
    try {
      final raw = await _openFiles();
      return await raw.transaction(() async {
        final index = await _scan(raw);
        final times = index.valid.keys;
        if (times.contains(time) || index.invalid.contains(time)) {
          return AutoBackupResult._listed(index, 'autoBackupNameConflict');
        }
        if (times.length >= keep && time.isBefore(times.elementAt(keep - 1))) {
          return AutoBackupResult._listed(index, 'autoBackupInvalidTime');
        }
        reason = 'autoBackupWriteFailed';
        final BackupCoverage? coverage;
        try {
          coverage = await _inspect(json);
        } on Object {
          return AutoBackupResult._listed(index, reason);
        }
        if (!await raw.write(key, json)) {
          return AutoBackupResult._listed(index, reason);
        }
        var verified = false;
        try {
          final saved = await raw.read(key);
          verified = saved.state == RawReadState.present && saved.value == json;
        } on Object {
          // 回读异常与内容不一致都只清理这次写入的包。
        }
        if (!verified) {
          await raw.remove(key);
          return AutoBackupResult._listed(index, reason);
        }
        index.valid[time] = coverage;
        reason = 'autoBackupPruneFailed';
        return _prune(raw, index, keep);
      });
    } on Object {
      return AutoBackupResult._failed(reason);
    }
  });
}

/// 将目录边界检查收在 RawStore 文件后端。原子写、事务与删除沿用 FileRawStore。
class _BackupFiles extends FileRawStore {
  _BackupFiles._(super.directory);

  static Future<_BackupFiles> open(
    Future<Directory> Function() documents,
  ) async {
    final root = await documents();
    final folder = Directory(
      '${root.path}${Platform.pathSeparator}auto_backups',
    );
    final type = await FileSystemEntity.type(folder.path, followLinks: false);
    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.directory) {
      throw const FileSystemException('自动备份目录不可用');
    }
    return _BackupFiles._(folder);
  }

  @override
  List<String> listKeys() => super.listKeys().where((key) {
    final type = FileSystemEntity.typeSync(
      fileFor(key).path,
      followLinks: false,
    );
    return type == FileSystemEntityType.file;
  }).toList();
}
