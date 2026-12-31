import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'startup_timing.dart';
import 'storage/file_raw_store.dart';
import 'storage/queue.dart';
import 'storage/storage_service.dart';
import 'storage/storage_session.dart';

/// 只限制首屏等待时间，不取消正在恢复的事务。
const Duration kStorageBootstrapTimeout = Duration(seconds: 8);

/// 启动页和业务层共享会话，迟到的结果同样可见。
class StorageBootstrap {
  const StorageBootstrap._(this.session, this._store);

  /// 前后台各自引擎内共享同一份会话。
  final StorageSession session;
  final FileRawStore _store;

  /// 读盘尚未完成时保持 initializing，不把慢盘报为坏盘。
  StorageReadState get state => session.status.value.state;

  /// 目录未就绪时禁止启动任何直接访问独立业务键的功能。
  bool get waitingForStorage =>
      !_store.directoryReady || session.status.value.loading;

  /// 后台入口没有等待页。未就绪时不要使用尚未恢复的业务键和全局库。
  StorageSession? get backgroundSession => waitingForStorage ? null : session;

  /// 每次读取当前会话结果，不保留已经失效的超时提示。
  String? get degradedReason {
    final current = session.status.value;
    if (current.timedOut) return '读取本机数据超时，仍在等待原任务完成。';
    if (current.loading) return '正在读取本机数据。';
    if (!_store.directoryReady) return '文档目录不可用，已暂停读写。请重试。';
    if (current.deviceIdSaveFailed) return '设备标识保存失败，下次启动可能重新生成。';
    return switch (state.state) {
      'corrupted' => '本机数据损坏，已保留原始数据。',
      'badVersion' => '不支持当前数据版本，已保留原始数据。',
      'ioError' => '本机数据读取失败，已保留原始数据。',
      _ => null,
    };
  }

  /// 是否需要提示用户。
  bool get degraded => degradedReason != null;
}

/// 只使用应用文档目录。获取失败后仍可在原会话重试。
Future<StorageBootstrap> bootstrapStorage({
  StartupTiming? timing,
  Future<Directory> Function() documentsDirectory =
      getApplicationDocumentsDirectory,
  Duration timeout = kStorageBootstrapTimeout,
}) async {
  final store = FileRawStore.deferred(
    () => timing?.time('directory', documentsDirectory) ?? documentsDirectory(),
  );
  final queue = SerialWriteQueue();
  final session = StorageSession(
    StorageService(
      startupTiming: timing,
      rawStore: store,
      todoStore: TodoStore(rawStore: store, queue: queue),
      queue: queue,
    ),
    persistDeviceId: true,
  );
  await session.start(timeout);
  return StorageBootstrap._(session, store);
}
