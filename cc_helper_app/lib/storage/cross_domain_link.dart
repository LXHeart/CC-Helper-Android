// 主信封中的联动记录由 agent 仓储读写，StorageService 直接导出，
// DataOps 恢复时也要逐行校验。纯数据模型和解析放在 storage 层共享，
// 仅依赖 Dart，避免存储层反向依赖 agent。

/// 已决历史保留上限。待确认建议不占历史名额。
const int kCrossDomainLinkMaxRecords = 200;

/// 运行、导出和恢复共用同一计数口径。
bool exceedsLinkHistoryLimit(Iterable<CrossDomainLink> links) =>
    links
        .where((item) => item.status != CrossDomainLinkStatus.suggested)
        .length >
    kCrossDomainLinkMaxRecords;

/// 联动规则（**三条**；键值稳定，进联动记录与开关）。
enum CrossDomainRule {
  /// 物品 3 天内到期 → 待办建议。
  expiryTodo('expiry_todo', '物品到期 → 待办'),

  /// 待办逾期 → 次日简报置顶。
  overdueBriefing('overdue_briefing', '待办逾期 → 简报置顶'),

  /// 习惯连续中断 3 天 → 简报中性事实提示。
  habitBreak('habit_break', '习惯中断 → 简报提示');

  const CrossDomainRule(this.key, this.label);

  /// 规则键（进联动记录）。
  final String key;

  /// 规则中文名（呈现用）。
  final String label;

  /// 由键取规则；不认识 → null（不猜）。
  static CrossDomainRule? byKey(String? key) {
    for (final rule in CrossDomainRule.values) {
      if (rule.key == key) return rule;
    }
    return null;
  }
}

/// 联动记录状态。
enum CrossDomainLinkStatus {
  /// 待确认（建议已生成，尚未落库）。
  suggested('suggested', '待确认'),

  /// 已确认（建议已被接受；到期待办已落库）。
  confirmed('confirmed', '已确认'),

  /// 已忽略（用户点了「本次不用」；同一来源 + 同一日期不再重复建议）。
  dismissed('dismissed', '已忽略'),

  /// 已撤销（已确认生成的待办已被一键删除）。
  undone('undone', '已撤销'),

  /// 已在简报提示（规则 ②③ 的当日提示记录；不产生待确认）。
  noted('noted', '已在简报提示');

  const CrossDomainLinkStatus(this.key, this.label);

  /// 状态键（进联动记录）。
  final String key;

  /// 状态中文名（呈现用）。
  final String label;

  /// 由键取状态；不认识 → null（不猜）。
  static CrossDomainLinkStatus? byKey(String? key) {
    for (final status in CrossDomainLinkStatus.values) {
      if (status.key == key) return status;
    }
    return null;
  }
}

/// 一条联动记录（**持久化形态**；JSON 往返无损）。
class CrossDomainLink {
  /// 构造联动记录。
  const CrossDomainLink({
    required this.id,
    required this.rule,
    required this.status,
    required this.sourceId,
    required this.sourceName,
    required this.detail,
    required this.dateKey,
    required this.createdAtMs,
    this.sourceDate,
    this.targetTodoId,
    this.decidedAtMs,
  });

  /// 记录 id（确定性：`cd-<规则键>-<来源 id>-<来源日期>`；同键 upsert = 天然幂等）。
  final String id;

  /// 规则。
  final CrossDomainRule rule;

  /// 状态。
  final CrossDomainLinkStatus status;

  /// 来源实体 id（物品 id / 待办聚合键 `overdue` / 习惯 id）。
  final String sourceId;

  /// 来源实体名（物品名 / `逾期待办` / 习惯名；呈现用）。
  final String sourceName;

  /// 事实描述（中性陈述；呈现用）。
  final String detail;

  /// 记录归属自然日（`YYYY-MM-DD`）。
  final String dateKey;

  /// 创建时刻（毫秒）。
  final int createdAtMs;

  /// 来源日期（到期日 / 简报日 / 最后打卡日；去重键的一部分）。
  final String? sourceDate;

