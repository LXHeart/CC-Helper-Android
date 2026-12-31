// ============================================================================
// storage/storage_session.dart —— 装载会话 + 应用级默认后端 Provider
// ----------------------------------------------------------------------------
// 分层（PA-1B 评审 C5 回修）：`StorageSession` 原在 `agent/persisted_data.dart`、
// `storageSessionProvider` 原在 `chat/chat_controller.dart` —— 记忆命令层
// （`memory/preference_controller.dart`）为了拿会话反向 import 对话控制器，
// 与本批新增的 chat→memory import 形成 chat→memory→chat 的环。
// 现将两者一起下沉到 storage 层：
//   · 记忆层 / 其它层只依赖本文件（或经 `agent/persisted_data.dart` 与
//     `chat/chat_controller.dart` 的历史 re-export），不再反向依赖 chat；
//   · 本文件只直接依赖 storage（StorageService / RawStore / WriteQueue）与
//     core_logic 的全局库对象，不依赖 chat / memory / agent 的其余部分
//     （`StorageService` 内部对 memory 存储件的依赖是既有方向，不由本文件新增）。
// ============================================================================

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core_logic/core/core.dart' show getDB;
import 'daily_plan_store.dart';
import 'memory_raw_store.dart';
import 'queue.dart';
import 'storage_service.dart';

/// 慢盘和最终状态在同一条通知链中，超时不终止原装载。
typedef StorageLoadStatus = ({
  StorageReadState state,
  bool loading,
  bool timedOut,
  bool deviceIdSaveFailed,
});

/// 存储会话（**一次装载、全工程共用**）。
///
/// ⚠️ **为什么要有这一层**：`StorageService.load()` 会**重置全局库对象**
///   （`core.getDB()`）→ 并发装载会互相踩（后一次装载覆盖前一次的结果）。
///   → 这里把「装载」收敛到**一个 Future** 上：**并发只装一次**。
///
/// 【职责】
///   · 生产路径：`main.dart` 引导期已 `load()` → 这里**不再读盘**；
///   · 单测路径：默认后端尚未装载 → 这里**补一次**（空盘 → 空库）。
///
/// 【守卫式重读盘（D-B3-01；架构裁定 2026-11-23 §1.2~§1.5）】
///   · 失败卡的「重试」口需要**真正触达磁盘**——引导期一次装载后
///     `readState` 恒非 `initializing` → 既有 `ensureLoaded()` 永远拿缓存
///     → 重试只是原地打转（`load()` 的缓存短路就是根因）。
///   · `reloadFromDisk()` 是**唯一**补这条通道的口子：**守卫放行 + 排既有写队列**。
class StorageSession {
  /// 构造会话。
  StorageSession(this.service, {this.persistDeviceId = false});

  /// 生产引导须在宣布就绪前持久化新生成的设备标识。
  final bool persistDeviceId;

  late final _status = ValueNotifier<StorageLoadStatus>((
    state: _currentState(),
    loading: false,
    timedOut: false,
    deviceIdSaveFailed: false,
  ));

  /// 包含初装、超时、重试和最终结果。
  ValueListenable<StorageLoadStatus> get status => _status;

  /// 首屏只等到截止时间。重试和业务读仍复用原装载。
  Future<void> start(Duration timeout) async {
    final pending = load();
    await pending
        .then<void>((_) {})
        .timeout(
          timeout,
          onTimeout: () {
            if (!_initialLoadInFlight) return;
            _status.value = (
              state: _status.value.state,
              loading: true,
              timedOut: true,
              deviceIdSaveFailed: false,
            );
          },
        );
  }

  void _publish(
    StorageReadState state, {
    bool loading = false,
    bool idFailed = false,
  }) {
    _status.value = (
      state: state,
      loading: loading,
      timedOut: false,
      deviceIdSaveFailed: idFailed,
    );
  }

  Future<StorageReadState> _read({required bool persistId}) async {
    var state = await service.load();
    var idFailed = false;
    if (persistId && state.deviceIdFresh && service.canWrite) {
      final id = getDB()?['deviceId'];
      idFailed = id is! String || !await service.persistFreshDeviceId(id);
      state = _currentState(deviceIdFresh: true);
    }
    _lastState = state;
    _publish(state, idFailed: idFailed);
    return state;
  }

  /// 存储编排层（主信封 + 待办信封）。
  final StorageService service;

  Future<StorageReadState>? _loading;
  StorageReadState? _lastState;

  /// **初装**是否仍在途（`load()` 尚未落定）。
  ///
  /// ⚠️ `_loading` **不清空**（缓存语义）→ 不能用它判「在途」→ 单列此标志。
  bool _initialLoadInFlight = false;

  /// **守卫式重载**是否在途（单飞遮蔽；裁定 §1.2「过渡窗口遮蔽」）。
  ///
  /// ⚠️ 重载会把 `readState` 短暂置回 `initializing` → 并发读者必须等它落定，
  ///   否则会读到旧库并**伪装成功**。
  Future<StorageReadState>? _reloading;

