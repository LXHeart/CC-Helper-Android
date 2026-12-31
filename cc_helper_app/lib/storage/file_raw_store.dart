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

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'envelope.dart' show StorageKeys;
import 'raw_store.dart';
import 'settings_backup.dart';

// flock 绑定每次 open 得到的文件描述，即使同一进程的不同引擎也互斥。
// 对目录自身上锁，不创建可被删掉重建的锁文件。进程退出时内核释放锁。
class _DirectoryLock {
  _DirectoryLock._(DynamicLibrary libc)
    : _malloc = libc
          .lookupFunction<
            Pointer<Uint8> Function(Size),
            Pointer<Uint8> Function(int)
          >('malloc'),
      _free = libc
          .lookupFunction<
            Void Function(Pointer<Uint8>),
            void Function(Pointer<Uint8>)
          >('free'),
      // open 的第三个变参只在创建文件时使用，这里只传两个具名实参。
      _open = libc
          .lookupFunction<
            Int32 Function(Pointer<Uint8>, Int32, VarArgs<()>),
            int Function(Pointer<Uint8>, int)
          >('open'),
      _openAt = libc
          .lookupFunction<
            Int32 Function(Int32, Pointer<Uint8>, Int32, VarArgs<()>),
            int Function(int, Pointer<Uint8>, int)
          >('openat'),
      _read = libc
          .lookupFunction<
            IntPtr Function(Int32, Pointer<Uint8>, Size),
            int Function(int, Pointer<Uint8>, int)
          >('read'),
      _flock = libc
          .lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>(
            'flock',
          ),
      close = libc.lookupFunction<Int32 Function(Int32), int Function(int)>(
        'close',
      );

  static final _DirectoryLock? instance = _resolve();

  static _DirectoryLock? _resolve() {
    if (!(Platform.isAndroid ||
        Platform.isIOS ||
        Platform.isMacOS ||
        Platform.isLinux)) {
      return null;
    }
    try {
      return _DirectoryLock._(DynamicLibrary.process());
    } on ArgumentError {
      return null; // 运行时未导出所需 libc 符号。
    }
  }

  final Pointer<Uint8> Function(int) _malloc;
  final void Function(Pointer<Uint8>) _free;
  final int Function(Pointer<Uint8>, int) _open;
  final int Function(int, Pointer<Uint8>, int) _openAt;
  final int Function(int, Pointer<Uint8>, int) _read;
  final int Function(int, int) _flock;
  final int Function(int) close;

  static final int Function(int, Pointer<Dart_CObject>) _post = NativeApi
      .postCObject
      .asFunction<int Function(int, Pointer<Dart_CObject>)>();

  // Dart_CObject 的全零表示 null。端口仍可接收时绝不接管，即使回调长时间阻塞。
  bool _ownerGone(int port) {
    final message = _malloc(128);
    if (message == nullptr) return false;
    try {
      message.asTypedList(128).fillRange(0, 128, 0);
      return _post(port, message.cast<Dart_CObject>()) == 0;
    } on Object {
      return false;
    } finally {
      _free(message);
    }
  }

  // 通过待回收的目录描述符核对原登记。fd 已被复用为其他文件或目录时禁止关闭。
  bool _registeredDirectory(int fd, String text) {
    final bytes = utf8.encode(text);
    final name = utf8.encode('.raw-store-holder');
    final capacity = bytes.length + name.length + 2;
    final buffer = _malloc(capacity);
    if (buffer == nullptr) return false;
    try {
      final data = buffer.asTypedList(capacity);
      data.setAll(0, name);
      data[name.length] = 0;
      final record = _openAt(fd, buffer, 0);
      if (record < 0) return false;
      try {
        final count = _read(record, buffer, bytes.length + 1);
        if (count != bytes.length) return false;
        for (var i = 0; i < count; i++) {
          if (data[i] != bytes[i]) return false;
        }
        return true;
      } finally {
        close(record);
      }
    } finally {
      _free(buffer);
    }
  }

