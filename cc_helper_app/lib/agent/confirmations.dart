// ============================================================================
// agent/confirmations.dart —— 待确认单登记（确认门的状态载体）
// ----------------------------------------------------------------------------
// 依据：requirements/agent-chat.md §5（CHAT-F06 确认流）+ §7（CHAT-AC-11/12）
//       + requirements/agent-tools.md §2.1 第 5 级（不可逆操作 → 确认门）
//
// 【口径】
//   · 不可逆操作（删除 / 清空 / 终局归档）先回**待确认卡**（含范围 + 不可撤销提示），
//     用户明确点选确认卡后才执行；取消或未决**不执行**（OV-6 / PE-6）；
//   · **同一确认单只能执行一次**（幂等作用域 = `confirm:<确认单 id>`）；
//   · 用户转而发送无关消息 → **不执行**，原确认问句保持可见可回达（CHAT-AC-12）；
//   · 授权凭证只来自应用确认卡事件携带的 confirmationId。普通消息和工具参数
//     不参与待确认单匹配。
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
    this.targetId,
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

  /// 生成确认单时解析出的实体 ID；执行期必须按该 ID 复核，防止同名目标漂移。
  final String? targetId;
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

  /// 校验应用确认卡事件是否仍绑定这一次待确认操作。
  ///
  /// 这不是从普通消息或工具参数推导凭证；调用方必须已经持有由确认卡
  /// 注入的 confirmationId。校验同时锁定工具和原目标，避免把一张卡串到
  /// 另一张同类卡或另一个实体。
  bool bindsInvocation(
    String confirmationId,
    String toolId,
    Map<String, Object> args,
  ) {
    final pending = byId(confirmationId);
    if (pending == null || pending.toolId != toolId) return false;
    return _sameBoundOperation(pending, args);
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

/// 确认单与应用确认卡重放参数的绑定校验。
///
/// 实体型操作在确认卡点击时会把解析出的稳定 id 注入参数；其它参数仍须
/// 与发起确认时一致。集合型操作没有 targetId，则要求整组参数一致。
bool _sameBoundOperation(
  PendingConfirmation pending,
  Map<String, Object> args,
) {
  final targetId = pending.targetId;
  if (targetId != null && targetId.isNotEmpty) {
    final requestedId = args['id']?.toString();
    if (requestedId != targetId) return false;
    return canonicalJson(_withoutId(pending.args)) ==
        canonicalJson(_withoutId(args));
  }
  return canonicalJson(pending.args) == canonicalJson(args);
}

Map<String, Object> _withoutId(Map<String, Object> args) {
  return Map<String, Object>.of(args)..remove('id');
}
