// ============================================================================
// storage/maintenance_gate.dart —— maintenance gate（照搬 storage-runtime.js）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §2.4「storage-runtime 4 个
//       raw IO 适配点处置」——「maintenance gate（`admit/close/setPhase/open`、
//       `ready/recoveryRequired/outcomeUnknown`）语义照搬」。
//
// 【移植说明】JS 的 Promise 队列语义**映射为 Dart async**，不逐行翻译：
//   · `admit()` 返回一个「释放」函数（Dart 用 `void Function()` 闭包照搬）；
//   · `close(next)` 在**有在途任务**时返回一个「全部释放后才兑现」的 Future
//     （Dart 用 [Completer] 照搬 `drained` 闸门）；
//   · `views` / `remember` / `view` = 「已确认读视图」（用于判定「被报告的失败
//     写入是否其实已落盘」——**只有键枚举/读回证明**，不由失败推断）。
// ============================================================================

import 'dart:async';

/// maintenance gate 的阶段。
enum MaintenancePhase {
  /// 正常（可写）。
  ready,

  /// 恢复期（不可写；必须先恢复）。
  recoveryRequired,

  /// 结果未知（不可写；清空是否落地不可确认）。
  outcomeUnknown,

  /// 清空准备中（快照 + journal 写入）。
  preparing,

  /// 清空删除中。
  deleting,

  /// 清空提交中（删 journal 的最后一步）。
  committing,

  /// 回滚中（按 journal 还原）。
  rollingBack,
}

/// gate 状态快照（照搬 `runtime.status()`）。
class MaintenanceStatus {
  /// 构造状态快照。
  const MaintenanceStatus({
    required this.status,
    required this.blocked,
    required this.reason,
  });

  /// 阶段名（字符串形态；与 JS 一致）。
  final String status;

  /// 是否禁止写入。
  final bool blocked;

  /// 禁止写入的原因（`recoveryRequired` / `busy` / 空串）。
  final String reason;
}

/// 维护闸门（**全局唯一**；照搬 `storage-runtime.js` 的模块级 gate）。
class MaintenanceGate {
  MaintenancePhase _phase = MaintenancePhase.ready;
  int _active = 0;
  Completer<void>? _drained;
  final Map<String, Object?> _views = <String, Object?>{};
  void Function(String scope)? _sessionInvalidator;

  /// 当前阶段。
  MaintenancePhase get phase => _phase;

  /// gate 是否开放（可写）。
  bool get isOpen => _phase == MaintenancePhase.ready;

  /// 不可写的原因（照搬 `runtime.reason()`）。
  String get reason =>
      (_phase == MaintenancePhase.recoveryRequired ||
          _phase == MaintenancePhase.outcomeUnknown)
      ? 'recoveryRequired'
      : 'busy';

  /// 状态快照（照搬 `runtime.status()`）。
  MaintenanceStatus get status => MaintenanceStatus(
    status: _phase.name,
    blocked: !isOpen,
    reason: isOpen ? '' : reason,
  );

  /// 登记会话失效回调（照搬 `setSessionInvalidator`）。
  void setSessionInvalidator(void Function(String scope) invalidator) {
    _sessionInvalidator = invalidator;
  }

  /// 触发会话失效（照搬 `invalidate`）。
  void invalidate(String scope) {
    _sessionInvalidator?.call(scope);
  }

  /// 申请一个在途名额（照搬 `admit()`）。
  ///
  /// 返回 **null** = gate 关闭（不许进）；否则返回一个**释放函数**（幂等）。
  void Function()? admit() {
    if (!isOpen) return null;
    _active++;
    var released = false;
    return () {
      if (released) return;
      released = true;
      _active--;
      if (_active == 0) {
        final done = _drained;
        _drained = null;
        if (done != null && !done.isCompleted) done.complete();
      }
    };
  }

  /// 关闭 gate 并等待在途任务全部结束（照搬 `close(next)`）。
  ///
  /// ⚠️ **关闭 gate 从不撤销已准入的任务**（原语义）。
  Future<void> close(MaintenancePhase next) {
    _phase = next;
    if (_active == 0) return Future<void>.value();
    final completer = Completer<void>();
    _drained = completer;
    return completer.future;
  }

  /// 直接切阶段（照搬 `setPhase`；**不等待在途任务**）。
  void setPhase(MaintenancePhase next) {
    _phase = next;
  }

  /// 重新开放 gate 并清空「已确认读视图」（照搬 `open()`）。
  void open() {
    _phase = MaintenancePhase.ready;
    _views.clear();
  }

  /// 记住某个键的**已确认读视图**（照搬 `remember`）。
  ///
  /// [value] 形如 `{state: 'present', raw: ...}` 或 `{state: 'absent'}`。
  void remember(String key, Object? value) {
    _views[key] = value;
  }

  /// 取某个键的已确认读视图（照搬 `view`；未记住 → ioError 视图）。
  Object? view(String key) {
    final v = _views[key];
    if (v == null) {
      return <String, Object?>{'state': 'ioError'};
    }
    return v;
  }
}
