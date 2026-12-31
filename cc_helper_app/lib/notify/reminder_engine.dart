// ============================================================================
// notify/reminder_engine.dart —— 提醒引擎的**安装与接线**（批 9 S4）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/batch9-engineering-design.md §2.4（写成功后
//       依次触发：变更信号 → 提醒重排钩子）、§3.4（应用启动/回前台是对账
//       触发源）、§3.2（headless 回调句柄登记）。
//
// 【接线面】（一个入口装完；生产从 main.dart 调，单测可整束替换）
//   · changeSignal(todo) → ReminderCommander.syncAll()（**消费既有变更信号**，
//     不改 storage 实现——§2.4 提醒重排钩子的落点）；
//   · 应用启动 / 回前台 → RecoveryReconciler.reconcile('appStart')；
//   · 桥 configure：登记 headless 回调句柄（receiver 侧启动 isolate 用）。
//
// 【纪律】
//   · 全部 fire-and-forget + 吞错（引擎故障不阻断业务 UI；不假报成功）；
//   · 时区读取失败 → buildDeviceReminderZone 已兜底 FixedOffsetZone；
//   · 本文件不跑门/不写账——效果全部在 commander / gate / reconciler 里
//     （单测可分别打）。
// ============================================================================

import 'dart:async';
import 'dart:ui' show PluginUtilities;

import 'package:flutter/widgets.dart';

import '../agent/persisted_data.dart' show StorageSession;
import '../storage/change_signal.dart';
import 'habit_reminder.dart' show syncHabitReminders;
import 'recovery_reconciler.dart';
import 'reminder_commander.dart';
import 'reminder_zone_tz.dart';
import 'schedule_reminder.dart';
import 'todo_alarm_bridge.dart';
import 'todo_reminder_publisher.dart' show sharedTodoNotifyMaintenance;

/// **前台可见面收敛轮询间隔**（批 9 S5b · D-B9-01）。
///
/// 划掉回调链（插件 deleteIntent）已按 D-B9-01 根因处置摘除 → 台账摘账改由
/// 对账收敛：resume 即刻一次 + 前台（resumed）期间每 [kShadeConvergePollInterval]
/// 一次。暂停（paused）即停轮询（不留常驻 watcher；进程死亡由下次 resume/
/// 变更信号/扫描兜底）。
const Duration kShadeConvergePollInterval = Duration(seconds: 15);

/// 提醒引擎句柄（**测试 / 后续切片可观测**；生产 main 不需要读它）。
class ReminderEngineHandle {
  /// 构造句柄。
  ReminderEngineHandle({
    required this.commander,
    required this.reconciler,
    required this.deps,
  });

  /// 排程指挥器。
  final ReminderCommander commander;

  /// 恢复对账器。
  final RecoveryReconciler reconciler;

  /// 依赖束。
  final TodoAlarmDeps deps;

  bool _disposed = false;
  bool _installed = false;
  _LifecycleObserver? _observer;

  Timer? _shadePollTimer;
  // 每次恢复独立登记，重叠时按快照并集保护。只等待快照读出，不等待发布或排桥。
  final _backupBatches = <Completer<void>, Map<String, Map<String, dynamic>>>{};
  final _backupZoneKey = Object();
  bool _todoSyncPending = false;

  /// 前台收敛轮询是否在跑（**可观测**： resumed = true；paused/dispose = false；
  /// 测试与后续切片据此断言生命周期，不窥探内部句柄）。
  bool get shadePollActive =>
      !_disposed && _shadePollTimer != null && _shadePollTimer!.isActive;

