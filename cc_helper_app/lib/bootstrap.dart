// ============================================================================
// bootstrap.dart —— 应用引导（**存储装载**：runApp 之前完成）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1（main.dart 入口职责）
//       + §2.4（RawStore 抽象 + 文件实现）+ §3 C-1（信封装载 / 迁移 / 损坏态）
//
// 【职责】
//   1. 构造 **FileRawStore**（应用文档目录 JSON 文件；写 = temp + rename 原子替换）；
//   2. 构造 **StorageService**（主信封 + 待办信封，**共用一条写队列**）；
//   3. `load()`（**含迁移链 / 损坏态判别**）→ 得到读盘状态；
//   4. 新生成的设备标识**立刻落盘**（否则下次冷启动会再生成一个）。
//
// 【纪律】
//   · **不白屏阻塞**：装载有**超时上限**；超时 → 如实进入「读不出来」态，
//     应用照常起来（写不进去就失败，不假装有数据）；
//   · **损坏态走既有降级**：`load()` 不做 `recoverCorrupted` → 主键损坏时
//     **保留用户数据**（不静默清空），`canWrite` 为假 → 写入如实失败；
//   · **生产不用内存后端**：这里**总是**返回文件后端；即使目录取不到，
//     也用临时目录兜底（**不静默回退到内存**）。
// ============================================================================

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'agent/persisted_data.dart';
import 'core_logic/core/core.dart';
import 'storage/file_raw_store.dart';
import 'storage/queue.dart';
import 'storage/storage_service.dart';

/// 装载超时上限（**不白屏阻塞**）。
const Duration kStorageBootstrapTimeout = Duration(seconds: 8);

/// 引导结果（**会话 + 降级说明**）。
class StorageBootstrap {
  /// 构造引导结果。
  const StorageBootstrap({
    required this.session,
    required this.state,
    this.degradedReason,
  });

  /// 存储会话（**全工程共用这一份**；装载只发生一次）。
  final StorageSession session;

  /// 读盘状态（`ok` / `empty` / `corrupted` / `badVersion` / `ioError`）。
  final StorageReadState state;

  /// 降级说明（**没有降级 → null**）。
  final String? degradedReason;

  /// 是否进入降级（读不出来 / 损坏）。
  bool get degraded => degradedReason != null;
}

/// 构造并装载存储（**runApp 之前完成**）。
///
/// ⚠️ **总是返回文件后端的会话** → 生产**不会**静默回退到内存实现。
Future<StorageBootstrap> bootstrapStorage() async {
  final degraded = <String>[];
  Directory directory;
  try {
    directory = await getApplicationDocumentsDirectory();
  } on Object catch (error) {
    // ⚠️ 目录取不到 → 临时目录兜底（**不静默回退到内存**：数据仍写盘）。
    degraded.add('文档目录不可用（$error），改用临时目录。');
    directory = Directory('${Directory.systemTemp.path}/cc_helper_app_storage');
  }

  final store = FileRawStore(directory);
  // ⚠️ 主信封与待办信封**共用一条写队列** → 所有写入串行化（顺序可保证）。
  final queue = SerialWriteQueue();
  final todoStore = TodoStore(rawStore: store, queue: queue);
  final service = StorageService(
    rawStore: store,
    todoStore: todoStore,
    queue: queue,
  );
  final session = StorageSession(service);

  StorageReadState state;
  try {
    state = await session.load().timeout(kStorageBootstrapTimeout);
  } on TimeoutException {
    degraded.add('存储装载超时（${kStorageBootstrapTimeout.inSeconds} 秒）——本次进入读不出来态。');
    state = const StorageReadState(
      state: 'ioError',
      writable: false,
      corrupted: false,
      deviceIdFresh: false,
      loadError: true,
    );
  } on Object catch (error) {
    degraded.add('存储装载失败（$error）——本次进入读不出来态。');
    state = const StorageReadState(
      state: 'ioError',
      writable: false,
      corrupted: false,
      deviceIdFresh: false,
      loadError: true,
    );
  }

  if (state.state == 'corrupted') {
    degraded.add('主信封损坏（已保留原始数据，未清空）——本次不可写。');
  } else if (state.state == 'badVersion') {
    degraded.add('主信封版本不认识（已保留原始数据）——本次不可写。');
  } else if (state.loadError) {
    degraded.add('主信封读不出来（已保留原始数据）——本次不可写。');
  }

  // ⚠️ **新生成的设备标识必须立刻落盘**（否则下次冷启动会再生成一个）。
  if (state.deviceIdFresh && service.canWrite) {
    final db = getDB();
    if (db != null) {
      final saved = await service.persistFreshDeviceId(
        db['deviceId'] as String,
      );
      if (!saved) degraded.add('设备标识落盘失败（下次冷启动会重新生成）。');
    }
  }

  if (degraded.isNotEmpty) {
    debugPrint('[bootstrap] 存储降级：${degraded.join(' / ')}');
  }
  return StorageBootstrap(
    session: session,
    state: state,
    degradedReason: degraded.isEmpty ? null : degraded.join(' / '),
  );
}
