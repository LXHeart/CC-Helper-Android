import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'file_raw_store.dart';
import 'queue.dart';
import 'raw_store.dart';

/// 自动备份目录的状态。只有成功枚举后，空列表才表示从未自动备份。
class AutoBackupResult {
  AutoBackupResult._listed(List<DateTime> times, [this.reason])
    : timestamps = List<DateTime>.unmodifiable(times);

  const AutoBackupResult._failed(this.reason) : timestamps = null;

  /// 操作是否完整成功，包括写入后的滚动清理。
  bool get ok => reason == null;

  /// 失败原因码，不回显路径、文件内容或平台异常。
  final String? reason;

  /// 备份文件名中的本地时间，最新在前。无法确认目录状态时为 null。
  final List<DateTime>? timestamps;

  /// 最新一份的时间，精确到秒。读取失败时应先处理 [reason]。
  DateTime? get lastBackupAt {
    final values = timestamps;
    return values == null || values.isEmpty ? null : values.first;
  }

  /// 当前实际份数，不以设置的保留上限代替。
  int? get count => timestamps?.length;
}

/// 管理应用文档目录下独立的 `auto_backups/`。不写时间戳键，不参与清空事务。
class AutoBackupStore {
  /// 传入存储会话的写队列。测试可将应用文档目录定位到临时目录。
  AutoBackupStore({
    required this._queue,
    Future<Directory> Function()? documentsDirectory,
    Future<FileRawStore> Function()? openFiles,
  }) : _openFiles =
           openFiles ??
           (() => _BackupFiles.open(
             documentsDirectory ?? getApplicationDocumentsDirectory,
           ));

  /// 保留份数的三个可选档位。
  static const Set<int> retentionOptions = <int>{2, 4, 8};

  /// 默认滚动保留最近四份。
  static const int defaultKeep = 4;

  final WriteQueue _queue;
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

  static List<DateTime> _scan(FileRawStore raw) =>
      raw.listKeys().map(_parse).whereType<DateTime>().toList()
        ..sort((a, b) => b.compareTo(a));

  /// 每次重新枚举文件名。尚未生成过备份时无需创建目录或写入任何状态。
  Future<AutoBackupResult> list() => _queue.submit(() async {
    try {
      final raw = await _openFiles();
      return AutoBackupResult._listed(_scan(raw));
    } on Object {
      return const AutoBackupResult._failed('autoBackupReadFailed');
    }
  });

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
        final times = _scan(raw);
        if (times.contains(time)) {
          return AutoBackupResult._listed(times, 'autoBackupNameConflict');
        }
        if (times.length >= keep && time.isBefore(times[keep - 1])) {
          return AutoBackupResult._listed(times, 'autoBackupInvalidTime');
        }
        reason = 'autoBackupWriteFailed';
        if (!await raw.write(key, json)) {
          return AutoBackupResult._listed(times, reason);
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
          return AutoBackupResult._listed(times, reason);
        }
        times.add(time);
        times.sort((a, b) => b.compareTo(a));
        reason = 'autoBackupPruneFailed';
        while (times.length > keep) {
          if (!await raw.remove(_key(times.last))) {
            return AutoBackupResult._listed(_scan(raw), reason);
          }
          times.removeLast();
        }
        return AutoBackupResult._listed(times);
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