  /// 解除接线（测试收尾用；生产生命周期 = 应用进程）。
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _shadePollTimer?.cancel();
    _shadePollTimer = null;
    deps.session.service.changeSignal.removeListener(_onTodoChanged);
    deps.session.service.changeSignal.removeListener(_onScheduleChanged);
    deps.session.service.changeSignal.removeListener(_onHabitsChanged);
    final observer = _observer;
    if (observer != null) WidgetsBinding.instance.removeObserver(observer);
    _observer = null;
  }

  /// 变更信号消费口（写成功后触发，D-B7-02；串行队列外跑，排程失败
  ///   不反推业务失败——§2.4：重排失败不反推）。
  ///
  /// ⚠️ **批 9 S5**：同步对账**可见通知面**（§4.1「完成/删除后按剩余有效
  ///   子项重建摘要」）——应用内完成 / 删除 / 清空后，若该待办的子通知还在
  ///   栏上，撤掉并重绘组摘要（覆盖非「通知动作」路径的完成；失败不反推）。
  ///   ⚠️ **批 9 S5b（D-B9-01）**：对账体换成 `_reconcileVisibleNow`（含 shade
  ///   核账；划掉回调链已摘除，台账摘账全走对账收敛）。
  void _onTodoChanged(StorageChangeScope scope) {
    if (_disposed) return;
    if (!scope.involves(StorageChangeScope.todo)) return;
    final restored = deps.session.service.changeSignal.restoredKeys;
    if (restored != null) {
      if (!restored.contains('todo')) return;
      // 旧机台账不能证明新机已挂闹钟。沿用恢复对账的重挂与已消费判定。
      final ready = Completer<void>();
      _backupBatches[ready] = const <String, Map<String, dynamic>>{};
      unawaited(
        _guard(() async {
          try {
            await runZoned(
              () => reconciler.reconcile(
                source: 'backup',
                onSnapshot: (tasks) {
                  _backupBatches[ready] = tasks;
                  ready.complete();
                },
              ),
              zoneValues: {_backupZoneKey: ready},
            );
          } finally {
            _backupBatches.remove(ready);
            if (!ready.isCompleted) ready.complete(); // 读失败也要释放普通同步。
            if (_backupBatches.isEmpty && _todoSyncPending && !_disposed) {
              _todoSyncPending = false;
              unawaited(
                _guard(() => commander.syncAll(skipTask: _reservedForBackup)),
              );
            }
          }
          if (!_disposed) await _reconcileVisibleNow();
          return null;
        }),
      );
      return;
    }
    // 对账自己的写账信号合并到收尾。用户变更立即同步：与快照逐项相同的任务
    // （含待裁决的超窗活账）留给恢复对账；改期、完成或新设提醒的立即处理，
    // 旧快照随后的撤桥会因任务已改而退出。
    if (_backupBatches.isNotEmpty) _todoSyncPending = true;
    if (!_backupBatches.containsKey(Zone.current[_backupZoneKey])) {
      final affected = deps.session.service.todoStore.changedTaskIds;
      unawaited(
        _guard(
          () => commander.syncAll(
            skipTask: _reservedForBackup,
            onlyIds: affected,
          ),
        ),
      );
    }
    unawaited(_guard(_reconcileVisibleNow));
  }

  Future<bool> _reservedForBackup(Map<String, dynamic> task) async {
    // 等待期间可能又有恢复开始，每次唤醒都按仍在途的批次判断。
    while (_backupBatches.keys.any((ready) => !ready.isCompleted)) {
      await Future.wait(_backupBatches.keys.map((ready) => ready.future));
    }
    if (_disposed) return true;
    final id = task['id'];
    // 只保护与快照逐项相同的任务。按 id 整条跳过会让阻塞期间新设的提醒
    // 排不上桥，过点后收尾同步只剩 unplanned。
    return _backupBatches.values.any((snapshot) {
      final prior = id is String ? snapshot[id] : null;
      return prior != null && sameReminderPlan(task, prior);
    });
  }

  /// 日程变更信号消费口（P1-1：写成功后重排日程闹钟；与待办同一触发次序，
  ///   排程失败不反推业务失败）。
  void _onScheduleChanged(StorageChangeScope scope) {
    if (_disposed) return;
    if (!scope.involves(StorageChangeScope.schedule)) return;
    final restored = deps.session.service.changeSignal.restoredKeys;
    if (restored != null && !restored.contains('schedule')) return;
    unawaited(_guard(_syncSchedule));
  }

  /// 日程提醒全量重排（与待办 `commander.syncAll()` 同级；失败由 [_guard] 吞掉）。
  Future<Object?> _syncSchedule() async {
    await const ScheduleReminderSync().syncAll(
      session: deps.session,
      zone: deps.zone,
      settings: deps.settings,
      bridge: deps.bridge,
      nowMs: deps.nowMs,
    );
    return null;
  }

  Future<Object?> _syncHabits() async {
    await syncHabitReminders(
      deps.session.service.habitsStore,
      bridge: deps.bridge,
      clock: deps.now,
    );
    return null;
  }

  void _onHabitsChanged(StorageChangeScope scope) {
    if (_disposed || !scope.involves(StorageChangeScope.habits)) return;
    final restored = deps.session.service.changeSignal.restoredKeys;
    if (restored != null && !restored.contains('habits')) return;
    unawaited(_guard(_syncHabits));
  }

  /// 可见面对账（resume / 变更信号 / 前台收敛轮询共用的执行体）。
  Future<Object?> _reconcileVisibleNow() async {
    final maintenance = await sharedTodoNotifyMaintenance();
    await maintenance.reconcileVisible(deps.session.service.todoStore);
    return null;
  }

  /// 回前台（S5b 起 = 恢复对账 + **可见面即刻收敛** + 重启前台轮询）。
  void _onResumed() {
    if (_disposed) return;
    unawaited(_guard(() => reconciler.reconcile(source: 'appStart')));
    unawaited(_guard(_reconcileVisibleNow));
    unawaited(_guard(_syncSchedule));
    unawaited(_guard(_syncHabits));
    _startShadePoll();
  }

  /// 退后台 / 失焦：停收敛轮询（不留常驻 watcher；D-B9-01 处置注释）。
  void _onPaused() {
    _shadePollTimer?.cancel();
    _shadePollTimer = null;
  }

  /// 启动前台收敛轮询（已运行则先重置；disposed 自愈清理）。
  void _startShadePoll() {
    _shadePollTimer?.cancel();
    _shadePollTimer = Timer.periodic(kShadeConvergePollInterval, (_) {
      if (_disposed) {
        _shadePollTimer?.cancel();
        _shadePollTimer = null;
        return;
      }
      unawaited(_guard(_reconcileVisibleNow));
    });
  }

  /// 安装接线（信号 / 生命周期 / 回调句柄）。
  void install() {
    if (_disposed || _installed) return;
    _installed = true;
    deps.session.service.changeSignal.addListener(_onTodoChanged);
    deps.session.service.changeSignal.addListener(_onScheduleChanged);
    deps.session.service.changeSignal.addListener(_onHabitsChanged);
    _observer = _LifecycleObserver(onResume: _onResumed, onPause: _onPaused);
    WidgetsBinding.instance.addObserver(_observer!);
    // headless 回调句柄登记（receiver 启动 isolate 的入口指针）。
    final handle = PluginUtilities.getCallbackHandle(todoAlarmHeadlessEntry);
    assert(() {
      debugPrint(
        '[reminder-engine] headless callback handle = ${handle?.toRawHandle()}',
      );
      return true;
    }());
    if (handle != null) {
      unawaited(_guard(() => deps.bridge.configure(handle.toRawHandle())));
    }
  }

  /// 吞错兜底（fire-and-forget 的统一出口；失败不阻断业务 UI，不假报成功）。
  static Future<void> _guard(Future<Object?> Function() run) async {
    try {
      await run();
    } on Object {
      // 如实吞掉（引擎状态以库内账为准，可查）。
    }
  }
}

