// ============================================================================
// agent/cards.dart —— 结果卡片 payload 模型（**唯一**卡片模型）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §3 C-6（唯一卡片模型）
//       + requirements/agent-chat.md §5（CHAT-F06 工具调用透明度）
//       + requirements/agent-tools.md §9（TOOL-AC-01~25）
//       + docs/design/design-spec.md §2.3（结果卡解剖）/ §2.5（确认流卡）
//
// 【归属】development-plan.md §4 末共享文件表：`lib/agent/cards.dart`
//   = **唯一写入者 client-tools-b2**（本席），chat / data_center 双消费者。
//
// 【契约版本】C-6 **2026-11-22-2**（批 0 冻结版为 2026-11-22-1）。
//   本次扩展（批 2 落地所需，逐项登记）：
//     ① 卡片**种类** [CardKind]：结果 / 查询 / 多候选 / 待确认 / kit 计算
//        （design-spec §2.3 的三种变体 + §2.5 确认卡）；
//     ② **模块归属** [CardModule]：CHAT-F06 要求「卡片标注业务归属模块」；
//     ③ 字段行升级为 [CardField]（带 `numeric` 标记 → 数字 tabular 排版，
//        design-spec §2.3 第 3 条）；
//     ④ 条目行 / 候选行 [CardRow]（查询卡条目行 + 多候选选择行）；
//     ⑤ 失败原因行 [failureReason]（design-spec §2.3 第 4 条：原因行独立于披露行）；
//     ⑥ 「已修改」mini 标记 [edited]（design-spec §2.3 卡头行）；
//     ⑦ 分页提示 [pageHint]（查询卡「还有更多，可说『继续』」）；
//     ⑧ 确认门信息 [ConfirmInfo]（design-spec §2.5：问句 + 范围 + 不可逆提示）。
//   冻结契约的**语义未变**：摘要行 / 结构化字段列表 / 状态胶囊 / 动作集 / 披露行
//   五要素仍在（字段列表的类型从 `MapEntry` 换成信息量更大的 `CardField`）。
//
// 【纪律】
//   · 本文件是**唯一**卡片模型；chat 与 data_center 均消费它，**不得各写一份**；
//   · 状态**不得只靠颜色**表意（DoD 38）→ 每张卡必须带状态文字（[statusLabel]）；
//   · 禁用态换色**不用 opacity**（V10）；深底纯白字写字面量 `#FFFFFF`（V22）。
// ============================================================================

/// 工具执行状态（= 卡片状态胶囊的语义来源）。
enum ToolStatus {
  /// 成功。
  ok,

  /// 失败。
  failed,

  /// 已取消。
  cancelled,

  /// 待用户确认（不可逆操作）。
  confirmPending,

  /// 需要用户补答（歧义阶梯第 2/3 级：缺必填字段 / 可选语义不明）。
  needsInput,

  /// 多候选命中（歧义阶梯第 4 级：列出候选让用户选，不猜）。
  candidates,
}

/// 卡片种类（design-spec §2.3 的三种变体 + §2.5 确认卡）。
enum CardKind {
  /// 落库结果卡（记录类工具成功后）。
  result,

  /// 查询卡（`*.query` / `*.stats`：计数摘要 + 条目行）。
  query,

  /// 多候选选择卡（歧义阶梯第 4 级）。
  candidates,

  /// 待确认卡（不可逆操作的确认门）。
  confirm,

  /// kit 计算卡（纯计算结果，可复制）。
  kit,
}

/// 业务归属模块（CHAT-F06：用户可分辨数据写到了哪）。
enum CardModule {
  /// 物品保质期。
  expiry,

  /// 记账。
  ledger,

  /// 待办。
  todo,

  /// 体重。
  weight,

  /// 小工具（kit）。
  kit,

  /// **笔记**（批 9 新域 · AD-020）。
  ///
  /// ⚠️ 新增枚举值 → 消费方（`chat/widgets/result_card.dart` 的三处
  ///   `switch (module)`）**必须**同步补分支，否则编译不过。
  notes,

