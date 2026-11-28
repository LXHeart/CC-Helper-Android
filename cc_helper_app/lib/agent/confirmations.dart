// ============================================================================
// agent/confirmations.dart —— 待确认单登记（确认门的状态载体）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §5（CHAT-F06 确认流）+ §7（CHAT-AC-11/12）
//       + requirements/agent-tools.md §2.1 第 5 级（不可逆操作 → 确认门）
//
// 【口径】
//   · 不可逆操作（删除 / 清空 / 终局归档）先回**待确认卡**（含范围 + 不可撤销提示），
//     用户明确同意后才执行；取消或未决**不执行**（OV-6 / PE-6）；
//   · **同一确认单只能执行一次**（幂等作用域 = `confirm:<确认单 id>`）：
//     用户连说两次「确认」→ 第二次复述既有结果，不重复删；
//   · 用户转而发送无关消息 → **不执行**，原确认问句保持可见可回达（CHAT-AC-12）。
// ============================================================================

import 'json_utils.dart';

/// 一张待确认卡对应的待确认单。
class PendingConfirmation {
  /// 构造待确认单。
  const PendingConfirmation({
    required this.confirmationId,
    required this.toolId,
    required this.args,
    required this.messageId,
    required this.question,
  });

  /// 确认单 id（幂等作用域）。
  final String confirmationId;

  /// 待执行的工具 id。
  final String toolId;

  /// 待执行的参数（确认后据此再执行一次）。
  final Map<String, Object> args;

  /// 发起确认的用户消息 id。
  final String messageId;

  /// 确认问句（回显用）。
  final String question;
}

/// 待确认单登记（会话内有效）。
class ConfirmationRegistry {
  /// 构造登记。
  ConfirmationRegistry();

  final List<PendingConfirmation> _pending = <PendingConfirmation>[];

  /// 登记一张待确认卡。
  void put(PendingConfirmation confirmation) {
    // 同一确认单 id 只留一条（重复登记 → 覆盖）。
    _pending.removeWhere(
      (item) => item.confirmationId == confirmation.confirmationId,
    );
    _pending.add(confirmation);
  }

  /// 按 id 取。
  PendingConfirmation? byId(String confirmationId) {
    for (final item in _pending) {
      if (item.confirmationId == confirmationId) return item;
    }
    return null;
  }

  /// 匹配一次「已确认」的调用：同工具 + **同目标**。
  ///
  /// ⚠️ **D-B8-04**（模型自填 `confirmed:true` 绕过确认卡）：命中条件收紧为
  ///   「同工具 + 参数一致（**忽略** `confirmed` 这一确认标记本身）」→
  ///   模型拿**别处**的待确认单去动**另一条**记录时**匹配不上** → 不绑定确认单
  ///   → 不执行（宁可不执行，也不替用户同意别的目标）。
  ///   · 确认卡「确认执行」/ 规则路径文字确认走控制器注入的 `ctx.confirmationId`
  ///     → 本方法**不参与**（参数本就取自该待确认单，天然一致）；
  ///   · 整集合类工具（`ledger.clear` / `todo.clear_completed`）没有目标参数 →
  ///     去掉 `confirmed` 后参数集为空 → 一致 ✓。
  PendingConfirmation? match(String toolId, Map<String, Object> args) {
    for (final item in _pending.reversed) {
      if (item.toolId != toolId) continue;
      if (_sameArgs(item.args, args)) return item;
    }
    return null;
  }

  /// 消费（执行完毕后移除）。
  void consume(String confirmationId) {
    _pending.removeWhere((item) => item.confirmationId == confirmationId);
  }

  /// 当前未决的确认单（视图层可用）。
  List<PendingConfirmation> get pending =>
      List<PendingConfirmation>.unmodifiable(_pending);

  /// 清空。
  void clear() => _pending.clear();
}

/// 两次调用的参数是否一致（**忽略** `confirmed` 这一确认标记本身）。
///
/// ⚠️ **D-B8-04**：确认单只对**它签发时的那次调用**有效 → 参数必须一致
///   （否则模型可以拿别处的确认单去动另一条记录）。
bool _sameArgs(Map<String, Object> a, Map<String, Object> b) {
  return canonicalJson(_withoutConfirmed(a)) ==
      canonicalJson(_withoutConfirmed(b));
}

/// 去掉确认标记（`confirmed`）后的参数。
Map<String, Object> _withoutConfirmed(Map<String, Object> args) {
  return Map<String, Object>.of(args)..remove('confirmed');
}
