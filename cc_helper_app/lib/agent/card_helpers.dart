// ============================================================================
// agent/card_helpers.dart —— 卡片构造辅助（摘要行 / 字段行 / 状态胶囊 / 动作）
// ----------------------------------------------------------------------------
// 依据：docs/design/design-spec.md §2.3（结果卡解剖：卡头行 / 摘要行 / 字段区 /
//       披露行 / 失败态 / 动作行）+ §2.5（确认流卡）
//       + requirements/agent-chat.md §5（CHAT-F06 卡片五要素）
//
// 【纪律】
//   · 状态**不得只靠颜色**表意 → 每张卡都带状态文字；
//   · 失败态**无任何成功文案**（OV-2 / CHAT-AC-13 / TOOL-AC-24）；
//   · 数字字段标 [CardField.numeric] → 卡片里按 tabular 排版（CHAT-AC-14）。
// ============================================================================

import 'cards.dart';

/// 状态胶囊文案。
String statusLabelFor(ToolStatus status) {
  switch (status) {
    case ToolStatus.ok:
      return '成功';
    case ToolStatus.failed:
      return '失败';
    case ToolStatus.cancelled:
      return '已取消';
    case ToolStatus.confirmPending:
      return '待确认';
    case ToolStatus.needsInput:
      return '待补充';
    case ToolStatus.candidates:
      return '待选择';
  }
}

/// 字段行（数值字段请置 `numeric = true`）。
CardField field(String label, String value, {bool numeric = false}) =>
    CardField(label: label, value: value, numeric: numeric);

/// 数值字段行（金额 / 天数 / 体重等 → tabular 排版）。
CardField numberField(String label, String value) =>
    CardField(label: label, value: value, numeric: true);

/// 失败卡片（**无成功文案**；原因独立成行）。
CardPayload failureCard({
  required CardModule module,
  required String summary,
  required String reason,
  CardKind kind = CardKind.result,
  List<CardAction> actions = const <CardAction>[],
}) {
  return CardPayload(
    kind: kind,
    module: module,
    summary: summary,
    statusLabel: statusLabelFor(ToolStatus.failed),
    status: ToolStatus.failed,
    failureReason: reason,
    actions: actions,
  );
}

/// 「查看」动作（深链数据中心；批 3 页面未就绪 → 占位路由）。
CardAction viewAction(String module, String id) => CardAction(
  id: 'view',
  label: '查看',
  payload: <String, Object>{'module': module, 'id': id},
);

/// 「修改」动作（发起对话内修改流程）。
CardAction editAction(String module, String id) => CardAction(
  id: 'edit',
  label: '修改',
  payload: <String, Object>{'module': module, 'id': id},
);

/// 「删除」动作（触发确认流；破坏性）。
CardAction deleteAction(String module, String id) => CardAction(
  id: 'delete',
  label: '删除',
  destructive: true,
  requiresConfirm: true,
  payload: <String, Object>{'module': module, 'id': id},
);

/// 「撤销」动作（todo.complete 卡片存活期内）。
CardAction undoAction(String module, String id) => CardAction(
  id: 'undo',
  label: '撤销',
  payload: <String, Object>{'module': module, 'id': id},
);

/// 「复制」动作（kit 结果）。
CardAction copyAction(String text) => CardAction(
  id: 'copy',
  label: '复制',
  payload: <String, Object>{'text': text},
);

/// 确认门卡片（待确认态）。
CardPayload confirmCard({
  required CardModule module,
  required ConfirmInfo confirm,
}) {
  return CardPayload(
    kind: CardKind.confirm,
    module: module,
    summary: confirm.question,
    statusLabel: statusLabelFor(ToolStatus.confirmPending),
    status: ToolStatus.confirmPending,
    confirm: confirm,
    actions: <CardAction>[
      CardAction(
        id: 'confirm_accept',
        label: confirm.destructive
            ? '确认执行'
            : confirm.confirmationId.startsWith('todo.add:')
            ? '确认添加'
            : '确认',
        destructive: confirm.destructive,
        payload: <String, Object>{'confirmationId': confirm.confirmationId},
      ),
      if (!confirm.destructive &&
          confirm.confirmationId.startsWith('todo.add:'))
        CardAction(
          id: 'confirm_edit',
          label: '修改内容',
          payload: {'confirmationId': confirm.confirmationId},
        ),
      // ⚠️ **D-B8-03**：取消动作**必须**带 confirmationId —— 控制器按 payload
      //   里的确认单 id 消费登记并把卡片迁移为「已取消」；payload 为空 → 取到
      //   空串 → 静默无效（取消按钮点了没反应）。与 confirm_accept 同款写法。
      CardAction(
        id: 'confirm_cancel',
        label: '取消',
        payload: <String, Object>{'confirmationId': confirm.confirmationId},
      ),
    ],
  );
}

/// 多候选选择卡（待选择态）。
CardPayload candidatesCard({
  required CardModule module,
  required String summary,
  required String question,
  required List<CardRow> candidates,
  String? hint,
}) {
  return CardPayload(
    kind: CardKind.candidates,
    module: module,
    summary: summary,
    statusLabel: statusLabelFor(ToolStatus.candidates),
    status: ToolStatus.candidates,
    rows: candidates,
    disclosures: <CardDisclosure>[
      if (hint != null) CardDisclosure(text: hint, tone: 'hint'),
    ],
    actions: const <CardAction>[
      CardAction(id: 'candidates_confirm', label: '确定'),
    ],
  );
}