  /// **习惯打卡**（批 9 新域 · AD-020）。
  ///
  /// ⚠️ 新增枚举值 → 消费方同上。
  habits,

  /// **日程事件**（P1-1 新域）。
  ///
  /// ⚠️ 新增枚举值 → 消费方同上。
  schedule,

  /// **今日简报**（批 6 / client-notify-b6 新增：本地聚合的四块概览卡）。
  ///
  /// ⚠️ 新增枚举值 → 消费方（`chat/widgets/result_card.dart` 的三处
  ///   `switch (module)`）**必须**同步补分支，否则编译不过。
  briefing,

  /// **睡眠**（P1-4 健康三件套）。
  ///
  /// ⚠️ 新增枚举值 → 消费方同上。
  sleep,

  /// **偏好候选**（P1-D 新域：对话里检测到的待确认偏好提议）。
  ///
  /// 对话内候选卡专用（设计 1.3.6「提议呈现」）：卡片只是待确认提议的呈现，
  /// 动作走 `PreferenceController.confirm` / `reject`，用户点确认前不生效、
  /// 不进上下文。
  ///
  /// ⚠️ 新增枚举值 → 消费方（`chat/widgets/result_card.dart` 的三处
  ///   `switch (module)`）**必须**同步补分支，否则编译不过。
  preferenceCandidate,

  /// **每日规划仪式**（P1-A 新域：晨间规划 / 晚间复盘的本地聚合草稿卡）。
  ///
  /// 由 `agent/daily_ritual.dart` 的 `dailyRitualCard` 产出：晨间卡是**待确认
  /// 草稿**（用户点「确认今日计划」前不落任何提醒），晚间卡只做汇总。
  ///
  /// ⚠️ 新增枚举值 → 消费方（`chat/widgets/result_card.dart` 的三处
  ///   `switch (module)`）**必须**同步补分支，否则编译不过。
  ritual,
}

/// 折线图趋势点（批 9 D00d · ledger 六个月趋势的**结构化**数据位）。
///
/// ⚠️ 数值权威仍是确定性工具数据（F05-B1）；本类只是卡片内的**展示投影**，
///   逐月完整金额另有文字等价物（TOOL-AC-29）。
class TrendPoint {
  /// 构造趋势点。
  const TrendPoint({required this.month, required this.amountFen});

  /// 自然月（`YYYY-MM`；升序）。
  final String month;

  /// 该月该收支类型的合计（整数分；0 = 无支出 / 无收入月）。
  final int amountFen;
}

/// 卡片的结构化字段行（design-spec §2.3 第 3 条）。
class CardField {
  /// 构造字段行。
  const CardField({
    required this.label,
    required this.value,
    this.pinned = false,
    this.numeric = false,
    this.route,
  });

  /// 字段名（13dp `--text-sub` 居左）。
  final String label;

  /// 字段值（14dp `--text` 居右）。
  final String value;

  /// 是否为数字（数字用 tabular 排版、不加粗）。
  final bool numeric;

  /// 简报中显示在模块之前的提醒。
  final bool pinned;

  /// 简报附加信息的只读入口标识。历史快照只认固定入口。
  final String? route;
}

/// 卡片的条目行 / 候选行。
class CardRow {
  /// 构造条目行。
  const CardRow({
    required this.title,
    this.tag,
    this.value,
    this.desc,
    this.payload = const <String, Object>{},
  });

  /// 条目名（15dp `--text`）。
  final String title;

  /// 分类标签（`.tag` 小标签，可空）。
  final String? tag;

  /// 右侧数值 / 剩余天数（可空）。
  final String? value;

  /// 候选行的辨别说明（可空）。
  final String? desc;

  /// 行携带的业务数据（点击后回传给执行器）。
  final Map<String, Object> payload;
}

/// 卡片动作（按钮 / 菜单项）。
class CardAction {
  /// 构造卡片动作。
  const CardAction({
    required this.id,
    required this.label,
    this.destructive = false,
    this.requiresConfirm = false,
    this.payload = const <String, Object>{},
  });

