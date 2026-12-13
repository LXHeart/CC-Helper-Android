/// P1-2 记忆升级 · 偏好层（第二层）。
///
/// 与事实层（[PersonalMemory]，50 条逐条记忆）并列的独立信封：
/// 结构化偏好（作息 / 饮食忌口 / 消费习惯 / 常用地点），**每次只写一条、
/// 需用户确认才生效**。未确认的提议（[PreferenceStatus.pending]）只保存在
/// 本机，绝不随请求发送；只有 [PreferenceStatus.active] 的偏好才参与
/// 对话上下文匹配，且匹配口径与事实层一致（匹配才发送、发送前可见）。
///
/// 来源与生效时间全程可查：[source] 说明提议从哪来（手动记录 / 对话纠错），
/// [sourceDetail] 记一句话的来处，[confirmedAt] 记用户确认生效的时刻；
/// 停用（[PreferenceStatus.disabled]）与忘记（删除）都是一键操作。
///
/// P1-D 增补：[confidence] 记可信度（手动记录 1.0 / 对话纠错 0.7 /
/// 候选提议 0.5），[expiresAt] 记过期时刻（`null` = 不过期）；旧数据没有
/// 这两个键时，[decode] 按 [source] 补默认值，不判损坏。
enum PreferenceCategory {
  /// 作息（如起床 / 睡眠时间、免打扰偏好以外的作息习惯）。
  schedule,

  /// 饮食忌口（如不吃辣、不吃香菜）。
  diet,

  /// 消费习惯（如买菜常去的渠道、记账口径偏好）。
  spending,

  /// 常用地点（如常去的超市、健身房）。
  places,

  /// 其他结构化偏好。
  other;

  /// 存储值（稳定，不随枚举顺序变）。
  String get storageValue => switch (this) {
    PreferenceCategory.schedule => 'schedule',
    PreferenceCategory.diet => 'diet',
    PreferenceCategory.spending => 'spending',
    PreferenceCategory.places => 'places',
    PreferenceCategory.other => 'other',
  };

  /// 中文名（记忆页展示用）。
  String get label => switch (this) {
    PreferenceCategory.schedule => '作息',
    PreferenceCategory.diet => '饮食忌口',
    PreferenceCategory.spending => '消费习惯',
    PreferenceCategory.places => '常用地点',
    PreferenceCategory.other => '其他',
  };

  /// 存储值 → 分类；不认识返回 null（不猜）。
  static PreferenceCategory? fromStorage(String value) {
    for (final category in PreferenceCategory.values) {
      if (category.storageValue == value) return category;
    }
    return null;
  }
}

/// 偏好状态机：提议 →（用户确认）→ 生效 →（一键停用）→ 停用 →（再确认）→ 生效。
enum PreferenceStatus {
  /// 已提议、待用户确认；不参与对话、不发送。
  pending,

  /// 已确认生效；匹配到才随请求发送。
  active,

  /// 已停用；保留在本机，不再参与对话。
  disabled;

  /// 存储值（稳定）。
  String get storageValue => switch (this) {
    PreferenceStatus.pending => 'pending',
    PreferenceStatus.active => 'active',
    PreferenceStatus.disabled => 'disabled',
  };

  /// 中文名（记忆页展示用）。
  String get label => switch (this) {
    PreferenceStatus.pending => '待确认',
    PreferenceStatus.active => '已生效',
    PreferenceStatus.disabled => '已停用',
  };

  /// 存储值 → 状态；不认识返回 null（不猜）。
  static PreferenceStatus? fromStorage(String value) {
    for (final status in PreferenceStatus.values) {
      if (status.storageValue == value) return status;
    }
    return null;
  }
}

/// 一条结构化偏好（P1-2 偏好层）。
class UserPreference {
  /// 构造一条偏好；[confirmedAt] 只有确认生效后才有值。
  ///
  /// [confidence] 缺省按手动记录的 `1.0`（对话检测路显式传 `0.5`，
  /// 确认时按来源重算）；[expiresAt] 缺省 `null`（不过期）。
  const UserPreference({
    required this.id,
    required this.category,
    required this.title,
    required this.content,
    required this.status,
    required this.source,
    required this.sourceDetail,
    required this.createdAt,
    required this.updatedAt,
    this.confirmedAt,
    this.confidence = 1.0,
    this.expiresAt,
    this.revision = 1,
  });

  /// 稳定 id。
  final String id;

  /// 结构化分类（作息 / 饮食忌口 / 消费习惯 / 常用地点 / 其他）。
  final PreferenceCategory category;

  /// 短标题（≤40 字）。
  final String title;

  /// 偏好内容（≤500 字）。
  final String content;

  /// 当前状态（待确认 / 已生效 / 已停用）。
  final PreferenceStatus status;

