// ============================================================================
// storage/change_signal.dart —— **业务数据变更信号**（D-B7-02 · 分域刷新）
// ----------------------------------------------------------------------------
// 依据：docs/testing/defects/D-B7-02-datacenter-stale-counts.md
//       （数据中心进程内清空后计数陈旧；根因 = **读侧缓存没有失效通道**）
//
// 【为什么放在 storage 层】
//   **一切业务数据写入都从这里过**（主信封 `commit` / 待办 `mutate` /
//   模块级清空 / 清空全部）→ **一处发信号** → 读侧不必挨个写路径去通知
//   （**漏通知一处 = 又一次陈旧计数**）。
//
// 【分域口径】
//   · 一次变更**只影响它涉及的那些域** → 读侧按域订阅 → **清一个模块
//     只重算那一个模块**（其余域的缓存保持有效 → 不做无谓重算，
//     也不把别的域刷成失败态）。
//   · `all` = 全部业务域（清空全部 / 说不清改了哪一域时的保守取值）。
//
// 【时序口径】
//   · 信号在**写入成功之后**发（失败 / 回滚 → **不发** → 读侧保持原值，
//     不误刷成空态或失败态）。
//   · **同步发**：此刻内存库已是新值 → 读侧重算时读到的就是新值。
// ============================================================================

/// 一次业务数据变更的**作用域**（**分域刷新**；D-B7-02）。
enum StorageChangeScope {
  /// 物品域（主信封 `items`）。
  expiry,

  /// 账目域（主信封 `ledgerEntries`）。
  ledger,

  /// 待办域（独立键）。
  todo,

  /// 体重域（主信封 `weights`）。
  weight,

  /// 笔记域（独立键；**批 9 S1 新增**）。
  notes,

  /// 习惯域（独立键，含打卡；**批 9 S1 新增**）。
  habits,

  /// 日程域（独立键；**P1-1 新增**）。
  schedule,

  /// 睡眠域（独立键；**P1-4 新增**）。
  sleep,

  /// 记账闭环域（独立键：月度预算 + 订阅 + 待确认账单；**P1-3 新增**）。
  ledgerBudget,

  /// User-authored personal memories.
  personalMemory,

  /// P1-2 preference layer (structured preferences).
  preferences,

  /// P1-2 weekly-summary layer.
  weeklySummary,

  /// 定时任务的创建、修改、执行与清理。
  scheduledTasks,

  /// 全部业务域（清空全部 / 保守取值）。
  all;

  /// 本次变更是否**涉及**给定域（`all` 涉及所有域）。
  bool involves(StorageChangeScope domain) =>
      this == StorageChangeScope.all || this == domain;
}

/// **数据变更信号**（**一处发信号、读侧按域订阅**；D-B7-02）。
class StorageChangeSignal {
  final List<void Function(StorageChangeScope)> _listeners =
      <void Function(StorageChangeScope)>[];

  /// 最近一次同步通知失败。保留定位信息，不保存可能带有业务内容的异常原文。
  ({StorageChangeScope scope, Type errorType, StackTrace stack})?
  get lastFailure => _lastFailure;
  ({StorageChangeScope scope, Type errorType, StackTrace stack})? _lastFailure;

  /// 订阅变更（**读侧按域注册**）。
  void addListener(void Function(StorageChangeScope scope) listener) {
    _listeners.add(listener);
  }

  /// 退订变更。
  void removeListener(void Function(StorageChangeScope scope) listener) {
    _listeners.remove(listener);
  }

  /// 当前订阅者数量（**测试可观测**）。
  int get listenerCount => _listeners.length;

  /// **发一次变更信号**（**同步**；读侧据此重算）。
  ///
  /// ⚠️ **拷贝一份再遍历**：监听者可能在回调里退订 → 直接遍历会并发改集合。
  void emit(StorageChangeScope scope) => _dispatch(scope, null);

  /// 仅在同步分发期间可用。普通写入为 null，恢复回滚后为空集合。
  Set<String>? get restoredKeys => _restoredKeys;
  Set<String>? _restoredKeys;

  /// 读缓存均需重算。会写库的订阅者只处理实际提交的域。
  void emitRestore(Iterable<String> committed) =>
      _dispatch(StorageChangeScope.all, Set<String>.unmodifiable(committed));

  void _dispatch(StorageChangeScope scope, Set<String>? keys) {
    final previous = _restoredKeys;
    _restoredKeys = keys;
    try {
      final snapshot = List<void Function(StorageChangeScope)>.of(_listeners);
      for (final listener in snapshot) {
        try {
          listener(scope);
        } on Object catch (error, stack) {
          _lastFailure = (
            scope: scope,
            errorType: error.runtimeType,
            stack: stack,
          );
        }
      }
    } finally {
      _restoredKeys = previous;
    }
  }
}