  /// 装载存储（**并发只装一次**；已装载 → 直接返回当前状态）。
  ///
  /// ⚠️ **只装一次**：`load()` 会重置全局库对象（`core.getDB()`）→
  ///   并发装载会互相踩 → 这里把「装载」收敛到**一个 Future** 上。
  ///
  /// ⚠️ **重载在途 → 等终态**（裁定 §1.2）：不许把过渡态（`initializing`）
  ///   或旧缓存态交给并发读者。
  Future<StorageReadState> load() {
    // ⚠️ **重载在途 → 等终态**（不读过渡态、不读旧缓存）。
    final reloading = _reloading;
    if (reloading != null) return reloading;
    // ⚠️ **已装载 → 返回当前缓存态**（**不读盘**；重载后缓存即最新态）。
    final cached = _lastState;
    if (cached != null) return Future<StorageReadState>.value(cached);
    // ⚠️ **初装在途 → 复用同一个 Future**（并发只装一次）。
    final pending = _loading;
    if (pending != null) return pending;
    if (service.readState != 'initializing') {
      return Future<StorageReadState>.value(_currentState());
    }
    _initialLoadInFlight = true;
    final future = _read(persistId: persistDeviceId).whenComplete(() {
      _initialLoadInFlight = false;
    });
    _loading = future;
    _publish(_currentState(), loading: true);
    return future;
  }

  /// 守卫式重读盘（**只有读失败态才放行**；好档 no-op；并发单飞）。
  ///
  /// ⚠️ **纪律**（架构裁定 `2026-11-23-storage-reload-ruling.md` §1.2~§1.5）：
  ///   ① **守卫**：只在 `corrupted` / `badVersion` / `ioError` 或**模块级结构损坏**
  ///     （`moduleErrors` 非空）时放行；好档（`ok` / `empty` 且无模块错误）调用 =
  ///     **纯 no-op**（不读盘、不换库、无任何副作用）；
  ///   ② **并发纪律**：执行体排进**既有同一条写队列**（`service.queue`）→
  ///     与 `commit` / `save` / `mutate` 互斥（**零新原语**）；
  ///   ③ **不带 `recoverCorrupted`**：重试只重读，**不触发受保护恢复**
  ///     （「坏档不清空、留副本」的既有承诺原样保留）；
  ///   ④ **失败保留旧内存态**：重读仍坏 → 内存库原样保留（仅供诊断），
  ///     状态刷新为最新失败态（**不引入第二套失败枚举**）；
  ///   ⑤ **deviceIdFresh 同任务内立即落盘**（否则下次冷启动又生成一个）。
  Future<StorageReadState> reloadFromDisk() async {
    // 1) **初装仍在途 → 直接等它**（复用 `_loading`；不并发读盘）。
    if (_initialLoadInFlight) {
      final pending = _loading;
      if (pending != null) return pending;
    }
    // 2) **单飞**：进行中的重载复用同一 Future（**连点重试只重载一次**）。
    final running = _reloading;
    if (running != null) return running;
    // 3) **守卫**：好档 → no-op（返回当前缓存态，不读盘、不 setDB）。
    if (!_reloadAllowed()) {
      return _lastState ?? _currentState();
    }
    // 4) **执行体**：排进**既有同一条写队列**（发起顺序 = 完成顺序）。
    final future = service.queue.submit<StorageReadState>(
      () => _read(persistId: true),
    );
    _reloading = future;
    _publish(_currentState(), loading: true);
    try {
      return await future;
    } finally {
      _reloading = null;
    }
  }

  /// 是否放行重读盘（**守卫**：只有读失败态 / 模块级结构损坏才放行）。
  ///
  /// ⚠️ **安全前提**（裁定 §1.1）：守卫放行的状态下 `canWrite` **恒为假**
  ///   → 自装载起一切写口都被拒、从未入队 → **内存不存在「已改未落盘」的增量**
  ///   → 磁盘是唯一真相源 → 整库重读重放**不会丢用户数据**。
  bool _reloadAllowed() {
    final state = service.readState;
    if (state == 'corrupted' || state == 'badVersion' || state == 'ioError') {
      return true;
    }
    return service.moduleErrors.isNotEmpty;
  }

  /// 当前状态（**没走过 [load] 时按服务端的读盘状态拼一份**）。
  StorageReadState _currentState({bool deviceIdFresh = false}) {
    final state = service.readState;
    return StorageReadState(
      state: state,
      writable: service.canWrite,
      corrupted: state == 'corrupted',
      deviceIdFresh: deviceIdFresh,
      db: service.canWrite ? getDB() : null,
      moduleErrors: service.moduleErrors,
      loadError:
          state == 'ioError' || state == 'corrupted' || state == 'badVersion',
    );
  }

  /// 确保存储**已装载**（**并发只装一次**）。
  ///
  /// ⚠️ **装载失败不静默**：读盘状态留在 `ioError` / `corrupted` →
  ///   写不进去、读按「读不出来」如实报错（不伪装空库）。
  Future<void> ensureLoaded() async {
    await load();
  }
}

/// 存储会话（**应用级单例**；装载只发生一次）。
///
/// ⚠️ 生产路径：`main.dart` 引导期用**文件后端**覆盖本 Provider
///   （`bootstrapStorage()` → `StorageService.load()` 已完成）；
///   默认绑定 = 进程内后端（**仅供单测 / 未引导场景**）。
final storageSessionProvider = Provider<StorageSession>((ref) {
  final store = MemoryRawStore();
  // ⚠️ 主信封与待办信封**共用一条写队列** → 所有写入串行化。
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  return StorageSession(service);
});

/// 每日规划草稿存储（独立键；仅当日有效、不进备份）。
///
/// ⚠️ 评审 C4：`DailyPlanStore` 只留在 storage 层——页面经 agent 的
///   `DailyRitualDraftPort` 读写，不直接 import 本类型。
final dailyPlanStoreProvider = Provider<DailyPlanStore>((ref) {
  return ref.read(storageSessionProvider).service.dailyPlanStore;
});