  /// 动作 id（需求级稳定）。
  final String id;

  /// 动作文案。
  final String label;

  /// 是否为破坏性动作。
  final bool destructive;

  /// 是否需要二次确认。
  final bool requiresConfirm;

  /// 动作携带的业务数据（深链参数 / 目标 id）。
  final Map<String, Object> payload;
}

/// 卡片披露行（解释来源 / 影响范围 / 免责）。
class CardDisclosure {
  /// 构造披露行。
  const CardDisclosure({required this.text, this.tone});

  /// 披露文本。
  final String text;

  /// 语气（null = 中性）。
  final String? tone;
}

/// 确认门信息（design-spec §2.5）。
class ConfirmInfo {
  /// 构造确认门信息。
  const ConfirmInfo({
    required this.confirmationId,
    required this.question,
    required this.scope,
    required this.irreversible,
    this.destructive = true,
  });

  /// 确认单 id（幂等键的一部分：同一确认单只执行一次）。
  final String confirmationId;

  /// 问句标题（如「要删除「牛奶」这件物品吗？」）。
  final String question;

  /// 范围与后果行（写清受影响与不受影响项）。
  final String scope;

  /// 不可逆提示（行内文字，不用整块红底）。
  final String irreversible;

  /// 是否为破坏性确认（破坏性走危险按钮规格）。
  final bool destructive;
}

/// 旧版卡片曾写入的快照说明。新卡片不再生成，渲染层只用它过滤旧历史。
const String recordActionSnapshotNote = '卡片保留当时的结果，下方操作以当前记录为准。';

/// 可挂快操作的记录类模块（有稳定记录 id 的业务域）。
///
/// ⚠️ 用户已拍板「所有卡片都加」：除待办 / 习惯外，记账 / 笔记 / 体重 /
///   物品（保质期）的卡尾也挂快操作；kit / 简报没有记录，不挂。
const Set<CardModule> _recordActionModules = <CardModule>{
  CardModule.expiry,
  CardModule.ledger,
  CardModule.todo,
  CardModule.weight,
  CardModule.notes,
  CardModule.habits,
};

/// 结果卡片 payload（**唯一卡片模型**）。
class CardPayload {
  /// 构造结果卡片。
  const CardPayload({
    required this.kind,
    required this.module,
    required this.summary,
    required this.statusLabel,
    this.status = ToolStatus.ok,
    this.fields = const <CardField>[],
    this.rows = const <CardRow>[],
    this.actions = const <CardAction>[],
    this.disclosures = const <CardDisclosure>[],
    this.failureReason,
    this.edited = false,
    this.pageHint,
    this.confirm,
    this.trend = const <TrendPoint>[],
    this.recordId,
    this.linkId,
  });

  /// 卡片种类。
  final CardKind kind;

  /// 业务归属模块。
  final CardModule module;

  /// 摘要行（15dp/700 `--text`）。
  final String summary;

  /// 状态胶囊文案（状态**不得只靠颜色**表意，DoD 38）。
  final String statusLabel;

  /// 状态语义。
  final ToolStatus status;

  /// 结构化字段列表（保持工具返回序）。
  final List<CardField> fields;

  /// 条目行 / 候选行。
  final List<CardRow> rows;

  /// 动作集。
  final List<CardAction> actions;

  /// 披露行。
  final List<CardDisclosure> disclosures;

  /// 失败原因行（失败态独立成行，design-spec §2.3 第 4 条）。
  final String? failureReason;

  /// 是否带「已修改」mini 标记。
  final bool edited;

  /// 分页提示（查询卡）。
  final String? pageHint;

  /// 确认门信息（待确认卡）。
  final ConfirmInfo? confirm;

  /// 六个月趋势（批 9 D00d：折线图数据位；空 = 本卡无图）。
  final List<TrendPoint> trend;

  /// Stable identity for a fresh lookup; never a serialized write instruction.
  final String? recordId;

  /// 联动记录的只读关联，仅供历史卡同步状态。
  final String? linkId;