  // 上一进程退出或正常释放后的记录可能残存。存在记录时，先与接管方互斥，
  // 取得目录锁并清掉残留登记后才让等待者核实新的持锁者。
  int acquireForRegistration(Directory directory, File holder) {
    if (!holder.existsSync()) return tryAcquire(directory.path);
    final guard = Directory('${directory.path}/.raw-store-reclaim')
      ..createSync();
    final token = tryAcquire(guard.path);
    if (token < 0) return -1;
    try {
      final fd = tryAcquire(directory.path);
      if (fd < 0) return -1;
      try {
        if (holder.existsSync()) holder.deleteSync();
        return fd;
      } on Object {
        close(fd);
        rethrow;
      }
    } finally {
      close(token);
    }
  }

  // 仅争用时创建空的协调目录。两个等待者不能先后关闭同一个已复用的 fd。
  void recoverExitedOwner(Directory directory, File holder) {
    if (!holder.existsSync()) return;
    final guard = Directory('${directory.path}/.raw-store-reclaim');
    guard.createSync();
    final token = tryAcquire(guard.path);
    if (token < 0) return;
    try {
      final text = holder.readAsStringSync();
      final record = jsonDecode(text);
      if (record is! Map || record['pid'] != pid) return;
      final fd = record['fd'];
      final port = record['nativePort'];
      final id = record['id'];
      if (fd is! int ||
          fd < 3 ||
          fd == token ||
          port is! int ||
          port <= 0 ||
          id is! String ||
          !id.startsWith('$pid-$port-$fd-') ||
          !_ownerGone(port)) {
        return;
      }
      // 若正常释放恰好发生在等锁期间，旧记录已失效，不得再关闭旧 fd。
      final retry = tryAcquire(directory.path);
      if (retry >= 0) {
        close(retry);
        return;
      }
      if (holder.readAsStringSync() != text ||
          !_registeredDirectory(fd, text) ||
          _flock(fd, 2 | 4) != 0) {
        return;
      }
      holder.deleteSync();
      close(fd);
    } on Object {
      // 标识已更替、记录损坏或探测能力不可用，仍由正常取锁超时处理。
    } finally {
      close(token);
    }
  }

  int tryAcquire(String path) {
    const readOnly = 0;
    const exclusive = 2;
    const nonBlocking = 4;
    final bytes = utf8.encode(path);
    if (bytes.contains(0)) return -1;
    final buffer = _malloc(bytes.length + 1);
    if (buffer == nullptr) return -1;
    try {
      buffer.asTypedList(bytes.length + 1)
        ..setAll(0, bytes)
        ..[bytes.length] = 0;
      final fd = _open(buffer, readOnly);
      if (fd < 0) return -1;
      var acquired = false;
      try {
        acquired = _flock(fd, exclusive | nonBlocking) == 0;
        return acquired ? fd : -1;
      } finally {
        if (!acquired) close(fd);
      }
    } finally {
      _free(buffer);
    }
  }
}

/// 同一应用进程内，跨 Flutter 引擎核对一次异步操作的所有者。
/// 只在本机存储端口号，退出 isolate 时 VM 会关闭端口。不要用超时推断死亡。
class StoreOperationOwner {
  final _port = RawReceivePort((Object? _) {});

  /// 所有者所属的应用进程。
  int get process => pid;

  /// 仅本次异步操作持有的端口号。
  int get port => _port.sendPort.nativePort;

  /// 前台和 headless 引擎都在应用默认进程。重启后原进程的端口已经失效。
  static bool active(int process, int port) =>
      process == pid && !(_DirectoryLock.instance?._ownerGone(port) ?? false);

  /// 正常结束时主动注销端口。
  void close() => _port.close();
}

/// 应用文档目录下的 JSON 文件实现（**唯一的真实 IO 出口**）。
class FileRawStore implements RawStore {
  /// 构造文件实现。
  ///
  /// [directory] 应用文档目录（由 `path_provider` 给出）。
  FileRawStore(Directory directory) : _directory = directory, _resolve = null;