  /// 确认后生成的待办 id（仅规则 ① 已确认时有值；撤销用）。
  final String? targetTodoId;

  /// 用户决定的时刻（确认 / 忽略 / 撤销；毫秒；未决为 null）。
  final int? decidedAtMs;

  /// 复制一份并替换给定字段。
  CrossDomainLink copyWith({
    CrossDomainLinkStatus? status,
    String? targetTodoId,
    int? decidedAtMs,
    bool clearTargetTodoId = false,
  }) {
    return CrossDomainLink(
      id: id,
      rule: rule,
      status: status ?? this.status,
      sourceId: sourceId,
      sourceName: sourceName,
      detail: detail,
      dateKey: dateKey,
      createdAtMs: createdAtMs,
      sourceDate: sourceDate,
      targetTodoId: clearTargetTodoId
          ? null
          : (targetTodoId ?? this.targetTodoId),
      decidedAtMs: decidedAtMs ?? this.decidedAtMs,
    );
  }

  /// 序列化（进主信封）。
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'rule': rule.key,
    'status': status.key,
    'sourceId': sourceId,
    'sourceName': sourceName,
    'detail': detail,
    'dateKey': dateKey,
    'createdAtMs': createdAtMs,
    if (sourceDate != null) 'sourceDate': sourceDate,
    if (targetTodoId != null) 'targetTodoId': targetTodoId,
    if (decidedAtMs != null) 'decidedAtMs': decidedAtMs,
  };

  /// 反序列化（脏数据 → null = 该条损坏，跳过不炸整表）。
  static CrossDomainLink? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rule = CrossDomainRule.byKey(raw['rule'] as String?);
    final status = CrossDomainLinkStatus.byKey(raw['status'] as String?);
    final id = raw['id'];
    final sourceId = raw['sourceId'];
    final sourceName = raw['sourceName'];
    final detail = raw['detail'];
    final dateKey = raw['dateKey'];
    final createdAtMs = raw['createdAtMs'];
    if (rule == null ||
        status == null ||
        id is! String ||
        id.isEmpty ||
        sourceId is! String ||
        sourceId.isEmpty ||
        sourceName is! String ||
        detail is! String ||
        dateKey is! String ||
        createdAtMs is! num) {
      return null;
    }
    return CrossDomainLink(
      id: id,
      rule: rule,
      status: status,
      sourceId: sourceId,
      sourceName: sourceName,
      detail: detail,
      dateKey: dateKey,
      createdAtMs: createdAtMs.toInt(),
      sourceDate: raw['sourceDate'] as String?,
      targetTodoId: raw['targetTodoId'] as String?,
      decidedAtMs: raw['decidedAtMs'] is num
          ? (raw['decidedAtMs'] as num).toInt()
          : null,
    );
  }
}

/// 联动备份的字段闭集。三个可空字段允许缺省或显式为 null。
const Set<String> kCrossDomainLinkFields = <String>{
  'id',
  'rule',
  'status',
  'sourceId',
  'sourceName',
  'detail',
  'dateKey',
  'createdAtMs',
  'sourceDate',
  'targetTodoId',
  'decidedAtMs',
};

/// 按盘上顺序解析整表。重复 id、坏行或会被 fromJson 静默改写的时间均拒绝。

Map<String, CrossDomainLink>? parseCrossDomainLinksStrict(Object? raw) {
  if (raw is! List) return null;
  final links = <String, CrossDomainLink>{};
  for (final row in raw) {
    if (row is! Map || !row.keys.every(kCrossDomainLinkFields.contains)) {
      return null;
    }
    final CrossDomainLink? link;
    try {
      link = CrossDomainLink.fromJson(row);
    } on Object {
      // 非字符串枚举、可选字段类型错误和无法转成整数的数值也算坏行。
      return null;
    }
    if (link == null ||
        links.containsKey(link.id) ||
        row['createdAtMs'] != link.createdAtMs ||
        row['decidedAtMs'] != link.decidedAtMs) {
      return null;
    }
    links[link.id] = link;
  }
  return links;
}