  /// 提议来源：`manual`（记忆页手动记录）或 `correction`（对话纠错沉淀）。
  final String source;

  /// 来源说明（一句话，如“对话中提到不吃辣”；≤200 字）。
  final String sourceDetail;

  /// 提议时刻（毫秒）。
  final int createdAt;

  /// 最后修改时刻（毫秒）。
  final int updatedAt;

  /// 用户确认生效的时刻（毫秒；待确认时为 null）。
  final int? confirmedAt;

  /// 可信度（0–1 的两位小数）：手动记录 `1.0`、对话纠错 `0.7`、
  /// 候选提议 `0.5`（设计 1.3.2 表）。
  final double confidence;

  /// 过期时刻（毫秒）；`null` = 不过期。过期判断在读侧现算，不做后台清理。
  final int? expiresAt;

  /// 单调版本号（ stale 编辑校验用）。
  final int revision;

  /// 是否已生效（只有 active 才参与对话匹配）。
  bool get isActive => status == PreferenceStatus.active;

  /// 来源对应的默认可信度（设计 1.3.2 表）：手动记录 `1.0`、对话纠错 `0.7`。
  ///
  /// 候选提议的 `0.5` 由生成方显式传入，不取本默认。
  static double defaultConfidenceFor(String source) =>
      source == 'correction' ? 0.7 : 1.0;

  /// 存储形态。
  ///
  /// 两个新字段总是带出：`expiresAt` 为 `null` 时也写成 `null`（= 不过期），
  /// 读侧不再需要按来源推断「缺失」。
  Map<String, Object?> toJson() {
    final confirmed = confirmedAt;
    return <String, Object?>{
      'id': id,
      'category': category.storageValue,
      'title': title,
      'content': content,
      'status': status.storageValue,
      'source': source,
      'sourceDetail': sourceDetail,
      'confidence': confidence,
      'expiresAt': expiresAt,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      ...?confirmed == null
          ? null
          : <String, Object>{'confirmedAt': confirmed},
      'revision': revision,
    };
  }

  /// 严格解码；畸形记录返回 null（不静默丢弃，由读侧按损坏处理）。
  static UserPreference? decode(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final category = raw['category'];
    final title = raw['title'];
    final content = raw['content'];
    final status = raw['status'];
    final source = raw['source'];
    final sourceDetail = raw['sourceDetail'];
    final createdAt = raw['createdAt'];
    final updatedAt = raw['updatedAt'];
    final confirmedAt = raw['confirmedAt'];
    final rawConfidence = raw['confidence'];
    final rawExpiresAt = raw['expiresAt'];
    final hasConfidence = raw.containsKey('confidence');
    final revision = raw['revision'];
    final parsedCategory = category is String
        ? PreferenceCategory.fromStorage(category)
        : null;
    final parsedStatus = status is String
        ? PreferenceStatus.fromStorage(status)
        : null;
    if (id is! String ||
        id.trim().isEmpty ||
        parsedCategory == null ||
        title is! String ||
        title.trim().isEmpty ||
        title.length > 40 ||
        content is! String ||
        content.trim().isEmpty ||
        content.length > 500 ||
        parsedStatus == null ||
        source is! String ||
        (source != 'manual' && source != 'correction') ||
        sourceDetail is! String ||
        sourceDetail.length > 200 ||
        createdAt is! int ||
        createdAt < 0 ||
        updatedAt is! int ||
        updatedAt < createdAt ||
        (confirmedAt != null &&
            (confirmedAt is! int ||
                confirmedAt < createdAt ||
                parsedStatus == PreferenceStatus.pending)) ||
        (parsedStatus != PreferenceStatus.pending && confirmedAt == null) ||
        (hasConfidence &&
            !(rawConfidence is num &&
                rawConfidence >= 0 &&
                rawConfidence <= 1)) ||
        (rawExpiresAt != null &&
            (rawExpiresAt is! int || rawExpiresAt <= 0)) ||
        revision is! int ||
        revision < 1) {
      return null;
    }
    // 新键缺失 → 按来源补默认（旧数据不判损坏）；键存在时上面已严格校验。
    final resolvedConfidence = hasConfidence
        ? (rawConfidence as num).toDouble()
        : defaultConfidenceFor(source);
    final resolvedExpiresAt = rawExpiresAt as int?;
    return UserPreference(
      id: id,
      category: parsedCategory,
      title: title,
      content: content,
      status: parsedStatus,
      source: source,
      sourceDetail: sourceDetail,
      createdAt: createdAt,
      updatedAt: updatedAt,
      confirmedAt: confirmedAt as int?,
      confidence: resolvedConfidence,
      expiresAt: resolvedExpiresAt,
      revision: revision,
    );
  }
}