  /// 仅在装载或显式重试时解析目录，不能由普通业务操作自行切换。
  FileRawStore.deferred(this._resolve);

  final Future<Directory> Function()? _resolve;
  Directory? _directory;

  /// 目录就绪后始终绑定同一路径。
  bool get directoryReady => _directory != null;

  /// 由存储装载在写队列内调用，失败后可再次尝试。
  Future<void> openDirectory() async {
    _directory ??= await _resolve!();
  }

  /// 应用文档目录。
  Directory get directory =>
      _directory ?? (throw const FileSystemException('文档目录不可用'));

  // 同一 isolate 内的并发写即使时钟读数相同，也使用不同的临时路径。
  static int _tempSequence = 0;

  /// 键 → 文件路径。
  File fileFor(String key) => File('${directory.path}/$key.json');

  File _revisionFile(String key) => File('${directory.path}/.$key.rev');

  /// 在业务事务内复核版本。旧库首次读取时补标记，失败则调用方重读正文。
  Future<String?> reminderRevision(String key) async {
    try {
      if (!await fileFor(key).exists()) return null;
      final marker = _revisionFile(key);
      if (!await marker.exists()) {
        await marker.writeAsString('initial-${DateTime.now().microsecondsSinceEpoch}');
      }
      final revision = await marker.readAsString();
      if (revision.isNotEmpty) return revision;
    } on Object {
      // 无法证明版本未变。
    }
    return null;
  }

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
    if (!directoryReady) return const RawRead(RawReadState.ioError);
    if (key == SettingsBackup.key) return SettingsBackup.read();
    final file = fileFor(key);
    try {
      if (!file.existsSync()) {
        // ⚠️ **只有枚举证明缺席**才算 absent；这里枚举的是同一目录 → 结论可靠。
        final absent = !listKeys().contains(key);
        return RawRead(absent ? RawReadState.absent : RawReadState.ioError);
      }
      // 大文件走分块 UTF-8 解码，避免在完整文本之外再分配等长的字节数组。
      final raw = await file.length() < _chunkSize
          ? await file.readAsString()
          : await file.openRead().transform(utf8.decoder).join();
      return RawRead(RawReadState.present, raw);
    } catch (_) {
      // ⚠️ 读取异常**不得**伪装成 absent（IF-project-05）。
      return const RawRead(RawReadState.ioError);
    }
  }

  /// 每笔事务独占目录至回调结束。取锁失败不能改走另一套互斥协议。
  @override
  Future<T> transaction<T>(Future<T> Function() action) async {
    if (!directoryReady) throw RawStoreTransactionException('ioError');
    final lock = _DirectoryLock.instance;
    if (lock == null) return _markerTransaction(action);
    final waiting = Stopwatch()..start();
    final holder = File('${directory.path}/.raw-store-holder');
    var nextProbe = 0;
    RawReceivePort? lifetime;
    String? identity;
    var fd = -1;
    try {
      while (fd < 0) {
        try {
          if (!directory.existsSync()) await directory.create(recursive: true);
          fd = lock.acquireForRegistration(directory, holder);
          if (fd >= 0) {
            // 端口与本次事务同寿命。探测只投递 null，按 RawReceivePort 契约先装接收器。
            lifetime = RawReceivePort((Object? _) {});
            final port = lifetime.sendPort.nativePort;
            final id =
                '$pid-$port-$fd-${DateTime.now().microsecondsSinceEpoch}';
            final registration = jsonEncode({
              'pid': pid,
              'nativePort': port,
              'fd': fd,
              'id': id,
            });
            // 已独占目录，只有本次持锁者能写登记临时文件。
            final temp = File('${holder.path}.tmp');
            try {
              temp.writeAsStringSync(registration);
              temp.renameSync(holder.path);
              identity = registration;
            } on FileSystemException catch (error) {
              // 登记失败不能跨过第一个 await。外层 finally 同步关闭 fd 和端口，
              // 否则本 isolate 退出后等待者没有证据回收这笔锁。
              try {
                if (temp.existsSync()) temp.deleteSync();
              } on FileSystemException {
                // 保留原始登记错误。
              }
              throw RawStoreTransactionException('ioError', error);
            }
          } else if (waiting.elapsedMilliseconds >= nextProbe) {
            nextProbe = waiting.elapsedMilliseconds + 150;
            lock.recoverExitedOwner(directory, holder);
          }
        } on FileSystemException {
          // 同原有事务约定，目录不可用也只等到本次取锁期限。
        }
        if (fd >= 0) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        if (waiting.elapsed >= const Duration(seconds: 5)) {
          throw RawStoreTransactionException('lockTimeout');
        }
      }
      // 应用升级后遗留的旧标记不再承担锁所有权，只有持锁者可以清理。
      await _deleteFileQuietly(File('${directory.path}/.raw-store.lock'));
      return await action();
    } on RawStoreTransactionException {
      rethrow;
    } catch (error) {
      throw RawStoreTransactionException('ioError', error);
    } finally {
      // 仍持锁且端口仍存活时撤销自己的登记，避免旧持有者删掉下一笔登记。
      if (fd >= 0 && identity != null) {
        try {
          if (holder.readAsStringSync() == identity) holder.deleteSync();
        } on FileSystemException {
          // 未清掉的记录由下一位取得目录锁的持有者清理。
        }
      }
      if (fd >= 0) lock.close(fd);
      lifetime?.close();
    }
  }

  // 仅在平台或运行时不支持上述系统调用时使用原协议，不能按超时抢锁。
  Future<T> _markerTransaction<T>(Future<T> Function() action) async {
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

  static const int _chunkSize = 256 * 1024;

  static Future<void> _writeText(File temp, String text) async {
    if (text.length <= _chunkSize) {
      await temp.writeAsString(text, flush: true);
      return;
    }
    final output = await temp.open(mode: FileMode.write);
    try {
      for (var start = 0; start < text.length;) {
        var end = start + _chunkSize;
        if (end >= text.length) {
          end = text.length;
        } else if ((text.codeUnitAt(end - 1) & 0xfc00) == 0xd800) {
          end--; // 不在 UTF-16 代理对中间断开。
        }
        await output.writeString(text.substring(start, end));
        start = end;
      }
      await output.flush();
    } finally {
      await output.close();
    }
  }

  @override
  Future<bool> write(String key, Object value) async {
    if (!directoryReady) return false;
    if (key == SettingsBackup.key) return SettingsBackup.write(value);
    final file = fileFor(key);
    File? temp;
    try {
      if (!directory.existsSync()) {
        await directory.create(recursive: true);
      }
      final text = value is String ? value : jsonEncode(value);
      // ⚠️ **原子替换**：先写本次写入独有的 temp，再 rename 覆盖目标。
      // Android 的备份排除规则只匹配具体文件或目录。随机后缀不能用固定 .tmp 路径覆盖。
      var target = file.path;
      if (const {
        'cc.outreach.v1',
        'cc.outreach.clues.v1',
        'cc.proactive.inbox.v1',
        'shelf-life-manager-v1_restore_snapshot',
      }.contains(key)) {
        final staging = Directory('${directory.path}/cc_outreach_staging');
        await staging.create(recursive: true);
        target = '${staging.path}/$key.json';
      }
      temp = File(
        '$target.${pid}_${Isolate.current.hashCode}_'
        '${DateTime.now().microsecondsSinceEpoch}_${_tempSequence++}.tmp',
      );
      await _writeText(temp, text);
      // 在同一目录事务内先失效旧版本再原子替换。标记仅含写入序号等，无业务数据。
      if (key == StorageKeys.todo || key == StorageKeys.schedule) {
        await _revisionFile(key).writeAsString(temp.path.split('/').last);
      }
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
    if (!directoryReady) return false;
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
