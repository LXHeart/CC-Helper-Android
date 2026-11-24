// ============================================================================
// notify/notify_hooks.dart —— 工具层 ↔ 通知层的**取消预排钩子**
// ----------------------------------------------------------------------------
// 依据：2026-11-23 批 6 派发简报 §三·1
//       （「在 expiry.update/delete/ack/handle 四工具路径挂**取消预排**最小钩子」）
//
// 【归属】批 6（client-notify-b6）。
//
// 【纪律】
//   · **工具层零结构改动**：只调一个**顶层函数** → 不往 `ToolContext` /
//     `ToolRegistry` 加字段（避免动共享契约文件）；
//   · **没装钩子 → 静默返回**（单测 / 未初始化场景不炸）；
//   · 钩子内部失败**如实吞掉**（不把通知层的失败抛进业务工具链）。
// ============================================================================

/// 取消预排的钩子签名（物品 id → 撤掉该物品的准点预排）。
typedef ScheduledCancelHook = Future<void> Function(String itemId);

ScheduledCancelHook? _hook;

/// 装上钩子（**应用初始化时**；主理人集成点：`main.dart` / `chat_controller.dart`）。
void installScheduledCancelHook(ScheduledCancelHook hook) {
  _hook = hook;
}

/// 撤掉钩子（**测试用**；避免跨用例串味）。
void uninstallScheduledCancelHook() {
  _hook = null;
}

/// 取消某物品的准点预排（**物品变更 / 删除 / ack / handle** 时调用）。
///
/// ⚠️ **幂等**：物品没有预排时是空操作；失败**不抛**。
Future<void> cancelScheduledFor(String itemId) async {
  final hook = _hook;
  if (hook == null || itemId.isEmpty) return;
  try {
    await hook(itemId);
  } on Object {
    // 撤不掉 → 如实吞掉（**不谎称已撤**；下次扫描仍按既有位处理）。
  }
}