class _LifecycleObserver extends WidgetsBindingObserver {
  _LifecycleObserver({required this.onResume, required this.onPause});

  final void Function() onResume;

  final void Function() onPause;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      onPause();
    }
  }
}

/// **启动提醒引擎**（生产入口；main.dart 一行调用，fire-and-forget + 吞错）。
///
/// ⚠️ 时区构造是异步的（读设备 IANA 标识）→ 安装本身异步完成；
///   安装完成前到达的 todo 变更信号会丢——可接受：下一次任意 todo 写入或
///   启动对账会补齐排程（幂等），不产生用户可见错误。
void startReminderEngine({required StorageSession session}) {
  unawaited(
    ReminderEngineHandle._guard(() => installReminderEngine(session: session)),
  );
}

/// **安装提醒引擎**（接线 + 启动对账；返回句柄供测试 / 后续切片观测）。
Future<ReminderEngineHandle> installReminderEngine({
  required StorageSession session,
  TodoAlarmDeps? deps,
}) async {
  final resolved = deps ?? await _buildSessionDeps(session);
  final commander = ReminderCommander(resolved);
  final reconciler = RecoveryReconciler(deps: resolved);
  final handle = ReminderEngineHandle(
    commander: commander,
    reconciler: reconciler,
    deps: resolved,
  );
  handle.install();
  // 启动对账（应用启动触发源；§3.4）。
  unawaited(
    ReminderEngineHandle._guard(() => reconciler.reconcile(source: 'appStart')),
  );
  // P1-1：启动时重排日程闹钟（与待办启动对账同触发源）。
  unawaited(ReminderEngineHandle._guard(() => handle._syncSchedule()));
  unawaited(ReminderEngineHandle._guard(handle._syncHabits));
  return handle;
}

/// 以**已装载**的会话构建依赖束（main.dart 的 boot.session；不二次自举）。
Future<TodoAlarmDeps> _buildSessionDeps(StorageSession session) async {
  final zone = await buildDeviceReminderZone();
  return buildSessionTodoAlarmDeps(session: session, zone: zone);
}