  /// 记录类模块的成功结果卡与查询卡可挂快操作；习惯的幂等撤销卡也可操作。
  /// 失败、待确认与无记录的卡不挂。
  bool get supportsRecordActions =>
      (status == ToolStatus.ok ||
          (module == CardModule.habits &&
              status == ToolStatus.cancelled &&
              kind == CardKind.result &&
              recordId != null &&
              recordId!.isNotEmpty)) &&
      confirm == null &&
      (kind == CardKind.result || kind == CardKind.query) &&
      _recordActionModules.contains(module);

  /// Existing live receipts already carry their identity in view/undo actions.
  String? get quickRecordId {
    if (!supportsRecordActions) return null;
    final stored = recordId;
    if (stored != null && stored.isNotEmpty) return stored;
    for (final action in actions) {
      if (action.payload['module'] == module.name &&
          const {'view', 'edit', 'undo'}.contains(action.id)) {
        final id = action.payload['id'];
        if (id is String && id.isNotEmpty) return id;
      }
    }
    return null;
  }

  /// 复制一份并替换给定字段（卡片原地迁移用：确认卡 → 结果卡）。
  CardPayload copyWith({
    CardKind? kind,
    CardModule? module,
    String? summary,
    String? statusLabel,
    ToolStatus? status,
    List<CardField>? fields,
    List<CardRow>? rows,
    List<CardAction>? actions,
    List<CardDisclosure>? disclosures,
    String? failureReason,
    bool? edited,
    String? pageHint,
    ConfirmInfo? confirm,
    List<TrendPoint>? trend,
    String? recordId,
    bool clearFailureReason = false,
    bool clearConfirm = false,
  }) {
    return CardPayload(
      kind: kind ?? this.kind,
      module: module ?? this.module,
      summary: summary ?? this.summary,
      statusLabel: statusLabel ?? this.statusLabel,
      status: status ?? this.status,
      fields: fields ?? this.fields,
      rows: rows ?? this.rows,
      actions: actions ?? this.actions,
      disclosures: disclosures ?? this.disclosures,
      failureReason: clearFailureReason
          ? null
          : (failureReason ?? this.failureReason),
      edited: edited ?? this.edited,
      pageHint: pageHint ?? this.pageHint,
      confirm: clearConfirm ? null : (confirm ?? this.confirm),
      trend: trend ?? this.trend,
      recordId: recordId ?? this.recordId,
      linkId: linkId,
    );
  }

  /// Persist the visual snapshot and safe record references in local history.
  ///
  /// Candidate payloads, action payloads, and confirmation IDs can trigger
  /// writes, so they are deliberately omitted. Pending confirmations are
  /// rendered as closed after a process restart. Successful record references
  /// (todo / habit / ledger / note / weight / expiry) are retained only for
  /// re-reading current records, not replaying old actions.
  Map<String, Object?> toHistoryJson() {
    final pendingConfirmation = status == ToolStatus.confirmPending;
    final closedConfirmation =
        status == ToolStatus.confirmPending || confirm != null;
    final hasLiveActions = actions.isNotEmpty;
    final disablePendingInteraction =
        closedConfirmation ||
        ((kind == CardKind.candidates || status == ToolStatus.needsInput) &&
            hasLiveActions);
    return <String, Object?>{
      'kind': kind.name,
      'module': module.name,
      'summary': closedConfirmation ? (confirm?.question ?? summary) : summary,
      'statusLabel': disablePendingInteraction ? '应用重启后已关闭' : statusLabel,
      'status': disablePendingInteraction
          ? ToolStatus.cancelled.name
          : status.name,
      if (quickRecordId != null) 'recordId': quickRecordId,
      if (linkId != null) 'linkId': linkId,
      'fields': <Map<String, Object?>>[
        for (final field in fields)
          <String, Object?>{
            'label': field.label,
            'value': field.value,
            'numeric': field.numeric,
            if (module == CardModule.briefing && field.pinned) 'pinned': true,
            if (module == CardModule.briefing && field.route == 'ledger')
              'route': field.route,
          },
      ],
      'rows': <Map<String, Object?>>[
        for (final row in rows)
          <String, Object?>{
            'title': row.title,
            if (row.tag != null) 'tag': row.tag,
            if (row.value != null) 'value': row.value,
            if (row.desc != null) 'desc': row.desc,
            if (supportsRecordActions && row.payload['id'] is String)
              'recordId': row.payload['id'],
          },
      ],
      'disclosures': <Map<String, Object?>>[
        if (linkId == null || !disablePendingInteraction)
          for (final disclosure in disclosures)
            <String, Object?>{
              'text': disclosure.text,
              if (disclosure.tone != null) 'tone': disclosure.tone,
            },
        if (pendingConfirmation && confirm != null) ...<Map<String, Object?>>[
          <String, Object?>{'text': confirm!.scope},
          <String, Object?>{'text': confirm!.irreversible, 'tone': 'danger'},
        ],
        if (hasLiveActions && (!supportsRecordActions || quickRecordId == null))
          <String, Object?>{
            'text': linkId != null
                ? '历史卡片仅供查看，请在联动记录中处理。'
                : '历史卡片仅供查看，请在新消息中重新发起操作。',
          },
      ],
      if (failureReason != null) 'failureReason': failureReason,
      if (pageHint != null && module != CardModule.expiry) 'pageHint': pageHint,
      'trend': <Map<String, Object?>>[
        for (final point in trend)
          <String, Object?>{'month': point.month, 'amountFen': point.amountFen},
      ],
    };
  }

  /// Make an inert snapshot suitable for a history provider, including
  /// in-memory test/session providers that do not cross JSON storage.
  CardPayload historySnapshot() => fromHistoryJson(toHistoryJson())!;

  /// Decode a visual history snapshot. Unknown or malformed snapshots are
  /// ignored as an optional field; executable actions are never restored.
  static CardPayload? fromHistoryJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      final kind = CardKind.values.byName(raw['kind'] as String);
      final module = CardModule.values.byName(raw['module'] as String);
      final status = ToolStatus.values.byName(raw['status'] as String);
      final summary = raw['summary'] as String;
      final statusLabel = raw['statusLabel'] as String;
      final allowsReferences =
          (status == ToolStatus.ok ||
              (module == CardModule.habits &&
                  status == ToolStatus.cancelled &&
                  kind == CardKind.result &&
                  raw['recordId'] is String &&
                  (raw['recordId']! as String).isNotEmpty)) &&
          (kind == CardKind.result || kind == CardKind.query) &&
          _recordActionModules.contains(module);
      final fields = _historyList(raw['fields'], (item) {
        return CardField(
          label: item['label'] as String,
          value: item['value'] as String,
          numeric: item['numeric'] == true,
          pinned: module == CardModule.briefing && item['pinned'] == true,
          route: module == CardModule.briefing && item['route'] == 'ledger'
              ? 'ledger'
              : null,
        );
      });
      final rows = _historyList(raw['rows'], (item) {
        return CardRow(
          title: item['title'] as String,
          tag: item['tag'] as String?,
          value: item['value'] as String?,
          desc: item['desc'] as String?,
          payload: allowsReferences && item['recordId'] is String
              ? <String, Object>{'id': item['recordId']! as String}
              : const <String, Object>{},
        );
      });
      final disclosures = _historyList(raw['disclosures'], (item) {
        return CardDisclosure(
          text: item['text'] as String,
          tone: item['tone'] as String?,
        );
      });
      final trend = _historyList(raw['trend'], (item) {
        return TrendPoint(
          month: item['month'] as String,
          amountFen: item['amountFen'] as int,
        );
      });
      final failureReason = raw['failureReason'];
      final edited = raw['edited'];
      final pageHint = raw['pageHint'];
      if (failureReason != null && failureReason is! String) return null;
      if (edited != null && edited is! bool) return null;
      if (pageHint != null && pageHint is! String) return null;
      return CardPayload(
        kind: kind,
        module: module,
        summary: summary,
        statusLabel: statusLabel,
        status: status,
        fields: fields,
        rows: rows,
        disclosures: disclosures,
        failureReason: failureReason as String?,
        edited: edited == true,
        pageHint: pageHint as String?,
        trend: trend,
        linkId: module == CardModule.todo && raw['linkId'] is String
            ? raw['linkId'] as String
            : null,
        recordId: allowsReferences && raw['recordId'] is String
            ? raw['recordId']! as String
            : null,
      );
    } on Object {
      return null;
    }
  }

  static List<T> _historyList<T>(
    Object? raw,
    T Function(Map<Object?, Object?> item) decode,
  ) {
    if (raw is! List) throw const FormatException('Invalid card list');
    return <T>[
      for (final item in raw)
        if (item is Map<Object?, Object?>)
          decode(item)
        else
          throw const FormatException('Invalid card item'),
    ];
  }
}

/// 候选偏好卡 · 「确认生效」动作 id（P1-D 裁决 9：对话内新卡专用文案）。
///
/// ⚠️ 记忆页既有确认卡仍用「确认生效 / 不用此条」的按钮文案与页面内动作
///   （`personal_memory_page.dart`），本卡是**新**的对话内卡片，动作 id 独立。
const String preferenceCandidateConfirmActionId = 'preference_confirm';

/// 候选偏好卡 · 「不用记」动作 id（P1-D 裁决 9）。
const String preferenceCandidateRejectActionId = 'preference_reject';

/// 候选偏好卡动作 payload 里的偏好 id 键（确认 / 放弃时按 id 现读条目）。
const String preferenceCandidateIdPayloadKey = 'preferenceId';

/// 对话内候选偏好确认卡（设计 1.3.6「提议呈现」/ 工单裁决 9）。
///
/// 只呈现一条**待确认**提议：摘要行是「要不要记下「标题」？」问句（卡片条目
/// 只渲染卡片、不渲染消息气泡文本，问句必须进卡片才看得见），字段区给分类与
/// 内容，披露行给来源说明；动作为「确认生效 / 不用记」两个。用户点确认前
/// 不生效、不进上下文（设计 1.4「不自动写库」）。
///
/// ⚠️ 卡片状态用 [ToolStatus.confirmPending]、状态文案「待确认」——状态不只
///   靠颜色表意（DoD 38）。
/// ⚠️ 动作 payload 只带稳定 id [preferenceCandidateIdPayloadKey]，不带条目
///   快照：确认 / 放弃时按 id 现读当前条目，revision 校验交给命令层（避免拿
///   旧快照误改他条）。
CardPayload preferenceCandidateCard({
  required String preferenceId,
  int? expiresAt,
  required String categoryLabel,
  required String title,
  required String content,
  required String sourceDetail,
}) {
  return CardPayload(
    kind: CardKind.confirm,
    module: CardModule.preferenceCandidate,
    summary: '要不要记下「$title」？',
    statusLabel: '待确认',
    status: ToolStatus.confirmPending,
    fields: <CardField>[
      CardField(label: '分类', value: categoryLabel),
      CardField(label: '内容', value: content),
    ],
    actions: <CardAction>[
      CardAction(
        id: preferenceCandidateConfirmActionId,
        label: '确认生效',
        payload: <String, Object>{
          preferenceCandidateIdPayloadKey: preferenceId,
        },
      ),
      CardAction(
        id: preferenceCandidateRejectActionId,
        label: '不用记',
        destructive: true,
        payload: <String, Object>{
          preferenceCandidateIdPayloadKey: preferenceId,
        },
      ),
    ],
    disclosures: <CardDisclosure>[
      CardDisclosure(text: '来源：$sourceDetail'),
      if (expiresAt != null)
        CardDisclosure(
          text:
              '候选有效至 ${DateTime.fromMillisecondsSinceEpoch(expiresAt).toString().substring(0, 16)}',
        ),
      const CardDisclosure(text: '确认前不会生效，也不会用在对话里。'),
    ],
  );
}
